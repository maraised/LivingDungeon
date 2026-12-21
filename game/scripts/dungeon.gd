class_name Dungeon
extends Node3D
## Map, geometry, lighting and collision queries for the test dungeon.
##
## Cell (x, z) covers world x in [x*CELL, (x+1)*CELL), z in [z*CELL, (z+1)*CELL).
## Everything is axis-aligned, so collision is a simple circle vs grid check.
##
##  Room A (1..8, 1..8)  --door (9,4)--  corridor x 10..15, z 4  --door (16,4)--
##  Room B (17..24, 1..8)  with three pillars  --  stairs alcove (25,4)

const CELL := 2.4
const WALL_H := 3.6
const DOOR_TOP := 2.62
const TILE_WALL := 2.4
const TILE_FLOOR := 3.6
const DOT_RADIUS := 0.095        # turn-based centre dot on each square: radius (m)
const DOT_ALPHA := 0.12          # centre opacity; the dot fades to 0 at its edge
const DOT_COLOR := Color(0.88, 0.78, 0.6)   # warm pale stone, not white
const DOT_Y := 0.02              # centre dot sits just above the floor
const HL_Y := 0.031              # highlight sits just above the dots

# Theme key per zone of the test map (see themes.gd). Room A, corridor and
# stairs are the Dungeons of Doom; Room B shows the Gnomish Mines.
const ZONE_THEME := {"room_a": "doom", "corridor": "doom", "room_b": "mines", "stairs": "doom"}

enum T { ROCK, FLOOR, DOOR, STAIRS, PILLAR }

## Test-map geometry (Room A, corridor, Room B, pillars) is built automatically
## on _ready(). The NetHack frontend sets this to false and calls
## load_nethack_map() whenever NetHack's level changes instead.
var auto_test_map := true
var level_root: Node3D           # all built level geometry lives under this node
var level_signature := ""        # NetHack map signature currently built
var nh_theme_key := ""
var stairs_cells: Dictionary = {}   # Vector2i -> true (up) / false (down)
var _lit_cells: Dictionary = {}     # Vector2i -> true: lit by the level itself (NetHack 'lit' probe rows)
var _door_lights: Dictionary = {}   # Vector2i -> OmniLight3D (on when the door is closed)

var cells: Dictionary = {}       # Vector2i -> {t: int, corridor: bool, open: bool, feature?: String, ...}
var doors: Dictionary = {}       # Vector2i -> Door
var features: Dictionary = {}    # Vector2i -> Node3D (fountain, altar, throne, grave, sink, tree, trap, drawbridge, bars)
var pillars: Dictionary = {}     # Vector2i -> Rect2 (world x, z box)
var torches: Array = []          # {light, flame, flame_y, anchor, base, phase, pulse}
var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _cell_zone: Dictionary = {}  # Vector2i -> theme key
var _zone_mats: Dictionary = {}  # theme key -> material set
var mat_lava: StandardMaterial3D
var mat_water: StandardMaterial3D
var mat_ice: StandardMaterial3D

# turn-based helpers (shown only in turn-based mode): a small faint dot in the
# middle of every floored square, and a soft highlight on the aimed square
var squares_root: MeshInstance3D
var highlight_root: Node3D
var _hl_fill_mat: StandardMaterial3D
var _hl_line_mat: StandardMaterial3D

var mat_wall: StandardMaterial3D
var mat_floor: StandardMaterial3D
var mat_cobble: StandardMaterial3D
var mat_ceiling: StandardMaterial3D
var mat_stone: StandardMaterial3D
var mat_pillar: StandardMaterial3D
var mat_wood: StandardMaterial3D
var mat_iron: StandardMaterial3D
var mat_flame: StandardMaterial3D
var mat_dark: StandardMaterial3D


func _ready() -> void:
	_rng.seed = 20261218
	_make_materials()
	level_root = Node3D.new()
	level_root.name = "Level"
	add_child(level_root)
	if auto_test_map:
		_build_map()
		_build_floor_and_walls()
		_build_pillars()
		_build_stairs(Vector2i(25, 4), false)
		_build_doors()
		_build_torches()
		_build_square_marks()
		_build_highlight()


## Throw away everything built for the current level (geometry, lights, doors,
## dots, highlight) and start with empty maps.
func _clear_level() -> void:
	if level_root != null:
		level_root.queue_free()
	level_root = Node3D.new()
	level_root.name = "Level"
	add_child(level_root)
	cells.clear()
	doors.clear()
	features.clear()
	pillars.clear()
	torches.clear()
	_cell_zone.clear()
	stairs_cells.clear()
	_lit_cells.clear()
	_door_lights.clear()
	squares_root = null
	highlight_root = null
	_hl_fill_mat = null
	_hl_line_mat = null

# ------------------------------------------------------------------ materials

## Material set for one theme: wall, floor, corridor, ceiling, stone, pillar.
func _theme_mats(key: String) -> Dictionary:
	if _zone_mats.has(key):
		return _zone_mats[key]
	var th := Themes.get_theme(key)
	var ts := Vector3(1.0 / TILE_WALL, 1.0 / TILE_WALL, 1.0)
	var tf := Vector3(1.0 / TILE_FLOOR, 1.0 / TILE_FLOOR, 1.0)
	var ceil_scale := Vector3(1.0 / (TILE_WALL * 1.7), 1.0 / (TILE_WALL * 1.7), 1.0)
	var out := {
		"wall": TexUtil.pbr(th.wall, ts, th.wall_tint, 1.0, 1.0),
		"floor": TexUtil.pbr(th.floor, tf, th.floor_tint, 1.0, 1.0),
		"corridor": TexUtil.pbr(th.corridor, tf, th.corridor_tint, 1.0, 1.0),
		"ceiling": TexUtil.pbr(th.wall, ceil_scale, th.ceiling_tint, 1.05, 1.0),
		"stone": TexUtil.pbr(th.wall, Vector3(1.25, 1.25, 1.0), th.stone_tint, 1.0, 1.0),
		"pillar": TexUtil.pbr(th.wall, Vector3(2.4, 2.0, 1.0), th.stone_tint, 1.0, 1.0),
	}
	_zone_mats[key] = out
	return out


