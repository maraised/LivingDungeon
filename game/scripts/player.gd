class_name Player
extends Node3D
## First- and third-person camera rig with two movement modes:
##   smooth free walk (default): arrows move relative to the look direction,
##     mouse looks, time crawls while standing still (VoxHack style)
##   turn-based steps: the camera aims at one of the 8 neighbouring squares
##     (mouse/touch look, or Left/Right to turn the aim by 45 degrees); that
##     square is highlighted and Up steps into it. Down steps backwards.
##     On touch an 8-way pad (hud.gd) steps one square per tap; the stick is
##     only used in smooth mode. Fast taps are queued: up to TURN_BUFFER_MAX
##     steps wait while the current slide finishes, then run one after another.
## W A S D is never read here: those keys go to NetHack as its own commands.
## On touch screens a tap without a drag is reported to the game (tap to move),
## on PC a left click is (click to move).

const EYE := 1.68
## The knight model's 1.80 m bounding box is measured to the tip of its raised
## sword; the helmet / body top is only about 1.34 m then. Scale the figure
## so the helmet reaches 1.80 m and the first-person eye height (1.68 m) sits
## inside the head instead of 0.34 m above it.
const AVATAR_BODY_SCALE := 1.345
const WALK_SPEED := 3.5
const RADIUS := 0.34
const MOUSE_SENS := 0.0022
const TOUCH_SENS := 0.0042
const TAP_SLOP := 14.0          # px a touch may move and still count as a tap
const TAP_MS := 450             # longest touch press that still counts as a tap
const PITCH_LIMIT := 1.2
const STEP_TIME := 0.12
const TURN_BUFFER_MAX := 3      # taps remembered while a step is still sliding
const THIRD_DIST := 4.1
const SECTOR := PI * 0.25      # 45 degrees: one of 8 aim directions

var game: Node
var dungeon: Dungeon
var cam: Camera3D
var hud = null       # Hud (look test) or NHud (NetHack frontend)
## NetHack mode: the camera rig only aims and reports step wishes; NetHack
## itself resolves every move and the token follows the probe's hero cell.
var nh_mode := false

var yaw := 0.0
var pitch := -0.08
var third_person := false
var velocity := Vector3.ZERO
var world_rate := 0.12        # 0.12 while still, 1.0 while moving (smooth mode)
var moving := false
var busy_step := false
var turn_queue: Array[Vector2i] = []   # buffered step directions (world cells)
var trauma := 0.0
var step_hop_t := 1.0
var attack_cool := 0.0
var bump_cool := 0.0

var avatar: Node3D
var avatar_hop: Node3D
var avatar_idle: Node3D
var lantern: OmniLight3D
var avatar_model_loaded := false

# test hook (used by the headless self test): x = strafe right, y = forward
var test_move := Vector2.ZERO

# touch controls
var joy_vec := Vector2.ZERO
var joy_index := -1
var joy_base := Vector2.ZERO
var joy_pos := Vector2.ZERO
var look_index := -1
var look_last := Vector2.ZERO
var _tap_index := -1            # touch being watched for a tap (tap to move)
var _tap_start := Vector2.ZERO
var _tap_ms := 0
var _tap_moved := false

# NetHack token: in VoxHack mode the free walk controller (nh_main._walk_tick)
# moves the body itself (nh_walk_moving = a free-walk step happened this frame);
# this glide path is used for travel, turn-based steps and every NetHack-driven
# move (nh_place). nh_path holds the cell centres NetHack has reported and the
# token has not reached yet.
const VOX_STEP_SEC := 0.6      # travel glide: seconds per 2.4 m cell at full speed (4 m/s)
const TB_STEP_SEC := 0.2       # seconds per cell in turn-based mode
const NH_SETTLE_SEC := 0.09    # quick pull-back/alignment to a cell centre
var nh_path: Array[Vector3] = []
var nh_speed_scale := 1.0      # 0.35..1.0: gentle joystick tilt walks slower
var nh_moving := false
var nh_walk_moving := false    # the VoxHack free walk moved the body this frame
var _nh_seg_from := Vector3.ZERO
var _nh_seg_len := 1.0
var _nh_settle_from := Vector3.ZERO
var _nh_settle_to := Vector3.ZERO
var _nh_settle_t := -1.0       # >= 0: a quick settle to a cell centre is running
var _nh_settle_dur := NH_SETTLE_SEC

