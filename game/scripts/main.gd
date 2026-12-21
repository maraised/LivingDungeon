extends Node3D
## Living Dungeon: look-and-feel test for a 3D NetHack front end.
## Godot 4.7, Mobile renderer. NetHack itself is NOT wired in yet.
##
## Controls
##   Arrows ............ move (Up/Down = along the look, Left/Right = strafe)
##   Turn-based ........ Left/Right turn the aim, Up steps into the lit square
##   Mouse ............. look; left click attacks (or recaptures the mouse)
##   Tab ............... first person <-> third person
##   G ................. smooth free walk <-> turn-based steps
##   M ................. map: open / close the pull-up map (the minimap is always there)
##   E ................. use (open/close the nearest door, look at the stairs)
##   R ................. reset the test
##   Touch ............. left-bottom joystick moves, drag elsewhere to look,
##                       on-screen buttons for View / Mode / Map / Attack / Use / Reset

const START_CELL := Vector2i(3, 5)

## heights: WeAreHack's curated sizes (same as SpeciesData.SPECIES:
## goblin 1.30 m, floating eye 1.50 m, jackal 1.00 m, hill orc 1.75 m,
## minotaur and gelatinous cube 2.60 m)
const MONSTER_DEFS: Array = [
	{"key": "goblin", "name": "goblin", "file": "NH_o_Goblin.glb", "hp": 2, "height": 1.30, "cell": Vector2i(6, 5), "interval": 1.15, "hop": 0.22, "tilt": [-6.00, 0.30, 2.69], "dmg": 1},
	{"key": "floating eye", "name": "floating eye", "file": "HK_E_SchwebendesAuge.glb", "hp": 1, "height": 1.50, "cell": Vector2i(5, 2), "interval": 1.6, "hop": 0.10, "float": true, "dmg": 1},
	{"key": "jackal", "name": "jackal", "file": "HK_J_Schakal.glb", "hp": 2, "height": 1.00, "cell": Vector2i(2, 7), "interval": 0.85, "hop": 0.24, "tilt": [8.25, 0.00, -0.50], "dmg": 1},
	{"key": "hill orc", "name": "hill orc", "file": "NH_o_Huegelork.glb", "hp": 3, "height": 1.75, "cell": Vector2i(19, 5), "interval": 1.25, "hop": 0.26, "tilt": [-0.25, 0.00, 0.00], "dmg": 2},
	{"key": "minotaur", "name": "minotaur", "file": "HK_m_Minotaurus.glb", "hp": 5, "height": 2.60, "cell": Vector2i(21, 5), "interval": 1.8, "hop": 0.32, "tilt": [4.25, 0.00, 0.50], "dmg": 2},
	{"key": "gelatinous cube", "name": "gelatinous cube", "file": "HK_g_Gallertwuerfel.glb", "hp": 4, "height": 2.60, "cell": Vector2i(22, 2), "interval": 2.2, "hop": 0.16, "jelly": true, "tilt": [1.00, 0.00, -0.25], "dmg": 2},
]

var dungeon: Dungeon
var fx: Fx
var player: Player
var hud: Hud
var camera: Camera3D
var monsters: Array = []

var turn_based := false
var map_open := false         # pull-up map is on screen; the world waits
var player_hp := 30
var player_max_hp := 30
var dead := false
var ai_paused := false

var _shadow_tex: Texture2D
var _stairs_msg_cool := 0.0
var _selftest_started := false
var _map_prev_captured := false


func _ready() -> void:
	randomize()
	_setup_environment()
	_shadow_tex = TexUtil.load_image_texture("res://assets/textures/contact_shadow.png")

	dungeon = Dungeon.new()
	dungeon.name = "Dungeon"
	add_child(dungeon)

	fx = Fx.new()
	fx.name = "Fx"
	add_child(fx)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 78.0
	camera.near = 0.05
	camera.far = 90.0
	add_child(camera)
	camera.make_current()

	player = Player.new()
	player.name = "Player"
	player.game = self
	player.dungeon = dungeon
	player.cam = camera
	add_child(player)

	hud = Hud.new()
	hud.name = "Hud"
	hud.dungeon = dungeon
	hud.player = player
	hud.main = self
	add_child(hud)
	player.hud = hud
	player.reset_to_cell(START_CELL)
	_spawn_monsters()

	hud.view_pressed.connect(player.toggle_view)
	hud.mode_pressed.connect(toggle_mode)
	hud.attack_pressed.connect(func(): player_attack())
	hud.use_pressed.connect(use_action)
	hud.reset_pressed.connect(reset_game)
	hud.pad_pressed.connect(player.turn_step_dir)
	hud.map_pressed.connect(toggle_map)
	hud.set_pad_mode(turn_based)
	hud.show_message("Living Dungeon test: six monsters, a door, stairs. Try everything.")
	if "--selftest" in OS.get_cmdline_user_args():
		_start_selftest.call_deferred()
	if "--shot" in OS.get_cmdline_user_args():
		var args := OS.get_cmdline_user_args()
		var idx := args.find("--shot")
		if idx + 1 < args.size():
			_start_shot_tour.call_deferred(args[idx + 1])


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.01, 0.016)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.40, 0.46, 0.66)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.055, 0.085)
	env.fog_density = 0.014
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)