func _make_materials() -> void:
	var dm := _theme_mats(Themes.DEFAULT_KEY)
	mat_wall = dm.wall
	mat_floor = dm.floor
	mat_cobble = dm.corridor
	mat_ceiling = dm.ceiling
	mat_stone = dm.stone
	mat_pillar = dm.pillar
	mat_wood = TexUtil.pbr("wood", Vector3(1.0, 1.8, 1.0), Color(1.05, 0.86, 0.66), 0.95, 1.0)
	mat_iron = TexUtil.flat(Color(0.09, 0.09, 0.105), 0.5, 0.85)
	mat_iron.metallic_specular = 0.7
	mat_dark = TexUtil.flat(Color(0.004, 0.004, 0.007), 1.0)
	mat_flame = StandardMaterial3D.new()
	mat_flame.albedo_color = Color(0.12, 0.05, 0.02)
	mat_flame.roughness = 0.9
	mat_flame.emission_enabled = true
	mat_flame.emission = Color(1.0, 0.52, 0.14)
	mat_flame.emission_energy_multiplier = 4.2
	# real-map terrain surfaces (NetHack maps can contain lava, water and ice)
	mat_lava = TexUtil.flat(Color(0.32, 0.06, 0.02), 0.85)
	mat_lava.emission_enabled = true
	mat_lava.emission = Color(1.0, 0.32, 0.05)
	mat_lava.emission_energy_multiplier = 1.5
	mat_water = TexUtil.flat(Color(0.06, 0.15, 0.28, 0.82), 0.12, 0.25)
	mat_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_ice = TexUtil.flat(Color(0.58, 0.76, 0.9), 0.14, 0.2)
	mat_ice.metallic_specular = 0.7


# ------------------------------------------------------------------ map

func _set_cell(c: Vector2i, t: int, corridor: bool) -> void:
	cells[c] = {"t": t, "corridor": corridor, "open": false}


func _carve_rect(x0: int, z0: int, x1: int, z1: int, corridor: bool) -> void:
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			_set_cell(Vector2i(x, z), T.FLOOR, corridor)


func _build_map() -> void:
	_carve_rect(1, 1, 8, 8, false)       # Room A
	_carve_rect(17, 1, 24, 8, false)     # Room B
	for x in range(10, 16):
		_set_cell(Vector2i(x, 4), T.FLOOR, true)
	_set_cell(Vector2i(9, 4), T.DOOR, true)
	_set_cell(Vector2i(16, 4), T.DOOR, true)
	_set_cell(Vector2i(25, 4), T.STAIRS, true)
	for p in [Vector2i(19, 3), Vector2i(19, 6), Vector2i(21, 3)]:
		_set_cell(p, T.PILLAR, false)
		var cc := cell_center(p)
		pillars[p] = Rect2(cc.x - 0.62, cc.z - 0.62, 1.24, 1.24)


func _chunk_cells(kind: String) -> Array:
	var out: Array = []
	for c in cells:
		var info: Dictionary = cells[c]
		var is_corr: bool = info.corridor
		var is_stairs: bool = int(info.t) == T.STAIRS
		if kind == "stairs" and is_stairs:
			out.append(c)
		elif kind == "corridor" and is_corr and not is_stairs:
			out.append(c)
		elif kind == "room_a" and not is_corr and c.x <= 8:
			out.append(c)
		elif kind == "room_b" and not is_corr and c.x >= 17:
			out.append(c)
	out.sort_custom(func(a, b): return (a.y * 100 + a.x) < (b.y * 100 + b.x))
	return out


# ------------------------------------------------------------------ geometry

func _build_floor_and_walls() -> void:
	for zone in ["room_a", "corridor", "room_b", "stairs"]:
		var zone_cells := _chunk_cells(zone)
		var key: String = ZONE_THEME[zone]
		for c in zone_cells:
			_cell_zone[c] = key
		var tm := _theme_mats(key)
		_build_chunk(zone, zone_cells, tm.wall, tm.corridor if zone == "corridor" else tm.floor, tm.ceiling)


func _build_chunk(chunk_name: String, cell_list: Array, wall_mat: Material, floor_mat: Material, ceil_mat: Material) -> void:
	if cell_list.is_empty():
		return
	var st_w := SurfaceTool.new()
	st_w.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_f := SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nf := 0
	var nw := 0
	var ts: float = TILE_WALL
	var tf: float = TILE_FLOOR
	for c in cell_list:
		var x0: float = float(c.x) * CELL
		var x1: float = x0 + CELL
		var z0: float = float(c.y) * CELL
		var z1: float = z0 + CELL
		# floor (skipped on the stairs cell: the stairwell goes down there)
		if int(cells[c].t) != T.STAIRS:
			_add_quad(st_f,
				Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3(x1, 0, z0), Vector3(x0, 0, z0), Vector3.UP,
				Vector2(x0 / tf, z1 / tf), Vector2(x1 / tf, z1 / tf), Vector2(x1 / tf, z0 / tf), Vector2(x0 / tf, z0 / tf))
			nf += 1
		# ceiling
		_add_quad(st_c,
			Vector3(x0, WALL_H, z0), Vector3(x1, WALL_H, z0), Vector3(x1, WALL_H, z1), Vector3(x0, WALL_H, z1), Vector3.DOWN,
			Vector2(x0 / ts, z0 / ts), Vector2(x1 / ts, z0 / ts), Vector2(x1 / ts, z1 / ts), Vector2(x0 / ts, z1 / ts))
		# walls on sides that touch rock
		for side in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			if type_at(c + side) != T.ROCK:
				continue
			if side == Vector2i(0, -1):
				_add_quad(st_w, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, WALL_H, z0), Vector3(x0, WALL_H, z0), Vector3(0, 0, 1),
					Vector2(x0 / ts, WALL_H / ts), Vector2(x1 / ts, WALL_H / ts), Vector2(x1 / ts, 0), Vector2(x0 / ts, 0))
			elif side == Vector2i(1, 0):
				_add_quad(st_w, Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x1, WALL_H, z1), Vector3(x1, WALL_H, z0), Vector3(-1, 0, 0),
					Vector2(z0 / ts, WALL_H / ts), Vector2(z1 / ts, WALL_H / ts), Vector2(z1 / ts, 0), Vector2(z0 / ts, 0))
			elif side == Vector2i(0, 1):
				_add_quad(st_w, Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3(x0, WALL_H, z1), Vector3(x1, WALL_H, z1), Vector3(0, 0, -1),
					Vector2(x1 / ts, WALL_H / ts), Vector2(x0 / ts, WALL_H / ts), Vector2(x0 / ts, 0), Vector2(x1 / ts, 0))
			else:
				_add_quad(st_w, Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3(x0, WALL_H, z0), Vector3(x0, WALL_H, z1), Vector3(1, 0, 0),
					Vector2(z1 / ts, WALL_H / ts), Vector2(z0 / ts, WALL_H / ts), Vector2(z0 / ts, 0), Vector2(z1 / ts, 0))
			nw += 1
	var am := ArrayMesh.new()
	if nw > 0:
		_commit_surface(st_w, am, wall_mat)
	if nf > 0:
		_commit_surface(st_f, am, floor_mat)
	_commit_surface(st_c, am, ceil_mat)
	var mi := MeshInstance3D.new()
	mi.name = "Chunk_" + chunk_name
	mi.mesh = am
	level_root.add_child(mi)


