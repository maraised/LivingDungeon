class_name FeatureModels
extends RefCounted
## 3D props for NetHack map features that WeAreHack ships no models for:
## fountain '{', altar '_', throne '\', grave 'G', sink 's', tree 'T',
## drawbridge '=', bars 'B' and trap '^'. Every prop is built from primitives in
## code (origin = centre of the cell floor, y = 0 is the floor), in the stone /
## wood / iron look of the dungeon theme, so a NetHack level can show real 3D
## terrain instead of a plain floor tile. WeAreHack's own item pack has one
## matching model - the floor tile with big spikes - and the trap uses it.

const CELL := 2.4
const TRAP_MODEL := "k_floor_tile_big_spikes.glb"
## Feature cells the body cannot walk into (same rule as nh_main's
## WALK_OPEN_CHARS: trees and bars stop it; altars, graves, thrones, traps,
## drawbridges, ice, fountains and sinks are open terrain the hero can enter).
const BLOCKING := "TB"
const FEATURE_CHARS := "{_\\GsT^=B"

static var _mats: Dictionary = {}


## True when the NetHack terrain char is a feature with a 3D prop.
static func has_feature(ch: String) -> bool:
	return ch.length() == 1 and FEATURE_CHARS.find(ch) >= 0


## True when a feature cell blocks walking (tree, bars).
static func is_blocking(ch: String) -> bool:
	return ch.length() == 1 and BLOCKING.find(ch) >= 0


