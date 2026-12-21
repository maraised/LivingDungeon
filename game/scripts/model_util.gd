class_name ModelUtil
extends RefCounted
## Helpers for the static WeAreHack GLB monster models.
##
## The GLB files are loaded as imported scenes (GLB -> PackedScene, textures
## extracted and imported by Godot), measured, turned to face -Z, scaled to a
## target size and put with their feet on y = 0
## and their body centred over the cell. The models have no skeleton and no
## animation clips; all motion comes from code (tweens, sine wobble, particles).

static var _templates: Dictionary = {}


static func load_glb(res_path: String) -> Node3D:
	if not ResourceLoader.exists(res_path):
		push_error("Model not found: " + res_path)
		return null
	var packed := load(res_path) as PackedScene
	if packed == null:
		push_error("Could not load model scene: " + res_path)
		return null
	return packed.instantiate() as Node3D


## Drops the cached template scenes (call before quitting so no model resources
## outlive the scene tree).
static func clear_cache() -> void:
	for key in _templates.keys():
		var n: Node = _templates[key]
		if is_instance_valid(n) and n.get_parent() == null:
			n.free()
	_templates.clear()


static func mesh_nodes(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		out.append_array(mesh_nodes(c))
	return out


static func combined_aabb(node: Node, xf: Transform3D = Transform3D.IDENTITY) -> AABB:
	var box := AABB()
	var first := true
	var t := xf
	if node is Node3D:
		t = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		box = t * (node as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in node.get_children():
		var cb := combined_aabb(c, t)
		if cb.size != Vector3.ZERO:
			if first:
				box = cb
				first = false
			else:
				box = box.merge(cb)
	return box


## Returns a Node3D holding the normalised model. Metadata: "height" (metres).
## float_mode scales floating creatures by their largest dimension instead of
## their height (the eye is wider than it is tall).
## tilt_deg: WeAreHack's KIPPEN straightening angles in degrees (x, y, z).
static func make_figure(res_path: String, target_size: float, float_mode := false, tilt_deg := Vector3.ZERO) -> Node3D:
	var template: Node3D = _templates.get(res_path)
	if template == null:
		template = load_glb(res_path)
		if template == null:
			return null
		_templates[res_path] = template
	var model := template.duplicate() as Node3D
	if model == null:
		return null
	var holder := Node3D.new()
	holder.name = "Figure"
	# WeAreHack's NetHack/Hack GLBs look toward +Z (Godot's forward is -Z),
	# its Rogue GLBs (RG_*) already look toward -Z. Many Hack/NetHack models
	# were generated slightly crooked: tilt_deg turns them straight again.
	var rot := Basis.IDENTITY
	if not res_path.get_file().begins_with("RG_"):
		rot = Basis(Vector3.UP, PI)
	if tilt_deg != Vector3.ZERO:
		rot = rot * Basis.from_euler(Vector3(deg_to_rad(tilt_deg.x), deg_to_rad(tilt_deg.y), deg_to_rad(tilt_deg.z)))
	model.transform = Transform3D(rot, Vector3.ZERO)
	holder.add_child(model)
	var box := combined_aabb(model)
	var biggest: float = box.size.y
	if float_mode:
		biggest = maxf(box.size.y, maxf(box.size.x, box.size.z))
	var f: float = target_size / biggest if biggest > 0.001 else 1.0
	var cx: float = box.position.x + box.size.x * 0.5
	var cz: float = box.position.z + box.size.z * 0.5
	model.transform = Transform3D(rot.scaled(Vector3.ONE * f), Vector3(-cx * f, -box.position.y * f, -cz * f))
	holder.set_meta("height", box.size.y * f)
	holder.set_meta("width", maxf(box.size.x, box.size.z) * f)
	return holder
