class_name NHState
extends RefCounted
## Snapshot of the real NetHack 3.6.7 game state, read from the probe file that
## src/nh_sonde.c writes before every player command (see nethack/overlay).
##
## Map coordinates are 0-based map cells: x = 0..78 (NetHack columns 1..79),
## y = 0..20 (NetHack rows 0..20). Terrain characters in `rows`:
##   ' ' unknown/stone  '|' '-' 'c' wall  '+' doorway  'o' open door
##   'D' closed door  '.' room floor  '#' corridor  '<' '>' stairs / ladder
##   'B' bars  'T' tree  's' sink  '_' altar  'G' grave  '\' throne
##   '{' fountain  '~' pool  '}' water  'L' lava  'I' ice  '=' drawbridge
##   '^' trap

const MAP_W := 79
const MAP_H := 21

var valid := false
var depth := 1
var branch := 0
var hp := 0
var max_hp := 1
var moves := 0
var ac := 0
var xp := 1
var exp := 0
var gold := 0
var energy := 0
var max_energy := 0
var hunger := 0
var dark := false
var poly := false
var hero := Vector2i.ZERO
var weapon_kind := 0
var weapon_name := "none"
var rows: PackedStringArray = PackedStringArray()
var lit_rows: PackedStringArray = PackedStringArray()   # "1" = lit by the level, "0" = dark
## What the NetHack tty map shows per cell: char from mapglyph(glyph_at())
## (the same call tty_print_glyph() makes) and its NetHack colour digit
## (0..15 = CLR_*, 'n' = NO_COLOR).
var tty_rows: PackedStringArray = PackedStringArray()
var tty_cols: PackedStringArray = PackedStringArray()
## NetHack's own farlook text per cell, key "x,y" (do_screen_description,
## the text getpos()/autodescribe prints).
var look_desc: Dictionary = {}
var inventory: Array = []   # {letter, name} - player's pack, for the item prompts
var items: Array = []       # {x, y, cls, seen, name, descr, color}
var monsters: Array = []    # {x, y, idx, hp, maxhp, letter, awake, tame, peaceful, seen, name}


static func _pad_row(s: String) -> String:
	if s.length() >= MAP_W:
		return s.substr(0, MAP_W)
	return s + " ".repeat(MAP_W - s.length())


