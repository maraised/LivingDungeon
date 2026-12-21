class_name DungeonMapView
extends Control
## Minimap (corner) and pull-up map.
##
## NetHack mode (setup_nh): everything is drawn from the real NetHack 3.6.7
## state in the probe file (NHState). Only what NetHack says the hero knows is
## shown: unknown cells stay dark, unseen monsters are not drawn, items only
## when NetHack marks them as seen. Terrain symbols:
##   ' ' nothing   walls dark grey   '.' room floor   '#' corridor (darker)
##   '+' 'o' open doorway   'D' closed door (orange)   '<' '>' stairs / ladder (blue)
##   water '~' '}' (blue)   lava 'L' (red)   ice 'I' (pale blue)   fountain '{{'
##   altar, grave, throne, tree, trap (small coloured marks)
## Seen monsters are red dots (pets gold), the hero is the gold arrow (points
## where the camera aims) and the aimed square has a thin gold outline.
##
## The pull-up map (big = true) shows the WHOLE 79x21 level grid at x1, so the
## dark unexplored squares show how much of the level is still unknown. Its
## ASCII mode draws the map like the normal NetHack ASCII screen (set_ascii).
## Zoom (set_zoom, 1.0 .. 2.5) keeps the same footprint and shows a smaller
## crop with bigger cells, centred on the hero or on the farlook/travel cursor;
## when zoomed the map can be dragged to pan (big_pan_by), and the view follows
## the hero again as soon as the hero (or cursor) moves.
## The corner minimap crops to the part of the level the hero knows; zoom
## keeps the same corner footprint and a crop centred on the hero, so small
## (phone) screens can still read it.
##
## The old test-map prototype (setup) is still used by the look test scene.
##
## Pull-up map interaction: `cell_tapped(cell)` fires when a cell of the big
## map is clicked / tapped. The main scene turns that into a map selection, a
## farlook cursor position or a travel target. The cursor cell (farlook /
## travel) is outlined cyan, the selected cell gold.

signal cell_tapped(cell: Vector2i)
signal zoom_step(step: int)     # pull-up map: mouse wheel over the map zooms in / out

const BG := Color(0.028, 0.032, 0.046, 0.86)
const BORDER := Color(0.58, 0.47, 0.3, 0.55)
const ROCK_RING := Color(0.105, 0.11, 0.14, 0.94)
const UNKNOWN := Color(0.07, 0.075, 0.095, 1.0)
const GRID_LINE := Color(0.17, 0.18, 0.22, 0.55)
const WALL := Color(0.27, 0.28, 0.34, 0.98)
const FLOOR_DOOM := Color(0.46, 0.38, 0.29, 1.0)
const FLOOR_MINES := Color(0.46, 0.37, 0.24, 1.0)
const DOOR_CLOSED := Color(0.92, 0.62, 0.24, 1.0)
const DOOR_OPEN := Color(0.2, 0.18, 0.13, 1.0)
const STAIRS := Color(0.42, 0.64, 0.98, 1.0)
const STAIRS_UP := Color(1.0, 0.82, 0.45, 1.0)
const PILLAR := Color(0.62, 0.6, 0.56, 1.0)
const WATER := Color(0.14, 0.32, 0.56, 1.0)
const LAVA := Color(0.86, 0.32, 0.1, 1.0)
const ICE := Color(0.6, 0.78, 0.9, 1.0)
const GRAVE := Color(0.56, 0.56, 0.6, 1.0)
const MONSTER := Color(0.96, 0.36, 0.28, 1.0)
const MONSTER_PET := Color(1.0, 0.82, 0.36, 1.0)
const ITEM := Color(0.82, 0.86, 0.96, 0.9)
const PLAYER := Color(1.0, 0.86, 0.48, 1.0)
const AIM := Color(1.0, 0.86, 0.48, 0.95)

