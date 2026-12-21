class_name Fx
extends Node3D
## Blood bursts (CPU particles), floor splats and a small damage flash helper.

var splat_mat: StandardMaterial3D
var drop_mat: StandardMaterial3D
var drop_mesh: SphereMesh
var splat_mesh: QuadMesh
var splats_root: Node3D
var _splats: Array = []
var _splat_serial := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 987654321
	splats_root = Node3D.new()
	splats_root.name = "Splats"
	add_child(splats_root)

	var splat_tex := TexUtil.load_image_texture("res://assets/textures/blood_splat.png")
	splat_mat = TexUtil.unshaded_alpha(Color(0.82, 0.76, 0.76, 0.95), splat_tex)
	splat_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	splat_mesh = QuadMesh.new()
	splat_mesh.size = Vector2(1.0, 1.0)

	drop_mat = StandardMaterial3D.new()
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.albedo_color = Color(0.62, 0.03, 0.025)
	drop_mesh = SphereMesh.new()
	drop_mesh.radius = 0.04
	drop_mesh.height = 0.085
	drop_mesh.radial_segments = 6
	drop_mesh.rings = 3
	drop_mesh.material = drop_mat


## Red droplets flying out from `pos` in direction `dir`.
func blood_burst(pos: Vector3, dir: Vector3, heavy := false) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 64 if heavy else 26
	p.lifetime = 0.75
	p.explosiveness = 0.94
	p.randomness = 0.35
	p.local_coords = false
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length() < 0.01:
		flat = Vector3(0, 0, -1)
	p.direction = (flat.normalized() + Vector3(0.0, 0.65, 0.0)).normalized()
	p.spread = 44.0 if heavy else 34.0
	p.initial_velocity_min = 1.8
	p.initial_velocity_max = 7.5 if heavy else 4.8
	p.gravity = Vector3(0, -11.5, 0)
	p.damping_min = 0.6
	p.damping_max = 1.6
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.45 if heavy else 1.15
	p.mesh = drop_mesh
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.6).timeout.connect(p.queue_free)


## Leaves a dark red splat on the floor near `pos`.
func blood_splat(pos: Vector3, size: float) -> void:
	_splat_serial += 1
	var aspect := _rng.randf_range(0.82, 1.2)
	var spin := Basis(Vector3.UP, _rng.randf() * TAU)
	var flat := Basis(Vector3.RIGHT, -PI * 0.5)
	var scl := Basis.from_scale(Vector3(size * aspect, size, 1.0))
	var origin := Vector3(
		pos.x + _rng.randf_range(-0.22, 0.22) * size,
		0.022 + float(_splat_serial % 40) * 0.0008,
		pos.z + _rng.randf_range(-0.22, 0.22) * size)
	var mi := MeshInstance3D.new()
	mi.mesh = splat_mesh
	mi.material_override = splat_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.transform = Transform3D(spin * flat * scl, origin)
	splats_root.add_child(mi)
	_splats.append(mi)
	if _splats.size() > 56:
		var old = _splats.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func clear_splats() -> void:
	for s in _splats:
		if is_instance_valid(s):
			s.queue_free()
	_splats.clear()
	for c in splats_root.get_children():
		c.queue_free()