func _spawn_monsters() -> void:
	for m in monsters:
		if is_instance_valid(m):
			m.queue_free()
	monsters.clear()
	for def in MONSTER_DEFS:
		var m := LivingMonster.new()
		m.name = "Monster_" + str(def.key).replace(" ", "_")
		add_child(m)
		m.build(def, def.cell, dungeon, _shadow_tex)
		monsters.append(m)


# ------------------------------------------------------------------ rules (test only)

func can_player_act() -> bool:
	return not dead and not map_open and not player.busy_step


func monster_at_cell(cell: Vector2i, ignore = null) -> LivingMonster:
	for m in monsters:
		if not is_instance_valid(m):
			continue
		if not m.alive or m == ignore:
			continue
		if m.cell == cell:
			return m
	return null


func toggle_mode() -> void:
	if dead:
		return
	turn_based = not turn_based
	if turn_based:
		player.snap_to_cell()
	else:
		player.turn_queue.clear()
	dungeon.set_turn_mode(turn_based)
	hud.set_pad_mode(turn_based)
	if turn_based:
		player.cancel_joystick()
		_update_highlight()
	hud.show_message("Movement: turn-based steps (tap the 8-way pad)" if turn_based else "Movement: smooth free walk (VoxHack style)")


## Open or close the pull-up map. While it is open the world waits: steps,
## attacks, Use/Reset/Mode keys and the smooth-mode monsters are all paused.
func toggle_map() -> void:
	if dead and not map_open:
		return
	map_open = not map_open
	if map_open:
		_map_prev_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		player.cancel_joystick()
		player.look_index = -1
	hud.set_map_open(map_open)
	if DisplayServer.get_name() != "headless" and not OS.has_feature("mobile") and not OS.has_feature("web"):
		if map_open:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif _map_prev_captured and not dead:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if k.keycode == KEY_M and not dead:
			toggle_map()
			get_viewport().set_input_as_handled()
		elif k.keycode == KEY_ESCAPE and map_open:
			toggle_map()
			get_viewport().set_input_as_handled()


## Turn-based only: light up the square the camera aims at. Gold = floor,
## red = monster, blue = stairs, grey = pillar; walls are not highlighted.
func _update_highlight() -> void:
	var tcell: Vector2i = player.aim_cell()
	var typ := dungeon.type_at(tcell)
	if typ == Dungeon.T.ROCK:
		dungeon.clear_highlight()
		return
	var col := Color(1.0, 0.82, 0.45)
	if typ == Dungeon.T.PILLAR:
		col = Color(0.68, 0.66, 0.62)
	elif typ == Dungeon.T.STAIRS:
		col = Color(0.55, 0.75, 1.0)
	elif monster_at_cell(tcell) != null:
		col = Color(1.0, 0.36, 0.28)
	dungeon.set_highlight(tcell, col)


func _best_attack_target() -> LivingMonster:
	var origin: Vector3 = player.position + Vector3(0.0, 1.4, 0.0)
	var fwd: Vector3 = player.look_dir()
	fwd.y = 0.0
	fwd = fwd.normalized()
	var best: LivingMonster = null
	var best_d := 1e9
	for m in monsters:
		if not is_instance_valid(m) or not m.alive:
			continue
		var to := Vector3(m.position.x, origin.y, m.position.z) - origin
		var d := to.length()
		if d > 2.9:
			continue
		var dirn := to / maxf(d, 0.001)
		if fwd.dot(dirn) < 0.4:
			continue
		if d < best_d:
			best_d = d
			best = m
	return best


## Left click / Attack button: hit the nearest monster in front of the player.
func player_attack() -> void:
	if not can_player_act():
		return
	var target := _best_attack_target()
	if target != null:
		player_attack_monster(target, true)
	else:
		hud.show_message("You swing at nothing.")
		player.add_shake(0.08)
		if turn_based:
			after_player_action()


## Bump or click attack on one monster. `from_action` = this uses the player's turn.
func player_attack_monster(mon: LivingMonster, from_action := true) -> void:
	if dead or not is_instance_valid(mon) or not mon.alive:
		return
	var dir := mon.position - player.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.001 else Vector3(0, 0, -1)
	mon.face(player.position)
	var res: Dictionary = mon.take_hit(1, dir, fx)
	player.add_shake(0.16)
	if bool(res.dead):
		hud.show_message("You kill the %s!" % mon.display_name)
	else:
		hud.show_message("You hit the %s. (%d/%d)" % [mon.display_name, int(res.hp), mon.max_hp])
	if turn_based and from_action:
		after_player_action()


func after_player_step() -> void:
	after_player_action()


## After any turn-based action: every monster takes its turn at once. There is
## no player lockout, so the next tap or step can follow at any speed.
func after_player_action() -> void:
	if dead or not turn_based:
		return
	_monsters_take_turn()


func _monsters_take_turn() -> void:
	if ai_paused:
		return
	for m in monsters.duplicate():
		if dead:
			break
		if is_instance_valid(m) and m.alive:
			_monster_act(m)