# ASCII (NetHack terminal look) colours
const A_WALL := Color(0.78, 0.78, 0.84)
const A_FLOOR := Color(0.72, 0.55, 0.34)
const A_CORRIDOR := Color(0.66, 0.64, 0.58)
const A_DOOR := Color(0.92, 0.64, 0.28)
const A_DOOR_OPEN := Color(0.72, 0.54, 0.34)
const A_STAIRS := Color(0.96, 0.96, 1.0)
const A_WATER := Color(0.36, 0.58, 0.92)
const A_LAVA := Color(0.96, 0.46, 0.2)
const A_ICE := Color(0.66, 0.84, 0.96)
const A_FOUNTAIN := Color(0.42, 0.68, 0.96)
const A_ALTAR := Color(0.86, 0.82, 0.62)
const A_THRONE := Color(0.82, 0.72, 0.52)
const A_GRAVE := Color(0.7, 0.7, 0.74)
const A_TREE := Color(0.36, 0.66, 0.36)
const A_TRAP := Color(0.9, 0.32, 0.3)
const A_ITEM := Color(0.86, 0.9, 1.0)
const A_MONSTER := Color(0.98, 0.5, 0.42)
const A_PET := Color(1.0, 0.86, 0.42)
const A_PLAYER := Color(1.0, 0.92, 0.6)

const BIG_CELL_PX := 12.0
const BIG_PAD := 10.0
const MINI_CELL_PX := 7.0
const MINI_ZOOM_MAX := 2.5

var dungeon: Dungeon
var player: Player
var main: Node
var nh_main: Node = null     # set in NetHack mode: draws NHState instead
var big := false
var ascii := false
var cell_px := 8.0
var pad := 9.0
var map_size := Vector2.ZERO
var zoom := 1.0             # 1.0 = whole map (pull-up) / known area (minimap), up to 2.5
var big_center := Vector2(39.5, 10.5)   # pull-up map: view centre in cell units
var big_follow := true      # pull-up map: centre on the hero / cursor

var _min_cell := Vector2i.ZERO
var _cols := 0
var _rows := 0
var _origin := Vector2.ZERO   # pixel position of the top-left corner of _min_cell
var _big_follow_cell := Vector2i(-999, -999)
var _press_start := Vector2.ZERO
var _drag_last := Vector2.ZERO
var _drag_moved := false
var _pressing := false
var _touch_down := false
var _touch_index := -1
var _rock: Array[Vector2i] = []
var _cells: Array[Vector2i] = []
var _nh_sig := "x"


## Test-map prototype. Call before adding the view to the scene tree.
func setup(d: Dungeon, p: Player, m: Node, is_big: bool, px: float, padding: float) -> void:
	dungeon = d
	player = p
	main = m
	nh_main = null
	big = is_big
	cell_px = px
	pad = padding
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compute_layout()
	queue_redraw()


## NetHack mode. Call before adding the view to the scene tree.
func setup_nh(m: Node, is_big: bool, px: float, padding: float) -> void:
	nh_main = m
	main = m
	player = m.player
	big = is_big
	cell_px = px
	pad = padding
	mouse_filter = Control.MOUSE_FILTER_STOP if is_big else Control.MOUSE_FILTER_IGNORE
	if is_big:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_nh_sig = "x"
	_compute_nh_layout()
	queue_redraw()


## Zoom (1.0 = normal, 2.5 = closest). The minimap keeps its size and crops
## closer around the hero; the pull-up map keeps its footprint, crops around
## the hero / cursor and can be dragged to pan.
func set_zoom(z: float) -> void:
	z = clampf(z, 1.0, MINI_ZOOM_MAX)
	if absf(z - zoom) < 0.001:
		return
	zoom = z
	if big:
		big_follow = true
	_nh_sig = "x"
	_compute_nh_layout()
	queue_redraw()


## Pull-up map: recentre on the hero (or the farlook / travel cursor).
func reset_view() -> void:
	big_follow = true
	_big_follow_cell = Vector2i(-999, -999)
	_nh_sig = "x"
	_compute_nh_layout()
	queue_redraw()


## Pull-up map: pan by `px` screen pixels (drag). The zoomed view stays inside
## the level bounds. It follows the hero again when the hero (or cursor) moves.
func big_pan_by(px: Vector2) -> void:
	if not big or zoom <= 1.001 or cell_px <= 0.0:
		return
	big_follow = false
	big_center -= px / cell_px
	_nh_sig = "x"
	_compute_nh_layout()
	queue_redraw()


## Map cell under a local pixel position, or (-999, -999) outside the map.
func cell_at(pos: Vector2) -> Vector2i:
	if cell_px <= 0.0:
		return Vector2i(-999, -999)
	var gx := int(floor((pos.x - _origin.x) / cell_px)) + _min_cell.x
	var gy := int(floor((pos.y - _origin.y) / cell_px)) + _min_cell.y
	if gx < 0 or gy < 0 or gx >= NHState.MAP_W or gy >= NHState.MAP_H:
		return Vector2i(-999, -999)
	return Vector2i(gx, gy)