static func _mat(key: String, col: Color, metallic := 0.0, rough := 0.7, emission := 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m


static func _box(sz: Vector3, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = sz
	return _mi(b, mat, pos, rot)


static func _cyl(rt: float, rb: float, h: float, mat: Material, pos: Vector3, rot := Vector3.ZERO, seg := 14) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _mi(c, mat, pos, rot)


static func _sphere(r: float, mat: Material, pos: Vector3, seg := 12, rings := 7) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = rings
	return _mi(s, mat, pos)


static func _torus(inner: float, outer: float, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 18
	t.ring_segments = 8
	return _mi(t, mat, pos, rot)


static func _mi(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	return mi


## Build the prop for NetHack terrain char `ch`. `mats` holds the theme
## materials "stone", "wood" and "iron". Returns an empty Node3D for an
## unknown char.
static func build(ch: String, mats: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Feature"
	match ch:
		"{":
			_fountain(root, mats)
		"_":
			_altar(root, mats)
		"\\":
			_throne(root, mats)
		"G":
			_grave(root, mats)
		"s":
			_sink(root, mats)
		"T":
			_tree(root, mats)
		"^":
			_trap(root, mats)
		"=":
			_drawbridge(root, mats)
		"B":
			_bars(root, mats)
	return root


## '{' fountain: a two-tier stone fountain with blue water.
static func _fountain(root: Node3D, mats: Dictionary) -> void:
	var stone: Material = mats["stone"]
	var water := _mat("water", Color(0.08, 0.30, 0.55, 0.9), 0.1, 0.06, 0.18)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var stream := _mat("stream", Color(0.65, 0.85, 0.98, 0.75), 0.0, 0.05, 0.45)
	stream.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# step ring, basin wall and rim
	root.add_child(_cyl(0.92, 1.0, 0.14, stone, Vector3(0, 0.07, 0), Vector3.ZERO, 18))
	root.add_child(_cyl(0.74, 0.66, 0.5, stone, Vector3(0, 0.39, 0), Vector3.ZERO, 18))
	root.add_child(_torus(0.62, 0.82, stone, Vector3(0, 0.66, 0)))
	# water surface
	root.add_child(_cyl(0.62, 0.62, 0.04, water, Vector3(0, 0.62, 0), Vector3.ZERO, 18))
	# centre pedestal and upper bowl
	root.add_child(_cyl(0.12, 0.18, 0.62, stone, Vector3(0, 0.9, 0), Vector3.ZERO, 12))
	root.add_child(_cyl(0.16, 0.34, 0.14, stone, Vector3(0, 1.24, 0), Vector3.ZERO, 14))
	root.add_child(_cyl(0.28, 0.28, 0.03, water, Vector3(0, 1.31, 0), Vector3.ZERO, 14))
	# water jet and four falling streams
	root.add_child(_cyl(0.035, 0.05, 0.42, stream, Vector3(0, 1.52, 0), Vector3.ZERO, 8))
	for k in 4:
		var a: float = float(k) * PI * 0.5 + PI * 0.25
		root.add_child(_cyl(0.022, 0.022, 0.64, stream, Vector3(cos(a) * 0.42, 0.95, sin(a) * 0.42), Vector3.ZERO, 6))


## '_' altar: a stone altar block on a two-step dais, gold bowl and two candles.
static func _altar(root: Node3D, mats: Dictionary) -> void:
	var stone: Material = mats["stone"]
	var gold := _mat("gold", Color(0.82, 0.64, 0.26), 0.85, 0.3)
	var wax := _mat("wax", Color(0.88, 0.83, 0.68), 0.0, 0.6)
	var flame := _mat("candle_flame", Color(1.0, 0.62, 0.2), 0.0, 0.5, 3.0)
	root.add_child(_box(Vector3(1.7, 0.16, 1.4), stone, Vector3(0, 0.08, 0)))
	root.add_child(_box(Vector3(1.4, 0.14, 1.1), stone, Vector3(0, 0.23, 0)))
	root.add_child(_box(Vector3(0.95, 0.68, 0.62), stone, Vector3(0, 0.64, 0)))
	root.add_child(_box(Vector3(1.2, 0.12, 0.82), stone, Vector3(0, 1.04, 0)))
	root.add_child(_box(Vector3(0.78, 0.09, 0.03), gold, Vector3(0, 0.64, 0.32)))
	root.add_child(_cyl(0.2, 0.12, 0.1, gold, Vector3(0, 1.15, 0), Vector3.ZERO, 14))
	for sx in [-0.42, 0.42]:
		root.add_child(_cyl(0.045, 0.055, 0.2, wax, Vector3(sx, 1.2, 0.0), Vector3.ZERO, 8))
		root.add_child(_sphere(0.04, flame, Vector3(sx, 1.34, 0.0), 8, 4))


## '\' throne (front faces +Z): stone dais, tall wooden chair, red cushions,
## armrests and gold knobs.
static func _throne(root: Node3D, mats: Dictionary) -> void:
	var stone: Material = mats["stone"]
	var wood: Material = mats["wood"]
	var gold := _mat("gold", Color(0.82, 0.64, 0.26), 0.85, 0.3)
	var velvet := _mat("velvet", Color(0.32, 0.06, 0.08), 0.0, 0.9)
	root.add_child(_box(Vector3(1.6, 0.14, 1.6), stone, Vector3(0, 0.07, 0)))
	root.add_child(_box(Vector3(0.98, 0.46, 0.9), wood, Vector3(0, 0.37, 0.04)))
	root.add_child(_box(Vector3(0.82, 0.1, 0.72), velvet, Vector3(0, 0.65, 0.08)))
	root.add_child(_box(Vector3(0.98, 1.5, 0.2), wood, Vector3(0, 0.92, -0.4)))
	root.add_child(_box(Vector3(0.7, 0.95, 0.06), velvet, Vector3(0, 0.95, -0.29)))
	for sx in [-0.5, 0.5]:
		root.add_child(_box(Vector3(0.2, 0.62, 0.86), stone, Vector3(sx, 0.45, 0.02)))
		root.add_child(_box(Vector3(0.26, 0.1, 0.92), wood, Vector3(sx, 0.82, 0.02)))
		root.add_child(_sphere(0.1, gold, Vector3(sx, 0.92, 0.44), 10, 5))
		root.add_child(_sphere(0.11, gold, Vector3(sx * 0.76, 1.72, -0.4), 10, 5))
	root.add_child(_sphere(0.14, gold, Vector3(0, 1.78, -0.4), 12, 6))


## 'G' grave (front faces +Z): headstone with a round top and carved cross on a
## plinth, and a raised earth mound in front.
static func _grave(root: Node3D, mats: Dictionary) -> void:
	var stone: Material = mats["stone"]
	var slab := _mat("headstone", Color(0.42, 0.42, 0.44), 0.0, 0.8)
	var dark := _mat("headstone_dark", Color(0.24, 0.24, 0.26), 0.0, 0.85)
	var earth := _mat("earth", Color(0.15, 0.11, 0.08), 0.0, 0.98)
	root.add_child(_box(Vector3(0.96, 0.14, 0.44), stone, Vector3(0, 0.07, -0.62)))
	root.add_child(_box(Vector3(0.72, 0.82, 0.16), slab, Vector3(0, 0.52, -0.62)))
	root.add_child(_cyl(0.36, 0.36, 0.16, slab, Vector3(0, 0.93, -0.62), Vector3(PI * 0.5, 0, 0), 16))
	root.add_child(_box(Vector3(0.075, 0.42, 0.03), dark, Vector3(0, 0.6, -0.53)))
	root.add_child(_box(Vector3(0.28, 0.075, 0.03), dark, Vector3(0, 0.68, -0.53)))
	root.add_child(_box(Vector3(0.86, 0.12, 1.15), earth, Vector3(0, 0.06, 0.36)))
	root.add_child(_box(Vector3(0.58, 0.12, 0.9), earth, Vector3(0, 0.13, 0.36)))


## 's' sink (front faces +Z, tap at the back): pedestal, stone basin with dark
## water and an iron tap.
static func _sink(root: Node3D, mats: Dictionary) -> void:
	var stone: Material = mats["stone"]
	var iron: Material = mats["iron"]
	var water := _mat("sink_water", Color(0.10, 0.16, 0.22, 0.9), 0.1, 0.08, 0.05)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	root.add_child(_box(Vector3(0.66, 0.1, 0.66), stone, Vector3(0, 0.05, 0)))
	root.add_child(_cyl(0.2, 0.3, 0.64, stone, Vector3(0, 0.42, 0), Vector3.ZERO, 12))
	root.add_child(_cyl(0.56, 0.4, 0.24, stone, Vector3(0, 0.86, 0), Vector3.ZERO, 16))
	root.add_child(_cyl(0.45, 0.45, 0.03, water, Vector3(0, 0.98, 0), Vector3.ZERO, 16))
	root.add_child(_cyl(0.045, 0.06, 0.56, iron, Vector3(0, 1.2, -0.52), Vector3.ZERO, 10))
	root.add_child(_cyl(0.045, 0.045, 0.36, iron, Vector3(0, 1.46, -0.36), Vector3(PI * 0.5, 0, 0), 10))
	root.add_child(_cyl(0.04, 0.045, 0.12, iron, Vector3(0, 1.4, -0.2), Vector3.ZERO, 10))
	root.add_child(_box(Vector3(0.14, 0.05, 0.14), iron, Vector3(0, 1.52, -0.52)))


## 'T' tree: dark trunk with roots and branches, dense dark green foliage.
static func _tree(root: Node3D, _mats: Dictionary) -> void:
	var bark := _mat("bark", Color(0.2, 0.13, 0.08), 0.0, 0.95)
	var leaf := _mat("leaf", Color(0.07, 0.17, 0.09), 0.0, 0.9)
	var leaf2 := _mat("leaf2", Color(0.09, 0.21, 0.1), 0.0, 0.9)
	root.add_child(_cyl(0.17, 0.3, 1.6, bark, Vector3(0, 0.8, 0), Vector3.ZERO, 10))
	for k in 3:
		var a: float = float(k) * TAU / 3.0 + 0.4
		root.add_child(_cyl(0.07, 0.15, 0.5, bark, Vector3(cos(a) * 0.32, 0.16, sin(a) * 0.32), Vector3(sin(a) * 0.9, 0, -cos(a) * 0.9), 8))
	root.add_child(_cyl(0.07, 0.11, 0.9, bark, Vector3(0.3, 1.75, 0.1), Vector3(0.25, 0, -0.65), 8))
	root.add_child(_cyl(0.07, 0.11, 0.8, bark, Vector3(-0.28, 1.7, -0.1), Vector3(-0.2, 0, 0.65), 8))
	var f1 := _sphere(0.82, leaf, Vector3(0, 2.45, 0))
	f1.scale = Vector3(1.05, 0.85, 1.05)
	root.add_child(f1)
	var f2 := _sphere(0.6, leaf2, Vector3(0.46, 2.15, 0.2), 10, 6)
	f2.scale = Vector3(1.0, 0.85, 1.0)
	root.add_child(f2)
	var f3 := _sphere(0.56, leaf, Vector3(-0.44, 2.2, -0.22), 10, 6)
	f3.scale = Vector3(1.0, 0.85, 1.0)
	root.add_child(f3)
	root.add_child(_sphere(0.5, leaf2, Vector3(0.05, 3.0, -0.05), 10, 6))


## '^' trap: WeAreHack's own floor tile with big spikes (item pack model
## k_floor_tile_big_spikes.glb), fitted flat into the cell. Falls back to a
## dark plate with steel spikes when the model is missing.
static func _trap(root: Node3D, _mats: Dictionary) -> void:
	var path := "res://assets/items/" + TRAP_MODEL
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var model := packed.instantiate() as Node3D
			if model != null:
				var box: AABB = ModelUtil.combined_aabb(model)
				if box.size.x > 0.001 and box.size.z > 0.001:
					var sx: float = (CELL - 0.24) / maxf(box.size.x, box.size.z)
					var sy: float = sx * 0.55
					var cx: float = box.position.x + box.size.x * 0.5
					var cz: float = box.position.z + box.size.z * 0.5
					model.position = Vector3(-cx * sx, -box.position.y * sy + 0.005, -cz * sx)
					model.scale = Vector3(sx, sy, sx)
					root.add_child(model)
					return
				model.free()
	var plate := _mat("trap_plate", Color(0.13, 0.11, 0.1), 0.1, 0.9)
	var steel := _mat("trap_steel", Color(0.62, 0.64, 0.68), 0.85, 0.3)
	root.add_child(_box(Vector3(2.1, 0.04, 2.1), plate, Vector3(0, 0.02, 0)))
	for gx in [-0.62, 0.0, 0.62]:
		for gz in [-0.62, 0.0, 0.62]:
			root.add_child(_cyl(0.0, 0.09, 0.46, steel, Vector3(gx, 0.27, gz), Vector3.ZERO, 8))


## '=' lowered drawbridge: wooden plank deck with dark plank seams and iron
## edge bands (the floor tile below is built with the wood texture too).
static func _drawbridge(root: Node3D, mats: Dictionary) -> void:
	var iron: Material = mats["iron"]
	var deck := _mat("deck", Color(0.36, 0.24, 0.13), 0.02, 0.85)
	var deck2 := _mat("deck_dark", Color(0.24, 0.16, 0.09), 0.02, 0.9)
	root.add_child(_box(Vector3(2.3, 0.1, 2.3), deck, Vector3(0, 0.05, 0)))
	for i in 6:
		root.add_child(_box(Vector3(0.3, 0.03, 2.28), deck2, Vector3(-0.95 + 0.38 * float(i), 0.115, 0)))
	for sz in [-1.05, 1.05]:
		root.add_child(_box(Vector3(2.3, 0.05, 0.14), iron, Vector3(0, 0.13, sz)))
	for sx in [-1.08, 1.08]:
		root.add_child(_box(Vector3(0.14, 0.05, 2.3), iron, Vector3(sx, 0.13, 0)))


## 'B' bars: iron cage filling the cell (perimeter frame, vertical bars in two
## rows along both axes, horizontal crossbars). The body cannot pass.
static func _bars(root: Node3D, mats: Dictionary) -> void:
	var iron: Material = mats["iron"]
	var top_y := 3.5
	var bar_h: float = top_y - 0.1
	var bar_y: float = (top_y + 0.1) * 0.5
	for sz in [-0.98, 0.98]:
		root.add_child(_box(Vector3(2.3, 0.16, 0.16), iron, Vector3(0, top_y, sz)))
		root.add_child(_box(Vector3(2.3, 0.1, 0.16), iron, Vector3(0, 0.05, sz)))
	for sx in [-0.98, 0.98]:
		root.add_child(_box(Vector3(0.16, 0.16, 2.3), iron, Vector3(sx, top_y, 0)))
		root.add_child(_box(Vector3(0.16, 0.1, 2.3), iron, Vector3(sx, 0.05, 0)))
	for sz in [-0.5, 0.5]:
		for i in 5:
			root.add_child(_cyl(0.06, 0.06, bar_h, iron, Vector3(-0.86 + 0.43 * float(i), bar_y, sz), Vector3.ZERO, 8))
	for sx in [-0.5, 0.5]:
		for bz in [-0.5, 0.0, 0.5]:
			root.add_child(_cyl(0.06, 0.06, bar_h, iron, Vector3(sx, bar_y, bz), Vector3.ZERO, 8))
	for cy in [1.15, 2.3]:
		for sz in [-0.5, 0.5]:
			root.add_child(_box(Vector3(2.0, 0.09, 0.1), iron, Vector3(0, cy, sz)))
		for sx in [-0.5, 0.5]:
			root.add_child(_box(Vector3(0.1, 0.09, 2.0), iron, Vector3(sx, cy, 0)))