func _monster_act(m: LivingMonster) -> void:
	if dead or not m.alive:
		return
	var pcell: Vector2i = dungeon.cell_of(player.position)
	var d := pcell - m.cell
	var manhattan := absi(d.x) + absi(d.y)
	var dist_world := Vector2(player.position.x - m.position.x, player.position.z - m.position.z).length()
	if manhattan > 10 and dist_world > 12.0:
		return
	if manhattan <= 1 or dist_world < 1.8:
		m.do_attack(player.position + Vector3(0.0, 1.3, 0.0), dungeon)
		_damage_player(m.damage, m.display_name)
		return
	# step toward the player: preferred axis first, then the other
	var options: Array = []
	if absi(d.x) >= absi(d.y):
		options = [Vector2i(int(signi(d.x)), 0), Vector2i(0, int(signi(d.y)))]
	else:
		options = [Vector2i(0, int(signi(d.y))), Vector2i(int(signi(d.x)), 0)]
	for step in options:
		var st: Vector2i = step
		if st == Vector2i.ZERO:
			continue
		var tgt: Vector2i = m.cell + st
		var typ := dungeon.type_at(tgt)
		if typ == Dungeon.T.DOOR:
			if not dungeon.is_door_open(tgt):
				if dungeon.set_door_open(tgt, true, true):
					hud.show_message("The %s opens the door." % m.display_name)
				return
		elif typ != Dungeon.T.FLOOR:
			continue
		if monster_at_cell(tgt, m) != null:
			continue
		m.start_hop(tgt, dungeon)
		return


func bump_door(cell: Vector2i) -> void:
	if dungeon.set_door_open(cell, true, true):
		hud.show_message("You open the door.")


func on_step_into_closed_door(cell: Vector2i) -> bool:
	if not dungeon.set_door_open(cell, true, true):
		return false
	hud.show_message("You open the door.")
	after_player_action()
	return true


func bump_stairs() -> void:
	if _stairs_msg_cool > 0.0:
		return
	_stairs_msg_cool = 1.5
	hud.show_message("Stairs down. In the full game, NetHack changes levels here.")


func use_action() -> void:
	if dead:
		return
	var cell = dungeon.nearest_door(player.position, 2.9)
	if cell != null:
		var opening := not dungeon.is_door_open(cell)
		if not opening and dungeon.cell_of(player.position) == cell:
			hud.show_message("You stand in the doorway.")
			return
		dungeon.set_door_open(cell, opening, true)
		hud.show_message("You open the door." if opening else "You close the door.")
		if turn_based:
			after_player_action()
		return
	if player.position.distance_to(dungeon.cell_center(dungeon.stairs_cell())) < 3.0:
		_stairs_msg_cool = 0.0
		bump_stairs()
		return
	hud.show_message("Nothing to use here.")


func _damage_player(amount: int, source_name: String) -> void:
	if dead:
		return
	player_hp = maxi(0, player_hp - amount)
	player.add_shake(0.45)
	hud.flash_damage()
	hud.show_message("The %s hits you! (-%d HP)" % [source_name, amount])
	if player_hp <= 0:
		_die()


func _die() -> void:
	dead = true
	player.turn_queue.clear()
	dungeon.clear_highlight()
	hud.set_dead(true, "You die...\nPress R or tap Reset")
	hud.show_message("You die...")


func reset_game() -> void:
	dead = false
	player_hp = player_max_hp
	ai_paused = false
	fx.clear_splats()
	dungeon.reset_doors()
	player.reset_to_cell(START_CELL)
	_spawn_monsters()
	hud.set_dead(false)
	hud.show_message("Fresh start.")


# ------------------------------------------------------------------ main loop

func _process(delta: float) -> void:
	_stairs_msg_cool = maxf(0.0, _stairs_msg_cool - delta)
	var rate := 1.0
	if not turn_based:
		rate = player.world_rate
	if map_open:
		rate = 0.0   # pull-up map: monsters stop moving and acting
	for m in monsters:
		if not is_instance_valid(m):
			continue
		m.rate = rate
		m.player_pos = player.position
		if turn_based or dead or ai_paused or not m.alive:
			continue
		m.act_timer += delta * rate
		if m.act_timer >= m.interval and not m.hopping:
			m.act_timer = 0.0
			_monster_act(m)
	if turn_based and not dead:
		_update_highlight()
	else:
		dungeon.clear_highlight()


func _unhandled_input(event: InputEvent) -> void:
	if map_open:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if k.keycode == KEY_G:
			toggle_mode()
		elif k.keycode == KEY_E:
			use_action()
		elif k.keycode == KEY_R:
			reset_game()


# ------------------------------------------------------------------ headless self test

func _st_check(fails: Array, ok: bool, label: String) -> void:
	if ok:
		print("SELFTEST pass: ", label)
	else:
		fails.append(label)
		print("SELFTEST FAIL: ", label)