var _step_tween: Tween
var _aim_tween: Tween
var _avatar_t := 0.0


func _ready() -> void:
	_build_avatar()
	lantern = OmniLight3D.new()
	lantern.name = "Lantern"
	lantern.light_color = Color(1.0, 0.72, 0.45)
	lantern.light_energy = 1.9
	lantern.omni_range = 11.5
	lantern.omni_attenuation = 1.25
	lantern.position = Vector3(0.0, 1.5, 0.0)
	add_child(lantern)
	# Capture the mouse on desktop only; touch screens use drag-to-look.
	if DisplayServer.get_name() != "headless" and not OS.has_feature("mobile") and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_avatar() -> void:
	avatar = Node3D.new()
	avatar.name = "Avatar"
	add_child(avatar)
	avatar_hop = Node3D.new()
	avatar.add_child(avatar_hop)
	avatar_idle = Node3D.new()
	avatar_hop.add_child(avatar_idle)
	var fig := ModelUtil.make_figure("res://assets/models/NH_At_Ritter.glb", 1.8, false, Vector3(0.0, 0.0, 1.75))
	if fig != null:
		avatar_model_loaded = true
		fig.scale = Vector3.ONE * AVATAR_BODY_SCALE
		avatar_idle.add_child(fig)
	var sh_tex := TexUtil.load_image_texture("res://assets/textures/contact_shadow.png")
	if sh_tex != null:
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		var sm := TexUtil.unshaded_alpha(Color(0.0, 0.0, 0.0, 0.55), sh_tex)
		var sh := MeshInstance3D.new()
		sh.mesh = q
		sh.material_override = sm
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(1.35, 1.35, 1.0))
		sh.transform = Transform3D(b, Vector3(0.0, 0.025, 0.0))
		avatar.add_child(sh)
	avatar.visible = false


# ------------------------------------------------------------------ setup / reset

func reset_to_cell(cell: Vector2i) -> void:
	if _step_tween:
		_step_tween.kill()
		_step_tween = null
	if _aim_tween:
		_aim_tween.kill()
		_aim_tween = null
	busy_step = false
	turn_queue.clear()
	nh_path.clear()
	_nh_settle_t = -1.0
	nh_moving = false
	nh_walk_moving = false
	nh_speed_scale = 1.0
	step_hop_t = 1.0
	velocity = Vector3.ZERO
	joy_vec = Vector2.ZERO
	joy_index = -1
	look_index = -1
	_tap_index = -1
	test_move = Vector2.ZERO
	position = dungeon.cell_center(cell)
	world_rate = 0.12
	trauma = 0.0
	avatar.visible = third_person
	if hud != null:
		hud.set_crosshair(not third_person)
		hud.set_joystick(false, Vector2.ZERO, Vector2.ZERO)
	# start looking east toward the first door
	look_toward(dungeon.cell_center(Vector2i(8, 4)) + Vector3(0.0, 1.5, 0.0))


func look_toward(target: Vector3) -> void:
	var eye := position + Vector3(0.0, EYE, 0.0)
	var d := target - eye
	yaw = atan2(-d.x, -d.z)
	pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -PITCH_LIMIT, PITCH_LIMIT)


## NetHack mode: NetHack reports the cell the hero now stands on. Add it to
## the glide path (nh_path); _process glides the token through the path at a
## constant speed. `snap` = jump there at once (start, level change,
## teleport): a target that is not next to the queued cell also snaps.
func nh_place(cell: Vector2i, snap := false) -> void:
	turn_queue.clear()
	velocity = Vector3.ZERO
	var target := dungeon.cell_center(cell)
	if snap or position.distance_to(target) > Dungeon.CELL * 1.75:
		_nh_jump(target)
		return
	if nh_path.is_empty():
		if position.distance_to(target) < 0.02:
			position = target
			return
		_nh_append(target)
		return
	var tail: Vector3 = nh_path[nh_path.size() - 1]
	if tail.distance_to(target) < 0.05:
		return                     # already queued
	if tail.distance_to(target) <= Dungeon.CELL * 1.75:
		_nh_append(target)         # next cell of the walk: queue it seamlessly
		return
	_nh_jump(target)               # far away: teleport, stairs, level change


func _nh_jump(target: Vector3) -> void:
	nh_path.clear()
	_nh_settle_t = -1.0
	nh_moving = false
	nh_walk_moving = false
	position = target
	_nh_seg_from = target
	_nh_seg_len = 1.0
	step_hop_t = 1.0