## Pull-up map only: draw the map as NetHack ASCII symbols instead of tiles.
func set_ascii(on: bool) -> void:
	if ascii == on:
		return
	ascii = on
	_nh_sig = "x"
	_compute_nh_layout()
	queue_redraw()


# ------------------------------------------------------------------ test map

func _compute_layout() -> void:
	_rock.clear()
	_cells.clear()
	if dungeon == null:
		return
	var min_x := 1 << 30
	var min_y := 1 << 30
	var max_x := -(1 << 30)
	var max_y := -(1 << 30)
	for c in dungeon.cells.keys():
		min_x = mini(min_x, c.x)
		min_y = mini(min_y, c.y)
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
		_cells.append(c)
	_cells.sort_custom(func(a, b): return (a.y * 1000 + a.x) < (b.y * 1000 + b.x))
	_min_cell = Vector2i(min_x - 1, min_y - 1)
	_cols = max_x - min_x + 3
	_rows = max_y - min_y + 3
	var in_ring := {}
	for c in _cells:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var q := c + Vector2i(dx, dy)
				if dungeon.cells.has(q) or in_ring.has(q):
					continue
				in_ring[q] = true
				_rock.append(q)
	map_size = Vector2(float(_cols) * cell_px + pad * 2.0, float(_rows) * cell_px + pad * 2.0)
	custom_minimum_size = map_size
	size = map_size


func _cell_rect(c: Vector2i, inset := 0.0) -> Rect2:
	return Rect2(
		pad + float(c.x - _min_cell.x) * cell_px + inset,
		pad + float(c.y - _min_cell.y) * cell_px + inset,
		cell_px - inset * 2.0, cell_px - inset * 2.0)


func _floor_color(_c: Vector2i) -> Color:
	return _theme_floor(dungeon.theme_key_at(_c) if dungeon != null else "doom")


func _theme_floor(key: String) -> Color:
	match key:
		"mines":
			return FLOOR_MINES
		"gehennom":
			return Color(0.5, 0.25, 0.2, 1.0)
		"sokoban":
			return Color(0.56, 0.56, 0.54, 1.0)
		"castle":
			return Color(0.42, 0.45, 0.52, 1.0)
		"medusa":
			return Color(0.3, 0.42, 0.4, 1.0)
	return FLOOR_DOOM


func _draw_test_map() -> void:
	if dungeon == null or player == null or main == null:
		return
	for c in _rock:
		draw_rect(_cell_rect(c), ROCK_RING)
	for c in _cells:
		var info: Dictionary = dungeon.cells[c]
		var typ := int(info.t)
		var col := _floor_color(c)
		if bool(info.corridor):
			col = col.darkened(0.22)
		draw_rect(_cell_rect(c), col)
		if typ == Dungeon.T.DOOR:
			if bool(info.open):
				var r := _cell_rect(c)
				var bar: float = maxf(1.0, r.size.y * 0.2)
				draw_rect(Rect2(r.position.x, r.position.y, r.size.x, bar), col.darkened(0.45))
				draw_rect(Rect2(r.position.x, r.position.y + r.size.y - bar, r.size.x, bar), col.darkened(0.45))
			else:
				draw_rect(_cell_rect(c, cell_px * 0.1), DOOR_CLOSED)
		elif typ == Dungeon.T.STAIRS:
			draw_rect(_cell_rect(c, cell_px * 0.08), STAIRS)
		elif typ == Dungeon.T.PILLAR:
			draw_rect(_cell_rect(c, cell_px * 0.22), PILLAR)
	if bool(main.turn_based) and not bool(main.dead):
		var ac: Vector2i = player.aim_cell()
		if dungeon.type_at(ac) != Dungeon.T.ROCK:
			draw_rect(_cell_rect(ac, 0.75), AIM, false, 2.0 if big else 1.2)
	var dot_r: float = maxf(1.5, cell_px * 0.24)
	for m in main.monsters:
		if not is_instance_valid(m) or not m.alive:
			continue
		draw_circle(_cell_rect(m.cell).get_center(), dot_r, MONSTER)
	var pc := Vector2(
		pad + (player.position.x / Dungeon.CELL - float(_min_cell.x)) * cell_px,
		pad + (player.position.z / Dungeon.CELL - float(_min_cell.y)) * cell_px)
	_draw_player_arrow(pc, player.yaw)


