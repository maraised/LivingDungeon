class_name Themes
extends RefCounted
## Look of each dungeon branch.
##
## WeAreHack-VR (Petzisoft) picks its look from the branch number (u.uz.dnum,
## written by its NetHack probe) and depth: its own table has entries for the
## Gnomish Mines, Sokoban and Gehennom; all other branches use depth bands
## (wood mine, rock adit, masoned dungeon, crypt). It has no special-level looks
## (Castle, Medusa ...), so those fall back to the branch look.
##
## This test keeps the same idea as a plain table: every entry names a texture
## set inside assets/textures plus tints and a torch colour. Dungeon gives each
## zone of the test map a key. When NetHack is wired in, the probe's branch
## number (or a special-level name) picks the key.

const DEFAULT_KEY := "doom"

const TABLE := {
	"doom": {
		"name": "Dungeons of Doom",
		"wall": "dom_stone", "wall_tint": Color(0.86, 0.86, 0.9),
		"floor": "floor", "floor_tint": Color(0.9, 0.87, 0.83),
		"corridor": "cobble", "corridor_tint": Color(0.82, 0.8, 0.78),
		"ceiling_tint": Color(0.3, 0.3, 0.34),
		"stone_tint": Color(0.8, 0.79, 0.78),
		"light": Color(1.0, 0.6, 0.28),
	},
	"mines": {
		"name": "Gnomish Mines",
		"wall": "mine_rock", "wall_tint": Color(0.95, 0.93, 0.86),
		"floor": "mine_ground", "floor_tint": Color(0.92, 0.84, 0.72),
		"corridor": "mine_ground", "corridor_tint": Color(0.84, 0.78, 0.68),
		"ceiling_tint": Color(0.26, 0.25, 0.23),
		"stone_tint": Color(0.72, 0.7, 0.64),
		"light": Color(1.0, 0.7, 0.4),
	},
	"gehennom": {
		"name": "Gehennom",
		"wall": "geh_wall", "wall_tint": Color(0.96, 0.72, 0.62),
		"floor": "geh_ground", "floor_tint": Color(0.82, 0.64, 0.58),
		"corridor": "geh_ground", "corridor_tint": Color(0.76, 0.58, 0.52),
		"ceiling_tint": Color(0.24, 0.12, 0.1),
		"stone_tint": Color(0.6, 0.42, 0.36),
		"light": Color(1.0, 0.46, 0.26),
	},
	"sokoban": {
		"name": "Sokoban",
		"wall": "dom_stone", "wall_tint": Color(1.0, 0.98, 0.94),
		"floor": "soko_tile", "floor_tint": Color(0.92, 0.92, 0.9),
		"corridor": "soko_tile", "corridor_tint": Color(0.86, 0.86, 0.84),
		"ceiling_tint": Color(0.42, 0.42, 0.42),
		"stone_tint": Color(0.9, 0.89, 0.86),
		"light": Color(1.0, 0.85, 0.65),
	},
	"castle": {
		"name": "Castle (special level)",
		"wall": "dom_stone", "wall_tint": Color(0.74, 0.78, 0.86),
		"floor": "floor", "floor_tint": Color(0.8, 0.82, 0.86),
		"corridor": "cobble", "corridor_tint": Color(0.76, 0.78, 0.82),
		"ceiling_tint": Color(0.26, 0.28, 0.33),
		"stone_tint": Color(0.72, 0.75, 0.8),
		"light": Color(1.0, 0.82, 0.62),
	},
	"medusa": {
		"name": "Medusa's Island (special level)",
		"wall": "mine_rock", "wall_tint": Color(0.72, 0.9, 0.84),
		"floor": "mine_ground", "floor_tint": Color(0.62, 0.74, 0.7),
		"corridor": "mine_ground", "corridor_tint": Color(0.56, 0.68, 0.64),
		"ceiling_tint": Color(0.18, 0.26, 0.26),
		"stone_tint": Color(0.6, 0.72, 0.68),
		"light": Color(0.72, 0.95, 0.86),
	},
}

## Branch number from NetHack's dat/dungeon.def -> theme key.
## 0 Doom, 1 Gehennom, 2 Gnomish Mines, 4 Sokoban (3 Quest, 5 Ludios, 6 Vlad, 7 Planes are not themed yet).
const BRANCH_KEYS := {0: "doom", 1: "gehennom", 2: "mines", 4: "sokoban"}


static func get_theme(key: String) -> Dictionary:
	if TABLE.has(key):
		return TABLE[key]
	return TABLE[DEFAULT_KEY]


static func key_for_branch(branch: int) -> String:
	if BRANCH_KEYS.has(branch):
		return BRANCH_KEYS[branch]
	return DEFAULT_KEY