func _nh_append(target: Vector3) -> void:
	_nh_settle_t = -1.0
	if nh_path.is_empty():
		_nh_seg_from = position
		_nh_seg_len = maxf(0.01, _nh_seg_from.distance_to(target))
	nh_path.append(target)


## Append one waypoint (a cell centre) to the constant-speed glide path. The
## walk controller starts a predicted step this way: the glide starts at once
## and NetHack confirms it during the glide.
func nh_append_point(target: Vector3) -> void:
	if nh_path.is_empty() and position.distance_to(target) < 0.02:
		position = target
		return
	_nh_append(target)


## Stop at once where the token is (the player let go of the stick or key).
## The token may rest between two cell centres; nh_main resumes from there.
func nh_freeze() -> void:
	nh_path.clear()
	_nh_settle_t = -1.0
	nh_moving = false
	nh_walk_moving = false
	busy_step = false
	step_hop_t = 1.0


## Quick, smooth pull onto `target` (a cell centre): used when the player let
## go early or NetHack refuses a predicted step. Never a jump.
func nh_settle_to(target: Vector3, duration := NH_SETTLE_SEC) -> void:
	nh_path.clear()
	var d := position.distance_to(target)
	if d < 0.01:
		position = target
		_nh_settle_t = -1.0
		nh_moving = false
		busy_step = false
		step_hop_t = 1.0
		return
	_nh_settle_from = position
	_nh_settle_to = target
	_nh_settle_dur = clampf(duration, 0.02, 0.35)
	_nh_settle_t = 0.0


## True when the token stands still at `target` (nothing queued, not settling).
func nh_at(target: Vector3, eps := 0.05) -> bool:
	return nh_path.is_empty() and _nh_settle_t < 0.0 and position.distance_to(target) <= eps


## True while the token glides or settles toward a queued waypoint.
func nh_busy() -> bool:
	return not nh_path.is_empty() or _nh_settle_t >= 0.0


## Seconds until the token reaches the end of the queued glide path (0 when it
## stands still). nh_main uses this to send the next step key just in time.
func nh_glide_time_left() -> float:
	if nh_path.is_empty():
		return 0.0
	var speed := _nh_speed()
	if speed <= 0.001:
		return 0.0
	var d := position.distance_to(nh_path[0])
	for i in range(1, nh_path.size()):
		d += nh_path[i - 1].distance_to(nh_path[i])
	return d / speed


func _nh_speed() -> float:
	var cell_sec: float = TB_STEP_SEC if game.turn_based else VOX_STEP_SEC
	return Dungeon.CELL * clampf(nh_speed_scale, 0.2, 1.0) / cell_sec


## Constant-speed glide along nh_path (called every frame in NetHack mode).
func _advance_nh_glide(delta: float) -> void:
	if _nh_settle_t >= 0.0:
		_nh_settle_t += delta
		var t := clampf(_nh_settle_t / _nh_settle_dur, 0.0, 1.0)
		var e := t * t * (3.0 - 2.0 * t)
		position = _nh_settle_from.lerp(_nh_settle_to, e)
		nh_moving = true
		busy_step = true
		step_hop_t = t
		if t >= 1.0:
			position = _nh_settle_to
			_nh_settle_t = -1.0
			nh_moving = false
			busy_step = false
			step_hop_t = 1.0
		return
	nh_moving = false
	if nh_path.is_empty():
		busy_step = false
		step_hop_t = 1.0
		return
	nh_moving = true
	busy_step = true
	var remaining := _nh_speed() * delta
	var guard := 0
	while remaining > 0.0 and not nh_path.is_empty() and guard < 4:
		guard += 1
		var target: Vector3 = nh_path[0]
		var d: Vector3 = target - position
		var dist := d.length()
		if dist <= remaining:
			position = target
			remaining -= dist
			nh_path.remove_at(0)
			_nh_seg_from = target
			if not nh_path.is_empty():
				_nh_seg_len = maxf(0.01, _nh_seg_from.distance_to(nh_path[0]))
		else:
			position += d / dist * remaining
			remaining = 0.0
	if nh_path.is_empty():
		busy_step = false
		step_hop_t = 1.0
	else:
		# hop phase = progress from the last cell centre to the next one
		var seg: float = maxf(0.01, _nh_seg_len)
		step_hop_t = clampf(1.0 - position.distance_to(nh_path[0]) / seg, 0.0, 1.0)