func _commit_surface(st: SurfaceTool, am: ArrayMesh, mat: Material) -> void:
	st.generate_tangents()
	st.commit(am)
	var idx := am.get_surface_count() - 1
	am.surface_set_material(idx, mat)


## Adds a quad. p0..p3 are counter-clockwise seen from the front; Godot's front
## faces are clockwise, so the triangles are emitted in reversed order.
func _add_quad(st: SurfaceTool, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3,
		uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2) -> void:
	_vert(st, p0, n, uv0)
	_vert(st, p2, n, uv2)
	_vert(st, p1, n, uv1)
	_vert(st, p0, n, uv0)
	_vert(st, p3, n, uv3)
	_vert(st, p2, n, uv2)


func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)


func _prop(mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi


# ------------------------------------------------------------------ NetHack maps

## Build the 3D level for a real NetHack map (terrain rows from the probe,
## see NHState). `signature` identifies the map; nothing is rebuilt when it
## did not change. Theme key comes from the dungeon branch (Themes).
## `lit_rows`: probe "lit" rows (1 = lit by the level). Lit connected areas get
## shadowless ceiling fill lights, dark areas stay dark (hero lantern only).
func load_nethack_map(rows: PackedStringArray, theme_key: String, signature: String, lit_rows: PackedStringArray = PackedStringArray()) -> void:
	if signature == level_signature:
		return
	level_signature = signature
	nh_theme_key = theme_key
	_clear_level()
	_lit_cells.clear()
	for y in mini(lit_rows.size(), 21):
		var lrow: String = lit_rows[y]
		for x in mini(lrow.length(), 79):
			if lrow.substr(x, 1) == "1":
				_lit_cells[Vector2i(x, y)] = true
	var rooms: Array = []
	var corridors: Array = []
	var lava: Array = []
	var water: Array = []
	var ice: Array = []
	var drawbridges: Array = []
	for y in range(mini(rows.size(), 21)):
		var line: String = rows[y]
		for x in range(mini(line.length(), 79)):
			var ch := line.substr(x, 1)
			if ch == " " or ch == "|" or ch == "-" or ch == "c":
				continue
			var c := Vector2i(x, y)
			var info := {"t": T.FLOOR, "corridor": false, "open": false, "ch": ch}
			match ch:
				".":
					rooms.append(c)
				"#":
					info.corridor = true
					corridors.append(c)
				"+":
					# doorway: an open passage without a door leaf (frame only)
					info.t = T.DOOR
					info.open = true
					info["doorway"] = true
					corridors.append(c)
				"o":
					info.t = T.DOOR
					info.open = true
					corridors.append(c)
				"D":
					info.t = T.DOOR
					info.open = false
					corridors.append(c)
				"<", ">":
					info.t = T.STAIRS
					info.corridor = true
					info["up"] = (ch == "<")
					stairs_cells[c] = (ch == "<")
					corridors.append(c)
				"L":
					info["liquid"] = true
					lava.append(c)
				"~", "}":
					info["liquid"] = true
					water.append(c)
				"I":
					ice.append(c)
				"=":
					# lowered drawbridge: a wooden deck tile over the floor
					info["feature"] = "="
					drawbridges.append(c)
				"B":
					# bars: a normal floor tile with an iron cage prop; the body
					# cannot walk in (nh_main's WALK_OPEN_CHARS has no 'B')
					info["feature"] = "B"
					rooms.append(c)
				_:
					# fountain '{', altar '_', throne '\', grave 'G', sink 's',
					# tree 'T', trap '^': floor tile plus a 3D feature prop
					if FeatureModels.has_feature(ch):
						info["feature"] = ch
						rooms.append(c)
			cells[c] = info
			_cell_zone[c] = theme_key
	var tm := _theme_mats(theme_key)
	_build_chunk("rooms", rooms, tm.wall, tm.floor, tm.ceiling)
	_build_chunk("corridors", corridors, tm.wall, tm.corridor, tm.ceiling)
	if not lava.is_empty():
		_build_chunk("lava", lava, tm.wall, mat_lava, tm.ceiling)
	if not water.is_empty():
		_build_chunk("water", water, tm.wall, mat_water, tm.ceiling)
	if not ice.is_empty():
		_build_chunk("ice", ice, tm.wall, mat_ice, tm.ceiling)
	if not drawbridges.is_empty():
		_build_chunk("drawbridge", drawbridges, tm.wall, mat_wood, tm.ceiling)
	for c in stairs_cells:
		_build_stairs(c, bool(stairs_cells[c]))
	for c in cells:
		if int(cells[c].t) == T.DOOR:
			_add_level_door(c, str(cells[c].get("ch", "D")))
		elif cells[c].has("feature"):
			_add_feature(c, str(cells[c]["feature"]))
	_place_nethack_lights(theme_key)
	_build_square_marks()
	_build_highlight()


## A NetHack terrain feature (fountain, altar, throne, grave, sink, tree,
## trap, drawbridge, bars): a procedural prop from FeatureModels standing on
## the floor tile of the cell. WeAreHack ships no models for these features;
## the trap uses WeAreHack's own floor-tile spikes model.
func _add_feature(c: Vector2i, ch: String) -> void:
	var tm := _theme_mats(theme_key_at(c))
	var mats := {"stone": tm.stone, "wood": mat_wood, "iron": mat_iron}
	var node: Node3D = FeatureModels.build(ch, mats)
	if node == null or node.get_child_count() == 0:
		if node != null:
			node.free()
		return
	node.name = "Feature_%s_%d_%d" % [ch, c.x, c.y]
	node.position = cell_center(c)
	if ch in ["_", "\\", "G", "s"]:
		node.rotation.y = _feature_yaw(c)
	level_root.add_child(node)
	features[c] = node


## Facing (rotation about Y) for features with a front (+Z): toward the first
## open neighbour cell, so an altar, throne, grave or sink faces the room.
func _feature_yaw(c: Vector2i) -> float:
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		if type_at(c + d) != T.ROCK:
			if d == Vector2i(0, 1):
				return 0.0
			if d == Vector2i(0, -1):
				return PI
			if d == Vector2i(1, 0):
				return PI * 0.5
			return -PI * 0.5
	return 0.0


func _add_level_door(c: Vector2i, ch: String) -> void:
	# passage along X when the cells left/right of the door are open space
	var along_x: bool = type_at(c + Vector2i(1, 0)) != T.ROCK or type_at(c + Vector2i(-1, 0)) != T.ROCK
	if type_at(c + Vector2i(0, 1)) != T.ROCK or type_at(c + Vector2i(0, -1)) != T.ROCK:
		if type_at(c + Vector2i(1, 0)) == T.ROCK and type_at(c + Vector2i(-1, 0)) == T.ROCK:
			along_x = false
	var d := Door.create(c, cell_center(c), along_x, mat_wood, mat_iron, mat_stone)
	level_root.add_child(d)
	doors[c] = d
	if ch == "+":
		d.set_doorway(true)
	elif ch == "o":
		d.set_open(true, false)
	# a soft light on the frame (no shadows) only while the door is closed
	var dl := OmniLight3D.new()
	var dcol: Color = theme_at(c).light
	dl.light_color = dcol.lerp(Color(1.0, 0.78, 0.52), 0.4)
	dl.light_energy = 1.0
	dl.omni_range = 4.2
	dl.omni_attenuation = 1.4
	dl.position = cell_center(c) + Vector3(0.0, Dungeon.DOOR_TOP - 0.3, 0.0)
	dl.visible = (ch == "D")
	level_root.add_child(dl)
	_door_lights[c] = dl
	torches.append({"light": dl, "flame": null, "flame_y": 0.0, "anchor": Vector3.ZERO, "base": 1.0, "phase": 1.3 + float(c.x), "pulse": 1})


## Keep doors in step with NetHack without rebuilding the level: '+' doorway
## (frame only), 'o' open leaf (swings open), 'D' closed leaf (swings shut).
func sync_door_states(rows: PackedStringArray) -> bool:
	var changed := false
	for c in doors.keys():
		var cell: Vector2i = c
		if cell.y < 0 or cell.y >= rows.size() or cell.x < 0 or cell.x >= rows[cell.y].length():
			continue
		var ch := rows[cell.y].substr(cell.x, 1)
		var info: Dictionary = cells[cell]
		if ch == str(info.get("ch", "")):
			continue
		var d: Door = doors[cell]
		match ch:
			"+":
				d.set_doorway(true)
				info.open = true
			"o":
				d.set_doorway(false)
				d.set_open(true, true)
				info.open = true
			"D":
				d.set_doorway(false)
				d.set_open(false, true)
				info.open = false
			_:
				continue
		info.ch = ch
		if _door_lights.has(cell):
			(_door_lights[cell] as OmniLight3D).visible = (ch == "D")
		changed = true
	return changed


## Lights for a NetHack level. Every lit connected area (one lit room, or a
## lit corridor run) is covered evenly with shadowless ceiling fill lights so
## no lit room is darker than its neighbours; dark areas get no fill light.
func _place_nethack_lights(theme_key: String) -> void:
	var tm := Themes.get_theme(theme_key)
	var fill_col: Color = (tm.light as Color).lerp(Color(1.0, 0.9, 0.78), 0.6)
	var use_all := _lit_cells.is_empty()
	# connected components of lit cells (4-neighbour flood fill)
	var unvisited: Dictionary = {}
	for c in cells:
		if use_all or _lit_cells.has(c):
			unvisited[c] = true
	var comps: Array = []
	for c in unvisited.keys():
		if not unvisited.has(c):
			continue
		var comp: Array = []
		var stack: Array = [c]
		unvisited.erase(c)
		while not stack.is_empty():
			var q: Vector2i = stack.pop_back()
			comp.append(q)
			for side in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = q + side
				if unvisited.has(n):
					unvisited.erase(n)
					stack.append(n)
		comps.append(comp)
	const COVER := 4          # Manhattan radius (cells) one ceiling light covers well
	const FILL_MAX := 18
	var placed: Array[Vector2i] = []
	for comp in comps:
		var uncovered: Array = comp.duplicate()
		var first := true
		while not uncovered.is_empty() and placed.size() < FILL_MAX:
			var pick := Vector2i.ZERO
			if first:
				# first light: the cell nearest to the middle of the area
				var sx := 0.0
				var sy := 0.0
				for q in uncovered:
					sx += float(q.x)
					sy += float(q.y)
				var cen := Vector2(sx / float(uncovered.size()), sy / float(uncovered.size()))
				var best_d := 1e9
				for q in uncovered:
					var dd := Vector2(float(q.x) + 0.5 - cen.x, float(q.y) + 0.5 - cen.y).length_squared()
					if dd < best_d:
						best_d = dd
						pick = q
				first = false
			else:
				# next lights: the uncovered cell farthest from all lights so far
				var best := -1
				for q in uncovered:
					var dmin := 1 << 20
					for p in placed:
						dmin = mini(dmin, absi(q.x - p.x) + absi(q.y - p.y))
					if dmin > best:
						best = dmin
						pick = q
			placed.append(pick)
			_add_fill_light(pick, fill_col, 3.1, 17.0)
			var keep: Array = []
			for q in uncovered:
				if absi(q.x - pick.x) + absi(q.y - pick.y) > COVER:
					keep.append(q)
			uncovered = keep
		if not uncovered.is_empty():
			# budget reached: one light in the middle of what is left
			var sx2 := 0.0
			var sy2 := 0.0
			for q in uncovered:
				sx2 += float(q.x)
				sy2 += float(q.y)
			var q2 := Vector2i(roundi(sx2 / float(uncovered.size())), roundi(sy2 / float(uncovered.size())))
			placed.append(q2)
			_add_fill_light(q2, fill_col, 3.1, 17.0)
	_place_decor_torches(tm)


func _add_fill_light(c: Vector2i, col: Color, energy: float, light_range: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.0
	l.shadow_enabled = false
	l.position = cell_center(c) + Vector3(0.0, WALL_H - 0.35, 0.0)
	level_root.add_child(l)
	torches.append({"light": l, "flame": null, "flame_y": 0.0, "anchor": Vector3.ZERO, "base": energy, "phase": _rng.randf() * TAU, "pulse": 2})


## A few warm wall torches in lit areas for decoration (flame + small glow).
## They never illuminate dark rooms.
func _place_decor_torches(tm: Dictionary) -> void:
	var use_all := _lit_cells.is_empty()
	var cands: Array = []
	for c in cells:
		var info: Dictionary = cells[c]
		var typ := int(info.t)
		if typ == T.STAIRS or (typ == T.FLOOR and bool(info.get("liquid", false))):
			continue
		if typ != T.FLOOR and typ != T.DOOR:
			continue
		if not use_all and not _lit_cells.has(c):
			continue
		var sides := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
		var start_i: int = (c.x * 3 + c.y * 5) % 4
		for k in 4:
			var side: Vector2i = sides[(start_i + k) % 4]
			if type_at(c + side) == T.ROCK:
				cands.append([c, side])
				break
	cands.sort_custom(func(a, b):
		var ha: int = (int(a[0].x) * 7919 + int(a[0].y) * 104729 + int(a[0].x) * int(a[0].y) * 31) % 100003
		var hb: int = (int(b[0].x) * 7919 + int(b[0].y) * 104729 + int(b[0].x) * int(b[0].y) * 31) % 100003
		return ha < hb)
	var placed: Array = []
	for cand in cands:
		if placed.size() >= 4:
			break
		var c2: Vector2i = cand[0]
		var ok := true
		for p in placed:
			if absi(int(p.x) - c2.x) + absi(int(p.y) - c2.y) < 7:
				ok = false
				break
		if not ok:
			continue
		placed.append(c2)
		var side2: Vector2i = cand[1]
		var anchor := cell_center(c2) + Vector3(side2.x, 0, side2.y) * (CELL * 0.5)
		_add_torch(anchor, Vector3(-side2.x, 0, -side2.y), false, 1.4, 6.2, tm.light)


func _build_pillars() -> void:
	for p in pillars:
		var c := cell_center(p)
		var tm := _theme_mats(theme_key_at(p))
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.46
		cyl.bottom_radius = 0.52
		cyl.height = WALL_H
		cyl.radial_segments = 14
		cyl.rings = 1
		level_root.add_child(_prop(cyl, tm.pillar, Vector3(c.x, WALL_H * 0.5, c.z)))
		var base := BoxMesh.new()
		base.size = Vector3(1.24, 0.36, 1.24)
		level_root.add_child(_prop(base, tm.stone, Vector3(c.x, 0.18, c.z)))
		var cap := BoxMesh.new()
		cap.size = Vector3(1.2, 0.3, 1.2)
		level_root.add_child(_prop(cap, tm.stone, Vector3(c.x, WALL_H - 0.15, c.z)))


## Stairs in a cell. down = false: a stairwell with steps going down (blue
## glow from below). down = true: steps climbing toward the ceiling (warm glow).
func _build_stairs(cell: Vector2i, up := false) -> void:
	var c := cell_center(cell)
	var rim_ns := BoxMesh.new()
	rim_ns.size = Vector3(CELL, 0.14, 0.35)
	level_root.add_child(_prop(rim_ns, mat_stone, c + Vector3(0, 0.07, -(CELL * 0.5 - 0.175))))
	level_root.add_child(_prop(rim_ns, mat_stone, c + Vector3(0, 0.07, CELL * 0.5 - 0.175)))
	var rim_ew := BoxMesh.new()
	rim_ew.size = Vector3(0.35, 0.14, CELL - 0.7)
	level_root.add_child(_prop(rim_ew, mat_stone, c + Vector3(CELL * 0.5 - 0.175, 0.07, 0)))
	level_root.add_child(_prop(rim_ew, mat_stone, c + Vector3(-(CELL * 0.5 - 0.175), 0.07, 0)))
	var glow := OmniLight3D.new()
	# Both up and down stairs are a stairwell in the floor: steps descend toward
	# +X. An up stairway is the stair the hero came up by (warm glow) and a down
	# stairway leads on (blue glow). The cell centre stays free, so a hero on the
	# stairs (the game starts on them) never stands inside the steps.
	var pit := PlaneMesh.new()
	pit.size = Vector2(1.8, 1.8)
	var pit_mi := MeshInstance3D.new()
	pit_mi.mesh = pit
	pit_mi.material_override = mat_stone
	pit_mi.position = c + Vector3(0, -1.42, 0)
	level_root.add_child(pit_mi)
	# stone lining below floor level, so no void shows beside the steps
	var line_ns := BoxMesh.new()
	line_ns.size = Vector3(1.76, 1.46, 0.06)
	level_root.add_child(_prop(line_ns, mat_stone, c + Vector3(0, -0.73, -0.88)))
	level_root.add_child(_prop(line_ns, mat_stone, c + Vector3(0, -0.73, 0.88)))
	var line_ew := BoxMesh.new()
	line_ew.size = Vector3(0.06, 1.46, 1.76)
	level_root.add_child(_prop(line_ew, mat_stone, c + Vector3(-0.88, -0.73, 0)))
	level_root.add_child(_prop(line_ew, mat_stone, c + Vector3(0.88, -0.73, 0)))
	for i in 7:
		var top_y2 := -float(i) * 0.22
		var sx2 := c.x - 0.85 + 0.243 * float(i) + 0.1215
		var step2 := BoxMesh.new()
		step2.size = Vector3(0.243, 0.24, 1.7)
		level_root.add_child(_prop(step2, mat_stone, Vector3(sx2, top_y2 - 0.12, c.z)))
	if up:
		glow.light_color = Color(1.0, 0.78, 0.45)
		glow.light_energy = 1.1
		glow.omni_range = 3.2
		glow.omni_attenuation = 1.6
		glow.position = c + Vector3(0.1, -0.6, 0)
	else:
		glow.light_color = Color(0.35, 0.58, 0.95)
		glow.light_energy = 1.3
		glow.omni_range = 3.4
		glow.omni_attenuation = 1.6
		glow.position = c + Vector3(0.25, -0.85, 0)
	level_root.add_child(glow)
	torches.append({"light": glow, "flame": null, "flame_y": 0.0, "anchor": Vector3.ZERO, "base": 1.1 if up else 1.3, "phase": 2.1 + float(cell.y) * 0.3, "pulse": true})


func _build_doors() -> void:
	for c in cells:
		if int(cells[c].t) == T.DOOR:
			var d := Door.create(c, cell_center(c), true, mat_wood, mat_iron, mat_stone)
			level_root.add_child(d)
			doors[c] = d
			# a soft door light inside the frame (no shadows, so it reaches both
			# rooms) makes a closed wooden leaf easy to tell from an open passage
			var dl := OmniLight3D.new()
			var dcol: Color = theme_at(c).light
			dl.light_color = dcol.lerp(Color(1.0, 0.72, 0.45), 0.3)
			dl.light_energy = 1.1
			dl.omni_range = 4.4
			dl.omni_attenuation = 1.4
			dl.position = cell_center(c) + Vector3(0.0, Dungeon.DOOR_TOP - 0.3, 0.0)
			level_root.add_child(dl)
			torches.append({"light": dl, "flame": null, "flame_y": 0.0, "anchor": Vector3.ZERO, "base": 1.1, "phase": 1.3 + float(c.x), "pulse": true})


func _build_torches() -> void:
	# [cell, wall side (pointing from cell toward the wall), shadowed, energy, range]
	var wall_torches := [
		[Vector2i(2, 1), Vector2i(0, -1), true, 2.5, 8.8],
		[Vector2i(7, 1), Vector2i(0, -1), false, 2.3, 8.5],
		[Vector2i(3, 8), Vector2i(0, 1), false, 2.3, 8.5],
		[Vector2i(1, 3), Vector2i(-1, 0), false, 2.4, 8.5],
		[Vector2i(8, 6), Vector2i(1, 0), false, 2.4, 8.5],
		[Vector2i(11, 4), Vector2i(0, -1), false, 2.0, 7.5],
		[Vector2i(14, 4), Vector2i(0, 1), false, 2.0, 7.5],
		[Vector2i(20, 1), Vector2i(0, -1), true, 2.5, 9.0],
		[Vector2i(17, 6), Vector2i(-1, 0), false, 2.3, 8.5],
		[Vector2i(24, 2), Vector2i(1, 0), false, 2.3, 8.5],
		[Vector2i(22, 8), Vector2i(0, 1), false, 2.3, 8.5],
	]
	for wt in wall_torches:
		var cell: Vector2i = wt[0]
		var side: Vector2i = wt[1]
		var center := cell_center(cell)
		var anchor := center + Vector3(side.x, 0, side.y) * (CELL * 0.5)
		var tcol: Color = theme_at(cell).light
		_add_torch(anchor, Vector3(-side.x, 0, -side.y), wt[2], wt[3], wt[4], tcol)
	# two pillar torches in Room B, facing south into the room
	for spec in [[Vector2i(19, 3), Vector3(0, 0, 1), true], [Vector2i(21, 3), Vector3(0, 0, 1), false]]:
		var c2 := cell_center(spec[0])
		var inward: Vector3 = spec[1]
		var pcol: Color = theme_at(spec[0]).light
		_add_torch(c2 + inward * 0.50, inward, spec[2], 2.3, 8.0, pcol)


func _add_torch(anchor: Vector3, inward: Vector3, shadow: bool, energy: float, light_range: float, light_color: Color) -> void:
	var dir := inward.normalized()
	# wall plate
	var plate := BoxMesh.new()
	if absf(dir.x) > 0.5:
		plate.size = Vector3(0.05, 0.3, 0.22)
	else:
		plate.size = Vector3(0.22, 0.3, 0.05)
	level_root.add_child(_prop(plate, mat_iron, anchor + dir * 0.03 + Vector3(0, 2.3, 0)))
	# arm
	var arm := BoxMesh.new()
	if absf(dir.x) > 0.5:
		arm.size = Vector3(0.34, 0.05, 0.05)
	else:
		arm.size = Vector3(0.05, 0.05, 0.34)
	level_root.add_child(_prop(arm, mat_iron, anchor + dir * 0.17 + Vector3(0, 2.28, 0)))
	# cup
	var cup := CylinderMesh.new()
	cup.top_radius = 0.12
	cup.bottom_radius = 0.07
	cup.height = 0.2
	cup.radial_segments = 10
	level_root.add_child(_prop(cup, mat_iron, anchor + dir * 0.38 + Vector3(0, 2.24, 0)))
	# flame
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.075
	flame_mesh.height = 0.30
	flame_mesh.radial_segments = 10
	flame_mesh.rings = 6
	var flame := MeshInstance3D.new()
	flame.mesh = flame_mesh
	flame.material_override = mat_flame
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fpos := anchor + dir * 0.38
	var flame_y := 2.42
	flame.position = fpos + Vector3(0, flame_y, 0)
	level_root.add_child(flame)
	# light
	var light := OmniLight3D.new()
	light.light_color = light_color
	light.light_energy = energy
	light.omni_range = light_range
	light.omni_attenuation = 1.25
	light.shadow_enabled = shadow
	light.position = anchor + dir * 0.55 + Vector3(0, 2.55, 0)
	level_root.add_child(light)
	torches.append({"light": light, "flame": flame, "flame_y": flame_y, "anchor": fpos, "base": energy, "phase": _rng.randf() * TAU, "pulse": false})


# ------------------------------------------------------------------ turn-based grid + highlight

func _grid_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Soft round dot texture: opaque centre, alpha eases to zero at the rim.
## 64x64 pixels, made once at start, with mipmaps for far-away dots.
func _dot_texture() -> ImageTexture:
	var n := 64
	var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1.0, 1.0, 1.0, 0.0))
	var c := Vector2(float(n - 1) * 0.5, float(n - 1) * 0.5)
	var rad := float(n) * 0.5
	for y in n:
		for x in n:
			var d: float = Vector2(float(x), float(y)).distance_to(c) / rad
			var t: float = clampf(1.0 - d, 0.0, 1.0)
			var a: float = t * t * (3.0 - 2.0 * t)   # smooth falloff
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A small faint dot in the middle of every floored square (floor and door
## cells): like a pale mark worn into the floor. It shows where the squares
## are without any grid lines and looks part of the floor. One mesh, one draw
## call; hidden in smooth mode.
func _build_square_marks() -> void:
	squares_root = MeshInstance3D.new()
	squares_root.name = "TurnSquareDots"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r: float = DOT_RADIUS
	for c in cells:
		var typ := int(cells[c].t)
		if typ == T.STAIRS or typ == T.PILLAR:
			continue   # stairwell has no floor; pillar base covers the centre
		var cc := cell_center(c)
		var p0 := Vector3(cc.x - r, DOT_Y, cc.z + r)
		var p1 := Vector3(cc.x + r, DOT_Y, cc.z + r)
		var p2 := Vector3(cc.x + r, DOT_Y, cc.z - r)
		var p3 := Vector3(cc.x - r, DOT_Y, cc.z - r)
		# quad facing up (same vertex order as the floor quads), with UVs
		for item in [[p0, Vector2(0, 1)], [p2, Vector2(1, 0)], [p1, Vector2(1, 1)],
				[p0, Vector2(0, 1)], [p3, Vector2(0, 0)], [p2, Vector2(1, 0)]]:
			st.set_normal(Vector3.UP)
			st.set_uv(item[1])
			st.add_vertex(item[0])
	var am := ArrayMesh.new()
	st.commit(am)
	var gm := _grid_material()
	# opacity goes in the material colour: a vertex colour's alpha is not used
	# for transparency by StandardMaterial3D
	gm.albedo_color = Color(DOT_COLOR.r, DOT_COLOR.g, DOT_COLOR.b, DOT_ALPHA)
	gm.albedo_texture = _dot_texture()
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	am.surface_set_material(0, gm)
	squares_root.mesh = am
	squares_root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	squares_root.visible = false
	level_root.add_child(squares_root)


## Filled square + bright border, moved to the aimed cell.
func _build_highlight() -> void:
	highlight_root = Node3D.new()
	highlight_root.name = "TurnHighlight"
	highlight_root.visible = false
	level_root.add_child(highlight_root)
	_hl_fill_mat = _grid_material()
	_hl_line_mat = _grid_material()
	var inner: float = CELL - 0.18
	var fill := PlaneMesh.new()
	fill.size = Vector2(inner, inner)
	var fmi := MeshInstance3D.new()
	fmi.mesh = fill
	fmi.material_override = _hl_fill_mat
	fmi.position = Vector3(0.0, HL_Y, 0.0)
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	highlight_root.add_child(fmi)
	var bw := 0.045
	var half := inner * 0.5
	var bars := [
		[Vector2(0.0, -half), Vector2(inner + bw, bw)],
		[Vector2(0.0, half), Vector2(inner + bw, bw)],
		[Vector2(-half, 0.0), Vector2(bw, inner)],
		[Vector2(half, 0.0), Vector2(bw, inner)],
	]
	for r in bars:
		var q := PlaneMesh.new()
		q.size = r[1]
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = _hl_line_mat
		mi.position = Vector3(r[0].x, HL_Y + 0.004, r[0].y)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		highlight_root.add_child(mi)


func set_turn_mode(on: bool) -> void:
	if squares_root != null:
		squares_root.visible = on
	if not on:
		clear_highlight()


func set_highlight(cell: Vector2i, color: Color, fill_alpha := 0.04, line_alpha := 0.2) -> void:
	if highlight_root == null:
		return
	highlight_root.position = Vector3((float(cell.x) + 0.5) * CELL, 0.0, (float(cell.y) + 0.5) * CELL)
	var fc := color
	fc.a = fill_alpha
	_hl_fill_mat.albedo_color = fc
	var lc := color
	lc.a = line_alpha
	_hl_line_mat.albedo_color = lc
	highlight_root.visible = squares_root != null and squares_root.visible


func clear_highlight() -> void:
	if highlight_root != null:
		highlight_root.visible = false


## Cell under the highlight, or (-999, -999) when nothing is highlighted.
func highlight_cell() -> Vector2i:
	if highlight_root == null or not highlight_root.visible:
		return Vector2i(-999, -999)
	return cell_of(highlight_root.position)


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	_time += delta
	for t in torches:
		var light: OmniLight3D = t.light
		var ph: float = t.phase
		var pmode: int = int(t.pulse)
		if pmode == 2:
			# ceiling fill lights: barely-there breathing, rooms stay evenly lit
			light.light_energy = t.base * (0.96 + 0.04 * sin(_time * 1.3 + ph))
			continue
		if pmode == 1:
			light.light_energy = t.base * (0.86 + 0.14 * sin(_time * 1.4 + ph))
			continue
		var f: float = 0.82 + 0.13 * sin(_time * 9.7 + ph) + 0.07 * sin(_time * 21.3 + ph * 1.7) + 0.04 * sin(_time * 3.1 + ph)
		light.light_energy = t.base * f
		var fl: MeshInstance3D = t.flame
		var s: float = 0.9 + 0.16 * sin(_time * 11.0 + ph) + 0.07 * sin(_time * 23.0 + ph * 2.0)
		fl.scale = Vector3(s, 0.85 + 0.3 * f, s)
		fl.position = (t.anchor as Vector3) + Vector3(0, float(t.flame_y) + 0.02 * sin(_time * 13.0 + ph), 0)


# ------------------------------------------------------------------ queries

func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))