func _start_selftest() -> void:
	if _selftest_started:
		return
	_selftest_started = true
	var fails: Array = []
	print("SELFTEST begin")
	await get_tree().process_frame
	await get_tree().process_frame

	# ---- start state
	_st_check(fails, monsters.size() == 6, "six monsters spawned")
	var all_alive := true
	var all_models := true
	for m in monsters:
		if not is_instance_valid(m) or not m.alive:
			all_alive = false
		if not is_instance_valid(m) or not m.model_loaded:
			all_models = false
	_st_check(fails, all_alive, "all monsters alive at start")
	_st_check(fails, all_models, "all six monster GLB models decoded")
	_st_check(fails, player.avatar_model_loaded, "knight avatar GLB model decoded")
	_st_check(fails, dungeon.cells.size() == 137, "dungeon cells built (%d)" % dungeon.cells.size())
	_st_check(fails, dungeon.doors.size() == 2, "two doors registered")
	_st_check(fails, dungeon.theme_key_at(Vector2i(3, 5)) == "doom", "Room A uses the Dungeons of Doom theme")
	_st_check(fails, dungeon.theme_key_at(Vector2i(19, 5)) == "mines", "Room B uses the Gnomish Mines theme")
	var themes_ok := true
	for key in Themes.TABLE:
		var th: Dictionary = Themes.TABLE[key]
		for tex_key in ["wall", "floor", "corridor"]:
			var base: String = th[tex_key]
			for suffix in ["_diff.jpg", "_nor_gl.jpg", "_rough.jpg"]:
				if TexUtil.load_image_texture("res://assets/textures/" + base + suffix) == null:
					themes_ok = false
	_st_check(fails, themes_ok, "all %d theme texture sets load" % Themes.TABLE.size())
	var blocked_wall: Dictionary = dungeon.blocking_at(dungeon.cell_center(Vector2i(5, 0)), Player.RADIUS)
	_st_check(fails, bool(blocked_wall.blocked) and str(blocked_wall.kind) == "rock", "rock cell blocks movement")
	var door_block: Dictionary = dungeon.blocking_at(dungeon.cell_center(Vector2i(9, 4)), Player.RADIUS)
	_st_check(fails, bool(door_block.blocked) and str(door_block.kind) == "door", "closed door blocks movement")

	player_hp = 500
	player_max_hp = 500
	ai_paused = true

	# ---- smooth free walk: walk forward (Up arrow) into the closed door at (9,4)
	_st_check(fails, not turn_based, "starts in smooth free-walk mode")
	player.position = dungeon.cell_center(Vector2i(8, 4))
	player.velocity = Vector3.ZERO
	player.test_move = Vector2(0.0, 0.0)
	player.yaw = -PI * 0.5     # face east (+X)
	player.pitch = 0.0
	player.world_rate = 1.0
	await get_tree().process_frame
	player.test_move = Vector2(0.0, 1.0)
	await get_tree().create_timer(1.3).timeout
	player.test_move = Vector2.ZERO
	_st_check(fails, dungeon.is_door_open(Vector2i(9, 4)), "smooth walk: bumping a closed door opens it")
	_st_check(fails, player.position.x > 10.0 * Dungeon.CELL, "smooth walk: player walked through the doorway into the corridor (x=%.2f)" % player.position.x)
	await get_tree().create_timer(0.6).timeout
	_st_check(fails, player.world_rate < 0.3, "smooth walk: time crawls when standing still (rate=%.2f)" % player.world_rate)

	# ---- touch stick: pushing up (finger moves up the glass) walks forward
	player.position = dungeon.cell_center(Vector2i(12, 4))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5      # face east along the corridor
	player.pitch = 0.0
	player.world_rate = 1.0
	await get_tree().process_frame
	var joy_start_x: float = player.position.x
	# positions relative to the real viewport (100x100 in --headless, 1280x720 on a phone)
	var vs: Vector2 = player.get_viewport().get_visible_rect().size
	var jbase := Vector2(vs.x * 0.2, vs.y * 0.85)
	var jdrag := Vector2(jbase.x, jbase.y - vs.y * 0.6)   # finger moves up the glass
	var touch_ev := InputEventScreenTouch.new()
	touch_ev.index = 0
	touch_ev.pressed = true
	touch_ev.position = jbase
	player._unhandled_input(touch_ev)
	var drag_ev := InputEventScreenDrag.new()
	drag_ev.index = 0
	drag_ev.position = jdrag
	player._unhandled_input(drag_ev)
	await get_tree().create_timer(0.45).timeout
	var joy_vec_up: Vector2 = player.joy_vec
	var joy_end_x: float = player.position.x
	var rel_ev := InputEventScreenTouch.new()
	rel_ev.index = 0
	rel_ev.pressed = false
	rel_ev.position = jdrag
	player._unhandled_input(rel_ev)
	await get_tree().process_frame
	_st_check(fails, joy_vec_up.y > 0.4, "touch stick: pushing up gives forward input (joy.y=%.2f)" % joy_vec_up.y)
	_st_check(fails, joy_end_x > joy_start_x + 0.4, "touch stick: pushing up walks forward, not backward (dx=%.2f)" % (joy_end_x - joy_start_x))
	_st_check(fails, absf(player.joy_vec.x) < 0.01 and absf(player.joy_vec.y) < 0.01, "touch stick: releasing it clears the input")

	# ---- toggle to turn-based; snap to the cell centre; centre dots + highlight appear
	player.position = dungeon.cell_center(Vector2i(12, 4))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5
	player.pitch = 0.0
	_st_check(fails, not dungeon.squares_root.visible, "smooth mode: square centre dots are hidden")
	_st_check(fails, not hud.pad.visible, "smooth mode: 8-way touch pad is hidden")
	toggle_mode()
	await get_tree().process_frame
	_st_check(fails, turn_based, "Mode toggle switches to turn-based")
	var pcell: Vector2i = dungeon.cell_of(player.position)
	_st_check(fails, player.position.distance_to(dungeon.cell_center(pcell)) < 0.01, "turn-based: player snapped to a cell centre")
	_st_check(fails, dungeon.squares_root.visible, "turn-based: square centre dots are shown")
	_st_check(fails, player.aim_dir() == Vector2i(1, 0) and player.aim_cell() == Vector2i(13, 4), "aim: camera facing east targets the east square (%s)" % str(player.aim_dir()))
	await get_tree().process_frame
	_st_check(fails, dungeon.highlight_cell() == Vector2i(13, 4), "turn-based: highlighted square is the aimed cell (%s)" % str(dungeon.highlight_cell()))

	# ---- turn-based: step into closed door opens it (uses the turn); next step enters
	player.position = dungeon.cell_center(Vector2i(8, 4))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5
	player.pitch = 0.0
	dungeon.set_door_open(Vector2i(9, 4), false, false)
	await get_tree().create_timer(0.05).timeout
	player.turn_step_dir(Vector2i(0, 1))
	await get_tree().create_timer(0.4).timeout
	_st_check(fails, dungeon.is_door_open(Vector2i(9, 4)), "turn-based: stepping into a closed door opens it")
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(8, 4), "turn-based: opening the door used the step")
	player.turn_step_dir(Vector2i(0, 1))
	await get_tree().create_timer(0.4).timeout
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(9, 4), "turn-based: next step walks into the doorway")

	# ---- aim turn (Left arrow) + Up steps diagonally into the highlighted square
	player.position = dungeon.cell_center(Vector2i(4, 4))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5 - 0.3   # roughly east, still in the east sector
	player.pitch = 0.0
	await get_tree().process_frame
	_st_check(fails, player.aim_cell() == Vector2i(5, 4), "aim: slightly off-centre look still targets the east square")
	player.aim_turn(1)             # one square to the left: north-east diagonal
	await get_tree().create_timer(0.3).timeout
	_st_check(fails, player.aim_dir() == Vector2i(1, -1), "aim turn: Left arrow turns the aim 45 degrees (%s)" % str(player.aim_dir()))
	await get_tree().process_frame
	_st_check(fails, dungeon.highlight_cell() == Vector2i(5, 3), "aim turn: highlight follows to the diagonal square (%s)" % str(dungeon.highlight_cell()))
	player.turn_step_dir(Vector2i(0, 1))
	await get_tree().create_timer(0.4).timeout
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(5, 3), "turn-based: Up steps diagonally into the highlighted square (%s)" % str(dungeon.cell_of(player.position)))
	# ---- 8-way touch pad (turn-based): one tap = one step, works in both views
	_st_check(fails, hud.pad.visible, "turn-based: 8-way touch pad is shown")
	var vs_pad: Vector2 = player.get_viewport().get_visible_rect().size
	var stick_touch := InputEventScreenTouch.new()
	stick_touch.index = 7
	stick_touch.pressed = true
	stick_touch.position = Vector2(vs_pad.x * 0.2, vs_pad.y * 0.85)
	player._unhandled_input(stick_touch)
	await get_tree().process_frame
	_st_check(fails, player.joy_index == -1 and player.joy_vec.length() < 0.01, "turn-based: the stick is off, the 8-way pad replaces it")
	var stick_up := InputEventScreenTouch.new()
	stick_up.index = 7
	stick_up.pressed = false
	stick_up.position = stick_touch.position
	player._unhandled_input(stick_up)
	await get_tree().process_frame
	player.position = dungeon.cell_center(Vector2i(3, 4))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5          # east
	await get_tree().process_frame
	hud.pad_buttons[Vector2i(0, 1)].button_down.emit()
	await get_tree().create_timer(0.4).timeout
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(4, 4), "turn pad: tapping Up steps into the highlighted square (%s)" % str(dungeon.cell_of(player.position)))
	await get_tree().process_frame
	hud.pad_buttons[Vector2i(1, 1)].button_down.emit()
	await get_tree().create_timer(0.4).timeout
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(5, 5), "turn pad: tapping Up-Right steps diagonally (%s)" % str(dungeon.cell_of(player.position)))
	await get_tree().process_frame
	hud.pad_buttons[Vector2i(-1, 0)].button_down.emit()
	await get_tree().create_timer(0.4).timeout
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(5, 4), "turn pad: tapping Left steps one square left (%s)" % str(dungeon.cell_of(player.position)))

	# ---- fast tapping: three taps in one burst all become steps (no lockout)
	player.position = dungeon.cell_center(Vector2i(3, 4))
	player.yaw = -PI * 0.5          # east, along a row of free floor cells
	player.snap_to_cell()
	await get_tree().process_frame
	hud.pad_buttons[Vector2i(0, 1)].button_down.emit()
	hud.pad_buttons[Vector2i(0, 1)].button_down.emit()
	hud.pad_buttons[Vector2i(0, 1)].button_down.emit()
	_st_check(fails, player.busy_step and player.turn_queue.size() == 2, "fast taps: taps during a slide wait in the queue (%d waiting)" % player.turn_queue.size())
	await get_tree().create_timer(0.7).timeout
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(6, 4) and not player.busy_step, "fast taps: three taps in one burst make three steps (%s)" % str(dungeon.cell_of(player.position)))

	# ---- minimap + pull-up map (prototypes)
	_st_check(fails, hud.minimap.visible and hud.minimap.size.x > 100.0, "minimap is shown in the top-right corner (%dx%d)" % [int(hud.minimap.size.x), int(hud.minimap.size.y)])
	_st_check(fails, not hud.map_overlay.visible, "big map starts closed")
	hud.map_button.pressed.emit()
	await get_tree().process_frame
	_st_check(fails, map_open and hud.map_overlay.visible and hud.big_map.visible, "Map button opens the pull-up map")
	var map_cell: Vector2i = dungeon.cell_of(player.position)
	player.turn_step_dir(Vector2i(0, 1))
	await get_tree().create_timer(0.2).timeout
	_st_check(fails, dungeon.cell_of(player.position) == map_cell and not player.busy_step, "open map pauses the game: steps do nothing")
	hud.map_button.pressed.emit()
	await get_tree().process_frame
	_st_check(fails, not map_open and not hud.map_overlay.visible and can_player_act(), "Map button closes the map and the game runs again")

	# ---- bump attack in turn-based + monsters take their turn
	var goblin: LivingMonster = monsters[0]
	_st_check(fails, is_instance_valid(goblin) and all_alive, "goblin still alive before combat test")
	player.position = dungeon.cell_center(Vector2i(5, 5))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5     # face east, goblin home cell (6,5) is straight ahead
	ai_paused = false
	await get_tree().process_frame
	var hp_before: int = goblin.hp
	var php_before: int = player_hp
	player.turn_step_dir(Vector2i(0, 1))
	await get_tree().create_timer(0.7).timeout
	_st_check(fails, goblin.hp < hp_before, "bump into a monster attacks it")
	_st_check(fails, player_hp < php_before or goblin.cell != Vector2i(6, 5), "monsters take their turn after the player's action")

	# ---- kill the goblin with clicks, expect blood on the floor
	ai_paused = true
	var guard := 0
	while is_instance_valid(goblin) and goblin.alive and guard < 12:
		guard += 1
		player_attack_monster(goblin, true)
		await get_tree().create_timer(0.5).timeout
	_st_check(fails, is_instance_valid(goblin) and not goblin.alive, "repeated hits kill the monster")
	_st_check(fails, fx.splats_root.get_child_count() > 0, "blood splats left on the floor (%d)" % fx.splats_root.get_child_count())
	var bursts := 0
	for c in fx.get_children():
		if c is CPUParticles3D:
			bursts += 1
	_st_check(fails, bursts > 0, "blood droplet burst spawned (%d)" % bursts)

	# ---- click attack cone (mouse button path): hill orc at (19,5), player just south of it
	var orc: LivingMonster = monsters[3]
	_st_check(fails, is_instance_valid(orc) and orc.alive, "hill orc alive for click test")
	player.position = dungeon.cell_center(Vector2i(19, 4))
	player.velocity = Vector3.ZERO
	player.yaw = PI            # face south (+Z) toward the orc
	player.pitch = 0.0
	await get_tree().process_frame
	var orc_hp: int = orc.hp
	player_attack()
	await get_tree().create_timer(0.3).timeout
	_st_check(fails, orc.hp < orc_hp, "click attack hits the monster in front")

	# ---- stairs block the step and show the message
	player.position = dungeon.cell_center(Vector2i(24, 4))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5     # east, toward the stairs alcove (25,4)
	player.pitch = 0.0
	await get_tree().create_timer(0.1).timeout
	player.turn_step_dir(Vector2i(0, 1))
	await get_tree().process_frame
	_st_check(fails, dungeon.cell_of(player.position) == Vector2i(24, 4), "stairs cell blocks the step")
	_st_check(fails, "Stairs" in hud.msg_label.text, "stairs bump shows a message")

	# ---- view toggle: first <-> third person
	player.toggle_view()
	await get_tree().create_timer(0.2).timeout
	_st_check(fails, player.third_person and player.avatar.visible, "third-person view shows the knight avatar")
	_st_check(fails, camera.position.distance_to(player.position) > 1.5, "third-person camera orbits behind the player")
	player.toggle_view()
	await get_tree().create_timer(0.2).timeout
	_st_check(fails, not player.third_person and not player.avatar.visible, "first-person view hides the avatar")
	_st_check(fails, camera.position.distance_to(player.position + Vector3(0, Player.EYE, 0)) < 0.3, "first-person camera sits at eye height")

	# ---- Use button toggles a nearby door
	player.position = dungeon.cell_center(Vector2i(8, 4))
	dungeon.set_door_open(Vector2i(9, 4), true, false)
	await get_tree().process_frame
	use_action()
	await get_tree().create_timer(0.1).timeout
	_st_check(fails, not dungeon.is_door_open(Vector2i(9, 4)), "Use closes a nearby open door")

	# ---- NetHack terrain features: every feature char gets a floor tile + 3D prop
	# (WeAreHack ships no feature models: these are procedural; the trap uses
	# WeAreHack's spike floor tile k_floor_tile_big_spikes.glb)
	var feat_dungeon := Dungeon.new()
	feat_dungeon.auto_test_map = false
	add_child(feat_dungeon)
	var frow: String = "." + FeatureModels.FEATURE_CHARS + "."
	var frows := PackedStringArray()
	frows.append(frow)
	for i in 20:
		frows.append(" ".repeat(79))
	feat_dungeon.load_nethack_map(frows, "doom", "feature-selftest")
	var feat_ok := true
	var feat_report := ""
	for i in FeatureModels.FEATURE_CHARS.length():
		var cc := Vector2i(i + 1, 0)
		var chx: String = FeatureModels.FEATURE_CHARS.substr(i, 1)
		var node: Node3D = feat_dungeon.features.get(cc)
		var mesh_count: int = ModelUtil.mesh_nodes(node).size() if node != null else 0
		if not feat_dungeon.cells.has(cc) or feat_dungeon.type_at(cc) == Dungeon.T.ROCK or mesh_count < 2:
			feat_ok = false
		feat_report += "%s:%d " % [chx, mesh_count]
	_st_check(fails, feat_ok, "NetHack features each build a floor cell and a 3D prop (%s)" % feat_report.strip_edges())
	var bars_cell := Vector2i(FeatureModels.FEATURE_CHARS.find("B") + 1, 0)
	var tree_cell := Vector2i(FeatureModels.FEATURE_CHARS.find("T") + 1, 0)
	var bridge_cell := Vector2i(FeatureModels.FEATURE_CHARS.find("=") + 1, 0)
	var fountain_cell := Vector2i(FeatureModels.FEATURE_CHARS.find("{") + 1, 0)
	var trap_cell := Vector2i(FeatureModels.FEATURE_CHARS.find("^") + 1, 0)
	var trap_node: Node3D = feat_dungeon.features.get(trap_cell)
	var trap_model_ok: bool = trap_node != null and trap_node.get_child_count() == 1 \
			and trap_node.get_child(0).get_child_count() > 0 and ModelUtil.mesh_nodes(trap_node).size() >= 1 \
			and ResourceLoader.exists("res://assets/items/" + FeatureModels.TRAP_MODEL)
	var bars_block: bool = bool(feat_dungeon.blocking_at(feat_dungeon.cell_center(bars_cell), Player.RADIUS).blocked)
	var tree_block: bool = bool(feat_dungeon.blocking_at(feat_dungeon.cell_center(tree_cell), Player.RADIUS).blocked)
	_st_check(fails, feat_dungeon.cells.has(bars_cell) and feat_dungeon.type_at(bars_cell) != Dungeon.T.ROCK and bars_block \
			and tree_block and not feat_dungeon.can_monster_enter(bars_cell) and not feat_dungeon.can_monster_enter(tree_cell) \
			and feat_dungeon.can_monster_enter(fountain_cell) and feat_dungeon.can_monster_enter(bridge_cell) \
			and feat_dungeon.can_monster_enter(Vector2i(0, 0)), \
			"bars 'B' and trees 'T' are built cells that block the body; fountains, drawbridge and plain floor stay walkable")
	_st_check(fails, trap_model_ok, "the trap '^' uses WeAreHack's floor tile with big spikes (%s)" % FeatureModels.TRAP_MODEL)
	feat_dungeon.queue_free()

	# ---- every item model of WeAreHack's pack (res://assets/items/) is used,
	# except the listed spares that appearance-accurate models replaced
	# (fixed-colour potion bottles, wand, necklaces, parchment)
	var used_models: Array = ItemModels.referenced_files()
	used_models.append(FeatureModels.TRAP_MODEL)
	var unused_models: Array = []
	for f in DirAccess.get_files_at("res://assets/items"):
		var fn := str(f)
		if fn.ends_with(".import"):
			fn = fn.substr(0, fn.length() - 7)
		if not (fn.ends_with(".glb") or fn.ends_with(".gltf")):
			continue
		if not used_models.has(fn) and not unused_models.has(fn) and not ItemModels.REPLACED_MODELS.has(fn):
			unused_models.append(fn)
	_st_check(fails, unused_models.is_empty(), "every WeAreHack item model is used or a listed spare replaced by an appearance-accurate model (%d unexpected unused: %s)" % [unused_models.size(), str(unused_models)])
	var axe_node: Node3D = ItemModels.make(")", "axe")
	var axe_ok: bool = ModelUtil.mesh_nodes(axe_node).size() > 0
	axe_node.free()
	var mace_node: Node3D = ItemModels.make(")", "dwarvish axe")
	var mace_ok: bool = ModelUtil.mesh_nodes(mace_node).size() > 0
	mace_node.free()
	_st_check(fails, axe_ok and mace_ok, "axe and dwarvish axe place a real weapon model (q_AxeSmall.glb)")

	# ---- back to smooth mode and reset
	toggle_mode()
	await get_tree().process_frame
	_st_check(fails, not turn_based, "Mode toggle switches back to smooth walk")
	_st_check(fails, not dungeon.squares_root.visible, "smooth mode: square centre dots hidden again")
	_st_check(fails, not hud.pad.visible, "smooth mode: 8-way touch pad hidden again")
	ai_paused = false
	reset_game()
	await get_tree().create_timer(0.3).timeout
	var all_alive2 := true
	for m in monsters:
		if not is_instance_valid(m) or not m.alive:
			all_alive2 = false
	_st_check(fails, all_alive2 and monsters.size() == 6, "reset brings all six monsters back")
	_st_check(fails, player_hp == player_max_hp and not dead, "reset restores HP")
	_st_check(fails, not dungeon.is_door_open(Vector2i(9, 4)) and not dungeon.is_door_open(Vector2i(16, 4)), "reset closes both doors")
	_st_check(fails, dungeon.cell_of(player.position) == START_CELL, "reset returns the player to the start cell")

	if fails.is_empty():
		print("SELFTEST OK")
		get_tree().quit(0)
	else:
		print("SELFTEST FAILED: ", fails)
		get_tree().quit(1)


