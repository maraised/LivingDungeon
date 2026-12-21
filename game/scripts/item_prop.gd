class_name ItemProp
extends Node3D
## A 3D item lying on a dungeon floor cell (built from the probe "item" rows
## with seen = 1). The model comes from ItemModels and rests on the floor at
## y = 0: nothing bobs or turns, so a chest stands on its feet and a boulder
## sits solidly on the ground. A small yaw from the cell coordinates gives a
## natural dropped look and a soft contact shadow grounds the item.

var cell := Vector2i.ZERO
var item_cls := ""
var item_name := ""
var item_descr := ""        # NetHack appearance word (potion colour, scroll label, ...)
var item_color := ""        # NetHack colour digit of that appearance
var item_size := 0.0        # largest dimension in metres
var _yaw: Node3D


func build(p_cls: String, p_name: String, p_cell: Vector2i, at: Vector3, shadow_tex: Texture2D = null, p_descr := "", p_color := "") -> void:
	cell = p_cell
	item_cls = p_cls
	item_name = p_name
	item_descr = p_descr
	item_color = p_color
	position = at
	var h: int = (p_cell.x * 73856093) ^ (p_cell.y * 19349663) ^ ((p_cls.unicode_at(0) if p_cls != "" else 0) * 83492791)
	_yaw = Node3D.new()
	_yaw.name = "Yaw"
	_yaw.rotation.y = float(posmod(h, 6283)) * 0.001
	add_child(_yaw)
	var model := ItemModels.make(p_cls, p_name, p_descr, p_color)
	_yaw.add_child(model)
	var box := ModelUtil.combined_aabb(model)
	item_size = maxf(box.size.x, maxf(box.size.y, box.size.z))
	if shadow_tex != null and item_size > 0.001:
		# soft contact shadow, sized to the footprint (a long sword gets a long
		# narrow shadow, a chest a wide one)
		var sx: float = clampf(box.size.x * 1.25, 0.26, 1.5)
		var sz: float = clampf(box.size.z * 1.25, 0.26, 1.5)
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.0)
		var sm := TexUtil.unshaded_alpha(Color(0.0, 0.0, 0.0, 0.5), shadow_tex)
		var sh := MeshInstance3D.new()
		sh.name = "Shadow"
		sh.mesh = q
		sh.material_override = sm
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(sx, sz, 1.0))
		sh.transform = Transform3D(b, Vector3(0.0, 0.015, 0.0))
		_yaw.add_child(sh)