func parse(text: String) -> bool:
	var new_rows: PackedStringArray = PackedStringArray()
	var new_lit: PackedStringArray = PackedStringArray()
	var new_tty: PackedStringArray = PackedStringArray()
	var new_ttyc: PackedStringArray = PackedStringArray()
	var new_look: Dictionary = {}
	var new_inv: Array = []
	var new_items: Array = []
	var new_monsters: Array = []
	var got_end := false
	var new_depth := depth
	var new_branch := branch
	# Parse every scalar into a local first and copy it to the object only
	# when the whole probe is valid: a cut-off or broken file must never
	# leave half of the new state mixed with the old state.
	var n_hp := hp
	var n_max_hp := max_hp
	var n_moves := moves
	var n_ac := ac
	var n_xp := xp
	var n_exp := exp
	var n_gold := gold
	var n_energy := energy
	var n_max_energy := max_energy
	var n_hunger := hunger
	var n_dark := dark
	var n_poly := poly
	var n_hero := hero
	var n_weapon_kind := weapon_kind
	var n_weapon_name := weapon_name
	for raw in text.split("\n", false):
		var line: String = raw
		if line.begins_with("karte "):
			# "karte <y> <79 chars>" - keep trailing spaces of the row intact
			var sp1 := line.find(" ", 6)
			if sp1 < 0:
				continue
			var y := int(line.substr(6, sp1 - 6))
			var row_text := line.substr(sp1 + 1)
			if y >= 0 and y < MAP_H:
				while new_rows.size() <= y:
					new_rows.append(" ".repeat(MAP_W))
				new_rows[y] = _pad_row(row_text)
			continue
		if line.begins_with("lit "):
			# "lit <y> <79 chars of 0/1>" - 1 when the level itself lights the cell
			var sp2 := line.find(" ", 4)
			if sp2 < 0:
				continue
			var ly := int(line.substr(4, sp2 - 4))
			var lrow := line.substr(sp2 + 1)
			while new_lit.size() <= ly:
				new_lit.append("0".repeat(MAP_W))
			while lrow.length() < MAP_W:
				lrow += "0"
			new_lit[ly] = lrow.substr(0, MAP_W)
			continue
		if line.begins_with("tty ") or line.begins_with("ttyc "):
			# "tty <y> <79 chars>" / "ttyc <y> <79 colour digits>"
			var tt := line.begins_with("ttyc ")
			var off := 5 if tt else 4
			var sp3 := line.find(" ", off)
			if sp3 < 0:
				continue
			var ty := int(line.substr(off, sp3 - off))
			if ty < 0 or ty >= MAP_H:
				continue
			var tr := _pad_row(line.substr(sp3 + 1))
			var dst: PackedStringArray = new_ttyc if tt else new_tty
			while dst.size() <= ty:
				dst.append(" ".repeat(MAP_W) if not tt else "n".repeat(MAP_W))
			dst[ty] = tr
			continue
		var t := line.strip_edges().split(" ", false)
		if t.is_empty():
			continue
		match t[0]:
			"nhprobe":
				pass
			"level":
				# level depth <d> branch <b> hp <n> maxhp <n> moves <n> ac <n>
				#       xp <n> exp <n> gold <n> energy <cur> <max> hunger <n> dark <0|1> poly <0|1>
				var i := 1
				while i + 1 < t.size():
					var key := t[i]
					match key:
						"depth": new_depth = int(t[i + 1]); i += 2
						"branch": new_branch = int(t[i + 1]); i += 2
						"hp": n_hp = int(t[i + 1]); i += 2
						"maxhp": n_max_hp = int(t[i + 1]); i += 2
						"moves": n_moves = int(t[i + 1]); i += 2
						"ac": n_ac = int(t[i + 1]); i += 2
						"xp": n_xp = int(t[i + 1]); i += 2
						"exp": n_exp = int(t[i + 1]); i += 2
						"gold": n_gold = int(t[i + 1]); i += 2
						"energy":
							n_energy = int(t[i + 1])
							if i + 2 < t.size():
								n_max_energy = int(t[i + 2])
							i += 3
						"hunger": n_hunger = int(t[i + 1]); i += 2
						"dark": n_dark = int(t[i + 1]) != 0; i += 2
						"poly": n_poly = int(t[i + 1]) != 0; i += 2
						_: i += 1
			"hero":
				if t.size() >= 3:
					n_hero = Vector2i(int(t[1]), int(t[2]))
			"weapon":
				if t.size() >= 3:
					n_weapon_kind = int(t[1])
					n_weapon_name = t[2]
			"inv":
				if t.size() >= 3:
					new_inv.append({"letter": t[1], "name": " ".join(PackedStringArray(t.slice(2)))})
			"item":
				# item <x> <y> <cls> <seen> <name> [<appearance descr> [<CLR_* hex>]]
				if t.size() >= 6:
					new_items.append({
						"x": int(t[1]), "y": int(t[2]), "cls": t[3],
						"seen": int(t[4]) != 0, "name": t[5],
						"descr": (t[6] if t.size() >= 7 and t[6] != "-" else ""),
						"color": (t[7] if t.size() >= 8 else "")})
			"monster":
				if t.size() >= 12:
					new_monsters.append({
						"x": int(t[1]), "y": int(t[2]), "idx": int(t[3]),
						"hp": int(t[4]), "maxhp": int(t[5]), "letter": t[6],
						"awake": int(t[7]) != 0, "tame": int(t[8]) != 0,
						"peaceful": int(t[9]) != 0, "seen": int(t[10]) != 0,
						"name": t[11]})
			"look":
				# "look <y> <x> <text>" (spaces of the text are written as '_')
				if t.size() >= 4:
					new_look[t[2] + "," + t[1]] = t[3].replace("_", " ")
			"end":
				got_end = true
			_:
				pass
	if not got_end:
		return false
	depth = new_depth
	branch = new_branch
	hp = n_hp
	max_hp = n_max_hp
	moves = n_moves
	ac = n_ac
	xp = n_xp
	exp = n_exp
	gold = n_gold
	energy = n_energy
	max_energy = n_max_energy
	hunger = n_hunger
	dark = n_dark
	poly = n_poly
	hero = n_hero
	weapon_kind = n_weapon_kind
	weapon_name = n_weapon_name
	rows = new_rows
	while rows.size() < MAP_H:
		rows.append(" ".repeat(MAP_W))
	lit_rows = new_lit
	while lit_rows.size() < MAP_H:
		lit_rows.append("0".repeat(MAP_W))
	tty_rows = new_tty
	while tty_rows.size() < MAP_H:
		tty_rows.append(" ".repeat(MAP_W))
	tty_cols = new_ttyc
	while tty_cols.size() < MAP_H:
		tty_cols.append("n".repeat(MAP_W))
	look_desc = new_look
	inventory = new_inv
	items = new_items
	monsters = new_monsters
	valid = true
	return true