func _draw_player_arrow(pc: Vector2, yaw: float) -> void:
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-fwd.y, fwd.x)
	var s: float = maxf(3.4, cell_px * 0.42)
	draw_circle(pc, s * 1.2, Color(0.02, 0.02, 0.03, 0.8))
	draw_colored_polygon(PackedVector2Array([
		pc + fwd * s,
		pc - fwd * s * 0.7 + side * s * 0.72,
		pc - fwd * s * 0.32,
		pc - fwd * s * 0.7 - side * s * 0.72,
	]), PLAYER)


# ------------------------------------------------------------------ NetHack map

func _compute_nh_layout() -> void:
	if nh_main == null:
		return
	var st: NHState = nh_main.nh_state
	if st == null or not st.valid:
		return
	var z := clampf(zoom, 1.0, MINI_ZOOM_MAX)
	var sig := st.map_signature()
	# the follow cell is the farlook / travel cursor when cursor mode is on
	var follow := st.hero
	if big:
		if nh_main.has_method("cursor_cell"):
			var cc: Vector2i = nh_main.cursor_cell()
			if cc.x >= 0 and cc.y >= 0 and cc.x < NHState.MAP_W and cc.y < NHState.MAP_H:
				follow = cc
		if follow != _big_follow_cell:
			_big_follow_cell = follow
			big_follow = true
		sig += "|big|z" + str(z) + "|f" + str(follow) + "|c" + str(big_center) + "|fo" + ("1" if big_follow else "0")
	else:
		sig += "|mini|z" + str(z)
		if z > 1.001:
			sig += "|h" + str(st.hero)       # zoomed: crop follows the hero
	if sig == _nh_sig:
		return
	_nh_sig = sig
	if big:
		# pull-up map: whole 79x21 level at x1; zoom keeps the footprint and
		# shows a smaller crop with bigger cells
		cell_px = BIG_CELL_PX * z
		pad = BIG_PAD
		var view_w: float = float(NHState.MAP_W) * BIG_CELL_PX
		var view_h: float = float(NHState.MAP_H) * BIG_CELL_PX
		if z <= 1.001:
			_min_cell = Vector2i.ZERO
			_cols = NHState.MAP_W
			_rows = NHState.MAP_H
			_origin = Vector2(pad, pad)
		else:
			var vis_w: float = view_w / cell_px
			var vis_h: float = view_h / cell_px
			if big_follow:
				big_center = Vector2(float(follow.x) + 0.5, float(follow.y) + 0.5)
			big_center.x = clampf(big_center.x, vis_w * 0.5, float(NHState.MAP_W) - vis_w * 0.5)
			big_center.y = clampf(big_center.y, vis_h * 0.5, float(NHState.MAP_H) - vis_h * 0.5)
			var left: float = big_center.x - vis_w * 0.5
			var top: float = big_center.y - vis_h * 0.5
			_min_cell = Vector2i(floori(left), floori(top))
			_origin = Vector2(pad - (left - float(_min_cell.x)) * cell_px, pad - (top - float(_min_cell.y)) * cell_px)
			_cols = mini(NHState.MAP_W - _min_cell.x, ceili(vis_w) + 1)
			_rows = mini(NHState.MAP_H - _min_cell.y, ceili(vis_h) + 1)
		map_size = Vector2(view_w + pad * 2.0, view_h + pad * 2.0)
		custom_minimum_size = map_size
		size = map_size
	else:
		# minimap: crop to the part of the level NetHack says the hero knows
		cell_px = MINI_CELL_PX * z
		var min_x := 1 << 30
		var min_y := 1 << 30
		var max_x := -(1 << 30)
		var max_y := -(1 << 30)
		for y in NHState.MAP_H:
			var line: String = st.rows[y]
			for x in NHState.MAP_W:
				if line.substr(x, 1) != " ":
					min_x = mini(min_x, x)
					min_y = mini(min_y, y)
					max_x = maxi(max_x, x)
					max_y = maxi(max_y, y)
		if max_x < min_x:
			_min_cell = Vector2i.ZERO
			_cols = 0
			_rows = 0
		else:
			var kx := maxi(0, min_x - 1)
			var ky := maxi(0, min_y - 1)
			var base_cols: int = mini(NHState.MAP_W, max_x + 2) - kx
			var base_rows: int = mini(NHState.MAP_H, max_y + 2) - ky
			if z <= 1.001:
				_min_cell = Vector2i(kx, ky)
				_cols = base_cols
				_rows = base_rows
			else:
				# zoomed in: same footprint, smaller crop centred on the hero
				_cols = clampi(int(round(float(base_cols) / z)), 1, base_cols)
				_rows = clampi(int(round(float(base_rows) / z)), 1, base_rows)
				_min_cell.x = clampi(st.hero.x - int(floor(float(_cols) * 0.5)), 0, maxi(0, NHState.MAP_W - _cols))
				_min_cell.y = clampi(st.hero.y - int(floor(float(_rows) * 0.5)), 0, maxi(0, NHState.MAP_H - _rows))
		pad = 8.0
		_origin = Vector2(pad, pad)
		map_size = Vector2(float(_cols) * cell_px + pad * 2.0, float(_rows) * cell_px + pad * 2.0)
	custom_minimum_size = map_size
	size = map_size