func snap_to_cell() -> void:
	if _step_tween:
		_step_tween.kill()
		_step_tween = null
	if _aim_tween:
		_aim_tween.kill()
		_aim_tween = null
	busy_step = false
	turn_queue.clear()
	nh_path.clear()
	_nh_settle_t = -1.0
	nh_moving = false
	nh_walk_moving = false
	step_hop_t = 1.0
	velocity = Vector3.ZERO
	position = dungeon.cell_center(dungeon.cell_of(position))
	_nh_seg_from = position


func look_dir() -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


# ------------------------------------------------------------------ aim (turn-based target)

## 8-way direction the camera faces. Sector 0 = north (-Z), 2 = west (-X),
## 4 = south (+Z), 6 = east (+X); odd numbers are diagonals.
func aim_sector() -> int:
	return posmod(roundi(yaw / SECTOR), 8)


func sector_dir(k: int) -> Vector2i:
	var a := float(k) * SECTOR
	return Vector2i(roundi(-sin(a)), roundi(-cos(a)))


func aim_dir() -> Vector2i:
	return sector_dir(aim_sector())


## Cell the camera points at: the square highlighted in turn-based mode.
func aim_cell() -> Vector2i:
	return dungeon.cell_of(position) + aim_dir()


## Turns the aim (and with it the camera) one square to the left (step = +1)
## or right (step = -1). Costs no turn.
func aim_turn(step: int) -> void:
	if _aim_tween:
		_aim_tween.kill()
	var target := (roundf(yaw / SECTOR) + float(step)) * SECTOR
	_aim_tween = create_tween()
	_aim_tween.tween_property(self, "yaw", target, 0.11).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## VoxHack mode: free view turn from the arrow keys (radians, + = left).
func turn_view(amount: float) -> void:
	if _aim_tween:
		_aim_tween.kill()
		_aim_tween = null
	yaw += amount


## Turn-based mode: snap the camera to the nearest 45 degree aim square.
func snap_aim_to_sector() -> void:
	if _aim_tween:
		_aim_tween.kill()
		_aim_tween = null
	yaw = roundf(yaw / SECTOR) * SECTOR


func add_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)


func toggle_view() -> void:
	third_person = not third_person
	avatar.visible = third_person
	if third_person:
		pitch = clampf(pitch, -0.85, 0.7)
	if hud != null:
		hud.set_crosshair(not third_person)
		hud.show_message("View: third person" if third_person else "View: first person")


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	# The pull-up map does not block movement: arrow keys keep working while it
	# is open (tap keys, the pad and the arrows are handled elsewhere).
	if game.get("nh_mode") == true and game.get("commands_open") == true:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not game.dead:
			var mm := event as InputEventMouseMotion
			_cancel_aim_tween()
			yaw -= mm.relative.x * MOUSE_SENS
			pitch = clampf(pitch - mm.relative.y * MOUSE_SENS, -PITCH_LIMIT, PITCH_LIMIT)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# mouse clicks emulated from a touch screen are ignored here: a tap is
		# handled as a real touch below (tap to move)
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and mb.device != InputEvent.DEVICE_ID_EMULATION:
			if nh_mode:
				# PC click to move: with a captured mouse the click point is the
				# screen centre (the crosshair); with a free pointer it is the
				# pointer position, and the mouse is captured again
				if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					game.player_click(get_viewport().get_visible_rect().size * 0.5)
				else:
					game.player_click(mb.position)
					if not bool(game.get("commands_open")):
						Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				game.player_attack()
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if nh_mode and game.has_method("nh_stop_auto"):
			game.nh_stop_auto()
		if key.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif key.keycode == KEY_TAB:
			toggle_view()
		elif game.turn_based and not game.dead:
			# Up steps into the highlighted square, Down steps backwards on tap;
			# Left/Right turn the aim by 45 degrees. In NetHack mode the key
			# goes to NetHack (nh_step_dir); the look test moves the token itself.
			match key.keycode:
				KEY_UP:
					turn_step_dir(Vector2i(0, 1))
				KEY_DOWN:
					turn_step_dir(Vector2i(0, -1))
				KEY_LEFT:
					aim_turn(1)
				KEY_RIGHT:
					aim_turn(-1)
	elif event is InputEventScreenTouch:
		_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_drag(event as InputEventScreenDrag)