## Terrain character at a map cell, or ' ' when outside the map.
func terrain_at(c: Vector2i) -> String:
	if c.y < 0 or c.y >= MAP_H or c.x < 0 or c.x >= MAP_W or c.y >= rows.size():
		return " "
	return (rows[c.y] as String).substr(c.x, 1)


## True when the level itself lights the map cell (lit room floor, room wall).
func lit_at(c: Vector2i) -> bool:
	if c.y < 0 or c.y >= lit_rows.size() or c.x < 0 or c.x >= MAP_W:
		return false
	var row: String = lit_rows[c.y]
	return c.x < row.length() and row[c.x] == "1"


## Character the NetHack tty map shows at a map cell (' ' when none).
func tty_at(c: Vector2i) -> String:
	if c.y < 0 or c.y >= MAP_H or c.x < 0 or c.x >= MAP_W or c.y >= tty_rows.size():
		return " "
	return (tty_rows[c.y] as String).substr(c.x, 1)


## NetHack colour digit of the tty character at a map cell ('n' = no colour).
func tty_color_at(c: Vector2i) -> String:
	if c.y < 0 or c.y >= tty_cols.size() or c.x < 0 or c.x >= MAP_W:
		return "n"
	var row: String = tty_cols[c.y]
	return row.substr(c.x, 1) if c.x < row.length() else "n"


## NetHack's own farlook description of a cell ("" when none / unexplored).
func look_text(c: Vector2i) -> String:
	return str(look_desc.get("%d,%d" % [c.x, c.y], ""))


## Name of an inventory item by its inventory letter, or "" when unknown.
func inv_name(letter: String) -> String:
	for it in inventory:
		if str(it.letter) == letter:
			return str(it.name)
	return ""


func level_key() -> String:
	return "%d:%d" % [branch, depth]


## Changes whenever the visible map (terrain, doors, items...) changed.
func map_signature() -> String:
	return "%d:%d|" % [branch, depth] + "\n".join(rows)


## Map signature that ignores door open/closed state (door cells '+' 'o' 'D'
## are all the same structure). The dungeon only rebuilds when this changes.
func structure_signature() -> String:
	var norm := ""
	for r in rows:
		var s: String = r
		s = s.replace("o", "+").replace("D", "+")
		norm += s + "\n"
	return "%d:%d|" % [branch, depth] + norm


func seen_monsters() -> Array:
	var out: Array = []
	for m in monsters:
		if bool(m.seen):
			out.append(m)
	return out


func seen_monster_at(c: Vector2i):
	for m in monsters:
		if bool(m.seen) and int(m.x) == c.x and int(m.y) == c.y:
			return m
	return null
