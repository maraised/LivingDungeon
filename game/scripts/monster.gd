class_name LivingMonster
extends Node3D
## One static WeAreHack GLB model made to feel alive with code only:
## sine breathing, floating, jelly wobble, hop arcs between cells, attack
## lunges, hit recoil with a red overlay, a death topple and blood.
##
## Node layout:
##   self (ground position, facing)
##     _hop   y arc while hopping / gliding
##       _anim  one-shot tweens (lunge, recoil, death topple)
##         _idle  per-frame sine motion (breath, float, jelly wobble)
##           Figure (normalised GLB)
##     _shadow  contact-shadow quad on the floor (stays down)

var display_name := "monster"
var key := ""
var hp := 1
var max_hp := 1
var alive := true
var cell := Vector2i.ZERO
var interval := 1.2
var act_timer := 0.0
var damage := 1
var rate := 1.0
var player_pos := Vector3.ZERO
var body_height := 1.0
var is_floater := false
var is_jelly := false
var hop_height := 0.22
var hop_dur := 0.34
var hover_y := 0.55            # floaters: height of the model above the floor
var hopping := false
var hop_t := 0.0
var flash := 0.0
var target_yaw := 0.0
var model_loaded := false

var _hop: Node3D
var _anim: Node3D
var _idle: Node3D
var _shadow: MeshInstance3D
var _move_tween: Tween
var _flash_mats: Array = []
var _hop_from := Vector3.ZERO
var _hop_to := Vector3.ZERO
var _time := 0.0
var _phase := 0.0


func build(def: Dictionary, at_cell: Vector2i, d: Dungeon, shadow_tex: Texture2D) -> void:
	key = str(def.key)
	display_name = str(def.get("name", def.key))
	hp = int(def.get("hp", 1))
	max_hp = hp
	damage = int(def.get("dmg", 1))
	interval = float(def.get("interval", 1.2))
	is_floater = bool(def.get("float", false))
	is_jelly = bool(def.get("jelly", false))
	hop_height = float(def.get("hop", 0.22))
	hop_dur = float(def.get("hop_dur", 0.34))
	cell = at_cell
	position = d.cell_center(at_cell)
	_phase = fposmod(float(at_cell.x * 1.37 + at_cell.y * 2.11 + at_cell.x * at_cell.y * 0.13), TAU)

	_hop = Node3D.new()
	_hop.name = "Hop"
	add_child(_hop)
	_anim = Node3D.new()
	_anim.name = "Anim"
	_hop.add_child(_anim)
	_idle = Node3D.new()
	_idle.name = "Idle"
	_anim.add_child(_idle)

	# Empty file = species has no 3D model yet: use the proxy figure below.
	var file_name := str(def.get("file", ""))
	var fig: Node3D = null
	if file_name != "":
		var tilt := Vector3.ZERO
		var tv = def.get("tilt", null)
		if tv is Array and (tv as Array).size() >= 3:
			tilt = Vector3(float(tv[0]), float(tv[1]), float(tv[2]))
		fig = ModelUtil.make_figure("res://assets/models/" + file_name, float(def.height), is_floater, tilt)
	var shadow_w := 0.9
	if fig != null:
		model_loaded = true
		_idle.add_child(fig)
		body_height = float(fig.get_meta("height"))
		shadow_w = maxf(float(fig.get_meta("width")) * 1.3, 0.7)
		# Per-instance additive red overlay, used for the hit flash.
		for node in ModelUtil.mesh_nodes(fig):
			var mi := node as MeshInstance3D
			var fm := TexUtil.unshaded_alpha(Color(1.0, 0.1, 0.05, 0.0))
			fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mi.material_overlay = fm
			_flash_mats.append(fm)
		if is_floater:
			# tall floaters (elementals, vortices: WeAreHack height 3.00 m)
			# hover lower so the top stays under the 3.6 m dungeon ceiling
			hover_y = clampf(0.55, 0.10, maxf(0.10, 3.40 - body_height))
			_idle.position.y = hover_y
	else:
		# proxy figure (no GLB model for this species): a simple hooded shape
		# in the colour given by the caller. Only used when fig == null.
		var ph: float = clampf(float(def.get("height", 1.2)), 0.8, 2.2)
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.24
		mesh.height = ph
		mesh.radial_segments = 12
		mesh.rings = 4
		var tint: Color = def.get("tint", Color(0.46, 0.2, 0.2))
		# keep the placeholder figure dark and muted so real GLB models stand out
		tint = tint.lerp(Color(0.2, 0.19, 0.24), 0.3).darkened(0.35)
		var mi2 := MeshInstance3D.new()
		mi2.mesh = mesh
		mi2.material_override = TexUtil.flat(tint, 0.75)
		mi2.position.y = ph * 0.5
		_idle.add_child(mi2)
		var fm2 := TexUtil.unshaded_alpha(Color(1.0, 0.1, 0.05, 0.0))
		fm2.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mi2.material_overlay = fm2
		_flash_mats.append(fm2)
		body_height = ph
		shadow_w = maxf(ph * 0.55, 0.7)
		if is_floater:
			hover_y = clampf(0.55, 0.10, maxf(0.10, 3.40 - body_height))
			_idle.position.y = hover_y
	if shadow_tex != null:
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		var sm := TexUtil.unshaded_alpha(Color(0.0, 0.0, 0.0, 0.62), shadow_tex)
		_shadow = MeshInstance3D.new()
		_shadow.mesh = q
		_shadow.material_override = sm
		_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(shadow_w, shadow_w, 1.0))
		_shadow.transform = Transform3D(b, Vector3(0.0, 0.02, 0.0))
		add_child(_shadow)