func _touch(e: InputEventScreenTouch) -> void:
	var vs := get_viewport().get_visible_rect().size
	if e.pressed:
		_tap_index = e.index
		_tap_start = e.position
		_tap_ms = Time.get_ticks_msec()
		_tap_moved = false
		# the left drag stick walks in smooth free-walk mode (the look test and
		# NetHack VoxHack mode); turn-based mode uses the 8-way pad instead.
		if not game.turn_based and joy_index == -1 and e.position.x < vs.x * 0.45 and e.position.y > vs.y * 0.42:
			joy_index = e.index
			joy_base = e.position
			joy_pos = e.position
			joy_vec = Vector2.ZERO
			hud.set_joystick(true, joy_base, joy_pos)
		elif look_index == -1:
			look_index = e.index
			look_last = e.position
	else:
		if e.index == joy_index:
			cancel_joystick()
		elif e.index == look_index:
			look_index = -1
		if e.index == _tap_index:
			_tap_index = -1
			# a tap (no drag) on the 3D view walks there in NetHack mode
			if nh_mode and not _tap_moved and Time.get_ticks_msec() - _tap_ms <= TAP_MS:
				game.player_click(e.position)


func cancel_joystick() -> void:
	joy_index = -1
	joy_vec = Vector2.ZERO
	if hud != null:
		hud.set_joystick(false, Vector2.ZERO, Vector2.ZERO)


func _drag(e: InputEventScreenDrag) -> void:
	if game.dead:
		return
	if e.index == _tap_index and (e.position - _tap_start).length() > TAP_SLOP:
		_tap_moved = true    # a drag (look or stick), not a tap
	if e.index == joy_index:
		var off := e.position - joy_base
		var maxr := 88.0
		if off.length() > maxr:
			off = off.normalized() * maxr
		joy_pos = joy_base + off
		# screen y points down: flip it so +y means "pushed up" (forward)
		joy_vec = Vector2(off.x, -off.y) / maxr
		if joy_vec.length() < 0.16:
			joy_vec = Vector2.ZERO
		hud.set_joystick(true, joy_base, joy_pos)
	elif e.index == look_index:
		var d := e.position - look_last
		look_last = e.position
		_cancel_aim_tween()
		yaw -= d.x * TOUCH_SENS
		pitch = clampf(pitch - d.y * TOUCH_SENS, -PITCH_LIMIT, PITCH_LIMIT)


func _cancel_aim_tween() -> void:
	if _aim_tween:
		_aim_tween.kill()
		_aim_tween = null


# ------------------------------------------------------------------ turn-based steps

func _world_dir_from_input(inp: Vector2i) -> Vector2i:
	if inp == Vector2i.ZERO:
		return Vector2i.ZERO
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var w := fwd * float(inp.y) + right * float(inp.x)
	if w.length() < 0.01:
		return Vector2i.ZERO
	return sector_dir(roundi(atan2(-w.x, -w.z) / SECTOR))


func _solid_cell(c: Vector2i) -> bool:
	var t := dungeon.type_at(c)
	return t == Dungeon.T.ROCK or t == Dungeon.T.PILLAR


## One full turn-based step toward `input` (x = right, y = forward relative to
## the look), in any of 8 directions. With nothing else pressed, Up is a step
## into the highlighted square the camera aims at.
##
## Fast tapping: while the last step is still sliding, taps wait in
## `turn_queue` (up to TURN_BUFFER_MAX) and run one after another as soon as
## the slide ends. Nothing locks the player out after a step, so tapping as
## fast as you like keeps the knight moving; blocked taps are simply dropped.
func turn_step_dir(input: Vector2i) -> void:
	if not game.turn_based or game.dead or input == Vector2i.ZERO:
		return
	if game.map_open and not nh_mode:
		return
	var dir := _world_dir_from_input(input)
	if dir == Vector2i.ZERO:
		return
	if nh_mode:
		# real NetHack: send the direction key; NetHack resolves the step
		game.nh_step_dir(dir)
		return
	if busy_step:
		if turn_queue.size() < TURN_BUFFER_MAX:
			turn_queue.append(dir)
		return
	_do_turn_step(dir)