func _nh_in_view(c: Vector2i) -> bool:
	return c.x >= _min_cell.x and c.y >= _min_cell.y and c.x < _min_cell.x + _cols and c.y < _min_cell.y + _rows


func _nh_cell_rect(c: Vector2i, inset := 0.0) -> Rect2:
	return Rect2(
		_origin.x + float(c.x - _min_cell.x) * cell_px + inset,
		_origin.y + float(c.y - _min_cell.y) * cell_px + inset,
		maxf(1.0, cell_px - inset * 2.0), maxf(1.0, cell_px - inset * 2.0))


## Whole-grid background (dark unexplored squares) and a faint cell grid.
func _draw_nh_background() -> void:
	if big:
		# the pull-up map footprint is fixed; cells are cut to it in _draw()
		var view := Rect2(Vector2(pad, pad), Vector2(float(NHState.MAP_W) * BIG_CELL_PX, float(NHState.MAP_H) * BIG_CELL_PX))
		draw_rect(view, UNKNOWN)
		for gx in range(0, _cols + 1):
			var x: float = _origin.x + float(gx) * cell_px
			if x > view.position.x + 0.5 and x < view.end.x - 0.5:
				draw_line(Vector2(x, view.position.y), Vector2(x, view.end.y), GRID_LINE, 1.0)
		for gy in range(0, _rows + 1):
			var y: float = _origin.y + float(gy) * cell_px
			if y > view.position.y + 0.5 and y < view.end.y - 0.5:
				draw_line(Vector2(view.position.x, y), Vector2(view.end.x, y), GRID_LINE, 1.0)
		draw_rect(view, Color(0.36, 0.34, 0.3, 0.7), false, 1.0)
		return
	var origin := Vector2(pad, pad)
	var full := Vector2(float(_cols) * cell_px, float(_rows) * cell_px)
	draw_rect(Rect2(origin, full), UNKNOWN)


func _nh_hero_point(st: NHState) -> Vector2:
	# hero arrow: at the sliding world position when the player is on this level
	var pc := _nh_cell_rect(st.hero).get_center()
	if player != null and dungeon != null and not dungeon.cells.is_empty():
		var pcell: Vector2i = dungeon.cell_of(player.position)
		if absi(pcell.x - st.hero.x) <= 2 and absi(pcell.y - st.hero.y) <= 2:
			pc = Vector2(
				_origin.x + (player.position.x / Dungeon.CELL - float(_min_cell.x)) * cell_px,
				_origin.y + (player.position.z / Dungeon.CELL - float(_min_cell.y)) * cell_px)
	return pc


func _draw_nh_map() -> void:
	if nh_main == null:
		return
	var st: NHState = nh_main.nh_state
	if st == null or not st.valid or _cols <= 0 or _rows <= 0:
		return
	_draw_nh_background()
	if ascii:
		# ASCII works for both maps: the whole level in the pull-up map and the
		# cropped known area in the corner minimap
		_draw_nh_ascii(st)
	else:
		_draw_nh_tiles(st)
	_draw_nh_markers(st)