func cell_center(cell: Vector2i) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * CELL, 0.0, (float(cell.y) + 0.5) * CELL)


func type_at(cell: Vector2i) -> int:
	if cells.has(cell):
		return int(cells[cell].t)
	return T.ROCK


func is_door_open(cell: Vector2i) -> bool:
	return cells.has(cell) and int(cells[cell].t) == T.DOOR and bool(cells[cell].open)


## First stairs-down cell of the level (test map compatibility).
func stairs_cell() -> Vector2i:
	for c in cells:
		if int(cells[c].t) == T.STAIRS:
			return c
	return Vector2i(-1, -1)


func theme_key_at(cell: Vector2i) -> String:
	if _cell_zone.has(cell):
		return _cell_zone[cell]
	return Themes.DEFAULT_KEY


func theme_at(cell: Vector2i) -> Dictionary:
	return Themes.get_theme(theme_key_at(cell))


func can_monster_enter(cell: Vector2i) -> bool:
	if not cells.has(cell) or int(cells[cell].t) != T.FLOOR:
		return false
	var f := str(cells[cell].get("feature", ""))
	return f == "" or not FeatureModels.is_blocking(f)


func set_door_open(cell: Vector2i, open: bool, animate := true) -> bool:
	if not doors.has(cell):
		return false
	var d: Door = doors[cell]
	if d.is_open == open:
		return false
	d.set_open(open, animate)
	cells[cell].open = open
	return true