## Resolves one step in world direction `dir`: slide, attack, open a door,
## bump the stairs or do nothing. A floor step ends with the monsters' turn.
func _do_turn_step(dir: Vector2i) -> void:
	var from_cell: Vector2i = dungeon.cell_of(position)
	var target: Vector2i = from_cell + dir
	# no diagonal squeeze between two solid corner cells (NetHack rule)
	if dir.x != 0 and dir.y != 0:
		if _solid_cell(from_cell + Vector2i(dir.x, 0)) and _solid_cell(from_cell + Vector2i(0, dir.y)):
			return
	var typ := dungeon.type_at(target)
	if typ == Dungeon.T.ROCK or typ == Dungeon.T.PILLAR:
		return
	if typ == Dungeon.T.STAIRS:
		game.bump_stairs()
		return
	var mon: LivingMonster = game.monster_at_cell(target)
	if mon != null:
		game.player_attack_monster(mon, true)
		return
	if typ == Dungeon.T.DOOR and not dungeon.is_door_open(target):
		game.on_step_into_closed_door(target)
		return
	# free floor cell: slide there, then let the turn resolve
	busy_step = true
	step_hop_t = 0.0
	_step_tween = create_tween()
	_step_tween.tween_property(self, "position", dungeon.cell_center(target), STEP_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _step_tween.finished
	_step_tween = null
	busy_step = false
	game.after_player_step()
	# a tap that came in during the slide runs at once (fast tapping)
	while not busy_step and not turn_queue.is_empty() and game.turn_based and not game.dead and not game.map_open:
		_do_turn_step(turn_queue.pop_front())


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	attack_cool = maxf(0.0, attack_cool - delta)
	bump_cool = maxf(0.0, bump_cool - delta)
	trauma = maxf(0.0, trauma - delta * 1.7)
	if busy_step:
		step_hop_t = minf(1.0, step_hop_t + delta / STEP_TIME)

	if nh_mode:
		# NetHack: the hero token only follows the cells NetHack reports
		# (nh_place). Time stands still unless NetHack gets a command.
		world_rate = 1.0
		velocity = Vector3.ZERO
		if game.turn_based and (joy_index != -1 or joy_vec != Vector2.ZERO):
			cancel_joystick()
		_advance_nh_glide(delta)
		moving = nh_moving or (nh_walk_moving and not nh_busy())
	elif game.turn_based:
		# look test, turn-based demo steps
		world_rate = 1.0
		velocity = Vector3.ZERO
		moving = false
		if joy_index != -1 or joy_vec != Vector2.ZERO:
			cancel_joystick()
	else:
		if game.dead:
			velocity = velocity.move_toward(Vector3.ZERO, delta * 20.0)
			moving = false
		else:
			_smooth_move(delta)

	var view_text := "Third person" if third_person else "First person"
	var mode_text := "Turn-based steps" if game.turn_based else "Smooth free walk"
	hud.set_status(view_text, mode_text, world_rate, game.turn_based, game.player_hp, game.player_max_hp)
	_update_avatar(delta)
	_update_camera()


func _smooth_input() -> Vector2:
	if game.map_open:
		return Vector2.ZERO
	if test_move.length() > 0.001:
		return test_move.limit_length(1.0)
	var v := Vector2.ZERO
	v.x = (1.0 if Input.is_action_pressed("ui_right") else 0.0) - (1.0 if Input.is_action_pressed("ui_left") else 0.0)
	v.y = (1.0 if Input.is_action_pressed("ui_up") else 0.0) - (1.0 if Input.is_action_pressed("ui_down") else 0.0)
	v += joy_vec
	return v.limit_length(1.0)


func _smooth_move(delta: float) -> void:
	var inp := _smooth_input()
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var want := fwd * inp.y + right * inp.x
	if want.length() > 1.0:
		want = want.normalized()
	velocity = velocity.lerp(want * WALK_SPEED, 1.0 - exp(-12.0 * delta))
	var step := velocity * delta
	if absf(step.x) > 0.00001:
		_try_axis(Vector3(step.x, 0.0, 0.0))
	if absf(step.z) > 0.00001:
		_try_axis(Vector3(0.0, 0.0, step.z))
	moving = velocity.length() > 0.25
	var target_rate := 1.0 if (moving or inp.length() > 0.05) else 0.12
	world_rate = lerpf(world_rate, target_rate, 1.0 - exp(-6.0 * delta))


func _try_axis(d: Vector3) -> void:
	var cand := position + d
	var hit := dungeon.blocking_at(cand, RADIUS)
	if not hit.blocked:
		if _monster_block(cand, d):
			if d.x != 0.0:
				velocity.x = 0.0
			if d.z != 0.0:
				velocity.z = 0.0
			return
		position = cand
		return
	if d.x != 0.0:
		velocity.x = 0.0
	if d.z != 0.0:
		velocity.z = 0.0
	match str(hit.kind):
		"door":
			if bump_cool <= 0.0:
				bump_cool = 0.25
				game.bump_door(hit.cell)
		"stairs":
			if bump_cool <= 0.0:
				bump_cool = 0.6
				game.bump_stairs()


func _monster_block(cand: Vector3, d: Vector3) -> bool:
	var dir := d.normalized()
	var probe := cand + dir * (RADIUS + 0.05)
	probe.y = 0.0
	var mon: LivingMonster = game.monster_at_cell(dungeon.cell_of(probe))
	if mon == null:
		return false
	if mon.position.distance_to(Vector3(cand.x, 0.0, cand.z)) > 1.5:
		return false
	if attack_cool <= 0.0:
		attack_cool = 0.55
		game.player_attack_monster(mon, false)
	return true


func _update_avatar(delta: float) -> void:
	_avatar_t += delta
	avatar.rotation.y = yaw
	var hop_y := 0.0
	if busy_step and step_hop_t < 1.0:
		hop_y = sin(PI * clampf(step_hop_t, 0.0, 1.0)) * 0.14
	elif not game.turn_based and moving:
		hop_y = absf(sin(_avatar_t * 9.0)) * 0.07
	avatar_hop.position.y = hop_y
	var s: float = sin(_avatar_t * 1.7)
	avatar_idle.scale = Vector3(1.0 + 0.012 * s, 1.0 + 0.022 * s, 1.0 + 0.012 * s)
	avatar_hop.rotation.x = -0.05 if (moving and not game.turn_based) else 0.0


func _update_camera() -> void:
	var fwd := look_dir()
	var shake := Vector3.ZERO
	if trauma > 0.001:
		var tm := Time.get_ticks_msec() * 0.001
		var s2 := trauma * trauma * 0.07
		shake = Vector3(sin(tm * 61.0) + sin(tm * 37.0) * 0.5, sin(tm * 53.0) * 0.8, cos(tm * 47.0)) * s2
	if not third_person:
		# no head bob or hop in first person: the view stays level
		var eye_pos := position + Vector3(0.0, EYE, 0.0)
		cam.position = eye_pos + shake
		cam.look_at(eye_pos + shake + fwd, Vector3.UP)
		cam.rotation.z += trauma * trauma * 0.03 * sin(Time.get_ticks_msec() * 0.043)
	else:
		var tp := clampf(pitch, -0.85, 0.72)
		var fwd3 := Vector3(-sin(yaw) * cos(tp), sin(tp), -cos(yaw) * cos(tp))
		var pivot := position + Vector3(0.0, 1.55, 0.0)
		var allowed := THIRD_DIST
		for i in range(1, 25):
			var dist: float = THIRD_DIST * float(i) / 24.0
			var sample := pivot - fwd3 * dist
			if dungeon.is_solid_point(sample):
				# stop 0.3 m in front of the obstacle so the near plane stays
				# clear of the wall it would otherwise touch
				allowed = maxf(0.3, THIRD_DIST * float(i - 1) / 24.0 - 0.3)
				break
		var cam_pos := pivot - fwd3 * allowed + shake
		var cramped := clampf((1.6 - allowed) / 1.6, 0.0, 1.0)
		if cramped > 0.0:
			# cramped (a wall, closed door or corridor right behind the knight):
			# lift the camera so it looks over the shoulder instead of clipping
			# into the geometry
			cam_pos.y += cramped * 1.3
		if cam_pos.y < 0.35:
			cam_pos.y = 0.35
		cam.position = cam_pos
		# in a cramped spot the camera turns toward the knight, so the avatar
		# stays in frame instead of dropping below it
		var look_far := cam_pos + shake * 0.25 + fwd3 * 4.0
		var look_hero := pivot - Vector3(0.0, 0.55, 0.0) + shake * 0.25
		cam.look_at(look_far.lerp(look_hero, cramped * 0.95), Vector3.UP)
		cam.rotation.z += trauma * trauma * 0.02 * sin(Time.get_ticks_msec() * 0.043)