func _draw_nh_tiles(st: NHState) -> void:
	var theme_key: String = str(nh_main.nh_theme_key)
	var floor_col := _theme_floor(theme_key)
	for gy in _rows:
		for gx in _cols:
			var c := _min_cell + Vector2i(gx, gy)
			var ch := st.terrain_at(c)
			if ch == " ":
				continue
			match ch:
				"c", "|", "-", "B":
					draw_rect(_nh_cell_rect(c), WALL)
					continue
				"D":
					draw_rect(_nh_cell_rect(c, cell_px * 0.1), DOOR_CLOSED)
					continue
				"<":
					draw_rect(_nh_cell_rect(c, cell_px * 0.08), STAIRS_UP)
					continue
				">":
					draw_rect(_nh_cell_rect(c, cell_px * 0.08), STAIRS)
					continue
				"L":
					draw_rect(_nh_cell_rect(c), LAVA)
					continue
				"~", "}":
					draw_rect(_nh_cell_rect(c), WATER)
					continue
				"I":
					draw_rect(_nh_cell_rect(c), ICE)
					continue
				"{":
					draw_rect(_nh_cell_rect(c), Color(0.16, 0.34, 0.56))
					draw_circle(_nh_cell_rect(c).get_center(), maxf(1.2, cell_px * 0.2), Color(0.45, 0.72, 0.92))
					continue
				"_":
					draw_rect(_nh_cell_rect(c, cell_px * 0.22), Color(0.78, 0.78, 0.84))
					continue
				"G":
					draw_rect(_nh_cell_rect(c, cell_px * 0.26), GRAVE)
					continue
				"\\":
					draw_rect(_nh_cell_rect(c, cell_px * 0.2), Color(0.62, 0.46, 0.26))
					continue
				"T":
					draw_rect(_nh_cell_rect(c), Color(0.12, 0.24, 0.14))
					draw_circle(_nh_cell_rect(c).get_center(), maxf(1.5, cell_px * 0.3), Color(0.2, 0.42, 0.22))
					continue
				"s":
					draw_rect(_nh_cell_rect(c), floor_col)
					draw_rect(_nh_cell_rect(c, cell_px * 0.28), Color(0.4, 0.42, 0.46))
					continue
				"=":
					draw_rect(_nh_cell_rect(c), DOOR_OPEN)
					draw_circle(_nh_cell_rect(c).get_center(), maxf(1.2, cell_px * 0.2), Color(0.55, 0.42, 0.25))
					continue
				_:
					pass
			var col := floor_col
			if ch == "#":
				col = floor_col.darkened(0.24)
			draw_rect(_nh_cell_rect(c), col)
			if ch == "+" or ch == "o":
				var r := _nh_cell_rect(c)
				var bar: float = maxf(1.0, r.size.y * 0.2)
				draw_rect(Rect2(r.position.x, r.position.y, r.size.x, bar), DOOR_OPEN)
				draw_rect(Rect2(r.position.x, r.position.y + r.size.y - bar, r.size.x, bar), DOOR_OPEN)
			elif ch == "^":
				draw_circle(_nh_cell_rect(c).get_center(), maxf(1.0, cell_px * 0.15), Color(0.78, 0.24, 0.2))

	# items NetHack says the hero has seen
	for it in st.items:
		if not bool(it.seen):
			continue
		var ic := Vector2i(int(it.x), int(it.y))
		if not _nh_in_view(ic):
			continue
		draw_circle(_nh_cell_rect(ic).get_center() + Vector2(-cell_px * 0.18, cell_px * 0.2), maxf(1.0, cell_px * 0.13), ITEM)

	# seen monsters only: red dots, pets gold
	var dot_r: float = maxf(1.5, cell_px * 0.26)
	for m in st.monsters:
		if not bool(m.seen):
			continue
		var mc := Vector2i(int(m.x), int(m.y))
		if not _nh_in_view(mc):
			continue
		draw_circle(_nh_cell_rect(mc).get_center(), dot_r, MONSTER_PET if bool(m.tame) else MONSTER)

	_draw_player_arrow(_nh_hero_point(st), player.yaw if player != null else 0.0)


## Fallback symbol + NetHack colour digit for a terrain character when the tty
## row has no glyph for the cell. The pairs are NetHack 3.6.7's own defaults
## (src/drawing.c defsyms and include/color.h HI_* values): wall/floor/corridor
## CLR_GRAY, dark-room floor CLR_BLACK, closed door '+' CLR_BROWN, open door
## '-'/'|' CLR_BROWN, doorway '.' CLR_GRAY, bars '#' and trap '^' CLR_CYAN
## (HI_METAL), water '}' CLR_BLUE, lava '}' CLR_RED, ice '.' CLR_CYAN,
## fountain '{' CLR_BRIGHT_BLUE, throne '\\' CLR_YELLOW (HI_GOLD), grave '|'
## CLR_WHITE, tree '#' CLR_GREEN, lowered drawbridge '.' CLR_BROWN.
func _ascii_glyph(ch: String) -> Array:
	match ch:
		"c":
			return ["-", "7"]
		"|", "-":
			return [ch, "7"]
		"B":
			return ["#", "6"]
		"+":
			return [".", "7"]
		"o":
			return ["-", "3"]
		"D":
			return ["+", "3"]
		".":
			return [".", "7"]
		"#":
			return ["#", "7"]
		"<", ">":
			return [ch, "7"]
		"~", "}":
			return ["}", "4"]
		"L":
			return ["}", "1"]
		"I":
			return [".", "6"]
		"{":
			return ["{", "c"]
		"_":
			return ["_", "7"]
		"\\":
			return ["\\", "b"]
		"G":
			return ["|", "f"]
		"T":
			return ["#", "2"]
		"s":
			return ["#", "7"]
		"=":
			return [".", "3"]
		"^":
			return ["^", "6"]
	return [ch, "7"]