func reset_doors() -> void:
	for cell in doors:
		var d: Door = doors[cell]
		d.set_open(false, false)
		cells[cell].open = false


func nearest_door(pos: Vector3, max_dist: float):
	var best = null
	var best_d := max_dist
	for cell in doors:
		var cc := cell_center(cell)
		var dist := Vector2(pos.x - cc.x, pos.z - cc.z).length()
		if dist < best_d:
			best_d = dist
			best = cell
	return best


## Circle-vs-grid collision for the smooth walker. Returns
## {blocked: bool, cell: Vector2i, kind: "rock"|"stairs"|"door"|"jamb"|"pillar"|"feature"|""}.
func blocking_at(pos: Vector3, radius: float) -> Dictionary:
	var x0 := floori((pos.x - radius) / CELL)
	var x1 := floori((pos.x + radius) / CELL)
	var z0 := floori((pos.z - radius) / CELL)
	var z1 := floori((pos.z + radius) / CELL)
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var c := Vector2i(cx, cz)
			var t := type_at(c)
			if t == T.ROCK:
				return {"blocked": true, "cell": c, "kind": "rock"}
			if t == T.STAIRS:
				return {"blocked": true, "cell": c, "kind": "stairs"}
			if t == T.DOOR:
				if not bool(cells[c].open):
					return {"blocked": true, "cell": c, "kind": "door"}
				# the open doorway is narrower than the cell: stone jambs on both sides
				var zc := (float(c.y) + 0.5) * CELL
				if absf(pos.z - zc) > CELL * 0.5 - 0.30 - radius:
					return {"blocked": true, "cell": c, "kind": "jamb"}
			if t == T.PILLAR:
				var r: Rect2 = pillars[c]
				var nx: float = clampf(pos.x, r.position.x, r.position.x + r.size.x)
				var nz: float = clampf(pos.z, r.position.y, r.position.y + r.size.y)
				var dx := pos.x - nx
				var dz := pos.z - nz
				if dx * dx + dz * dz < radius * radius:
					return {"blocked": true, "cell": c, "kind": "pillar"}
			if t == T.FLOOR and cells[c].has("feature") and FeatureModels.is_blocking(str(cells[c]["feature"])):
				return {"blocked": true, "cell": c, "kind": "feature"}
	return {"blocked": false, "cell": Vector2i.ZERO, "kind": ""}


## True for rock cells, the ceiling and the floor. Used to pull the third-person
## camera in when a wall would be in the way.
func is_solid_point(p: Vector3) -> bool:
	if p.y < 0.12 or p.y > WALL_H - 0.22:
		return true
	var c := cell_of(p)
	var t := type_at(c)
	if t == T.ROCK:
		return true
	if t == T.DOOR and not bool(cells[c].open):
		return true
	return false
