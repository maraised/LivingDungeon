class_name Door
extends Node3D
## A hinged dungeon door built from primitives: stone jambs and lintel, a
## wooden leaf with iron bands and a ring handle. It opens by swinging into
## the room ahead (+X local). Collision is handled in Dungeon via the cell state.
## "Doorway" mode (NetHack '+', an open passage without a door) hides the leaf
## and its hinge and keeps only the stone frame.

var cell: Vector2i
var is_open := false
var _doorway := false
var _hinge: Node3D
var _tween: Tween
const OPEN_ANGLE := 1.85   # radians, about 106 degrees toward +X


static func create(p_cell: Vector2i, at: Vector3, passage_along_x: bool, wood: StandardMaterial3D, iron: StandardMaterial3D, stone: StandardMaterial3D) -> Door:
	var d := Door.new()
	d.name = "Door_%d_%d" % [p_cell.x, p_cell.y]
	d.cell = p_cell
	d.position = at
	if not passage_along_x:
		d.rotation.y = PI * 0.5
	d._build(wood, iron, stone)
	return d


func _build(wood: StandardMaterial3D, iron: StandardMaterial3D, stone: StandardMaterial3D) -> void:
	var half: float = Dungeon.CELL * 0.5
	var depth := 0.62          # along the passage axis (X)
	var jamb_w := 0.30
	var opening_half: float = half - jamb_w
	var panel_w: float = opening_half * 2.0 - 0.06
	var panel_h: float = Dungeon.DOOR_TOP - 0.05

	# Stone frame: two jambs and a lintel that fills the wall above the opening.
	var jamb_mesh := BoxMesh.new()
	jamb_mesh.size = Vector3(depth, Dungeon.DOOR_TOP, jamb_w)
	add_child(_mi(jamb_mesh, stone, Vector3(0, Dungeon.DOOR_TOP * 0.5, half - jamb_w * 0.5)))
	add_child(_mi(jamb_mesh, stone, Vector3(0, Dungeon.DOOR_TOP * 0.5, -(half - jamb_w * 0.5))))
	var lintel_mesh := BoxMesh.new()
	lintel_mesh.size = Vector3(depth, Dungeon.WALL_H - Dungeon.DOOR_TOP, Dungeon.CELL)
	add_child(_mi(lintel_mesh, stone, Vector3(0, Dungeon.DOOR_TOP + (Dungeon.WALL_H - Dungeon.DOOR_TOP) * 0.5, 0)))

	# Hinge on the north jamb; the leaf extends toward +Z when closed.
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = Vector3(0, 0, -opening_half)
	add_child(_hinge)

	var leaf := BoxMesh.new()
	leaf.size = Vector3(0.09, panel_h, panel_w)
	_hinge.add_child(_mi(leaf, wood, Vector3(0, panel_h * 0.5, panel_w * 0.5)))

	var band := BoxMesh.new()
	band.size = Vector3(0.13, 0.14, panel_w + 0.02)
	_hinge.add_child(_mi(band, iron, Vector3(0, 0.62, panel_w * 0.5)))
	_hinge.add_child(_mi(band, iron, Vector3(0, 1.92, panel_w * 0.5)))

	var ring := TorusMesh.new()
	ring.inner_radius = 0.035
	ring.outer_radius = 0.075
	ring.rings = 12
	ring.ring_segments = 8
	var handle := _mi(ring, iron, Vector3(0.075, 1.12, panel_w - 0.18))
	handle.rotation.z = PI * 0.5     # ring plane vertical, facing along X
	_hinge.add_child(handle)


func _mi(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi


## NetHack doorway (no door leaf, only the frame). Leaving doorway mode
## returns to a closed leaf so set_open(true) can swing it open.
func set_doorway(v: bool) -> void:
	if v == _doorway:
		return
	_doorway = v
	if _tween:
		_tween.kill()
	if v:
		is_open = true
		_hinge.visible = false
	else:
		is_open = false
		_hinge.visible = true
		_hinge.rotation.y = 0.0


func set_open(v: bool, animate := true) -> void:
	if v == is_open:
		return
	is_open = v
	if _tween:
		_tween.kill()
	var target := OPEN_ANGLE if v else 0.0
	if animate:
		_tween = create_tween()
		_tween.tween_property(_hinge, "rotation:y", target, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if v else Tween.EASE_IN_OUT)
	else:
		_hinge.rotation.y = target