## NetHack terminal colour of a tty colour digit ('0'..'9', 'a'..'f' = CLR_*,
## 'n' = NO_COLOR). The palette follows NetHack's tty termcap colours: 0..7
## are the low-intensity ANSI colours, 9..14 (a..f without '8') their bright
## versions (9 = orange = bright red, a = bright green, b = yellow = bright
## brown, c = bright blue, d = bright magenta, e = bright cyan), f = white.
## CLR_GRAY (7) and NO_COLOR are the terminal's default light grey; CLR_BLACK
## is shown dark grey so a dark-room '.' stays visible on the dark panel.
func _nh_tty_color(digit: String) -> Color:
	match digit:
		"0": return Color(0.40, 0.40, 0.43)      # black: dark grey on the dark map
		"1": return Color(0.84, 0.22, 0.20)      # red
		"2": return Color(0.22, 0.68, 0.26)      # green
		"3": return Color(0.72, 0.50, 0.24)      # brown
		"4": return Color(0.26, 0.42, 0.90)      # blue
		"5": return Color(0.74, 0.30, 0.78)      # magenta
		"6": return Color(0.22, 0.72, 0.78)      # cyan
		"7": return Color(0.82, 0.82, 0.80)      # gray = default terminal text
		"9": return Color(1.0, 0.56, 0.20)       # orange (bright red)
		"a": return Color(0.42, 1.0, 0.42)       # bright green
		"b": return Color(1.0, 0.94, 0.42)       # yellow
		"c": return Color(0.48, 0.66, 1.0)       # bright blue
		"d": return Color(1.0, 0.56, 1.0)        # bright magenta
		"e": return Color(0.55, 0.96, 1.0)       # bright cyan
		"f": return Color(1.0, 1.0, 0.98)        # white
	return Color(0.82, 0.82, 0.80)               # 8 = NO_COLOR: default text


## RGB of a NetHack colour digit (shared with the 3D item models, so a
## "white potion" liquid and the white potion glyph use the same colour).
static func nh_color(digit: String) -> Color:
	match digit:
		"0": return Color(0.30, 0.30, 0.33)
		"1": return Color(0.84, 0.22, 0.20)
		"2": return Color(0.22, 0.68, 0.26)
		"3": return Color(0.72, 0.50, 0.24)
		"4": return Color(0.26, 0.42, 0.90)
		"5": return Color(0.74, 0.30, 0.78)
		"6": return Color(0.22, 0.72, 0.78)
		"7": return Color(0.82, 0.82, 0.80)
		"9": return Color(1.0, 0.56, 0.20)
		"a": return Color(0.42, 1.0, 0.42)
		"b": return Color(1.0, 0.94, 0.42)
		"c": return Color(0.48, 0.66, 1.0)
		"d": return Color(1.0, 0.56, 1.0)
		"e": return Color(0.55, 0.96, 1.0)
		"f": return Color(1.0, 1.0, 0.98)
	return Color(0.82, 0.82, 0.80)