func _exit_tree() -> void:
	ModelUtil.clear_cache()
	TexUtil.clear_cache()


# ------------------------------------------------------------------ screenshot tour (visual check)

func _shot_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SHOT saved: ", path, " ", img.get_width(), "x", img.get_height())
	else:
		print("SHOT failed: ", path)


## Scripted tour used to grab screenshots from a real renderer (see tools/run_screenshots.sh).
func _start_shot_tour(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	ai_paused = true
	print("SHOT render method: ", RenderingServer.get_current_rendering_method(), " (project setting: ", ProjectSettings.get_setting("rendering/renderer/rendering_method"), ") driver: ", RenderingServer.get_current_rendering_driver_name())
	await _shot_frames(55)
	await _save_shot(out_dir + "/01_roomA_first_person.png")

	player.toggle_view()
	await _shot_frames(25)

	# combat in third person with the goblin, seen from an angle so the knight
	# does not hide it
	var goblin: LivingMonster = monsters[0]
	if is_instance_valid(goblin) and goblin.alive:
		player.position = dungeon.cell_center(Vector2i(5, 5))
		player.velocity = Vector3.ZERO
		player.yaw = -PI * 0.5 - 0.6
		player.pitch = -0.16
		player.snap_to_cell()
		await _shot_frames(25)
		await _save_shot(out_dir + "/02_goblin_before_hit_third_person.png")
		player_attack_monster(goblin, false)
		await _shot_frames(6)
		await _save_shot(out_dir + "/03_goblin_hit_blood.png")
		player_attack_monster(goblin, false)
		await _shot_frames(40)
		await _save_shot(out_dir + "/04_goblin_dead_blood_splat.png")

	# Room B in first person: orc, minotaur, pillars and torches
	player.toggle_view()
	player.position = dungeon.cell_center(Vector2i(17, 5))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5
	player.pitch = 0.02
	await _shot_frames(30)
	await _save_shot(out_dir + "/05_roomB_first_person.png")

	# Room B in third person
	player.toggle_view()
	await _shot_frames(25)
	await _save_shot(out_dir + "/06_roomB_third_person.png")

	# stairs alcove in first person
	player.toggle_view()
	player.position = dungeon.cell_center(Vector2i(24, 4))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.5
	player.pitch = -0.42
	await _shot_frames(30)
	await _save_shot(out_dir + "/07_stairs_first_person.png")

	# turn-based: centre dots + soft highlight on a diagonal square, third then first person
	player.position = dungeon.cell_center(Vector2i(4, 5))
	player.velocity = Vector3.ZERO
	player.yaw = -PI * 0.25      # north-east diagonal: aims at (5,4)
	player.pitch = -0.5
	toggle_mode()               # turns on the centre dots, the highlight and the 8-way pad
	if not player.third_person:
		player.toggle_view()
	player.snap_to_cell()
	player.yaw = -PI * 0.25
	player.pitch = -0.5
	await _shot_frames(30)
	await _save_shot(out_dir + "/08_turn_based_aim_third_person.png")
	player.toggle_view()
	player.yaw = -PI * 0.25
	player.pitch = -0.55
	await _shot_frames(30)
	await _save_shot(out_dir + "/09_turn_based_aim_first_person.png")

	# pull-up map (prototype) over the turn-based view
	toggle_map()
	await _shot_frames(25)
	await _save_shot(out_dir + "/10_map_overlay.png")
	toggle_map()
	await _shot_frames(5)

	print("SHOT tour done")
	get_tree().quit(0)