static func yaw_to_face(dir: Vector3) -> float:
	return atan2(-dir.x, -dir.z)


func face(target: Vector3) -> void:
	var d := target - position
	if Vector2(d.x, d.z).length() > 0.001:
		target_yaw = yaw_to_face(d)
		rotation.y = target_yaw


## Start hopping to the centre of `to_cell`. `cell` becomes the destination at
## once, so other monsters treat it as reserved.
func start_hop(to_cell: Vector2i, d: Dungeon) -> void:
	if hopping or not alive:
		return
	_hop_from = Vector3(position.x, 0.0, position.z)
	_hop_to = d.cell_center(to_cell)
	cell = to_cell
	hopping = true
	hop_t = 0.0
	var dir := _hop_to - _hop_from
	if Vector2(dir.x, dir.z).length() > 0.001:
		target_yaw = yaw_to_face(dir)
		rotation.y = target_yaw


func do_attack(target_pos: Vector3, _d: Dungeon) -> void:
	face(target_pos)
	var reach: float = minf(0.7, 0.22 + body_height * 0.16)
	_lunge(reach, 0.3)


func _lunge(dist: float, dur: float) -> void:
	if _move_tween:
		_move_tween.kill()
	_anim.position = Vector3.ZERO
	_move_tween = create_tween()
	_move_tween.tween_property(_anim, "position", Vector3(0.0, 0.0, -dist), dur * 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(_anim, "position", Vector3.ZERO, dur * 0.65).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Returns {dead: bool, hp: int}.
func take_hit(dmg: int, hit_dir: Vector3, fx: Fx) -> Dictionary:
	if not alive:
		return {"dead": true, "hp": 0}
	hp -= dmg
	flash = 1.0
	# recoil backwards (local +Z, since the model faces -Z)
	if _move_tween:
		_move_tween.kill()
	_anim.position = Vector3.ZERO
	_move_tween = create_tween()
	_move_tween.tween_property(_anim, "position", Vector3(0.0, 0.0, 0.26), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move_tween.tween_property(_anim, "position", Vector3.ZERO, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var chest := Vector3(position.x, body_height * 0.55, position.z)
	fx.blood_burst(chest, hit_dir, false)
	fx.blood_splat(Vector3(position.x, 0.0, position.z), randf_range(0.55, 0.9))
	if hp <= 0:
		_die(fx, hit_dir)
		return {"dead": true, "hp": 0}
	return {"dead": false, "hp": hp}


func _die(fx: Fx, hit_dir: Vector3) -> void:
	alive = false
	hopping = false
	_hop.position.y = 0.0
	if _move_tween:
		_move_tween.kill()
	_anim.position = Vector3.ZERO
	flash = 1.0
	var chest := Vector3(position.x, body_height * 0.5, position.z)
	fx.blood_burst(chest, hit_dir, true)
	fx.blood_splat(Vector3(position.x, 0.0, position.z), randf_range(1.45, 1.95))
	fx.blood_splat(Vector3(position.x, 0.0, position.z), randf_range(0.9, 1.3))
	# topple onto its back around the feet (local +Z), away from the hit
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_anim, "rotation:x", 1.48, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(_anim, "position:y", 0.08, 0.55)
	# leave the corpse for a while, then shrink away
	var tw2 := create_tween()
	tw2.tween_interval(9.0)
	tw2.tween_property(_anim, "scale", Vector3(0.02, 0.02, 0.02), 0.45)
	if _shadow:
		tw2.parallel().tween_property(_shadow, "scale", Vector3(0.02, 0.02, 0.02), 0.45)
	tw2.tween_callback(queue_free)


## Quick shrink-away for a monster that left the hero's view (not killed).
func fade_out() -> void:
	alive = false
	hopping = false
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_anim, "scale", Vector3(0.02, 0.02, 0.02), 0.18)
	if _shadow:
		tw.tween_property(_shadow, "scale", Vector3(0.02, 0.02, 0.02), 0.18)
	tw.chain().tween_callback(queue_free)


func _process(delta: float) -> void:
	_time += delta
	if flash > 0.0:
		flash = maxf(0.0, flash - delta * 4.5)
		var a: float = clampf(flash, 0.0, 1.0) * 0.7
		for fm in _flash_mats:
			(fm as StandardMaterial3D).albedo_color = Color(1.0, 0.12, 0.05, a)
	if not alive:
		return

	if hopping:
		hop_t += delta * rate / maxf(hop_dur, 0.05)
		if hop_t >= 1.0:
			hop_t = 1.0
			hopping = false
		var e: float = hop_t * hop_t * (3.0 - 2.0 * hop_t)
		position = _hop_from.lerp(_hop_to, e)
		_hop.position.y = sin(PI * hop_t) * (hop_height * (0.35 if is_floater else 1.0))
		if not hopping:
			position = _hop_to
			_hop.position.y = 0.0
	else:
		position.y = 0.0

	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 9.0, 0.0, 1.0))

	# idle life: breathing, floating, jelly wobble
	var t: float = _time + _phase
	var s: float = sin(t * 1.7)
	if is_floater:
		_idle.position.y = hover_y + sin(t * 1.9) * 0.11
		_idle.scale = Vector3(1.0 + 0.02 * s, 1.0 + 0.02 * s, 1.0 + 0.02 * s)
	elif is_jelly:
		var w: float = sin(t * 2.6)
		_idle.scale = Vector3(1.0 + 0.055 * w, 1.0 - 0.06 * w, 1.0 + 0.045 * sin(t * 2.3 + 0.6))
		_idle.position.y = maxf(0.0, 0.035 * w)
	else:
		_idle.scale = Vector3(1.0 + 0.014 * s, 1.0 + 0.028 * s, 1.0 + 0.014 * s)

	# face the player when close, unless busy hopping
	var to_p := Vector3(player_pos.x - position.x, 0.0, player_pos.z - position.z)
	if not hopping and to_p.length() < 3.4 and to_p.length() > 0.05:
		target_yaw = yaw_to_face(to_p)