## ASCII mode: exactly what NetHack's tty map shows. The probe writes each
## cell from mapglyph(glyph_at(x, y)) - the same call tty_print_glyph() makes
## - with its NetHack colour (NetHack's "color" option is on), so hero,
## monsters, items, traps and terrain are the real terminal symbols in the
## real NetHack colours, one monospaced cell per map square. Works on the
## pull-up map and on the corner minimap.
func _draw_nh_ascii(st: NHState) -> void:
	var font := get_theme_default_font()
	if font == null:
		return
	var fs: int = maxi(7, int(round(cell_px * 1.0)))
	var base_dy := cell_px * 0.84
	for gy in _rows:
		var py := _origin.y + float(gy) * cell_px + base_dy
		for gx in _cols:
			var c := _min_cell + Vector2i(gx, gy)
			var ch := st.tty_at(c)
			var col := _nh_tty_color(st.tty_color_at(c))
			if ch == " ":
				var tch := st.terrain_at(c)
				if tch == " ":
					continue
				var g := _ascii_glyph(tch)
				ch = str(g[0])
				col = _nh_tty_color(str(g[1]))
			draw_string(font, Vector2(_origin.x + float(gx) * cell_px, py), ch,
				HORIZONTAL_ALIGNMENT_CENTER, cell_px, fs, col)


## Aim, farlook/travel cursor and map selection outlines (both map styles).
func _draw_nh_markers(st: NHState) -> void:
	# aimed square (turn-based mode only: VoxHack has no highlight)
	if bool(nh_main.turn_based) and not bool(nh_main.dead):
		var ac: Vector2i = nh_main.nh_aim_cell()
		if _nh_in_view(ac) and st.terrain_at(ac) != " ":
			draw_rect(_nh_cell_rect(ac, 0.75), AIM, false, 2.0 if big else 1.2)
	# farlook / travel cursor (cyan) and the cell selected on the map (gold)
	if nh_main.has_method("cursor_cell"):
		var cc: Vector2i = nh_main.cursor_cell()
		if _nh_in_view(cc):
			draw_rect(_nh_cell_rect(cc, 1.0), Color(0.55, 0.92, 1.0, 1.0), false, 3.0 if big else 2.0)
		var sc: Vector2i = nh_main.map_selected_cell()
		if _nh_in_view(sc):
			draw_rect(_nh_cell_rect(sc, 1.5), Color(1.0, 0.86, 0.36, 1.0), false, 3.0 if big else 2.0)


func _draw() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	style.border_color = BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	draw_style_box(style, Rect2(Vector2.ZERO, size))
	if nh_main != null:
		_draw_nh_map()
		if big and zoom > 1.001:
			# the zoomed map shows a crop: cover cell parts that reach past the
			# fixed map footprint, then draw the frame again on top
			var frame := Color(0.0297, 0.0338, 0.0482, 1.0)   # BG over the panel
			draw_rect(Rect2(0.0, 0.0, size.x, pad), frame)
			draw_rect(Rect2(0.0, size.y - pad, size.x, pad), frame)
			draw_rect(Rect2(0.0, pad, pad, size.y - pad * 2.0), frame)
			draw_rect(Rect2(size.x - pad, pad, pad, size.y - pad * 2.0), frame)
			var border := StyleBoxFlat.new()
			border.bg_color = Color(0.0, 0.0, 0.0, 0.0)
			border.border_color = BORDER
			border.set_border_width_all(1)
			border.set_corner_radius_all(8)
			draw_style_box(border, Rect2(Vector2.ZERO, size))
	else:
		_draw_test_map()


## Pull-up map input: tap a cell, drag to pan when zoomed, wheel to zoom.
func _gui_input(event: InputEvent) -> void:
	if nh_main == null or not big:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			accept_event()
			zoom_step.emit(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				accept_event()
				_pressing = true
				_press_start = mb.position
				_drag_last = mb.position
				_drag_moved = false
			elif _pressing:
				_pressing = false
				accept_event()
				if not _drag_moved:
					_tap_at(mb.position)
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pressing and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_drag_pan(mm.position)
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _touch_down:
				return
			accept_event()
			_touch_down = true
			_touch_index = t.index
			_press_start = t.position
			_drag_last = t.position
			_drag_moved = false
		elif _touch_down and t.index == _touch_index:
			_touch_down = false
			accept_event()
			if not _drag_moved:
				_tap_at(t.position)
		return
	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if _touch_down and sd.index == _touch_index:
			_drag_pan(sd.position)


func _drag_pan(pos: Vector2) -> void:
	var dv := pos - _drag_last
	_drag_last = pos
	if not _drag_moved:
		if (pos - _press_start).length() < 12.0:
			return
		_drag_moved = true
	if zoom > 1.001:
		big_pan_by(dv)


func _tap_at(pos: Vector2) -> void:
	var cell := cell_at(pos)
	if cell.x < 0:
		return
	cell_tapped.emit(cell)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	if nh_main != null:
		_compute_nh_layout()
	queue_redraw()
