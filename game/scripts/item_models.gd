class_name ItemModels
extends RefCounted
## 3D models for the items NetHack reports on the floor (probe "item" rows).
## CC0 GLB/glTF models from Quaternius ("Ultimate RPG Items") and Kay Lousberg
## (KayKit Dungeon Remastered / Adventurers) live in res://assets/items/.
## Weapons, armor, chests, food, coins, books and boulders use those real
## models where one fits; everything whose NetHack description defines its
## look is built from primitives in the NetHack appearance colours. Weapons
## have an explicit table (all 58 NetHack weapons, 6 projectiles and 3
## weapon-tools): a single
## dart, arrow, throwing star or boomerang is built in code, and no unknown
## weapon falls back to a sword.
##
## Appearance ("without spoiling identification"): the probe sends the name the
## player sees (otmp xname: "white potion", "scroll labeled ZELGO MER",
## "granite ring", "circular amulet", "white gem", "bag", "towel"), the object's
## appearance word (objects[].oc_descr) and NetHack's own colour code
## (objects[].oc_color, shuffled together with the description by NetHack).
## Models are chosen from THAT data, so look-alike items look the same:
##   potions  glass bottle, cork and a liquid in the potion's NetHack colour
##            ("white potion" = white liquid, "ruby" = red, "clear" = clear)
##   scrolls  the same scroll for all labels; the ribbon colour is fixed per
##            label text (the player reads the label anyway)
##   wands    shaft in the wand's NetHack colour, wood / metal / crystal look
##            and the shape word of its description (long, short, forked,
##            spiked, runed, jeweled, curved, hexagonal)
##   rings    metal band + gem from the ring's stone description and colour
##   amulets  pendant shape from the description (circular, spherical, oval,
##            triangular, pyramidal, square, concave, hexagonal, octagonal)
##   gems     faceted crystal in the gem's colour word; gray stones and rocks
##            are rounded lumps; worthless glass looks like a real gem
##   bags     every bag (sack, oilskin sack, bag of holding, bag of tricks)
##            uses the same pouch model (q_CoinPouch.glb)
##   tools    one model per tool: towel = folded cloth, key = key, lamp =
##            lamp, stethoscope, leash, lock pick, marker, mirror, ...
## Every function returns a Node3D whose origin is the bottom centre (the item
## stands on the floor at y = 0, it never floats) and whose largest dimension is
## the item's display size in metres (size_for): floor items are drawn larger
## than life so they read from a few cells away in the 3D view: a boulder is
## about 1.75 m across, a chest 1.15 m wide, a long sword 1.3 m, a potion
## 0.38 m, a scroll 0.46 m, a ring 0.22 m, a gem 0.20 m.

const P := "res://assets/items/"
const DEFAULT_SIZE := 0.4

const WEAPON_MODELS := {
	# Projectiles and thrown weapons: built in code (a single dart, arrow, star,
	# boomerang, bolt) - never a sword or a bundle of arrows.
	"arrow": "", "elven arrow": "", "orcish arrow": "", "silver arrow": "", "ya": "", "crossbow bolt": "",
	"dart": "", "shuriken": "", "boomerang": "",
	# Bows
	"bow": "q_WoodenBow.glb", "long bow": "q_WoodenBow.glb", "short bow": "q_WoodenBow.glb",
	"composite bow": "q_WoodenBow.glb", "yumi": "q_WoodenBow.glb", "elven bow": "q_WoodenBow.glb",
	"orcish bow": "q_WoodenBow.glb", "crossbow": "crossbow_1handed.gltf",
	# Daggers and knives
	"dagger": "dagger.gltf", "elven dagger": "dagger.gltf", "orcish dagger": "dagger.gltf", "silver dagger": "dagger.gltf",
	"knife": "q_Knife.glb", "athame": "q_Dagger.glb", "scalpel": "q_Dagger.glb",
	"stiletto": "q_Dagger.glb", "crysknife": "q_Dagger.glb", "shito": "q_Dagger.glb",
	# Swords
	"sword": "sword_1handed.gltf", "long sword": "sword_1handed.gltf", "short sword": "q_Sword.glb",
	"elven short sword": "q_Sword.glb", "orcish short sword": "q_Sword.glb", "dwarvish short sword": "q_Sword.glb",
	"scimitar": "sword_1handed.gltf", "silver saber": "sword_1handed.gltf", "katana": "sword_1handed.gltf",
	"wakizashi": "q_Sword2.glb", "sabre": "sword_1handed.gltf", "rapier": "sword_1handed.gltf",
	"broadsword": "sword_1handed.gltf", "elven broadsword": "sword_1handed.gltf", "broad sword": "sword_1handed.gltf",
	"runesword": "sword_1handed.gltf", "two-handed sword": "q_Claymore.glb", "tsurugi": "q_Claymore.glb",
	# Axes and picks
	"axe": "q_AxeSmall.glb", "battle axe": "q_AxeDouble.glb", "battle-axe": "q_AxeDouble.glb",
	"bearded axe": "axe_1handed.gltf",
	"dwarvish mattock": "", "pick-axe": "",
	# Spears and polearms
	"spear": "q_Spear.glb", "elven spear": "q_Spear.glb", "orcish spear": "q_Spear.glb",
	"dwarvish spear": "q_Spear.glb", "silver spear": "q_Spear.glb", "javelin": "q_Spear.glb",
	"trident": "", "lance": "", "partisan": "", "ranseur": "", "spetum": "", "glaive": "", "halberd": "",
	"bardiche": "", "voulge": "", "fauchard": "", "guisarme": "", "bill-guisarme": "",
	"lucern hammer": "", "bec de corbin": "", "pike": "",
	# Blunt weapons
	"mace": "", "morning star": "", "war hammer": "q_DoublesidedHammer.glb", "flail": "",
	"club": "", "quarterstaff": "staff.gltf", "staff": "staff.gltf", "aklys": "",
	# Special weapons / weapon-tools
	"rubber hose": "", "bullwhip": "", "worm tooth": "",
	"grappling hook": "", "unicorn horn": "", "hoe": "axe_1handed.gltf",
}

## NetHack's unidentified weapon descriptions (objects.c WEAPON/PROJECTILE
## oc_descr) -> the real weapon type. The probe sends the description the player
## sees until the weapon is identified.
const WEAPON_DESCR_ALIASES := {
	"runed arrow": "arrow", "crude arrow": "arrow", "bamboo arrow": "ya", "throwing star": "shuriken",
	"runed spear": "spear", "crude spear": "spear", "stout spear": "spear", "throwing spear": "javelin",
	"runed dagger": "dagger", "crude dagger": "dagger", "double-headed axe": "battle-axe",
	"double headed axe": "battle-axe", "runed short sword": "short sword", "crude short sword": "short sword",
	"broad short sword": "short sword", "curved sword": "scimitar", "runed broadsword": "broadsword",
	"samurai sword": "katana", "long samurai sword": "tsurugi", "vulgar polearm": "partisan",
	"hilted polearm": "ranseur", "forked polearm": "spetum", "single-edged polearm": "glaive",
	"single edged polearm": "glaive", "angled poleaxe": "halberd", "long poleaxe": "bardiche",
	"pole cleaver": "voulge", "broad pick": "dwarvish mattock", "pole sickle": "fauchard",
	"pruning hook": "guisarme", "hooked polearm": "bill-guisarme", "pronged polearm": "lucern hammer",
	"beaked polearm": "bec de corbin", "staff": "quarterstaff", "thonged club": "aklys",
	"iron hook": "grappling hook",
}

## Every NetHack 3.6.7 weapon, projectile and weapon-tool name (objects.c
## WEAPON, PROJECTILE and WEPTOOL entries, 58 + 6 + 3 = 67): used by the
## selftest to prove that each one gets its own model, including the plural
## names of floor stacks.
const NETHACK_WEAPONS: Array = [
	"dart", "shuriken", "boomerang", "spear", "elven spear", "orcish spear", "dwarvish spear", "silver spear",
	"javelin", "trident", "dagger", "elven dagger", "orcish dagger", "silver dagger", "athame", "scalpel",
	"knife", "stiletto", "worm tooth", "crysknife", "axe", "battle-axe", "short sword", "elven short sword",
	"orcish short sword", "dwarvish short sword", "scimitar", "silver saber", "broadsword", "elven broadsword",
	"long sword", "two-handed sword", "katana", "tsurugi", "runesword", "partisan", "ranseur", "spetum",
	"glaive", "lance", "halberd", "bardiche", "voulge", "dwarvish mattock", "fauchard", "guisarme",
	"bill-guisarme", "lucern hammer", "bec de corbin", "mace", "morning star", "war hammer", "club",
	"rubber hose", "quarterstaff", "aklys", "flail", "bullwhip",
	"arrow", "elven arrow", "orcish arrow", "silver arrow", "ya", "crossbow bolt",
	"pick-axe", "grappling hook", "unicorn horn",
]

## Models in res://assets/items/ that are kept in the folder as spares but are
## replaced by appearance-accurate procedural models (fixed-colour bottles for
## colour-accurate potions, fixed-texture wand, fixed necklaces, parchment, and
## the two generic plate-of-food models: every comestible has its own model).
## The look test fails if a NEW unused model appears that is not listed here.
const REPLACED_MODELS := ["wand.gltf", "q_Necklace.glb", "q_Necklace2.glb", "q_Parchment.glb",
	"k_bottle_A_brown.glb", "k_bottle_A_green.glb", "k_bottle_A_labeled_green.glb",
	"k_bottle_B_green.glb", "k_bottle_C_brown.glb", "k_plate_food_A.glb", "k_plate_food_B.glb",
	"arrow_bundle.gltf"]

## NetHack potion appearance words -> CLR_* digit, exactly as the POTION()
## entries in NetHack 3.6.7 src/objects.c pair them (NetHack's shuffle() moves
## description and colour together). Used when the probe colour token is
## missing (old callers, look test).
const POTION_WORDS := {"ruby": "1", "pink": "d", "orange": "9", "yellow": "b", "emerald": "a",
	"dark green": "2", "cyan": "6", "sky blue": "6", "brilliant blue": "c", "magenta": "5",
	"purple-red": "5", "puce": "1", "milky": "f", "swirly": "3", "bubbly": "f", "smoky": "7",
	"cloudy": "f", "effervescent": "7", "black": "0", "golden": "b", "brown": "3", "fizzy": "6",
	"dark": "0", "white": "f", "murky": "3", "clear": "6"}

## Gem colour words (GEM() entries in objects.c, oc_descr).
const GEM_WORDS := {"yellowish brown": "3", "white": "f", "red": "1", "orange": "9", "blue": "4",
	"black": "0", "green": "2", "yellow": "b", "violet": "5", "gray": "7", "grey": "7"}

## Ring stone words (RING() entries in objects.c) -> band metal.
const RING_BANDS := {"silver": "silver", "gold": "gold", "iron": "iron", "steel": "iron",
	"twisted": "iron", "wire": "iron", "engagement": "silver", "shiny": "silver",
	"bronze": "copper", "brass": "copper", "copper": "copper", "wooden": "wood",
	"ivory": "ivory", "pearl": "ivory", "bone": "ivory", "black onyx": "gold", "granite": "gold",
	"opal": "gold", "clay": "gold", "coral": "gold", "moonstone": "silver", "tiger eye": "gold",
	"jade": "gold", "agate": "gold", "topaz": "gold", "sapphire": "gold", "ruby": "gold",
	"diamond": "gold", "emerald": "gold"}

const RING_STONES := {"ruby": "1", "sapphire": "4", "emerald": "a", "jade": "2", "diamond": "f",
	"pearl": "f", "ivory": "f", "topaz": "b", "agate": "9", "black onyx": "0", "moonstone": "7",
	"opal": "d", "coral": "9", "clay": "3", "tiger eye": "3", "granite": "7", "bronze": "9",
	"brass": "b", "copper": "9", "silver": "7", "gold": "b", "steel": "7", "iron": "6"}

const WAND_METALS := ["tin", "brass", "copper", "silver", "platinum", "iridium", "zinc",
	"aluminum", "uranium", "iron", "steel", "lead", "gold"]
const WAND_GLASS := ["glass", "crystal"]

## Ribbon colours of scrolls: the same label text always gets the same colour.
const SCROLL_RIBBONS: Array = [Color(0.62, 0.16, 0.13), Color(0.17, 0.34, 0.62),
	Color(0.2, 0.45, 0.24), Color(0.55, 0.42, 0.14), Color(0.42, 0.22, 0.55),
	Color(0.16, 0.46, 0.48), Color(0.66, 0.36, 0.12), Color(0.5, 0.5, 0.54)]


static func _hash(s: String) -> int:
	var h := 0
	for i in s.length():
		h = (h * 31 + s.unicode_at(i)) & 0x7fffffff
	return h


## Test/debug helper: mesh count, bounding box (parent space), the sorted
## unique material colours of a built item model and how many materials carry
## a surface texture (`tex`). Two models with the same info look the same.
static func model_info(root: Node) -> Dictionary:
	var cols: Array = []
	var texs := 0
	var verts := 0
	var meshes := ModelUtil.mesh_nodes(root)
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var arrs: Array = mi.mesh.surface_get_arrays(s)
				if arrs.size() > Mesh.ARRAY_VERTEX and arrs[Mesh.ARRAY_VERTEX] != null:
					verts += (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var mats: Array = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var ov := mi.get_surface_override_material(s)
				if ov != null:
					mats.append(ov)
				else:
					var sm: Material = mi.mesh.surface_get_material(s)
					if sm != null:
						mats.append(sm)
		for m in mats:
			if m is BaseMaterial3D:
				var bm := m as BaseMaterial3D
				cols.append("%.2f,%.2f,%.2f,%.2f" % [bm.albedo_color.r, bm.albedo_color.g, bm.albedo_color.b, bm.albedo_color.a])
				if bm.albedo_texture != null:
					texs += 1
	cols.sort()
	return {"meshes": meshes.size(), "verts": verts, "aabb": ModelUtil.combined_aabb(root), "cols": cols, "tex": texs}


## Every model file of res://assets/items/ that ItemModels places (plus the
## trap tile of FeatureModels): the unit check in main.gd compares this list
## with the files in the item folder, so no WeAreHack item model is forgotten
## (only the spares in REPLACED_MODELS may stay unused).
static func referenced_files() -> Array:
	var out: Array = []
	for k in WEAPON_MODELS.keys():
		if str(WEAPON_MODELS[k]) != "":
			out.append(str(WEAPON_MODELS[k]))
	out.append_array([
		"k_coin_stack_small.glb", "k_coin_stack_medium.glb", "k_coin_stack_large.glb", "q_CoinPouch.glb",
		"q_Scroll.glb",
		"q_ArmorLeather.glb", "q_ArmorMetal.glb", "q_ArmorGolden.glb", "staff.gltf",
	])
	return out


## Real-world-ish size (largest dimension, metres) of an item on the floor.
static func size_for(cls: String, name: String, descr := "") -> float:
	var n := name.to_lower().replace("_", " ")
	var d := descr.to_lower().replace("_", " ")
	match cls:
		")":
			# Size by canonical weapon type, so floor-stack plurals ("darts"),
			# descriptions ("throwing star") and variants keep the right size.
			match weapon_key(n, d):
				"dagger", "elven dagger", "orcish dagger", "silver dagger", "athame", "scalpel", "knife", "stiletto", "crysknife", "shito":
					return 0.48
				"dart":
					return 0.55
				"shuriken":
					return 0.28
				"boomerang":
					return 0.62
				"crossbow bolt":
					return 0.55
				"arrow", "elven arrow", "orcish arrow", "silver arrow", "ya":
					return 0.85
				"worm tooth":
					return 0.36
				"rubber hose":
					return 0.50
				"bullwhip":
					return 0.78
				"two-handed sword", "tsurugi":
					return 1.65
				"unicorn horn", "grappling hook":
					return 0.55
				"javelin":
					return 1.35
				"trident":
					return 1.9
				"spear", "elven spear", "orcish spear", "dwarvish spear", "silver spear", "lance", "partisan", "ranseur", "spetum", "glaive", "halberd", "bardiche", "voulge", "dwarvish mattock", "fauchard", "guisarme", "bill-guisarme", "lucern hammer", "bec de corbin", "pick-axe", "pike":
					return 2.1
				"crossbow":
					return 1.0
				"bow", "long bow", "short bow", "composite bow", "yumi", "elven bow", "orcish bow":
					return 1.35
				"quarterstaff", "staff":
					return 1.65
				"short sword", "elven short sword", "orcish short sword", "dwarvish short sword", "wakizashi":
					return 0.92
				"sword", "long sword", "broadsword", "elven broadsword", "scimitar", "silver saber", "katana", "sabre", "rapier", "runesword":
					return 1.3
				"axe", "battle-axe", "bearded axe", "hoe", "mace", "war hammer", "flail", "morning star", "club", "aklys":
					return 1.0
			return 1.25
		"[":
			if n.find("shield") >= 0:
				return 0.8
			if n.find("boot") >= 0 or n.find("shoe") >= 0 or n.find("sandal") >= 0 or n.find("fumble") >= 0 or n.find("levitation") >= 0 or n.find("jumping") >= 0 or n.find("speed") >= 0 or n.find("water walking") >= 0:
				return 0.44
			if n.find("helm") >= 0 or n.find("fedora") >= 0 or n.find("cornuthaum") >= 0 or n.find("cap") >= 0 or n.find("hat") >= 0 or n.find("dunce") >= 0:
				return 0.46
			if n.find("cloak") >= 0 or n.find("petticoat") >= 0 or n.find("apron") >= 0 or n.find("smock") >= 0 or n.find("wrapping") >= 0:
				return 0.9
			if n.find("gauntlet") >= 0 or n.find("glove") >= 0:
				return 0.4
			return 0.82                      # body armor
		"%":
			if n.find("corpse") >= 0 or n.find("slime") >= 0:
				return 0.72
			if n.find("tin") >= 0:
				return 0.22
			if n.find("egg") >= 0:
				return 0.16
			if n.find("apple") >= 0 or n.find("orange") >= 0 or n.find("pear") >= 0 or n.find("banana") >= 0 or n.find("carrot") >= 0 or n.find("meatball") >= 0 or n.find("meat stick") >= 0 or n.find("candy bar") >= 0 or n.find("garlic") >= 0 or n.find("strawberry") >= 0:
				return 0.28
			if n.find("fortune cookie") >= 0:
				return 0.24
			if n.find("melon") >= 0 or n.find("ration") >= 0 or n.find("royal jelly") >= 0 or n.find("lembas") >= 0 or n.find("pancake") >= 0 or n.find("tripe") >= 0:
				return 0.38
			if n.find("glob of") >= 0 or n.find("kelp") >= 0 or n.find("eucalyptus") >= 0 or n.find("wolfsbane") >= 0 or n.find("meatball") >= 0:
				return 0.32
			if n.find("pie") >= 0:
				return 0.42
			if n.find("huge chunk") >= 0 or n.find("meal") >= 0:
				return 1.35
			return 0.34
		"!":
			return 0.38
		"?":
			return 0.46
		"/":
			return 0.52
		"(":
			if n.find("chest") >= 0:
				return 1.15
			if n.find("box") >= 0:
				return 1.05
			if n.find("sack") >= 0 or n.find("bag") >= 0 or n.find("pack") >= 0:
				return 0.62
			if n.find("towel") >= 0:
				return 0.42
			if n.find("land mine") >= 0:
				return 0.38
			if n.find("beartrap") >= 0:
				return 0.62
			if n.find("lantern") >= 0 or n.find("lamp") >= 0:
				return 0.44
			if n.find("crystal ball") >= 0:
				return 0.36
			if n.find("book") >= 0 or n.find("tome") >= 0 or n.find("manual") >= 0 or n.find("novel") >= 0 or n.find("spellbook") >= 0 or n.find("card") >= 0:
				return 0.40
			if n.find("figurine") >= 0:
				return 0.36
			if n.find("broom") >= 0 or n.find("staff") >= 0:
				return 1.75
			if n.find("key") >= 0 or n.find("lock pick") >= 0:
				return 0.28
			if n.find("credit card") >= 0:
				return 0.22
			if n.find("blindfold") >= 0:
				return 0.34
			if n.find("lenses") >= 0:
				return 0.26
			if n.find("mirror") >= 0 or n.find("looking glass") >= 0:
				return 0.42
			if n.find("stethoscope") >= 0:
				return 0.44
			if n.find("leash") >= 0:
				return 0.36
			if n.find("marker") >= 0:
				return 0.28
			if n.find("hook") >= 0:
				return 0.42
			if n.find("camera") >= 0:
				return 0.30
			if n.find("saddle") >= 0:
				return 0.72
			if n.find("tinning kit") >= 0:
				return 0.46
			if n.find("tin opener") >= 0:
				return 0.30
			if n.find("can of grease") >= 0:
				return 0.26
			if n.find("drum") >= 0:
				return 0.55
			if n.find("harp") >= 0:
				return 0.76
			if n.find("horn") >= 0 or n.find("bugle") >= 0:
				return 0.64
			if n.find("flute") >= 0:
				return 0.60
			if n.find("whistle") >= 0:
				return 0.36
			if n.find("bell") >= 0:
				return 0.34
			if n.find("candle") >= 0:
				return 0.38
			if n.find("tin") >= 0:
				return 0.24
			return 0.56
		"*":
			if n == "rock":
				return 0.26
			if n.find("stone") >= 0 and n.find("gemstone") < 0:
				return 0.22
			if d == "gray" or d == "grey":
				return 0.22
			return 0.20
		"=":
			return 0.22
		"\"":
			return 0.24
		"$":
			return 0.42
		"_":
			return 0.65
		"`":
			if n.find("statue") >= 0:
				return 1.75
			if n.find("boulder") >= 0:
				return 1.75
			return 0.40
		"0":
			return 0.55
	return DEFAULT_SIZE


static func _from_scene(file: String, size: float) -> Node3D:
	var path := P + file if not file.begins_with("res://") else file
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var model := packed.instantiate() as Node3D
	if model == null:
		return null
	var holder := Node3D.new()
	holder.add_child(model)
	var box := ModelUtil.combined_aabb(model)
	var biggest: float = maxf(box.size.y, maxf(box.size.x, box.size.z))
	if biggest < 0.0001:
		holder.free()
		return null
	var f: float = size / biggest
	var cx: float = box.position.x + box.size.x * 0.5
	var cz: float = box.position.z + box.size.z * 0.5
	model.position -= Vector3(cx, box.position.y, cz)
	holder.scale = Vector3.ONE * f
	return holder


## Wrap a hand-built model in a holder scaled so its largest dimension is `size`
## metres, centred over the origin and with its lowest point on y = 0.
## Scale vis so its biggest side is `size` metres. With ref > 0 the scale is
## size / ref instead (all parts of one shape family keep their proportions:
## a long wand stays longer than a short wand, at the same bar thickness).
static func _fit_node(vis: Node3D, size: float, ref := 0.0) -> Node3D:
	var holder := Node3D.new()
	holder.add_child(vis)
	var box := ModelUtil.combined_aabb(vis)
	var biggest: float = maxf(box.size.y, maxf(box.size.x, box.size.z))
	if biggest < 0.0001:
		return holder
	var f: float = (size / ref) if ref > 0.0 else (size / biggest)
	var cx: float = box.position.x + box.size.x * 0.5
	var cz: float = box.position.z + box.size.z * 0.5
	vis.position -= Vector3(cx, box.position.y, cz)
	holder.scale = Vector3.ONE * f
	return holder


## Lay a standing model (weapon / wand / broom, origin bottom-centre, long axis
## +Y) down on the floor: long axis along Z, centred over the origin, lowest
## point on y = 0. A flat weapon reads as a real item lying on the ground.
static func _lay_flat(vis: Node3D) -> Node3D:
	var pivot := Node3D.new()
	vis.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	pivot.add_child(vis)
	var box := ModelUtil.combined_aabb(vis)
	var cx: float = box.position.x + box.size.x * 0.5
	var cz: float = box.position.z + box.size.z * 0.5
	vis.position -= Vector3(cx, box.position.y, cz)
	return pivot


## Surface texture images with detail for the built (procedural) models: a few
## small grey tiles made once in code, so the fillers are textured and match
## the rest of the dungeon instead of one flat colour. The tile multiplies
## albedo_color: every material keeps its colour and gains grain, speckles,
## weave or brushed streaks. Triplanar mapping fits any primitive shape.
const TEX_SIZE := 128
static var _tex_cache: Dictionary = {}


## Deterministic 0..1 noise value for one texel (the same on every run).
static func _hnoise(seed0: int, x: int, y: int) -> float:
	var n: float = sin(float(x) * 12.9898 + float(y) * 78.233 + float(seed0 % 997) * 0.371) * 43758.5453
	return n - floorf(n)


static func _tex_tex(kind: String) -> ImageTexture:
	if _tex_cache.has(kind):
		return _tex_cache[kind]
	var img := Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8)
	var sd: int = _hash(kind) | 1
	for y in TEX_SIZE:
		for x in TEX_SIZE:
			var fx: float = float(x) / float(TEX_SIZE)
			var fy: float = float(y) / float(TEX_SIZE)
			var v := 0.88
			match kind:
				"wood":
					# long wavy grain lines with fine fibre streaks
					var ring: float = sin((fy * 9.0 + sin(fx * TAU + fy * 2.0) * 0.45) * TAU) * 0.5 + 0.5
					var fibre: float = 0.5 + 0.5 * sin(fx * TAU * 30.0 + _hnoise(sd, 0, y) * 4.0)
					v = 0.64 + 0.26 * ring + 0.08 * fibre + 0.05 * _hnoise(sd, x, y)
				"stone":
					# mottled rock patches, small pits and thin dark cracks
					var patch: float = _hnoise(sd, x / 8, y / 8)
					var pit: float = _hnoise(sd + 7, x / 2, y / 2)
					v = 0.72 + 0.22 * patch + 0.12 * pit
					if absf(fx - fy * 0.6 - 0.18) < 0.016 or absf(fx + fy * 0.8 - 1.05) < 0.014:
						v -= 0.2
				"cloth":
					# twill weave: diagonal ribs crossed by fine threads
					var ribs: float = 0.5 + 0.5 * sin((fx + fy) * TAU * 8.0)
					var threads: float = 0.5 + 0.5 * absf(sin(fx * TAU * 24.0))
					v = 0.72 + 0.13 * ribs + 0.08 * threads + 0.06 * _hnoise(sd, x, y)
				"metal":
					# brushed streaks along the tile and two bright scratches
					var brush: float = 0.5 + 0.5 * sin(fy * TAU * 22.0 + _hnoise(sd, 0, y) * 2.4)
					v = 0.78 + 0.13 * brush + 0.07 * _hnoise(sd, x, y)
					if absf(fy - 0.3 - 0.12 * sin(fx * 5.0)) < 0.007 or absf(fy - 0.72 - 0.1 * sin(fx * 4.0 + 1.0)) < 0.005:
						v += 0.12
				"food":
					# organic lumps with small dark pores / seeds
					v = 0.76 + 0.18 * _hnoise(sd, x / 4, y / 4) + 0.12 * _hnoise(sd + 5, x, y)
					if _hnoise(sd + 11, x / 2, y / 2) > 0.86:
						v -= 0.2
				_:
					v = 0.8 + 0.16 * _hnoise(sd, x / 2, y / 2) + 0.08 * _hnoise(sd + 3, x, y)
			v = clampf(v, 0.5, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	var t := ImageTexture.create_from_image(img)
	_tex_cache[kind] = t
	return t


## Material with colour, metal / roughness and a surface texture of `kind`
## ("grain", "wood", "stone", "cloth", "food", "metal"; "" = plain fill).
static func _mat_kind(col: Color, metallic: float, rough: float, emission: float, kind: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emission
	if kind != "":
		m.albedo_texture = _tex_tex(kind)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(2.8, 2.8, 2.8)
		m.roughness_texture = _tex_tex("grain")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	return m


## Standard material with the default fine grain texture (glowing materials
## stay plain).
static func _mat(col: Color, metallic := 0.15, rough := 0.55, emission := 0.0) -> StandardMaterial3D:
	return _mat_kind(col, metallic, rough, emission, "" if emission > 0.0 else "grain")


static func _glass_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.0
	m.roughness = 0.06
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _gem_mat(col: Color) -> StandardMaterial3D:
	if col.r + col.g + col.b < 0.6:
		# black gems (jet, obsidian, black onyx, black potion): very dark, glossy
		return _mat(Color(0.11, 0.10, 0.15), 0.2, 0.06, 0.0)
	return _mat(col, 0.15, 0.08, 0.28)


static func _mi(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	return mi


static func _box(sz: Vector3, mat: Material, pos: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = sz
	return _mi(b, mat, pos, rot)


static func _cyl(rt: float, rb: float, h: float, mat: Material, pos: Vector3, rot := Vector3.ZERO, seg := 20) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return _mi(c, mat, pos, rot)


static func _sphere(r: float, mat: Material, pos: Vector3, seg := 18, rings := 9) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = rings
	return _mi(s, mat, pos)


static func _torus(inner: float, outer: float, mat: Material, pos: Vector3, rot := Vector3.ZERO, rings := 24, ring_seg := 10) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = rings
	t.ring_segments = ring_seg
	return _mi(t, mat, pos, rot)


## RGB of a NetHack colour digit ('0'..'9', 'a'..'f'; 'n'/'' = no colour):
## the same palette as the ASCII map, so the 3D item and its tty glyph match.
static func _clr(code: String, fallback: Color) -> Color:
	if code.length() == 1 and code != "n" and "0123456789abcdef".find(code) >= 0:
		return DungeonMapView.nh_color(code)
	return fallback


static func _word_color(w: String, table: Dictionary, fallback: Color) -> Color:
	if table.has(w):
		return DungeonMapView.nh_color(str(table[w]))
	for k in table.keys():
		if w.find(str(k)) >= 0:
			return DungeonMapView.nh_color(str(table[k]))
	return fallback


static func _appearance_color(d: String, n: String, color: String, table: Dictionary, fallback: Color) -> Color:
	if color.length() == 1 and color != "n" and "0123456789abcdef".find(color) >= 0:
		return DungeonMapView.nh_color(color)
	var w := d if d != "" else n
	return _word_color(w, table, fallback)


## Recolour one named material of an imported GLB (e.g. the ribbon of q_Scroll).
static func _tint_surface_material(root: Node, mat_name: String, col: Color) -> void:
	for node in ModelUtil.mesh_nodes(root):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat: Material = mi.mesh.surface_get_material(s)
			if mat is StandardMaterial3D and str(mat.resource_name).find(mat_name) >= 0:
				var dup := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.albedo_color = col
				mi.set_surface_override_material(s, dup)


## Build a display node for an item class letter, the name the player sees and
## (from the probe) the appearance description word and NetHack colour digit.
static func make(cls: String, name: String, descr := "", color := "") -> Node3D:
	var holder := Node3D.new()
	holder.name = "ItemModel"
	var n := name.to_lower().replace("_", " ")
	var d := descr.to_lower().replace("_", " ")
	var size: float = size_for(cls, n, d)
	var vis: Node3D = null
	match cls:
		")":
			vis = _make_weapon(n, d, size)
		"[":
			vis = _fit_node(_make_armor(n), size)
		"%":
			vis = _fit_node(_make_food(n, d, color), size)
		"!":
			vis = _fit_node(_make_potion(n, d, color), size)
		"?":
			vis = _make_scroll(n, d, size)
		"/":
			# ref 0.34: the nominal wand (short 0.22, plain 0.30, long 0.38 m in the
			# builder); at size 0.52 the long wand is about 0.64 m on the floor
			vis = _lay_flat(_fit_node(_make_wand(n, d, color), size, 0.34))
		"(":
			var tool := _make_tool(n, d, color)
			if n.find("broom") >= 0:
				vis = _lay_flat(_fit_node(tool, size))
			else:
				vis = _fit_node(tool, size)
		"*":
			vis = _fit_node(_make_gem(n, d, color), size)
		"=":
			vis = _fit_node(_make_ring(n, d, color), size)
		"\"":
			vis = _fit_node(_make_amulet(n, d, color), size)
		"$":
			var coins := "k_coin_stack_medium.glb"
			var csize := 0.42
			if n.find("gold piece") >= 0:
				if _hash(n) % 2 == 0:
					coins = "k_coin_stack_large.glb"
					csize = 0.52
				else:
					coins = "k_coin_stack_small.glb"
					csize = 0.28
			vis = _from_scene(coins, csize)
		"_":
			vis = _fit_node(_make_blob(n), size)
		"`", "0":
			vis = _fit_node(_make_rock_or_statue(cls, n), size)
		_:
			vis = _from_scene("q_Scroll.glb", size)
	if vis == null:
		vis = _fit_node(_make_gem(n, d, color), 0.2)
	holder.add_child(vis)
	return holder


# ------------------------------------------------------------------ weapons

## Reduce a weapon name to the canonical NetHack weapon key. Handles the
## singular name from the probe, plural names of floor stacks ("darts",
## "arrows", "short swords", "worm teeth"), unidentified descriptions
## ("throwing star", "bamboo arrow", "runed broadsword"), erosion prefixes and
## elven / orcish / dwarvish / silver variants. Unknown names return "".
static func weapon_key(name: String, descr := "") -> String:
	var n := _clean_item_name(name)
	var d := _clean_item_name(descr)
	var cands: Array = []
	for raw in [n, d]:
		if str(raw) == "":
			continue
		for base in _weapon_name_variants(str(raw)):
			cands.append(base)
			cands.append(_singular_weapon(base))
	for cand in cands:
		var c := str(cand)
		if WEAPON_MODELS.has(c):
			return c
		if WEAPON_DESCR_ALIASES.has(c):
			return str(WEAPON_DESCR_ALIASES[c])
		var guess := _guess_weapon_key(c)
		if guess != "":
			return guess
	return ""


static func _clean_item_name(name: String) -> String:
	var n := name.to_lower().replace("_", " ").strip_edges()
	for pre in ["a ", "an ", "the "]:
		if n.begins_with(pre):
			n = n.substr(pre.length()).strip_edges()
			break
	# "a +1 long sword" / "+1 long sword" (inventory / look descriptions)
	while n.begins_with("+"):
		var sp := n.find(" ")
		if sp < 0:
			break
		n = n.substr(sp + 1).strip_edges()
	if n.begins_with("a "):
		n = n.substr(2)
	elif n.begins_with("an "):
		n = n.substr(3)
	return n.strip_edges()


static func _weapon_name_variants(n: String) -> Array:
	var out: Array = [n]
	var cur := n
	var changed := true
	while changed:
		changed = false
		for pre in ["very rusty ", "very corroded ", "thoroughly ", "badly ", "rusty ", "corroded ",
				"burnt ", "brittle ", "cracked ", "eroded ", "dilapidated ", "poisoned ", "cursed ",
				"blessed ", "uncursed ", "bloody "]:
			if cur.begins_with(pre):
				cur = cur.substr(pre.length()).strip_edges()
				if not out.has(cur):
					out.append(cur)
				changed = true
				break
	return out


static func _singular_weapon(w: String) -> String:
	if w.ends_with("knives"):
		return w.substr(0, w.length() - 6) + "knife"
	if w.ends_with("teeth"):
		return w.substr(0, w.length() - 5) + "tooth"
	if w.ends_with("axes"):
		return w.substr(0, w.length() - 4) + "axe"
	if w.ends_with("staves"):
		return w.substr(0, w.length() - 6) + "staff"
	if w.ends_with("hoses"):
		return w.substr(0, w.length() - 5) + "hose"
	if w.ends_with("ches") or w.ends_with("shes") or w.ends_with("sses") or w.ends_with("xes") or w.ends_with("zes"):
		return w.substr(0, w.length() - 2)
	if w.ends_with("s") and not w.ends_with("ss"):
		return w.substr(0, w.length() - 1)
	return w


## Keyword classification for longer weapon names ("blessed elven dagger",
## "a rusty long sword"): the base weapon type that decides the model.
static func _guess_weapon_key(w: String) -> String:
	if w.find("unicorn horn") >= 0:
		return "unicorn horn"
	if w.find("grappling") >= 0 or w == "iron hook":
		return "grappling hook"
	if w.find("crossbow") >= 0:
		return "crossbow"
	if w.find("arrow") >= 0:
		if w.find("ya") >= 0 or w.find("bamboo") >= 0:
			return "ya"
		if w.find("elven") >= 0 or w.find("runed") >= 0:
			return "elven arrow"
		if w.find("orcish") >= 0 or w.find("crude") >= 0:
			return "orcish arrow"
		if w.find("silver") >= 0:
			return "silver arrow"
		return "arrow"
	if w.find("bolt") >= 0:
		return "crossbow bolt"
	if w.find("boomerang") >= 0:
		return "boomerang"
	if w.find("shuriken") >= 0 or w.find("throwing star") >= 0:
		return "shuriken"
	if w.find("dart") >= 0:
		return "dart"
	if w.find("worm tooth") >= 0 or w.find("tooth") >= 0:
		return "worm tooth"
	if w.find("rubber hose") >= 0 or w.find("hose") >= 0:
		return "rubber hose"
	if w.find("bullwhip") >= 0 or w.find("whip") >= 0:
		return "bullwhip"
	if w.find("bec de corbin") >= 0 or w.find("beaked polearm") >= 0:
		return "bec de corbin"
	if w.find("lucern") >= 0 or w.find("pronged polearm") >= 0:
		return "lucern hammer"
	if w.find("bill-guisarme") >= 0 or w.find("bill guisarme") >= 0 or w.find("hooked polearm") >= 0:
		return "bill-guisarme"
	if w.find("guisarme") >= 0 or w.find("pruning hook") >= 0:
		return "guisarme"
	if w.find("fauchard") >= 0 or w.find("pole sickle") >= 0:
		return "fauchard"
	if w.find("bardiche") >= 0 or w.find("long poleaxe") >= 0:
		return "bardiche"
	if w.find("halberd") >= 0 or w.find("angled poleaxe") >= 0:
		return "halberd"
	if w.find("voulge") >= 0 or w.find("pole cleaver") >= 0:
		return "voulge"
	if w.find("glaive") >= 0 or w.find("single-edged polearm") >= 0 or w.find("single edged polearm") >= 0:
		return "glaive"
	if w.find("partisan") >= 0 or w.find("vulgar polearm") >= 0:
		return "partisan"
	if w.find("ranseur") >= 0 or w.find("hilted polearm") >= 0:
		return "ranseur"
	if w.find("spetum") >= 0 or w.find("forked polearm") >= 0:
		return "spetum"
	if w.find("mattock") >= 0 or w.find("broad pick") >= 0:
		return "dwarvish mattock"
	if w.find("pick-axe") >= 0 or w.find("pickaxe") >= 0:
		return "pick-axe"
	if w.find("trident") >= 0:
		return "trident"
	if w.find("javelin") >= 0 or w.find("throwing spear") >= 0:
		return "javelin"
	if w.find("lance") >= 0:
		return "lance"
	if w.find("spear") >= 0:
		if w.find("elven") >= 0 or w.find("runed") >= 0:
			return "elven spear"
		if w.find("orcish") >= 0 or w.find("crude") >= 0:
			return "orcish spear"
		if w.find("dwarvish") >= 0 or w.find("stout") >= 0:
			return "dwarvish spear"
		if w.find("silver") >= 0:
			return "silver spear"
		return "spear"
	if w.find("two-handed") >= 0 or w.find("two handed") >= 0:
		return "two-handed sword"
	if w.find("tsurugi") >= 0 or w.find("long samurai sword") >= 0:
		return "tsurugi"
	if w.find("katana") >= 0 or w.find("samurai sword") >= 0:
		return "katana"
	if w.find("wakizashi") >= 0:
		return "wakizashi"
	if w.find("short sword") >= 0:
		if w.find("elven") >= 0 or w.find("runed") >= 0:
			return "elven short sword"
		if w.find("orcish") >= 0 or w.find("crude") >= 0:
			return "orcish short sword"
		if w.find("dwarvish") >= 0 or w.find("broad short") >= 0:
			return "dwarvish short sword"
		return "short sword"
	if w.find("broadsword") >= 0 or w.find("broad sword") >= 0:
		if w.find("elven") >= 0 or w.find("runed") >= 0:
			return "elven broadsword"
		return "broadsword"
	if w.find("runesword") >= 0:
		return "runesword"
	if w.find("scimitar") >= 0 or w.find("curved sword") >= 0:
		return "scimitar"
	if w.find("saber") >= 0 or w.find("sabre") >= 0:
		return "silver saber"
	if w.find("rapier") >= 0:
		return "rapier"
	if w.find("long sword") >= 0:
		return "long sword"
	if w.find("sword") >= 0:
		return "sword"
	if w.find("dagger") >= 0:
		if w.find("elven") >= 0 or w.find("runed") >= 0:
			return "elven dagger"
		if w.find("orcish") >= 0 or w.find("crude") >= 0:
			return "orcish dagger"
		if w.find("silver") >= 0:
			return "silver dagger"
		return "dagger"
	if w.find("scalpel") >= 0:
		return "scalpel"
	if w.find("stiletto") >= 0:
		return "stiletto"
	if w.find("crysknife") >= 0:
		return "crysknife"
	if w.find("athame") >= 0:
		return "athame"
	if w.find("knife") >= 0:
		return "knife"
	if w.find("battle-axe") >= 0 or w.find("battle axe") >= 0 or w.find("double-headed axe") >= 0 or w.find("double headed axe") >= 0:
		return "battle-axe"
	if w.find("bearded axe") >= 0:
		return "bearded axe"
	if w.find("axe") >= 0:
		return "axe"
	if w.find("morning star") >= 0:
		return "morning star"
	if w.find("mace") >= 0:
		return "mace"
	if w.find("war hammer") >= 0 or w.find("hammer") >= 0:
		return "war hammer"
	if w.find("flail") >= 0:
		return "flail"
	if w.find("quarterstaff") >= 0 or w.find("staff") >= 0:
		return "quarterstaff"
	if w.find("aklys") >= 0 or w.find("thonged club") >= 0:
		return "aklys"
	if w.find("club") >= 0:
		return "club"
	if w.find("hoe") >= 0:
		return "hoe"
	if w.find("bow") >= 0:
		return "bow"
	return ""


## Build a weapon (')' item): real GLB for swords, axes, bows, daggers and
## spears; hand-built, shape-accurate models for projectiles and the weapons
## the item pack does not contain. Never falls back to a sword.
static func _make_weapon(name: String, descr: String, size: float) -> Node3D:
	var key := weapon_key(name, descr)
	var file: String = str(WEAPON_MODELS.get(key, ""))
	if file != "":
		var from_pack := _from_scene(file, size)
		if from_pack != null:
			return _lay_flat(from_pack)
	if key == "":
		return _lay_flat(_fit_node(_make_generic_weapon(), size))
	return _make_procedural_weapon(key, size)


static func _make_generic_weapon() -> Node3D:
	var h := Node3D.new()
	var wood := _mat_kind(Color(0.42, 0.28, 0.15), 0.05, 0.75, 0.0, "wood")
	var iron := _mat(Color(0.34, 0.35, 0.38), 0.8, 0.42)
	h.add_child(_cyl(0.026, 0.033, 0.95, wood, Vector3(0, 0.5, 0), Vector3.ZERO, 10))
	h.add_child(_cyl(0.045, 0.045, 0.10, iron, Vector3(0, 0.98, 0), Vector3.ZERO, 10))
	h.add_child(_sphere(0.048, iron, Vector3(0, 1.04, 0), 10, 5))
	h.add_child(_torus(0.032, 0.048, iron, Vector3(0, 0.10, 0), Vector3.ZERO, 12, 6))
	return h


static func _make_procedural_weapon(key: String, size: float) -> Node3D:
	match key:
		"dart":
			return _lay_flat(_fit_node(_make_dart(), size))
		"shuriken":
			return _fit_node(_make_shuriken(), size)
		"boomerang":
			return _fit_node(_make_boomerang(), size)
		"arrow", "elven arrow", "orcish arrow", "silver arrow", "ya":
			var fletch := Color(0.86, 0.84, 0.78)
			if key == "elven arrow":
				fletch = Color(0.24, 0.54, 0.26)
			elif key == "orcish arrow":
				fletch = Color(0.46, 0.16, 0.12)
			elif key == "silver arrow":
				fletch = Color(0.74, 0.82, 0.92)
			elif key == "ya":
				fletch = Color(0.56, 0.14, 0.12)
			return _lay_flat(_fit_node(_make_arrow(key, fletch), size))
		"crossbow bolt":
			return _lay_flat(_fit_node(_make_bolt(), size))
		"worm tooth":
			return _lay_flat(_fit_node(_make_worm_tooth(), size))
		"rubber hose":
			return _fit_node(_make_rubber_hose(), size)
		"bullwhip":
			return _fit_node(_make_bullwhip(), size)
		"mace":
			return _lay_flat(_fit_node(_make_mace(), size))
		"morning star":
			return _lay_flat(_fit_node(_make_morning_star(), size))
		"flail":
			return _lay_flat(_fit_node(_make_flail(), size))
		"club":
			return _lay_flat(_fit_node(_make_club(false), size))
		"aklys":
			return _lay_flat(_fit_node(_make_club(true), size))
		"grappling hook":
			return _fit_node(_make_grapple(), size)
		"unicorn horn":
			return _lay_flat(_fit_node(_make_unicorn_horn(), size))
		"trident", "lance", "partisan", "ranseur", "spetum", "glaive", "halberd", "bardiche", "voulge", "fauchard", "guisarme", "bill-guisarme", "lucern hammer", "bec de corbin", "dwarvish mattock", "pick-axe":
			return _lay_flat(_fit_node(_make_polearm(key), size))
		_:
			return _lay_flat(_fit_node(_make_generic_weapon(), size))


## A thin rod from a to b with radius r_a at a and r_b at b.
static func _rod(a: Vector3, b: Vector3, r_a: float, r_b: float, mat: Material, seg := 10) -> MeshInstance3D:
	var d := b - a
	var ln: float = d.length()
	var mi := _cyl(r_b, r_a, maxf(ln, 0.001), mat, (a + b) * 0.5, Vector3.ZERO, seg)
	if ln > 0.0001:
		mi.quaternion = Quaternion(Vector3.UP, d / ln)
	return mi


## A cone spike whose base is at `base` and whose tip is at base + dir * length.
static func _spike(base: Vector3, dir: Vector3, length: float, radius: float, mat: Material, seg := 8) -> MeshInstance3D:
	var d := dir.normalized()
	if d == Vector3.ZERO:
		d = Vector3.UP
	var mi := _cyl(0.0, radius, length, mat, base + d * (length * 0.5), Vector3.ZERO, seg)
	mi.quaternion = Quaternion(Vector3.UP, d)
	return mi


static func _weapon_mats() -> Dictionary:
	return {
		"wood": _mat_kind(Color(0.45, 0.28, 0.14), 0.05, 0.72, 0.0, "wood"),
		"dark_wood": _mat_kind(Color(0.27, 0.16, 0.09), 0.05, 0.78, 0.0, "wood"),
		"bamboo": _mat_kind(Color(0.58, 0.46, 0.22), 0.05, 0.62, 0.0, "wood"),
		"steel": _mat(Color(0.60, 0.62, 0.66), 0.86, 0.30),
		"bright": _mat(Color(0.82, 0.84, 0.88), 0.90, 0.22),
		"iron": _mat(Color(0.33, 0.34, 0.37), 0.82, 0.42),
		"brass": _mat(Color(0.66, 0.49, 0.18), 0.82, 0.34),
		"leather": _mat_kind(Color(0.32, 0.19, 0.10), 0.04, 0.82, 0.0, "cloth"),
		"dark_leather": _mat_kind(Color(0.16, 0.10, 0.07), 0.04, 0.80, 0.0, "cloth"),
		"rubber": _mat(Color(0.09, 0.09, 0.11), 0.05, 0.52),
		"bone": _mat_kind(Color(0.88, 0.84, 0.73), 0.04, 0.48, 0.0, "grain"),
		"ivory": _mat(Color(0.92, 0.90, 0.82), 0.06, 0.34),
	}


static func _add_fletching(h: Node3D, y: float, length: float, depth: float, col: Color, count := 3) -> void:
	var mat := _mat_kind(col, 0.0, 0.86, 0.0, "cloth")
	for k in count:
		var ang: float = TAU * float(k) / float(count)
		var off: float = 0.014 + depth * 0.5
		h.add_child(_box(Vector3(0.008, length, depth), mat,
			Vector3(sin(ang) * off, y, cos(ang) * off), Vector3(0.0, ang, 0.0)))
		# a darker split line across each feather gives the fletching detail
		var stripe := _box(Vector3(0.011, 0.014, depth * 0.92), _mat(col.darkened(0.35), 0.0, 0.9),
			Vector3(sin(ang) * (off + 0.004), y + length * 0.22, cos(ang) * (off + 0.004)), Vector3(0.0, ang, 0.0))
		h.add_child(stripe)


## A single arrow: wooden shaft, steel broadhead, three feather flights. `kind`
## picks the wood (bamboo for ya) and the head colour (silver for silver arrows).
static func _make_arrow(kind: String, fletch: Color) -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var wood: Material = m["wood"]
	if kind == "ya":
		wood = m["bamboo"]
	elif kind == "orcish arrow":
		wood = m["dark_wood"]
	elif kind == "silver arrow":
		wood = m["dark_wood"]
	var head_mat: Material = m["bright"] if kind == "silver arrow" else m["steel"]
	var shaft_len: float = 0.80 if kind == "ya" else 0.72
	var y0 := 0.06
	h.add_child(_cyl(0.0105, 0.0105, shaft_len, wood, Vector3(0, y0 + shaft_len * 0.5, 0), Vector3.ZERO, 8))
	# nock
	h.add_child(_cyl(0.015, 0.012, 0.035, m["dark_wood"], Vector3(0, y0, 0), Vector3.ZERO, 8))
	# broadhead: flattened four-sided diamond point in the floor plane after laying flat
	var head := _cyl(0.0, 0.044, 0.15, head_mat, Vector3(0, y0 + shaft_len + 0.062, 0), Vector3.ZERO, 4)
	head.scale.z = 0.30
	h.add_child(head)
	h.add_child(_torus(0.012, 0.021, m["brass"], Vector3(0, y0 + shaft_len - 0.005, 0), Vector3.ZERO, 10, 6))
	_add_fletching(h, y0 + 0.085, 0.16, 0.060, fletch, 3)
	return h


## A single throwing dart: slim dark shaft, small needle point, short bright
## flights and a brass weight ring. Clearly a dart, not a sword or arrow bundle.
static func _make_dart() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var shaft_len := 0.44
	h.add_child(_cyl(0.0075, 0.0075, shaft_len, m["dark_wood"], Vector3(0, 0.05 + shaft_len * 0.5, 0), Vector3.ZERO, 8))
	h.add_child(_cyl(0.0, 0.022, 0.085, m["steel"], Vector3(0, 0.05 + shaft_len + 0.040, 0), Vector3.ZERO, 4))
	h.add_child(_cyl(0.011, 0.009, 0.026, m["steel"], Vector3(0, 0.05, 0), Vector3.ZERO, 8))
	h.add_child(_torus(0.009, 0.017, m["brass"], Vector3(0, 0.05 + shaft_len * 0.62, 0), Vector3.ZERO, 10, 6))
	_add_fletching(h, 0.05 + 0.075, 0.105, 0.050, Color(0.24, 0.46, 0.82), 3)
	return h


## A four-point steel throwing star (shuriken) with a centre ring.
static func _make_shuriken() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	h.add_child(_torus(0.022, 0.040, m["iron"], Vector3(0, 0.018, 0), Vector3.ZERO, 16, 8))
	for k in 4:
		var pivot := Node3D.new()
		pivot.rotation.y = float(k) * PI * 0.5
		var blade := _cyl(0.0, 0.050, 0.165, m["steel"], Vector3(0.075, 0.018, 0), Vector3(0, 0, -PI * 0.5), 4)
		blade.scale.z = 0.34
		pivot.add_child(blade)
		h.add_child(pivot)
	h.add_child(_sphere(0.026, m["bright"], Vector3(0, 0.022, 0), 10, 5))
	return h


## A wooden V-shaped boomerang with painted bands, lying flat.
static func _make_boomerang() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var wood: Material = m["wood"]
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.rotation.y = float(side) * 0.92
		pivot.add_child(_box(Vector3(0.20, 0.034, 0.072), wood, Vector3(0.075, 0.03, 0), Vector3(0, 0.18 * float(side), 0)))
		pivot.add_child(_box(Vector3(0.20, 0.030, 0.062), wood, Vector3(0.265, 0.03, 0), Vector3(0, 0.48 * float(side), 0)))
		pivot.add_child(_box(Vector3(0.15, 0.025, 0.048), wood, Vector3(0.425, 0.03, 0), Vector3(0, 0.80 * float(side), 0)))
		# painted bands near the elbow and the tip
		pivot.add_child(_box(Vector3(0.035, 0.036, 0.076), _mat(Color(0.72, 0.18, 0.12), 0.1, 0.6), Vector3(0.10, 0.03, 0)))
		pivot.add_child(_box(Vector3(0.025, 0.028, 0.052), _mat(Color(0.86, 0.80, 0.64), 0.1, 0.6), Vector3(0.40, 0.03, 0)))
		h.add_child(pivot)
	h.add_child(_cyl(0.065, 0.065, 0.038, wood, Vector3(0, 0.03, 0), Vector3.ZERO, 12))
	return h


## A short crossbow bolt: thick dark shaft, stubby steel head, two stiff fins.
static func _make_bolt() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var shaft_len := 0.34
	h.add_child(_cyl(0.015, 0.015, shaft_len, m["dark_wood"], Vector3(0, 0.045 + shaft_len * 0.5, 0), Vector3.ZERO, 8))
	h.add_child(_cyl(0.014, 0.011, 0.03, m["steel"], Vector3(0, 0.045, 0), Vector3.ZERO, 8))
	var head := _cyl(0.0, 0.040, 0.12, m["steel"], Vector3(0, 0.045 + shaft_len + 0.045, 0), Vector3.ZERO, 4)
	head.scale.z = 0.38
	h.add_child(head)
	_add_fletching(h, 0.045 + 0.065, 0.11, 0.05, Color(0.24, 0.16, 0.10), 2)
	return h


## A curved ivory fang (worm tooth): thick dark base, ridged curve, sharp tip.
static func _make_worm_tooth() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var pts: Array = [Vector3(0.0, 0.02, 0.0), Vector3(0.02, 0.12, 0.005), Vector3(0.075, 0.22, 0.0),
		Vector3(0.145, 0.30, -0.01), Vector3(0.21, 0.35, 0.0), Vector3(0.26, 0.38, 0.01)]
	var rad: Array = [0.075, 0.070, 0.058, 0.045, 0.028, 0.0]
	for i in range(pts.size() - 1):
		h.add_child(_rod(pts[i], pts[i + 1], float(rad[i]), float(rad[i + 1]), m["bone"], 12))
	h.add_child(_torus(0.058, 0.082, _mat(Color(0.50, 0.42, 0.30), 0.05, 0.7), Vector3(0, 0.035, 0), Vector3.ZERO, 14, 6))
	for i in 3:
		var t: float = 0.16 + float(i) * 0.13
		h.add_child(_torus(0.048 - float(i) * 0.011, 0.064 - float(i) * 0.012, m["ivory"], Vector3(0.01 + float(i) * 0.045, t, 0), Vector3(0.0, 0.0, -0.28), 12, 6))
	return h


## A coiled black rubber hose with a brass nozzle.
static func _make_rubber_hose() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var t: Material = m["rubber"]
	var radii: Array = [0.165, 0.125, 0.085]
	for i in 3:
		var r: float = float(radii[i])
		h.add_child(_torus(r, r + 0.046, t, Vector3(0.012 * float(i), 0.030 + 0.026 * float(i), 0.008 * float(i)),
			Vector3(0.03 * float(i), 0.0, 0.04 * float(i)), 24, 8))
	# loose end with a brass coupling and ribbed collar
	h.add_child(_rod(Vector3(0.17, 0.04, 0.09), Vector3(0.30, 0.055, 0.16), 0.022, 0.022, t, 10))
	h.add_child(_cyl(0.030, 0.030, 0.045, m["brass"], Vector3(0.31, 0.056, 0.165), Vector3.ZERO, 12))
	h.add_child(_torus(0.020, 0.031, m["brass"], Vector3(0.335, 0.058, 0.18), Vector3.ZERO, 12, 6))
	for i in 3:
		h.add_child(_torus(0.021, 0.029, _mat(Color(0.16, 0.16, 0.18), 0.05, 0.6), Vector3(0.21 + 0.04 * float(i), 0.046 + 0.005 * float(i), 0.11 + 0.024 * float(i)), Vector3.ZERO, 12, 6))
	return h


## A coiled brown leather bullwhip: braided lash loops and a wrapped handle with
## brass pommel and wrist loop.
static func _make_bullwhip() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var lash: Material = m["dark_leather"]
	for i in 3:
		var r: float = 0.19 - 0.038 * float(i)
		h.add_child(_torus(r, r + 0.024, lash, Vector3(0.04, 0.022 + 0.014 * float(i), 0.02), Vector3(0.0, 0.2 * float(i), 0.0), 24, 6))
	# handle lying along X, wrapped leather with brass rings and pommel
	var handle: Material = m["leather"]
	h.add_child(_cyl(0.030, 0.025, 0.30, handle, Vector3(-0.24, 0.045, -0.02), Vector3(0, 0, PI * 0.5), 12))
	for i in 4:
		h.add_child(_torus(0.027, 0.036, _mat(Color(0.20, 0.12, 0.07), 0.05, 0.8), Vector3(-0.34 + 0.065 * float(i), 0.045, -0.02), Vector3(0, 0, PI * 0.5), 12, 6))
	h.add_child(_sphere(0.038, m["brass"], Vector3(-0.405, 0.045, -0.02), 12, 6))
	h.add_child(_torus(0.024, 0.034, lash, Vector3(-0.425, 0.03, -0.06), Vector3(0.4, 0.0, 0.0), 12, 6))
	# lash running from handle to the coil
	h.add_child(_rod(Vector3(-0.10, 0.045, -0.02), Vector3(0.05, 0.03, 0.04), 0.018, 0.012, lash, 8))
	h.add_child(_rod(Vector3(0.05, 0.03, 0.04), Vector3(0.18, 0.028, 0.04), 0.012, 0.007, lash, 8))
	return h


## A flanged mace: wooden haft, pommel and a heavy steel head with six fins.
static func _make_mace() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	h.add_child(_cyl(0.024, 0.030, 0.78, m["wood"], Vector3(0, 0.43, 0), Vector3.ZERO, 10))
	h.add_child(_sphere(0.045, m["steel"], Vector3(0, 0.045, 0), 12, 6))
	h.add_child(_torus(0.022, 0.036, m["brass"], Vector3(0, 0.66, 0), Vector3.ZERO, 12, 6))
	h.add_child(_cyl(0.062, 0.070, 0.24, m["steel"], Vector3(0, 0.94, 0), Vector3.ZERO, 10))
	h.add_child(_sphere(0.062, m["steel"], Vector3(0, 1.055, 0), 12, 6))
	for k in 6:
		var piv := Node3D.new()
		piv.rotation.y = TAU * float(k) / 6.0
		piv.add_child(_box(Vector3(0.030, 0.20, 0.060), m["bright"], Vector3(0.0, 0.94, 0.072)))
		h.add_child(piv)
	h.add_child(_spike(Vector3(0, 1.09, 0), Vector3.UP, 0.09, 0.030, m["steel"]))
	return h


## A morning star: long haft and a ball with steel spikes.
static func _make_morning_star() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	h.add_child(_cyl(0.025, 0.031, 0.92, m["wood"], Vector3(0, 0.49, 0), Vector3.ZERO, 10))
	h.add_child(_sphere(0.044, m["steel"], Vector3(0, 0.045, 0), 12, 6))
	h.add_child(_torus(0.022, 0.037, m["brass"], Vector3(0, 0.80, 0), Vector3.ZERO, 12, 6))
	var c := Vector3(0, 1.03, 0)
	h.add_child(_sphere(0.092, m["iron"], c, 14, 7))
	for dv in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
			Vector3(1, 1, 1), Vector3(-1, 1, 1), Vector3(1, -1, 1), Vector3(-1, -1, 1),
			Vector3(1, 1, -1), Vector3(-1, 1, -1), Vector3(1, -1, -1), Vector3(-1, -1, -1)]:
		h.add_child(_spike(c + (dv as Vector3).normalized() * 0.075, dv, 0.095, 0.026, m["steel"], 6))
	return h


## A flail: short haft, chain links and a spiked ball.
static func _make_flail() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	h.add_child(_cyl(0.027, 0.033, 0.54, m["wood"], Vector3(0, 0.31, 0), Vector3.ZERO, 10))
	h.add_child(_sphere(0.045, m["steel"], Vector3(0, 0.045, 0), 12, 6))
	h.add_child(_torus(0.022, 0.038, m["brass"], Vector3(0, 0.58, 0), Vector3.ZERO, 12, 6))
	for i in 4:
		var y: float = 0.63 + float(i) * 0.062
		var link := _torus(0.022, 0.040, m["iron"], Vector3(0.012 * float(i), y, 0.0),
			Vector3.ZERO if i % 2 == 0 else Vector3(0.0, 0.0, PI * 0.5), 12, 6)
		link.scale = Vector3(1.0, 0.55, 1.0)
		h.add_child(link)
	var c := Vector3(0.045, 0.93, 0)
	h.add_child(_sphere(0.088, m["iron"], c, 14, 7))
	for dv in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
			Vector3(1, 1, 1), Vector3(-1, 1, 1), Vector3(1, -1, 1), Vector3(-1, -1, 1),
			Vector3(1, 1, -1), Vector3(-1, 1, -1), Vector3(1, -1, -1), Vector3(-1, -1, -1)]:
		h.add_child(_spike(c + (dv as Vector3).normalized() * 0.070, dv, 0.085, 0.024, m["steel"], 6))
	return h


## A wooden club (or the thonged club aklys with a wrist strap).
static func _make_club(aklys: bool) -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var wood: Material = m["dark_wood"] if aklys else m["wood"]
	var ln: float = 0.56 if aklys else 0.72
	h.add_child(_cyl(0.090, 0.052, ln, wood, Vector3(0, 0.04 + ln * 0.5, 0), Vector3.ZERO, 12))
	h.add_child(_sphere(0.090, wood, Vector3(0, 0.04 + ln, 0), 12, 6))
	h.add_child(_torus(0.052, 0.068, m["leather"], Vector3(0, 0.10, 0), Vector3.ZERO, 12, 6))
	for i in 3:
		h.add_child(_torus(0.072 - 0.007 * float(i), 0.082 - 0.007 * float(i), m["dark_leather"],
			Vector3(0, 0.22 + 0.16 * float(i), 0), Vector3.ZERO, 12, 6))
	if aklys:
		h.add_child(_torus(0.055, 0.072, m["leather"], Vector3(0, 0.035, 0.09), Vector3(PI * 0.5, 0.0, 0.0), 14, 6))
		h.add_child(_rod(Vector3(0, 0.10, 0.0), Vector3(0, 0.03, 0.13), 0.012, 0.012, m["leather"], 8))
	return h


## A spiralled ivory unicorn horn.
static func _make_unicorn_horn() -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var pts: Array = [Vector3(0.0, 0.02, 0.0), Vector3(0.02, 0.14, 0.0), Vector3(0.055, 0.26, 0.0),
		Vector3(0.095, 0.37, 0.0), Vector3(0.135, 0.46, 0.0), Vector3(0.16, 0.52, 0.0)]
	var rad: Array = [0.090, 0.082, 0.068, 0.052, 0.034, 0.0]
	for i in range(pts.size() - 1):
		h.add_child(_rod(pts[i], pts[i + 1], float(rad[i]), float(rad[i + 1]), m["ivory"], 12))
	for i in 5:
		var y: float = 0.08 + 0.085 * float(i)
		var rr: float = 0.072 - 0.011 * float(i)
		var x: float = 0.004 + 0.020 * float(i) * float(i) * 0.45
		h.add_child(_torus(rr, rr + 0.014, _mat(Color(0.80, 0.76, 0.64), 0.05, 0.45), Vector3(x, y, 0.0), Vector3(0.0, 0.0, -0.22), 14, 6))
	return h


## Shaft + metal butt cap shared by the long polearms.
static func _polearm_shaft(h: Node3D, length: float, m: Dictionary, thick := 0.032) -> void:
	h.add_child(_cyl(thick * 0.86, thick, length, m["wood"], Vector3(0, 0.05 + length * 0.5, 0), Vector3.ZERO, 10))
	h.add_child(_cyl(thick * 1.08, thick * 1.08, 0.09, m["steel"], Vector3(0, 0.045, 0), Vector3.ZERO, 10))
	h.add_child(_torus(thick * 0.80, thick * 1.06, m["brass"], Vector3(0, 0.05 + length - 0.06, 0), Vector3.ZERO, 12, 6))


static func _leaf_blade(h: Node3D, mat: Material, y0: float, length: float, width: float) -> void:
	var lower := _cyl(width, 0.022, length * 0.36, mat, Vector3(0, y0 + length * 0.18, 0), Vector3.ZERO, 4)
	lower.scale.z = 0.30
	h.add_child(lower)
	var upper := _cyl(0.0, width, length * 0.64, mat, Vector3(0, y0 + length * 0.36 + length * 0.32, 0), Vector3.ZERO, 4)
	upper.scale.z = 0.30
	h.add_child(upper)


## One hand-built polearm per NetHack type, so halberd, bardiche, glaive,
## guisarme, lucern hammer, bec de corbin, mattock ... are distinguishable.
static func _make_polearm(key: String) -> Node3D:
	var h := Node3D.new()
	var m: Dictionary = _weapon_mats()
	var steel: Material = m["steel"]
	var bright: Material = m["bright"]
	match key:
		"trident":
			_polearm_shaft(h, 1.95, m, 0.030)
			h.add_child(_box(Vector3(0.25, 0.045, 0.045), steel, Vector3(0, 1.95, 0)))
			_leaf_blade(h, bright, 1.96, 0.44, 0.050)
			for sx in [-0.115, 0.115]:
				h.add_child(_rod(Vector3(sx, 1.95, 0), Vector3(sx, 2.12, 0), 0.024, 0.022, steel, 8))
				h.add_child(_spike(Vector3(sx, 2.11, 0), Vector3(-signf(sx) * 0.25, 1.0, 0), 0.22, 0.032, bright, 8))
		"lance":
			_polearm_shaft(h, 2.25, m, 0.038)
			h.add_child(_cyl(0.135, 0.050, 0.20, steel, Vector3(0, 1.62, 0), Vector3.ZERO, 14))
			_leaf_blade(h, bright, 2.28, 0.34, 0.050)
			h.add_child(_box(Vector3(0.17, 0.14, 0.010), _mat_kind(Color(0.62, 0.18, 0.12), 0.0, 0.85, 0.0, "cloth"), Vector3(0.10, 2.34, 0), Vector3(0.0, 0.0, -0.18)))
			h.add_child(_torus(0.036, 0.052, m["brass"], Vector3(0, 1.72, 0), Vector3.ZERO, 12, 6))
		"partisan":
			_polearm_shaft(h, 1.95, m)
			_leaf_blade(h, bright, 1.98, 0.48, 0.070)
			for sx in [-1.0, 1.0]:
				h.add_child(_spike(Vector3(float(sx) * 0.05, 1.99, 0), Vector3(float(sx) * 0.92, 0.40, 0), 0.19, 0.038, bright, 4))
		"ranseur":
			_polearm_shaft(h, 1.95, m)
			_leaf_blade(h, bright, 1.99, 0.42, 0.050)
			for sx in [-1.0, 1.0]:
				h.add_child(_spike(Vector3(float(sx) * 0.05, 1.94, 0), Vector3(float(sx) * 0.78, 0.62, 0), 0.26, 0.034, bright))
		"spetum":
			_polearm_shaft(h, 1.95, m)
			_leaf_blade(h, bright, 1.99, 0.34, 0.045)
			for sx in [-1.0, 1.0]:
				h.add_child(_spike(Vector3(float(sx) * 0.04, 1.88, 0), Vector3(float(sx) * 0.47, 0.88, 0), 0.36, 0.038, bright, 4))
		"glaive":
			_polearm_shaft(h, 1.90, m)
			h.add_child(_box(Vector3(0.105, 0.20, 0.032), steel, Vector3(0.055, 2.02, 0), Vector3(0.0, 0.0, -0.12)))
			h.add_child(_box(Vector3(0.095, 0.20, 0.030), steel, Vector3(0.090, 2.19, 0), Vector3(0.0, 0.0, -0.26)))
			h.add_child(_box(Vector3(0.018, 0.39, 0.034), bright, Vector3(0.142, 2.10, 0), Vector3(0.0, 0.0, -0.19)))
			h.add_child(_spike(Vector3(0.115, 2.27, 0), Vector3(0.38, 0.92, 0), 0.18, 0.045, bright, 4))
		"halberd":
			_polearm_shaft(h, 2.05, m)
			_leaf_blade(h, bright, 2.09, 0.30, 0.042)
			h.add_child(_box(Vector3(0.30, 0.36, 0.032), steel, Vector3(-0.17, 2.04, 0)))
			h.add_child(_box(Vector3(0.022, 0.36, 0.036), bright, Vector3(-0.322, 2.04, 0)))
			h.add_child(_spike(Vector3(-0.31, 2.21, 0), Vector3(-0.16, 0.99, 0), 0.15, 0.036, bright, 4))
			h.add_child(_spike(Vector3(0.03, 2.02, 0), Vector3(0.92, 0.38, 0), 0.17, 0.030, steel))
		"bardiche":
			_polearm_shaft(h, 2.00, m)
			h.add_child(_box(Vector3(0.40, 0.56, 0.034), steel, Vector3(-0.20, 2.02, 0)))
			h.add_child(_box(Vector3(0.024, 0.56, 0.038), bright, Vector3(-0.40, 2.02, 0)))
			h.add_child(_box(Vector3(0.10, 0.045, 0.04), steel, Vector3(-0.06, 1.76, 0)))
			h.add_child(_box(Vector3(0.10, 0.045, 0.04), steel, Vector3(-0.06, 2.28, 0)))
			h.add_child(_spike(Vector3(-0.38, 2.29, 0), Vector3(-0.20, 0.98, 0), 0.16, 0.038, bright, 4))
		"voulge":
			_polearm_shaft(h, 1.95, m)
			h.add_child(_box(Vector3(0.30, 0.40, 0.036), steel, Vector3(-0.14, 2.10, 0), Vector3(0.0, 0.0, -0.16)))
			h.add_child(_box(Vector3(0.024, 0.41, 0.040), bright, Vector3(-0.285, 2.12, 0), Vector3(0.0, 0.0, -0.16)))
			h.add_child(_spike(Vector3(0.0, 2.15, 0), Vector3(0.10, 0.99, 0), 0.22, 0.042, bright, 4))
		"fauchard":
			_polearm_shaft(h, 1.90, m)
			var pts_f: Array = [Vector3(0.0, 1.98, 0), Vector3(-0.13, 1.99, 0), Vector3(-0.235, 2.08, 0), Vector3(-0.24, 2.20, 0), Vector3(-0.16, 2.28, 0)]
			for i in range(pts_f.size() - 1):
				h.add_child(_rod(pts_f[i], pts_f[i + 1], 0.034 - 0.004 * float(i), 0.030 - 0.004 * float(i), steel, 8))
			h.add_child(_spike(Vector3(-0.165, 2.28, 0), Vector3(0.75, 0.66, 0), 0.15, 0.030, bright, 4))
			h.add_child(_box(Vector3(0.10, 0.035, 0.035), bright, Vector3(-0.05, 1.99, 0)))
		"guisarme":
			_polearm_shaft(h, 1.92, m)
			var pts_g: Array = [Vector3(0.0, 1.95, 0), Vector3(-0.12, 1.99, 0), Vector3(-0.22, 2.10, 0), Vector3(-0.21, 2.23, 0), Vector3(-0.13, 2.29, 0)]
			for i in range(pts_g.size() - 1):
				h.add_child(_rod(pts_g[i], pts_g[i + 1], 0.032 - 0.004 * float(i), 0.028 - 0.004 * float(i), steel, 8))
			h.add_child(_spike(Vector3(-0.13, 2.29, 0), Vector3(0.55, -0.84, 0), 0.15, 0.028, bright, 4))
			h.add_child(_spike(Vector3(0.0, 1.97, 0), Vector3(0.8, 0.6, 0), 0.16, 0.030, steel))
		"bill-guisarme":
			_polearm_shaft(h, 2.02, m)
			_leaf_blade(h, bright, 2.07, 0.34, 0.044)
			var pts_b: Array = [Vector3(0.0, 1.99, 0), Vector3(-0.15, 2.02, 0), Vector3(-0.26, 2.13, 0), Vector3(-0.23, 2.25, 0), Vector3(-0.15, 2.30, 0)]
			for i in range(pts_b.size() - 1):
				h.add_child(_rod(pts_b[i], pts_b[i + 1], 0.034 - 0.004 * float(i), 0.030 - 0.004 * float(i), steel, 8))
			h.add_child(_spike(Vector3(-0.15, 2.30, 0), Vector3(0.6, -0.8, 0), 0.15, 0.030, bright, 4))
			h.add_child(_spike(Vector3(0.03, 2.0, 0), Vector3(0.9, 0.3, 0), 0.15, 0.028, steel))
		"lucern hammer":
			_polearm_shaft(h, 2.00, m)
			h.add_child(_box(Vector3(0.25, 0.15, 0.13), steel, Vector3(0, 2.05, 0)))
			h.add_child(_box(Vector3(0.27, 0.035, 0.14), bright, Vector3(0, 2.05, 0)))
			h.add_child(_spike(Vector3(0, 2.10, 0), Vector3.UP, 0.24, 0.032, bright))
			for sx in [-1.0, 1.0]:
				h.add_child(_spike(Vector3(float(sx) * 0.055, 2.10, 0), Vector3(float(sx) * 0.36, 0.93, 0), 0.21, 0.028, bright))
		"bec de corbin":
			_polearm_shaft(h, 2.00, m)
			h.add_child(_box(Vector3(0.15, 0.15, 0.12), steel, Vector3(0.035, 2.05, 0)))
			h.add_child(_rod(Vector3(-0.035, 2.06, 0), Vector3(-0.21, 2.04, 0), 0.040, 0.030, steel, 8))
			h.add_child(_spike(Vector3(-0.20, 2.04, 0), Vector3(-0.94, -0.34, 0), 0.18, 0.030, bright))
			h.add_child(_spike(Vector3(0, 2.10, 0), Vector3.UP, 0.20, 0.032, bright))
		"dwarvish mattock":
			_polearm_shaft(h, 1.88, m, 0.038)
			h.add_child(_box(Vector3(0.15, 0.15, 0.10), steel, Vector3(0, 1.96, 0)))
			for sx in [-1.0, 1.0]:
				var pick := _spike(Vector3(float(sx) * 0.06, 1.96, 0), Vector3(float(sx), 0.10, 0), 0.38, 0.072, bright, 4)
				pick.scale.z = 0.50
				h.add_child(pick)
				h.add_child(_box(Vector3(0.18, 0.12, 0.045), steel, Vector3(float(sx) * 0.14, 1.96, 0)))
			h.add_child(_torus(0.036, 0.052, m["iron"], Vector3(0, 1.90, 0), Vector3.ZERO, 12, 6))
		"pick-axe":
			_polearm_shaft(h, 1.55, m, 0.032)
			h.add_child(_box(Vector3(0.12, 0.13, 0.10), steel, Vector3(0, 1.61, 0)))
			var pk := _spike(Vector3(-0.05, 1.61, 0), Vector3(-0.96, 0.28, 0), 0.38, 0.065, bright, 4)
			pk.scale.z = 0.55
			h.add_child(pk)
			h.add_child(_box(Vector3(0.17, 0.14, 0.045), steel, Vector3(0.13, 1.61, 0)))
			h.add_child(_box(Vector3(0.024, 0.14, 0.050), bright, Vector3(0.21, 1.61, 0)))
		_:
			_polearm_shaft(h, 1.95, m)
			_leaf_blade(h, bright, 1.99, 0.42, 0.052)
	return h


# ------------------------------------------------------------------ comestibles

## '%' food: one model per food the player can see (NetHack's name for the
## item, never its hidden identity). The slime mold is a wet green mound, a
## corpse is a carcass with a rib cage and a leg bone, fruit / bread / rations
## / pies / tins all have their own shape and colours.
static func _make_food(n: String, _d: String, _color: String) -> Node3D:
	var h := Node3D.new()
	var meat := _mat_kind(Color(0.58, 0.22, 0.18), 0.0, 0.6, 0.0, "food")
	var meat_d := _mat_kind(Color(0.42, 0.14, 0.12), 0.0, 0.7, 0.0, "food")
	var bone := _mat_kind(Color(0.9, 0.86, 0.74), 0.0, 0.45, 0.0, "grain")
	var leaf_g := _mat_kind(Color(0.22, 0.45, 0.16), 0.0, 0.65, 0.0, "grain")
	var brown := _mat_kind(Color(0.48, 0.3, 0.16), 0.0, 0.8, 0.0, "wood")
	if n.find("corpse") >= 0:
		# carcass: meat slab, rib cage arching over it, a leg bone and a haunch
		var body := _sphere(0.5, meat, Vector3(0, 0.14, 0), 12, 6)
		body.scale = Vector3(1.5, 0.42, 0.8)
		h.add_child(body)
		var slab := _sphere(0.5, meat_d, Vector3(0.1, 0.1, 0.08), 10, 5)
		slab.scale = Vector3(1.2, 0.3, 0.6)
		h.add_child(slab)
		for i in 4:
			var rib := _torus(0.16, 0.21, bone, Vector3(-0.28 + float(i) * 0.18, 0.24, 0.0), Vector3(0.0, 0.0, PI * 0.5), 12, 6)
			rib.scale = Vector3(1.0, 0.5, 0.72)
			h.add_child(rib)
		h.add_child(_cyl(0.035, 0.045, 0.7, bone, Vector3(0.42, 0.28, 0.02), Vector3(0.0, 0.4, 1.1), 8))
		h.add_child(_sphere(0.07, bone, Vector3(0.68, 0.5, 0.1), 8, 4))
		return h
	if n.find("slime mold") >= 0:
		# slime mold: wet green mound with darker spots, glossy and softly glowing
		var slime := StandardMaterial3D.new()
		slime.albedo_color = Color(0.42, 0.62, 0.18, 0.94)
		slime.roughness = 0.12
		slime.albedo_texture = _tex_tex("food")
		slime.uv1_triplanar = true
		slime.uv1_scale = Vector3(2.0, 2.0, 2.0)
		slime.emission_enabled = true
		slime.emission = Color(0.3, 0.5, 0.12)
		slime.emission_energy_multiplier = 0.12
		var dome := _sphere(0.36, slime, Vector3(0, 0.14, 0), 14, 7)
		dome.scale = Vector3(1.25, 0.55, 1.0)
		h.add_child(dome)
		h.add_child(_sphere(0.15, slime, Vector3(0.28, 0.12, 0.12), 10, 5))
		h.add_child(_sphere(0.11, slime, Vector3(-0.3, 0.09, -0.1), 10, 5))
		var spot := _mat_kind(Color(0.2, 0.34, 0.08), 0.0, 0.2, 0.0, "food")
		for sp in [Vector3(0.1, 0.3, 0.12), Vector3(-0.14, 0.27, -0.06), Vector3(0.24, 0.2, 0.02), Vector3(-0.04, 0.25, -0.2)]:
			var sm := _sphere(0.055, spot, sp, 8, 4)
			sm.scale = Vector3(1.0, 0.35, 1.0)
			h.add_child(sm)
		return h
	if n.find("glob of") >= 0:
		# pudding glob: glossy blob in the pudding's colour (gray, brown, green, black)
		var gcol := Color(0.55, 0.55, 0.55)
		if n.find("brown") >= 0:
			gcol = Color(0.45, 0.3, 0.16)
		elif n.find("green") >= 0:
			gcol = Color(0.3, 0.6, 0.2)
		elif n.find("black") >= 0:
			gcol = Color(0.1, 0.1, 0.12)
		var gm := _mat_kind(gcol, 0.0, 0.1, 0.0, "food")
		var gd := _sphere(0.34, gm, Vector3(0, 0.13, 0), 14, 7)
		gd.scale = Vector3(1.15, 0.62, 1.0)
		h.add_child(gd)
		h.add_child(_sphere(0.12, gm, Vector3(0.3, 0.07, 0.18), 8, 4))
		h.add_child(_sphere(0.1, gm, Vector3(-0.3, 0.06, -0.06), 8, 4))
		return h
	if n.find("tripe") >= 0:
		# tripe ration: folded pale-brown stomach slab with ridges
		var tm := _mat_kind(Color(0.72, 0.6, 0.48), 0.0, 0.55, 0.0, "food")
		var td := _mat_kind(Color(0.56, 0.42, 0.3), 0.0, 0.6, 0.0, "food")
		h.add_child(_box(Vector3(0.86, 0.07, 0.5), tm, Vector3(0, 0.035, 0)))
		for i in 5:
			h.add_child(_box(Vector3(0.08, 0.07, 0.5), td, Vector3(-0.32 + float(i) * 0.16, 0.085, 0.0)))
		h.add_child(_box(Vector3(0.5, 0.12, 0.34), tm, Vector3(0.12, 0.16, 0.02), Vector3(0.0, 0.18, 0.0)))
		return h
	if n.find("egg") >= 0:
		var em := _mat_kind(Color(0.95, 0.92, 0.84), 0.0, 0.35, 0.0, "grain")
		var egg := _sphere(0.22, em, Vector3(0, 0.26, 0), 14, 8)
		egg.scale = Vector3(0.82, 1.15, 0.82)
		h.add_child(egg)
		return h
	if n.find("meatball") >= 0:
		var mb := _sphere(0.2, meat_d, Vector3(0, 0.2, 0), 12, 6)
		mb.scale = Vector3(1.1, 0.9, 1.0)
		h.add_child(mb)
		return h
	if n.find("meat stick") >= 0:
		h.add_child(_cyl(0.022, 0.022, 0.8, bone, Vector3(0, 0.2, 0), Vector3(0.0, 0.0, PI * 0.5 - 0.25), 8))
		for i in 3:
			h.add_child(_sphere(0.11, meat_d, Vector3(-0.22 + float(i) * 0.2, 0.25 + float(i) * 0.04, 0.0), 10, 5))
		return h
	if n.find("huge chunk") >= 0:
		# huge chunk of meat: a big raw roast with a bone
		var hm := _sphere(0.5, meat, Vector3(0, 0.36, 0), 14, 8)
		hm.scale = Vector3(1.5, 1.05, 1.2)
		h.add_child(hm)
		h.add_child(_sphere(0.24, meat_d, Vector3(0.35, 0.22, 0.1), 10, 5))
		h.add_child(_cyl(0.05, 0.06, 0.5, bone, Vector3(-0.6, 0.32, 0.0), Vector3(0.0, 0.0, 1.05), 8))
		return h
	if n.find("kelp") >= 0 or n.find("eucalyptus") >= 0 or n.find("wolfsbane") >= 0:
		# kelp frond / eucalyptus leaf / sprig of wolfsbane: green leaves on a stem
		var lm := _mat_kind(Color(0.16, 0.36, 0.14) if n.find("kelp") >= 0 else Color(0.28, 0.5, 0.2), 0.0, 0.5, 0.0, "grain")
		h.add_child(_cyl(0.018, 0.024, 0.5, _mat_kind(Color(0.3, 0.4, 0.16), 0.0, 0.7, 0.0, "grain"), Vector3(0, 0.08, 0), Vector3(0.0, 0.0, PI * 0.5), 6))
		for i in 4:
			var lf := _sphere(0.24, lm, Vector3(-0.28 + float(i) * 0.18, 0.3 - float(i % 2) * 0.14, 0.04 * float(i % 2)), 8, 4)
			lf.scale = Vector3(0.9 if n.find("kelp") >= 0 else 0.62, 0.09, 0.42 if n.find("eucalyptus") >= 0 else 0.3)
			lf.rotation = Vector3(0.25 - 0.5 * float(i % 2), 0.4 * float(i) - 0.6, 0.5 * float(i % 2) - 0.25)
			h.add_child(lf)
		if n.find("wolfsbane") >= 0:
			for i in 3:
				h.add_child(_sphere(0.035, _mat_kind(Color(0.85, 0.78, 0.3), 0.0, 0.5, 0.0, "food"), Vector3(-0.16 + float(i) * 0.16, 0.46, 0.0), 6, 3))
		return h
	if n.find("apple") >= 0:
		var apple := _sphere(0.24, _mat_kind(Color(0.72, 0.1, 0.1), 0.0, 0.28, 0.0, "grain"), Vector3(0, 0.23, 0), 14, 8)
		apple.scale = Vector3(1.0, 0.9, 1.0)
		h.add_child(apple)
		h.add_child(_cyl(0.018, 0.024, 0.14, brown, Vector3(0.02, 0.47, 0.0), Vector3(0.0, 0.0, -0.2), 6))
		var al := _sphere(0.1, leaf_g, Vector3(0.12, 0.5, 0.0), 8, 4)
		al.scale = Vector3(1.1, 0.14, 0.55)
		al.rotation = Vector3(0.0, 0.4, 0.4)
		h.add_child(al)
		return h
	if n.find("orange") >= 0:
		h.add_child(_sphere(0.24, _mat_kind(Color(0.88, 0.48, 0.1), 0.0, 0.55, 0.0, "food"), Vector3(0, 0.23, 0), 14, 8))
		h.add_child(_cyl(0.03, 0.04, 0.05, leaf_g, Vector3(0, 0.48, 0), Vector3.ZERO, 8))
		h.add_child(_cyl(0.012, 0.018, 0.08, brown, Vector3(0, 0.5, 0), Vector3.ZERO, 6))
		return h
	if n.find("pear") >= 0:
		var pm := _mat_kind(Color(0.72, 0.74, 0.26), 0.0, 0.5, 0.0, "grain")
		h.add_child(_sphere(0.22, pm, Vector3(0, 0.2, 0), 12, 7))
		h.add_child(_sphere(0.14, pm, Vector3(0, 0.43, 0), 12, 6))
		h.add_child(_cyl(0.014, 0.02, 0.12, brown, Vector3(0.01, 0.58, 0.0), Vector3(0.0, 0.0, -0.15), 6))
		return h
	if n.find("melon") >= 0:
		var mm := _mat_kind(Color(0.28, 0.55, 0.18), 0.0, 0.45, 0.0, "grain")
		h.add_child(_sphere(0.36, mm, Vector3(0, 0.3, 0), 16, 9))
		for i in 5:
			var a: float = float(i) * PI / 5.0
			h.add_child(_torus(0.352, 0.37, _mat_kind(Color(0.12, 0.3, 0.08), 0.0, 0.5, 0.0, "grain"), Vector3(0, 0.3, 0), Vector3(PI * 0.5, a, 0.0), 18, 4))
		h.add_child(_cyl(0.02, 0.03, 0.12, brown, Vector3(0, 0.68, 0), Vector3.ZERO, 6))
		return h
	if n.find("banana") >= 0:
		var bm := _mat_kind(Color(0.92, 0.8, 0.18), 0.0, 0.45, 0.0, "grain")
		for i in 4:
			var seg := _sphere(0.16, bm, Vector3(-0.26 + float(i) * 0.17, 0.1 + sin(float(i) * 0.8) * 0.1, 0.04 * float(i) - 0.06), 10, 5)
			seg.scale = Vector3(1.35, 0.85, 0.85)
			seg.rotation = Vector3(0.0, 0.0, 0.55 - float(i) * 0.38)
			h.add_child(seg)
		h.add_child(_sphere(0.05, brown, Vector3(0.42, 0.32, 0.08), 6, 3))
		h.add_child(_sphere(0.04, brown, Vector3(-0.42, 0.1, -0.1), 6, 3))
		return h
	if n.find("carrot") >= 0:
		var cm := _mat_kind(Color(0.9, 0.42, 0.08), 0.0, 0.5, 0.0, "grain")
		h.add_child(_cyl(0.03, 0.16, 0.72, cm, Vector3(-0.06, 0.14, 0), Vector3(0.0, 0.0, PI * 0.5 + 0.22), 12))
		for i in 4:
			var cf := _sphere(0.12, leaf_g, Vector3(0.34 + 0.03 * float(i), 0.32 + 0.02 * float(i), -0.07 + 0.05 * float(i)), 6, 3)
			cf.scale = Vector3(1.4, 0.16, 0.32)
			cf.rotation = Vector3(0.3 * float(i) - 0.4, 0.7 * float(i) - 1.0, -0.6 + 0.25 * float(i))
			h.add_child(cf)
		return h
	if n.find("garlic") >= 0:
		var gm2 := _mat_kind(Color(0.93, 0.9, 0.82), 0.0, 0.5, 0.0, "grain")
		var bulb := _sphere(0.22, gm2, Vector3(0, 0.2, 0), 12, 7)
		bulb.scale = Vector3(1.0, 0.95, 1.0)
		h.add_child(bulb)
		h.add_child(_cyl(0.02, 0.05, 0.12, _mat_kind(Color(0.8, 0.74, 0.6), 0.0, 0.6, 0.0, "grain"), Vector3(0, 0.42, 0), Vector3.ZERO, 8))
		for i in 3:
			var cl := _sphere(0.09, _mat_kind(Color(0.86, 0.82, 0.72), 0.0, 0.55, 0.0, "grain"), Vector3(-0.1 + 0.1 * float(i), 0.08, 0.16 - 0.08 * absf(float(i) - 1.0)), 8, 4)
			cl.scale = Vector3(0.9, 1.0, 0.9)
			h.add_child(cl)
		return h
	if n.find("strawberry") >= 0:
		var sbm := _mat_kind(Color(0.78, 0.1, 0.12), 0.0, 0.35, 0.0, "food")
		h.add_child(_cyl(0.05, 0.2, 0.32, sbm, Vector3(0, 0.2, 0), Vector3(PI, 0.0, 0.0), 12))
		h.add_child(_sphere(0.06, sbm, Vector3(0, 0.04, 0), 8, 4))
		for i in 5:
			var a2: float = float(i) * TAU / 5.0
			var cap := _sphere(0.09, leaf_g, Vector3(cos(a2) * 0.13, 0.35, sin(a2) * 0.13), 6, 3)
			cap.scale = Vector3(1.0, 0.16, 0.5)
			cap.rotation = Vector3(0.0, -a2, 0.35)
			h.add_child(cap)
		return h
	if n.find("royal jelly") >= 0:
		var rj := StandardMaterial3D.new()
		rj.albedo_color = Color(0.95, 0.8, 0.3, 0.95)
		rj.roughness = 0.1
		rj.emission_enabled = true
		rj.emission = Color(0.8, 0.62, 0.15)
		rj.emission_energy_multiplier = 0.2
		var rjd := _sphere(0.3, rj, Vector3(0, 0.11, 0), 14, 7)
		rjd.scale = Vector3(1.15, 0.5, 1.0)
		h.add_child(rjd)
		return h
	if n.find("cream pie") >= 0:
		h.add_child(_cyl(0.34, 0.32, 0.07, _mat_kind(Color(0.78, 0.6, 0.32), 0.0, 0.7, 0.0, "food"), Vector3(0, 0.07, 0), Vector3.ZERO, 18))
		var cream := _sphere(0.29, _mat_kind(Color(0.96, 0.94, 0.88), 0.0, 0.4, 0.0, "food"), Vector3(0, 0.15, 0), 16, 7)
		cream.scale = Vector3(1.0, 0.42, 1.0)
		h.add_child(cream)
		h.add_child(_sphere(0.055, _mat_kind(Color(0.75, 0.08, 0.1), 0.0, 0.25, 0.0, "grain"), Vector3(0.02, 0.31, 0.0), 8, 4))
		return h
	if n.find("candy bar") >= 0:
		h.add_child(_box(Vector3(0.62, 0.16, 0.28), _mat_kind(Color(0.32, 0.18, 0.1), 0.0, 0.5, 0.0, "food"), Vector3(0, 0.08, 0)))
		h.add_child(_box(Vector3(0.26, 0.175, 0.3), _mat_kind(Color(0.85, 0.82, 0.7), 0.0, 0.7, 0.0, "grain"), Vector3(0.02, 0.08, 0)))
		return h
	if n.find("fortune cookie") >= 0:
		var fc := _mat_kind(Color(0.85, 0.64, 0.3), 0.0, 0.6, 0.0, "food")
		var c1 := _torus(0.14, 0.22, fc, Vector3(-0.08, 0.14, 0.0), Vector3(0.3, 0.2, 0.2), 14, 6)
		c1.scale = Vector3(1.0, 0.55, 1.0)
		h.add_child(c1)
		var c2 := _torus(0.14, 0.22, fc, Vector3(0.08, 0.14, 0.0), Vector3(-0.3, -0.2, -0.2), 14, 6)
		c2.scale = Vector3(1.0, 0.55, 1.0)
		h.add_child(c2)
		h.add_child(_box(Vector3(0.34, 0.012, 0.07), _mat_kind(Color(0.95, 0.93, 0.86), 0.0, 0.8, 0.0, ""), Vector3(0.02, 0.26, 0.02), Vector3(0.0, 0.4, 0.15)))
		return h
	if n.find("pancake") >= 0:
		var pk := _mat_kind(Color(0.82, 0.6, 0.28), 0.0, 0.55, 0.0, "food")
		for i in 3:
			h.add_child(_cyl(0.32 - 0.01 * float(i), 0.3 - 0.01 * float(i), 0.055, pk, Vector3(0.01 * float(i) - 0.01, 0.035 + 0.06 * float(i), 0.0), Vector3(0.0, 0.3 * float(i), 0.0), 16))
		h.add_child(_box(Vector3(0.12, 0.035, 0.12), _mat_kind(Color(0.98, 0.9, 0.5), 0.0, 0.4, 0.0, "grain"), Vector3(0.02, 0.2, 0.0), Vector3(0.0, 0.4, 0.1)))
		return h
	if n.find("lembas") >= 0:
		h.add_child(_box(Vector3(0.5, 0.075, 0.5), _mat_kind(Color(0.93, 0.9, 0.8), 0.0, 0.65, 0.0, "food"), Vector3(0, 0.04, 0), Vector3(0.0, 0.25, 0.0)))
		h.add_child(_box(Vector3(0.36, 0.08, 0.05), _mat_kind(Color(0.82, 0.72, 0.45), 0.0, 0.65, 0.0, "food"), Vector3(0, 0.045, 0.0), Vector3(0.0, 0.25, 0.0)))
		h.add_child(_box(Vector3(0.05, 0.08, 0.36), _mat_kind(Color(0.82, 0.72, 0.45), 0.0, 0.65, 0.0, "food"), Vector3(0, 0.045, 0.0), Vector3(0.0, 0.25, 0.0)))
		return h
	if n.find("cram") >= 0:
		var cw := _mat_kind(Color(0.78, 0.72, 0.55), 0.0, 0.8, 0.0, "cloth")
		h.add_child(_box(Vector3(0.5, 0.3, 0.3), _mat_kind(Color(0.5, 0.34, 0.18), 0.0, 0.7, 0.0, "food"), Vector3(0, 0.15, 0), Vector3(0.0, 0.2, 0.0)))
		h.add_child(_box(Vector3(0.06, 0.31, 0.31), cw, Vector3(-0.1, 0.15, 0.01), Vector3(0.0, 0.2, 0.0)))
		h.add_child(_box(Vector3(0.06, 0.31, 0.31), cw, Vector3(0.12, 0.15, -0.01), Vector3(0.0, 0.2, 0.0)))
		return h
	if n.find("food ration") >= 0:
		# food ration: a cloth-wrapped packet tied with a cord, a crust showing
		var cord := _mat_kind(Color(0.42, 0.3, 0.18), 0.0, 0.8, 0.0, "grain")
		h.add_child(_box(Vector3(0.56, 0.3, 0.4), _mat_kind(Color(0.62, 0.5, 0.32), 0.0, 0.8, 0.0, "cloth"), Vector3(0, 0.15, 0), Vector3(0.0, 0.15, 0.0)))
		h.add_child(_box(Vector3(0.06, 0.31, 0.42), cord, Vector3(0.02, 0.15, 0.01), Vector3(0.0, 0.15, 0.0)))
		h.add_child(_box(Vector3(0.07, 0.31, 0.42), cord, Vector3(-0.05, 0.15, 0.01), Vector3(0.0, 0.15, 0.0)))
		var crust := _sphere(0.11, _mat_kind(Color(0.78, 0.58, 0.3), 0.0, 0.6, 0.0, "food"), Vector3(0.26, 0.24, 0.04), 8, 4)
		crust.scale = Vector3(0.9, 0.7, 0.9)
		h.add_child(crust)
		return h
	if n.find("k-ration") >= 0 or n.find("c-ration") >= 0:
		# field rations: olive-drab package with a paper label band
		var band := _mat_kind(Color(0.86, 0.82, 0.68), 0.0, 0.8, 0.0, "cloth")
		if n.find("c-ration") >= 0:
			h.add_child(_cyl(0.2, 0.2, 0.34, _mat_kind(Color(0.4, 0.44, 0.26), 0.6, 0.42, 0.0, "metal"), Vector3(0, 0.17, 0), Vector3.ZERO, 16))
			h.add_child(_cyl(0.205, 0.205, 0.12, band, Vector3(0, 0.17, 0), Vector3.ZERO, 16))
		else:
			h.add_child(_box(Vector3(0.5, 0.3, 0.32), _mat_kind(Color(0.36, 0.4, 0.24), 0.42, 0.45, 0.0, "grain"), Vector3(0, 0.15, 0), Vector3(0.0, 0.12, 0.0)))
			h.add_child(_box(Vector3(0.3, 0.31, 0.33), band, Vector3(0.0, 0.15, 0.0), Vector3(0.0, 0.12, 0.0)))
		return h
	if n.find("tin") >= 0:
		return _make_tin()
	return _make_food_fallback(n)


## Fallback for a food name none of the models above knows: a small loaf.
static func _make_food_fallback(_n: String) -> Node3D:
	var h := Node3D.new()
	var bread := _mat_kind(Color(0.72, 0.52, 0.28), 0.0, 0.7, 0.0, "food")
	var loaf := _sphere(0.3, bread, Vector3(0, 0.15, 0), 10, 6)
	loaf.scale = Vector3(1.3, 0.62, 0.8)
	h.add_child(loaf)
	return h


# ------------------------------------------------------------------ potions

## '!' potion: a glass bottle with cork and a liquid in the potion's NetHack
## colour. The colour comes from the appearance word ("white potion",
## "ruby potion", "sky blue potion", ...) / NetHack's colour code, never from
## the potion's hidden type, so all potions described alike look alike.
static func _make_potion(n: String, d: String, color: String) -> Node3D:
	var h := Node3D.new()
	var liquid_col: Color = _appearance_color(d, n, color, POTION_WORDS, Color(0.2, 0.72, 0.78))
	var clearish: bool = d == "clear" or (d == "" and n.find("water") >= 0)
	var glass := _glass_mat(Color(0.80, 0.90, 0.96, 0.30))
	# body, shoulder, neck, lip, cork (total height about 0.24, fitted to 0.20 m)
	h.add_child(_cyl(0.050, 0.054, 0.115, glass, Vector3(0, 0.075, 0), Vector3.ZERO, 14))
	h.add_child(_cyl(0.022, 0.050, 0.035, glass, Vector3(0, 0.150, 0), Vector3.ZERO, 14))
	h.add_child(_cyl(0.020, 0.022, 0.040, glass, Vector3(0, 0.186, 0), Vector3.ZERO, 10))
	h.add_child(_cyl(0.026, 0.026, 0.012, glass, Vector3(0, 0.208, 0), Vector3.ZERO, 10))
	h.add_child(_cyl(0.017, 0.015, 0.030, _mat(Color(0.52, 0.36, 0.2), 0.0, 0.9), Vector3(0, 0.224, 0), Vector3.ZERO, 10))
	# the liquid fills the body and reaches a little into the shoulder
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(liquid_col.r, liquid_col.g, liquid_col.b, 0.42 if clearish else 1.0)
	lm.roughness = 0.08
	lm.metallic = 0.0
	lm.emission_enabled = true
	lm.emission = liquid_col
	lm.emission_energy_multiplier = 0.16
	if clearish:
		lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	h.add_child(_cyl(0.044, 0.048, 0.085, lm, Vector3(0, 0.062, 0), Vector3.ZERO, 14))
	h.add_child(_cyl(0.030, 0.044, 0.022, lm, Vector3(0, 0.1155, 0), Vector3.ZERO, 14))
	# a few bubbles for the "bubbly", "fizzy" and "effervescent" potions
	if d == "bubbly" or d == "fizzy" or d == "effervescent":
		var bub := _mat(liquid_col.lightened(0.5), 0.0, 0.1, 0.4)
		for bp in [Vector3(0.012, 0.108, 0.012), Vector3(-0.016, 0.117, -0.006), Vector3(0.004, 0.124, -0.014)]:
			h.add_child(_sphere(0.006, bub, bp, 6, 3))
	return h


# ------------------------------------------------------------------ scrolls

## '?' scroll: one scroll model for every label; the ribbon colour is fixed per
## label text ("ZELGO MER" always gets the same ribbon).
static func _make_scroll(_n: String, d: String, size: float) -> Node3D:
	var rib: Color = SCROLL_RIBBONS[_hash(d) % SCROLL_RIBBONS.size()] if d != "" else Color(0.62, 0.16, 0.13)
	var v := _from_scene("q_Scroll.glb", size)
	if v != null:
		_tint_surface_material(v, "DarkRed", rib)
		return v
	var h := Node3D.new()
	var paper := _mat(Color(0.84, 0.78, 0.62), 0.0, 0.9)
	h.add_child(_cyl(0.032, 0.032, size * 0.86, paper, Vector3(0, 0.036, 0), Vector3(0, 0, PI * 0.5), 12))
	h.add_child(_torus(0.034, 0.044, _mat(rib, 0.05, 0.6), Vector3(0.02, 0.036, 0), Vector3(0, PI * 0.5, 0), 12, 6))
	return h


# ------------------------------------------------------------------ wands

## '/' wand: shaft in the wand's NetHack colour, material (wood, metal or
## crystal) and the shape word of its description. Built standing (+Y), the
## caller lays it flat on the floor.
static func _make_wand(_n: String, d: String, color: String) -> Node3D:
	var h := Node3D.new()
	var look := d
	var metal := false
	var glass := false
	for k in WAND_METALS:
		if look.find(str(k)) >= 0:
			metal = true
	for k in WAND_GLASS:
		if look.find(str(k)) >= 0:
			glass = true
	var col: Color = _clr(color, Color(0.66, 0.68, 0.72) if metal or glass else Color(0.45, 0.30, 0.17))
	var m: StandardMaterial3D
	if glass:
		m = _glass_mat(Color(col.r, col.g, col.b, 0.78))
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.3
	elif metal:
		m = _mat(col, 0.88, 0.28)
	else:
		m = _mat(col, 0.05, 0.72)
	var length := 0.30
	if look.find("short") >= 0:
		length = 0.22
	elif look.find("long") >= 0:
		length = 0.38
	var segs := 6 if look.find("hexagonal") >= 0 else 10
	var r := 0.015
	var base_y := 0.02
	var top_y := base_y + length
	if look.find("curved") >= 0:
		h.add_child(_cyl(r, r, length * 0.52, m, Vector3(0, base_y + length * 0.26, 0), Vector3.ZERO, segs))
		h.add_child(_cyl(r, r, length * 0.52, m, Vector3(0.034, base_y + length * 0.71, 0), Vector3(0, 0, -0.55), segs))
		top_y = base_y + length * 0.64
	else:
		h.add_child(_cyl(r, r, length, m, Vector3(0, base_y + length * 0.5, 0), Vector3.ZERO, segs))
	if look.find("forked") >= 0:
		for sx in [-0.02, 0.02]:
			h.add_child(_cyl(r * 0.7, r * 0.7, 0.06, m, Vector3(sx, top_y + 0.02, 0), Vector3(0, 0, 0.35 if sx > 0 else -0.35), 8))
	elif look.find("spiked") >= 0:
		var spike := _mat(Color(0.75, 0.77, 0.82), 0.85, 0.3)
		for k in 3:
			var ang := float(k) * PI * 0.66
			h.add_child(_cyl(0.0, 0.007, 0.045, spike, Vector3(cos(ang) * 0.026, top_y - 0.045, sin(ang) * 0.026), Vector3(sin(ang) * 0.9, 0, -cos(ang) * 0.9), 6))
	elif look.find("jeweled") >= 0:
		h.add_child(_sphere(0.02, _gem_mat(Color(0.85, 0.16, 0.3)), Vector3(0, top_y + 0.012, 0), 8, 4))
	else:
		h.add_child(_sphere(r * 1.35, m, Vector3(0, top_y + 0.004, 0), 10, 5))
	if look.find("runed") >= 0:
		var rune := _mat(col.lightened(0.45), 0.3, 0.4, 0.35)
		for k in 3:
			h.add_child(_cyl(r * 1.3, r * 1.3, 0.012, rune, Vector3(0, base_y + length * (0.34 + 0.16 * float(k)), 0), Vector3.ZERO, segs))
	# grip
	h.add_child(_cyl(r * 1.3, r * 1.3, 0.035, _mat(Color(0.2, 0.16, 0.12), 0.1, 0.8), Vector3(0, base_y + 0.035, 0), Vector3.ZERO, segs))
	return h


# ------------------------------------------------------------------ rings

## '=' ring: metal band + gem, chosen from the ring's stone description
## ("granite ring", "silver ring", ...) and its NetHack colour.
static func _make_ring(n: String, d: String, color: String) -> Node3D:
	var h := Node3D.new()
	var stone := d
	if stone == "":
		# identified name without a description ("ring of protection"): keep a
		# fitting metal / stone look from the name where it names one
		for k in ["silver", "clay", "wooden", "copper", "brass", "ivory", "opal", "gold", "iron", "ruby", "emerald", "sapphire", "diamond", "jade", "agate", "topaz", "pearl", "bronze"]:
			if n.find(k) >= 0:
				stone = k
				break
	var band_kind := "gold"
	for k in RING_BANDS.keys():
		if stone.find(str(k)) >= 0:
			band_kind = str(RING_BANDS[k])
			break
	var band_cols := {"gold": Color(0.88, 0.70, 0.26), "silver": Color(0.82, 0.84, 0.88),
		"iron": Color(0.52, 0.54, 0.58), "copper": Color(0.80, 0.48, 0.24),
		"wood": Color(0.45, 0.30, 0.16), "ivory": Color(0.90, 0.86, 0.76)}
	var band := _mat(band_cols.get(band_kind, Color(0.88, 0.70, 0.26)), 0.88, 0.26)
	h.add_child(_torus(0.036, 0.052, band, Vector3(0, 0.055, 0), Vector3(PI * 0.5, 0, 0), 18, 8))
	var gcol: Color = _clr(color, _word_color(stone, RING_STONES, Color(0.75, 0.2, 0.35)))
	h.add_child(_sphere(0.017, _gem_mat(gcol), Vector3(0, 0.103, 0.0), 8, 4))
	return h


# ------------------------------------------------------------------ amulets

## '"' amulet: chain loop + pendant in the shape its description names
## ("circular amulet", "oval amulet", "hexagonal amulet", ...). All normal
## amulets share NetHack's metal colour; the Amulet of Yendor is always
## described by name, so the real one and the plastic imitation look alike.
static func _make_amulet(_n: String, d: String, color: String) -> Node3D:
	var h := Node3D.new()
	var shape := d
	if shape == "":
		shape = "circular"
	if shape.find("yendor") >= 0:
		var gold := _mat(Color(0.95, 0.76, 0.26), 0.9, 0.22)
		h.add_child(_torus(0.044, 0.052, _mat(Color(0.72, 0.56, 0.2), 0.9, 0.3), Vector3(0, 0.085, 0), Vector3(PI * 0.5, 0, 0), 18, 8))
		h.add_child(_cyl(0.038, 0.038, 0.012, gold, Vector3(0, 0.042, 0), Vector3(PI * 0.5, 0, 0), 16))
		h.add_child(_sphere(0.016, _gem_mat(Color(0.85, 0.1, 0.14)), Vector3(0, 0.042, 0.010), 8, 4))
		return h
	var mcol: Color = _clr(color, Color(0.62, 0.66, 0.70))
	var m := _mat(mcol, 0.85, 0.3)
	h.add_child(_torus(0.044, 0.052, _mat(mcol.darkened(0.3), 0.85, 0.35), Vector3(0, 0.085, 0), Vector3(PI * 0.5, 0, 0), 18, 8))
	var py := 0.042
	match shape:
		"spherical":
			h.add_child(_sphere(0.024, m, Vector3(0, py, 0), 14, 7))
		"oval":
			var ov := _sphere(0.022, m, Vector3(0, py, 0), 14, 7)
			ov.scale = Vector3(0.85, 1.28, 0.7)
			h.add_child(ov)
		"triangular":
			h.add_child(_cyl(0.03, 0.03, 0.012, m, Vector3(0, py, 0), Vector3(PI * 0.5, 0, 0), 3))
		"pyramidal":
			h.add_child(_cyl(0.003, 0.031, 0.05, m, Vector3(0, py, 0), Vector3.ZERO, 4))
		"square":
			h.add_child(_box(Vector3(0.046, 0.046, 0.011), m, Vector3(0, py, 0)))
		"concave":
			h.add_child(_torus(0.016, 0.028, m, Vector3(0, py, 0), Vector3(PI * 0.5, 0, 0), 16, 8))
			h.add_child(_cyl(0.016, 0.016, 0.006, _mat(mcol.darkened(0.45), 0.85, 0.4), Vector3(0, py, 0), Vector3(PI * 0.5, 0, 0), 12))
		"hexagonal":
			h.add_child(_cyl(0.027, 0.027, 0.012, m, Vector3(0, py, 0), Vector3(PI * 0.5, 0, 0), 6))
		"octagonal":
			h.add_child(_cyl(0.026, 0.026, 0.012, m, Vector3(0, py, 0), Vector3(PI * 0.5, 0, 0), 8))
		_:
			h.add_child(_cyl(0.027, 0.027, 0.012, m, Vector3(0, py, 0), Vector3(PI * 0.5, 0, 0), 16))
	return h


# ------------------------------------------------------------------ gems

## '*' gem or stone: a faceted crystal in the gem colour word of the
## description ("white gem" = white, "red gem" = red, ...). Identified gems
## keep the look of their colour word, so worthless glass looks exactly like
## a real gem of the same colour; gray stones, rocks and flint are rounded
## lumps instead of cut gems.
static func _make_gem(n: String, d: String, color: String) -> Node3D:
	var h := Node3D.new()
	var is_stone: bool = n == "rock" or n.find("luckstone") >= 0 or n.find("loadstone") >= 0 \
		or n.find("touchstone") >= 0 or n.find("flint") >= 0 or d == "gray" or d == "grey" \
		or (d == "" and n.find("stone") >= 0 and n.find("gemstone") < 0)
	if is_stone:
		var base: Color = _clr(color, Color(0.52, 0.52, 0.54))
		if n == "loadstone":
			base = Color(0.27, 0.26, 0.30)
		elif n == "luckstone" or n == "touchstone":
			base = Color(0.68, 0.66, 0.60)
		var lump := _sphere(0.16, _mat(base, 0.05, 0.92), Vector3(0, 0.125, 0), 7, 4)
		lump.scale = Vector3(1.12, 0.86, 1.0)
		lump.rotation = Vector3(0.15, 0.5, 0.1)
		h.add_child(lump)
		return h
	var gc: Color = _clr(color, _word_color(d if d != "" else n, GEM_WORDS, Color(0.35, 0.8, 0.85)))
	var m := _gem_mat(gc)
	# hexagonal bipyramid: crown pyramid, girdle prism, pavilion pyramid
	h.add_child(_cyl(0.0, 0.028, 0.036, m, Vector3(0, 0.086, 0), Vector3.ZERO, 6))
	h.add_child(_cyl(0.028, 0.028, 0.022, m, Vector3(0, 0.057, 0), Vector3.ZERO, 6))
	h.add_child(_cyl(0.028, 0.0, 0.032, m, Vector3(0, 0.030, 0), Vector3.ZERO, 6))
	return h


# ------------------------------------------------------------------ tools

static func _make_tool(n: String, d: String, color: String) -> Node3D:
	if n.find("chest") >= 0 or n.find("box") >= 0:
		return _make_chest(n.find("box") >= 0 and n.find("chest") < 0)
	if n.find("sack") >= 0 or n.find("bag") >= 0 or n.find("pack") >= 0:
		return _make_bag()
	if n.find("towel") >= 0:
		return _make_towel(color)
	if n.find("key") >= 0:
		return _make_key(color)
	if n.find("lock pick") >= 0:
		return _make_lockpick()
	if n.find("credit card") >= 0:
		return _make_card()
	if n.find("stethoscope") >= 0:
		return _make_stethoscope()
	if n.find("leash") >= 0:
		return _make_leash()
	if n.find("magic marker") >= 0:
		return _make_marker(color)
	if n.find("hook") >= 0:
		return _make_grapple()
	if n.find("blindfold") >= 0:
		return _make_blindfold()
	if n.find("lenses") >= 0:
		return _make_lenses()
	if n.find("mirror") >= 0 or n.find("looking glass") >= 0:
		return _make_mirror()
	if n.find("crystal ball") >= 0:
		return _make_crystal_ball()
	if n.find("camera") >= 0:
		return _make_camera()
	if n.find("saddle") >= 0:
		return _make_saddle()
	if n.find("tinning kit") >= 0:
		return _make_tinning_kit()
	if n.find("tin opener") >= 0:
		return _make_tin_opener()
	if n.find("can of grease") >= 0:
		return _make_grease_can()
	if n.find("land mine") >= 0:
		return _make_land_mine()
	if n.find("beartrap") >= 0:
		return _make_beartrap()
	if n.find("brass lantern") >= 0:
		return _make_lantern()
	if n.find("lamp") >= 0:
		return _make_oil_lamp()
	if n.find("whistle") >= 0:
		return _make_whistle()
	if n.find("flute") >= 0:
		return _make_flute()
	if n.find("bugle") >= 0 or n.find("horn") >= 0:
		return _make_horn(n.find("bugle") >= 0)
	if n.find("book") >= 0 or n.find("tome") >= 0 or n.find("manual") >= 0 or n.find("novel") >= 0 or n.find("spellbook") >= 0:
		return _make_book(d)
	if n.find("figurine") >= 0:
		return _make_figurine()
	if n.find("broom") >= 0:
		var v3 := _from_scene("staff.gltf", 1.5)
		if v3 != null:
			return v3
	if n.find("tin") >= 0:
		return _make_tin()
	if n.find("bell") >= 0:
		return _make_bell()
	if n.find("candle") >= 0:
		return _make_candle()
	if n.find("drum") >= 0:
		return _make_drum()
	if n.find("harp") >= 0:
		return _make_harp()
	# generic small tool fallback (unknown tool)
	var h3 := Node3D.new()
	h3.add_child(_cyl(0.025, 0.03, 0.34, _mat(Color(0.4, 0.27, 0.15), 0.05, 0.7), Vector3(0, 0.19, 0.04)))
	h3.add_child(_box(Vector3(0.2, 0.07, 0.05), _mat(Color(0.5, 0.52, 0.56), 0.8, 0.35), Vector3(0, 0.35, 0.04)))
	return h3


## Every bag (sack, oilskin sack, bag of holding, bag of tricks) uses this one
## pouch: NetHack's unidentified bags are all just "bag", so they look alike.
static func _make_bag() -> Node3D:
	var v := _from_scene("q_CoinPouch.glb", 0.42)
	if v != null:
		return v
	var h := Node3D.new()
	var cloth := _mat(Color(0.5, 0.38, 0.22), 0.02, 0.9)
	var b := _sphere(0.24, cloth, Vector3(0, 0.2, 0), 14, 8)
	b.scale = Vector3(1.0, 0.92, 0.86)
	h.add_child(b)
	h.add_child(_cyl(0.1, 0.17, 0.12, cloth, Vector3(0, 0.42, 0), Vector3.ZERO, 12))
	h.add_child(_torus(0.085, 0.115, _mat(Color(0.62, 0.5, 0.3), 0.05, 0.7), Vector3(0, 0.45, 0)))
	h.add_child(_cyl(0.07, 0.03, 0.1, cloth, Vector3(0, 0.53, 0), Vector3.ZERO, 10))
	return h


## Towel: folded cloth with a woven stripe in NetHack's towel colour (magenta).
static func _make_towel(color: String) -> Node3D:
	var h := Node3D.new()
	var cloth := _mat(Color(0.86, 0.84, 0.78), 0.0, 0.95)
	var stripe := _mat(_clr(color, Color(0.74, 0.30, 0.78)), 0.0, 0.9)
	for k in 3:
		h.add_child(_box(Vector3(0.30 - 0.02 * float(k), 0.035, 0.21 - 0.015 * float(k)), cloth, Vector3(0.006 * float(k), 0.018 + 0.036 * float(k), 0)))
	h.add_child(_box(Vector3(0.305, 0.012, 0.04), stripe, Vector3(0, 0.016, 0.06)))
	h.add_child(_box(Vector3(0.285, 0.012, 0.04), stripe, Vector3(0.006, 0.052, 0.055)))
	h.add_child(_box(Vector3(0.265, 0.012, 0.04), stripe, Vector3(0.012, 0.088, 0.05)))
	return h


static func _make_key(color: String) -> Node3D:
	var h := Node3D.new()
	var m := _mat(_clr(color, Color(0.66, 0.70, 0.76)), 0.88, 0.3)
	h.add_child(_cyl(0.014, 0.014, 0.20, m, Vector3(0, 0.11, 0.012), Vector3.ZERO, 10))
	h.add_child(_torus(0.028, 0.042, m, Vector3(0, 0.248, 0.012), Vector3(PI * 0.5, 0, 0), 14, 8))
	h.add_child(_box(Vector3(0.05, 0.022, 0.022), m, Vector3(0.028, 0.05, 0.012)))
	h.add_child(_box(Vector3(0.028, 0.02, 0.022), m, Vector3(0.017, 0.02, 0.012)))
	return h


static func _make_lockpick() -> Node3D:
	var h := Node3D.new()
	var steel := _mat(Color(0.66, 0.68, 0.74), 0.88, 0.28)
	var grip := _mat(Color(0.32, 0.22, 0.14), 0.05, 0.7)
	h.add_child(_cyl(0.009, 0.009, 0.13, steel, Vector3(-0.016, 0.085, 0), Vector3.ZERO, 8))
	h.add_child(_cyl(0.006, 0.006, 0.04, steel, Vector3(0.0, 0.142, 0), Vector3(0, 0, -0.9), 6))
	h.add_child(_cyl(0.009, 0.009, 0.07, grip, Vector3(-0.016, 0.038, 0), Vector3.ZERO, 8))
	h.add_child(_box(Vector3(0.085, 0.01, 0.014), steel, Vector3(0.02, 0.012, 0)))
	h.add_child(_box(Vector3(0.013, 0.03, 0.014), steel, Vector3(0.058, 0.026, 0)))
	h.add_child(_cyl(0.008, 0.008, 0.055, grip, Vector3(0.008, 0.03, 0.012)))
	return h


static func _make_card() -> Node3D:
	var h := Node3D.new()
	h.add_child(_box(Vector3(0.2, 0.012, 0.125), _mat(Color(0.88, 0.88, 0.9), 0.05, 0.45), Vector3(0, 0.006, 0)))
	h.add_child(_box(Vector3(0.2, 0.013, 0.028), _mat(Color(0.12, 0.12, 0.14), 0.1, 0.5), Vector3(0, 0.0062, -0.04)))
	h.add_child(_box(Vector3(0.05, 0.0135, 0.03), _mat(Color(0.8, 0.66, 0.2), 0.8, 0.3), Vector3(-0.06, 0.0062, 0.03)))
	return h


static func _make_stethoscope() -> Node3D:
	var h := Node3D.new()
	var tube := _mat(Color(0.14, 0.14, 0.16), 0.05, 0.55)
	var steel := _mat(Color(0.74, 0.76, 0.8), 0.9, 0.25)
	for sx in [-0.07, 0.07]:
		h.add_child(_cyl(0.011, 0.011, 0.12, tube, Vector3(sx, 0.19, 0), Vector3(0, 0, -0.28 * signf(sx)), 8))
		h.add_child(_sphere(0.016, steel, Vector3(sx * 0.86, 0.255, 0), 8, 4))
	h.add_child(_torus(0.05, 0.062, tube, Vector3(0, 0.115, 0), Vector3(PI * 0.5, 0, 0), 14, 7))
	h.add_child(_cyl(0.012, 0.014, 0.10, tube, Vector3(0, 0.045, 0.02), Vector3(0.3, 0, 0), 8))
	h.add_child(_cyl(0.042, 0.042, 0.022, steel, Vector3(0, 0.035, 0.075), Vector3(PI * 0.5 + 0.3, 0, 0), 14))
	return h


static func _make_leash() -> Node3D:
	var h := Node3D.new()
	var leather := _mat(Color(0.4, 0.25, 0.13), 0.05, 0.6)
	var buckle := _mat(Color(0.78, 0.68, 0.3), 0.88, 0.3)
	h.add_child(_torus(0.075, 0.10, leather, Vector3(0, 0.02, 0), Vector3.ZERO, 20, 6))
	h.add_child(_torus(0.062, 0.086, leather, Vector3(0.006, 0.052, 0), Vector3.ZERO, 20, 6))
	h.add_child(_torus(0.02, 0.032, buckle, Vector3(0.105, 0.022, 0.02), Vector3.ZERO, 12, 6))
	return h


static func _make_marker(color: String) -> Node3D:
	var h := Node3D.new()
	var col: Color = _clr(color, Color(0.84, 0.22, 0.20))
	var barrel := _mat(col, 0.1, 0.45)
	var steel := _mat(Color(0.72, 0.74, 0.78), 0.85, 0.3)
	h.add_child(_cyl(0.022, 0.022, 0.15, barrel, Vector3(0, 0.085, 0), Vector3.ZERO, 12))
	h.add_child(_cyl(0.026, 0.022, 0.03, _mat(col.darkened(0.3), 0.1, 0.5), Vector3(0, 0.175, 0), Vector3.ZERO, 12))
	h.add_child(_cyl(0.008, 0.018, 0.03, steel, Vector3(0, 0.205, 0), Vector3.ZERO, 10))
	h.add_child(_cyl(0.005, 0.002, 0.018, _mat(Color(0.08, 0.08, 0.1), 0.05, 0.6), Vector3(0, 0.229, 0), Vector3.ZERO, 8))
	return h


static func _make_grapple() -> Node3D:
	var h := Node3D.new()
	var steel := _mat(Color(0.56, 0.58, 0.62), 0.85, 0.35)
	var rope := _mat(Color(0.62, 0.52, 0.34), 0.0, 0.95)
	h.add_child(_cyl(0.016, 0.016, 0.14, steel, Vector3(0, 0.18, 0), Vector3.ZERO, 8))
	h.add_child(_torus(0.022, 0.034, steel, Vector3(0, 0.262, 0), Vector3(PI * 0.5, 0, 0), 12, 6))
	for k in 3:
		var a := float(k) * TAU / 3.0
		var dx := cos(a)
		var dz := sin(a)
		h.add_child(_cyl(0.014, 0.006, 0.11, steel, Vector3(dx * 0.045, 0.15, dz * 0.045), Vector3(dz * 1.0, 0.0, -dx * 1.0), 8))
	h.add_child(_torus(0.05, 0.068, rope, Vector3(0, 0.02, 0), Vector3.ZERO, 16, 6))
	return h


static func _make_blindfold() -> Node3D:
	var h := Node3D.new()
	var cloth := _mat(Color(0.10, 0.10, 0.12), 0.0, 0.9)
	h.add_child(_box(Vector3(0.17, 0.07, 0.022), _mat(Color(0.14, 0.14, 0.16), 0.0, 0.9), Vector3(0, 0.115, 0)))
	h.add_child(_torus(0.085, 0.108, cloth, Vector3(0, 0.02, 0), Vector3.ZERO, 20, 6))
	h.add_child(_torus(0.07, 0.09, cloth, Vector3(0, 0.048, 0), Vector3.ZERO, 20, 6))
	return h


static func _make_lenses() -> Node3D:
	var h := Node3D.new()
	var frame := _mat(Color(0.72, 0.74, 0.78), 0.85, 0.3)
	var lens := _glass_mat(Color(0.72, 0.9, 1.0, 0.45))
	for sx in [-0.058, 0.058]:
		h.add_child(_torus(0.045, 0.056, frame, Vector3(sx, 0.11, 0), Vector3(PI * 0.5, 0, 0), 16, 6))
		h.add_child(_cyl(0.044, 0.044, 0.008, lens, Vector3(sx, 0.11, 0), Vector3(PI * 0.5, 0, 0), 16))
	h.add_child(_cyl(0.006, 0.006, 0.03, frame, Vector3(0, 0.11, 0), Vector3(0, 0, PI * 0.5), 6))
	for sx in [-0.1, 0.1]:
		h.add_child(_box(Vector3(0.015, 0.016, 0.10), frame, Vector3(sx * 1.28, 0.11, -0.07), Vector3(0.35, 0.0, 0.0)))
	return h


static func _make_mirror() -> Node3D:
	var h := Node3D.new()
	var frame := _mat(Color(0.76, 0.64, 0.3), 0.88, 0.3)
	var glass := _mat(Color(0.72, 0.82, 0.9), 0.95, 0.05)
	h.add_child(_cyl(0.085, 0.085, 0.016, frame, Vector3(0, 0.2, 0), Vector3(PI * 0.5 - 0.35, 0, 0), 20))
	h.add_child(_cyl(0.072, 0.072, 0.018, glass, Vector3(0, 0.2, 0), Vector3(PI * 0.5 - 0.35, 0, 0), 20))
	h.add_child(_cyl(0.014, 0.017, 0.13, frame, Vector3(0, 0.075, 0.03), Vector3(-0.35, 0, 0), 10))
	return h


static func _make_crystal_ball() -> Node3D:
	var h := Node3D.new()
	var stand := _mat(Color(0.78, 0.64, 0.28), 0.85, 0.3)
	var glass := _glass_mat(Color(0.68, 0.86, 1.0, 0.55))
	glass.emission_enabled = true
	glass.emission = Color(0.4, 0.6, 0.95)
	glass.emission_energy_multiplier = 0.25
	h.add_child(_cyl(0.075, 0.1, 0.03, stand, Vector3(0, 0.015, 0), Vector3.ZERO, 16))
	h.add_child(_torus(0.055, 0.08, stand, Vector3(0, 0.065, 0), Vector3.ZERO, 16, 6))
	h.add_child(_sphere(0.092, glass, Vector3(0, 0.15, 0), 18, 10))
	return h


static func _make_camera() -> Node3D:
	var h := Node3D.new()
	var body := _mat(Color(0.12, 0.12, 0.14), 0.15, 0.55)
	var steel := _mat(Color(0.72, 0.74, 0.78), 0.85, 0.3)
	h.add_child(_box(Vector3(0.16, 0.095, 0.09), body, Vector3(0, 0.049, 0)))
	h.add_child(_box(Vector3(0.16, 0.012, 0.092), _mat(Color(0.32, 0.32, 0.36), 0.4, 0.45), Vector3(0, 0.085, 0)))
	h.add_child(_cyl(0.034, 0.038, 0.05, steel, Vector3(0, 0.05, 0.065), Vector3(PI * 0.5, 0, 0), 16))
	h.add_child(_cyl(0.028, 0.028, 0.052, _mat(Color(0.16, 0.22, 0.3), 0.6, 0.05), Vector3(0, 0.05, 0.068), Vector3(PI * 0.5, 0, 0), 16))
	h.add_child(_box(Vector3(0.03, 0.022, 0.03), steel, Vector3(-0.05, 0.102, 0)))
	return h


static func _make_saddle() -> Node3D:
	var h := Node3D.new()
	var leather := _mat(Color(0.38, 0.23, 0.12), 0.05, 0.6)
	var cloth := _mat(Color(0.55, 0.16, 0.14), 0.0, 0.85)
	h.add_child(_box(Vector3(0.5, 0.025, 0.4), cloth, Vector3(0, 0.0125, 0)))
	h.add_child(_box(Vector3(0.3, 0.06, 0.22), leather, Vector3(0, 0.055, 0)))
	for sx in [-0.22, 0.22]:
		h.add_child(_cyl(0.11, 0.125, 0.24, leather, Vector3(sx, 0.145, 0), Vector3(0, 0, PI * 0.5), 14))
	h.add_child(_sphere(0.065, leather, Vector3(0.22, 0.24, 0), 10, 6))
	h.add_child(_sphere(0.055, leather, Vector3(-0.22, 0.22, 0), 10, 6))
	return h


static func _make_tinning_kit() -> Node3D:
	var h := Node3D.new()
	var steel := _mat(Color(0.58, 0.60, 0.64), 0.8, 0.35)
	var wood := _mat(Color(0.4, 0.27, 0.15), 0.05, 0.7)
	h.add_child(_box(Vector3(0.24, 0.2, 0.15), steel, Vector3(0, 0.1, 0)))
	h.add_child(_box(Vector3(0.25, 0.03, 0.16), _mat(Color(0.36, 0.37, 0.4), 0.8, 0.4), Vector3(0, 0.2, 0)))
	h.add_child(_torus(0.05, 0.066, wood, Vector3(0, 0.265, 0), Vector3(PI * 0.5, 0, 0), 14, 6))
	h.add_child(_cyl(0.035, 0.045, 0.06, steel, Vector3(0.135, 0.13, 0), Vector3(0, 0, PI * 0.5), 12))
	return h


static func _make_tin_opener() -> Node3D:
	var h := Node3D.new()
	var steel := _mat(Color(0.7, 0.72, 0.76), 0.88, 0.28)
	var wood := _mat(Color(0.42, 0.28, 0.15), 0.05, 0.7)
	h.add_child(_box(Vector3(0.14, 0.022, 0.028), wood, Vector3(0, 0.011, 0)))
	h.add_child(_box(Vector3(0.09, 0.012, 0.03), steel, Vector3(0.11, 0.016, 0)))
	h.add_child(_cyl(0.02, 0.02, 0.012, steel, Vector3(0.16, 0.022, 0), Vector3.ZERO, 10))
	h.add_child(_box(Vector3(0.03, 0.03, 0.03), steel, Vector3(0.06, 0.03, 0.0)))
	return h


static func _make_grease_can() -> Node3D:
	var h := Node3D.new()
	var steel := _mat(Color(0.62, 0.64, 0.68), 0.82, 0.34)
	h.add_child(_cyl(0.05, 0.05, 0.11, steel, Vector3(0, 0.055, 0), Vector3.ZERO, 14))
	h.add_child(_cyl(0.052, 0.052, 0.012, _mat(Color(0.74, 0.58, 0.24), 0.85, 0.3), Vector3(0, 0.108, 0), Vector3.ZERO, 14))
	h.add_child(_cyl(0.016, 0.02, 0.035, steel, Vector3(0, 0.13, 0), Vector3.ZERO, 10))
	return h


static func _make_land_mine() -> Node3D:
	var h := Node3D.new()
	h.add_child(_cyl(0.15, 0.16, 0.045, _mat(Color(0.26, 0.25, 0.24), 0.5, 0.6), Vector3(0, 0.0225, 0), Vector3.ZERO, 18))
	h.add_child(_cyl(0.06, 0.07, 0.025, _mat(Color(0.8, 0.2, 0.16), 0.1, 0.5), Vector3(0, 0.055, 0), Vector3.ZERO, 12))
	return h


static func _make_beartrap() -> Node3D:
	var h := Node3D.new()
	var iron := _mat(Color(0.36, 0.36, 0.4), 0.8, 0.45)
	h.add_child(_torus(0.17, 0.2, iron, Vector3(0, 0.02, 0), Vector3.ZERO, 20, 6))
	for k in 8:
		var a := float(k) * TAU / 8.0
		var up := 1.0 if (k % 2) == 0 else -1.0
		h.add_child(_cyl(0.0, 0.016, 0.07, iron, Vector3(cos(a) * 0.15, 0.05, sin(a) * 0.15), Vector3(sin(a) * 0.5 * up, 0, -cos(a) * 0.5 * up), 6))
	h.add_child(_cyl(0.12, 0.12, 0.012, iron, Vector3(0, 0.012, 0), Vector3.ZERO, 16))
	return h


static func _make_lantern() -> Node3D:
	var h := Node3D.new()
	var brass := _mat(Color(0.78, 0.60, 0.24), 0.85, 0.3)
	h.add_child(_cyl(0.07, 0.085, 0.065, brass, Vector3(0, 0.033, 0), Vector3.ZERO, 16))
	h.add_child(_cyl(0.055, 0.06, 0.12, _glass_mat(Color(1.0, 0.92, 0.7, 0.5)), Vector3(0, 0.125, 0), Vector3.ZERO, 14))
	h.add_child(_sphere(0.026, _mat(Color(1.0, 0.86, 0.5), 0.0, 0.3, 0.9), Vector3(0, 0.115, 0), 8, 4))
	h.add_child(_cyl(0.04, 0.07, 0.05, brass, Vector3(0, 0.21, 0), Vector3.ZERO, 14))
	h.add_child(_torus(0.075, 0.088, brass, Vector3(0, 0.3, 0), Vector3(PI * 0.5, 0, 0), 16, 6))
	return h


static func _make_oil_lamp() -> Node3D:
	var h := Node3D.new()
	var m := _mat(Color(0.80, 0.62, 0.26), 0.88, 0.28)
	var body := _sphere(0.075, m, Vector3(0, 0.08, 0), 14, 8)
	body.scale = Vector3(1.25, 0.8, 1.0)
	h.add_child(body)
	h.add_child(_cyl(0.035, 0.05, 0.035, m, Vector3(0, 0.0175, 0), Vector3.ZERO, 12))
	h.add_child(_cyl(0.016, 0.038, 0.12, m, Vector3(0.128, 0.095, 0), Vector3(0, 0, -1.05), 12))
	h.add_child(_torus(0.026, 0.038, m, Vector3(-0.105, 0.085, 0), Vector3(0, PI * 0.5, 0.3), 14, 6))
	h.add_child(_cyl(0.03, 0.036, 0.022, m, Vector3(0, 0.142, 0), Vector3.ZERO, 12))
	return h


static func _make_whistle() -> Node3D:
	var h := Node3D.new()
	var m := _mat(Color(0.66, 0.68, 0.72), 0.88, 0.28)
	h.add_child(_cyl(0.02, 0.02, 0.14, m, Vector3(0.02, 0.02, 0), Vector3(0, 0, PI * 0.5), 12))
	h.add_child(_box(Vector3(0.05, 0.04, 0.04), m, Vector3(0.035, 0.036, 0)))
	h.add_child(_torus(0.022, 0.032, m, Vector3(-0.08, 0.02, 0), Vector3(0, PI * 0.5, 0), 12, 6))
	return h


static func _make_flute() -> Node3D:
	var h := Node3D.new()
	var wood := _mat(Color(0.5, 0.34, 0.18), 0.05, 0.65)
	h.add_child(_cyl(0.022, 0.022, 0.42, wood, Vector3(0, 0.022, 0), Vector3(0, 0, PI * 0.5), 12))
	var hole := _mat(Color(0.1, 0.08, 0.06), 0.0, 0.9)
	for k in 6:
		h.add_child(_cyl(0.008, 0.008, 0.046, hole, Vector3(-0.11 + 0.04 * float(k), 0.022, 0), Vector3(PI * 0.5, 0, 0), 8))
	h.add_child(_cyl(0.03, 0.03, 0.03, wood, Vector3(0.2, 0.022, 0), Vector3(0, 0, PI * 0.5), 12))
	return h


static func _make_horn(is_bugle: bool) -> Node3D:
	var h := Node3D.new()
	if is_bugle:
		var brass := _mat(Color(0.80, 0.64, 0.28), 0.85, 0.3)
		h.add_child(_cyl(0.03, 0.04, 0.22, brass, Vector3(0, 0.13, 0), Vector3.ZERO, 12))
		h.add_child(_cyl(0.085, 0.035, 0.15, brass, Vector3(0, 0.31, 0), Vector3.ZERO, 16))
		h.add_child(_cyl(0.03, 0.03, 0.05, brass, Vector3(0, 0.03, 0), Vector3.ZERO, 10))
		return h
	var bone := _mat(Color(0.86, 0.82, 0.72), 0.05, 0.5)
	h.add_child(_cyl(0.024, 0.068, 0.34, bone, Vector3(0, 0.17, 0), Vector3.ZERO, 14))
	h.add_child(_cyl(0.082, 0.026, 0.075, bone, Vector3(0.014, 0.365, 0), Vector3(0, 0, -0.25), 14))
	h.add_child(_cyl(0.03, 0.022, 0.05, bone, Vector3(-0.016, 0.465, 0), Vector3(0, 0, -0.25), 10))
	return h


static func _make_book(d: String) -> Node3D:
	var h := Node3D.new()
	var cover_col := Color(0.42, 0.26, 0.15)
	if d != "":
		var cols: Array = [Color(0.42, 0.26, 0.15), Color(0.24, 0.3, 0.42), Color(0.36, 0.2, 0.24),
			Color(0.26, 0.34, 0.24), Color(0.4, 0.34, 0.2)]
		cover_col = cols[_hash(d) % cols.size()]
	var cover := _mat_kind(cover_col, 0.05, 0.65, 0.0, "cloth")
	var pages := _mat_kind(Color(0.88, 0.84, 0.72), 0.0, 0.9, 0.0, "grain")
	var gold := _mat_kind(Color(0.82, 0.68, 0.3), 0.85, 0.3, 0.0, "metal")
	h.add_child(_box(Vector3(0.22, 0.26, 0.055), cover, Vector3(0.012, 0.135, 0)))
	h.add_child(_box(Vector3(0.205, 0.245, 0.06), pages, Vector3(0.016, 0.135, 0)))
	h.add_child(_box(Vector3(0.03, 0.27, 0.062), _mat(cover_col.darkened(0.25), 0.05, 0.7), Vector3(-0.1, 0.135, 0)))
	h.add_child(_box(Vector3(0.22, 0.02, 0.058), gold, Vector3(0.012, 0.26, 0)))
	h.add_child(_box(Vector3(0.06, 0.06, 0.058), gold, Vector3(0.03, 0.15, 0)))
	return h


static func _make_figurine() -> Node3D:
	var hf := Node3D.new()
	var stone := _mat_kind(Color(0.62, 0.58, 0.5), 0.05, 0.6, 0.0, "stone")
	hf.add_child(_box(Vector3(0.2, 0.05, 0.2), stone, Vector3(0, 0.025, 0)))
	hf.add_child(_cyl(0.06, 0.1, 0.28, stone, Vector3(0, 0.19, 0)))
	hf.add_child(_sphere(0.075, stone, Vector3(0, 0.38, 0), 10, 5))
	return hf


static func _make_tin() -> Node3D:
	var ht := Node3D.new()
	var steel := _mat_kind(Color(0.6, 0.62, 0.66), 0.8, 0.35, 0.0, "metal")
	var trim := _mat_kind(Color(0.72, 0.6, 0.3), 0.85, 0.3, 0.0, "metal")
	ht.add_child(_cyl(0.15, 0.15, 0.28, steel, Vector3(0, 0.15, 0), Vector3.ZERO, 16))
	ht.add_child(_cyl(0.16, 0.16, 0.03, trim, Vector3(0, 0.295, 0), Vector3.ZERO, 16))
	ht.add_child(_cyl(0.16, 0.16, 0.03, trim, Vector3(0, 0.015, 0), Vector3.ZERO, 16))
	return ht


static func _make_bell() -> Node3D:
	var hb := Node3D.new()
	var bronze := _mat(Color(0.72, 0.58, 0.26), 0.85, 0.32)
	hb.add_child(_cyl(0.05, 0.22, 0.3, bronze, Vector3(0, 0.17, 0), Vector3.ZERO, 14))
	hb.add_child(_sphere(0.06, bronze, Vector3(0, 0.36, 0), 10, 5))
	hb.add_child(_sphere(0.055, _mat(Color(0.35, 0.33, 0.3), 0.8, 0.4), Vector3(0, 0.055, 0), 8, 4))
	return hb


static func _make_candle() -> Node3D:
	var hc := Node3D.new()
	var wax := _mat(Color(0.9, 0.86, 0.72), 0.0, 0.6)
	hc.add_child(_cyl(0.09, 0.1, 0.05, _mat(Color(0.5, 0.42, 0.26), 0.8, 0.4), Vector3(0, 0.025, 0), Vector3.ZERO, 12))
	hc.add_child(_cyl(0.05, 0.06, 0.4, wax, Vector3(0, 0.25, 0), Vector3.ZERO, 12))
	hc.add_child(_cyl(0.008, 0.008, 0.05, _mat(Color(0.1, 0.09, 0.08), 0.0, 0.9), Vector3(0, 0.47, 0), Vector3.ZERO, 6))
	return hc


static func _make_drum() -> Node3D:
	var hd := Node3D.new()
	var skin := _mat(Color(0.82, 0.74, 0.58), 0.0, 0.75)
	var rim_m := _mat(Color(0.5, 0.34, 0.18), 0.15, 0.6)
	hd.add_child(_cyl(0.24, 0.24, 0.3, rim_m, Vector3(0, 0.17, 0), Vector3.ZERO, 18))
	hd.add_child(_cyl(0.25, 0.25, 0.045, skin, Vector3(0, 0.32, 0), Vector3.ZERO, 18))
	hd.add_child(_cyl(0.25, 0.25, 0.045, skin, Vector3(0, 0.022, 0), Vector3.ZERO, 18))
	return hd


static func _make_harp() -> Node3D:
	var hh := Node3D.new()
	var wood2 := _mat(Color(0.46, 0.3, 0.16), 0.05, 0.6)
	hh.add_child(_box(Vector3(0.5, 0.42, 0.06), wood2, Vector3(0, 0.21, 0)))
	hh.add_child(_box(Vector3(0.36, 0.32, 0.075), _mat(Color(0.1, 0.08, 0.06), 0.0, 0.9), Vector3(0, 0.2, 0)))
	for i in 6:
		hh.add_child(_box(Vector3(0.012, 0.32, 0.085), _mat(Color(0.85, 0.82, 0.7), 0.7, 0.3), Vector3(-0.15 + 0.06 * float(i), 0.2, 0)))
	return hh


# ------------------------------------------------------------------ armor / chest / blob / rocks

static func _make_armor(n: String) -> Node3D:
	if n.find("shield") >= 0:
		var h := Node3D.new()
		var wood := _mat(Color(0.42, 0.26, 0.14), 0.05, 0.7)
		var iron := _mat(Color(0.42, 0.43, 0.46), 0.75, 0.35)
		var disc := _cyl(0.19, 0.19, 0.035, wood, Vector3(0, 0.2, 0), Vector3(PI * 0.5, 0, 0), 8)
		h.add_child(disc)
		h.add_child(_torus(0.175, 0.21, iron, Vector3(0, 0.2, 0.0), Vector3(PI * 0.5, 0, 0), 16, 6))
		h.add_child(_sphere(0.055, iron, Vector3(0, 0.2, 0.02), 8, 4))
		return h
	if n.find("boot") >= 0 or n.find("shoe") >= 0 or n.find("sandal") >= 0 or n.find("fumble") >= 0 or n.find("levitation") >= 0 or n.find("jumping") >= 0 or n.find("speed") >= 0 or n.find("water walking") >= 0:
		var h2 := Node3D.new()
		var leather := _mat(Color(0.3, 0.18, 0.1), 0.05, 0.65)
		if n.find("levitation") >= 0 or n.find("water walking") >= 0:
			leather = _mat(Color(0.2, 0.36, 0.5), 0.1, 0.5)
		elif n.find("speed") >= 0:
			leather = _mat(Color(0.46, 0.3, 0.12), 0.1, 0.45)
		elif n.find("fumble") >= 0:
			leather = _mat(Color(0.4, 0.12, 0.12), 0.05, 0.6)
		for sx in [-0.085, 0.085]:
			h2.add_child(_box(Vector3(0.11, 0.1, 0.24), leather, Vector3(sx, 0.05, 0.03)))
			h2.add_child(_cyl(0.058, 0.066, 0.2, leather, Vector3(sx, 0.19, -0.04)))
		return h2
	if n.find("helm") >= 0 or n.find("fedora") >= 0 or n.find("cornuthaum") >= 0 or n.find("cap") >= 0 or n.find("hat") >= 0 or n.find("dunce") >= 0:
		var h3 := Node3D.new()
		var col := Color(0.45, 0.46, 0.5)
		var metal := 0.7
		if n.find("leather") >= 0 or n.find("fedora") >= 0 or n.find("dunce") >= 0:
			col = Color(0.36, 0.25, 0.16)
			metal = 0.05
		elif n.find("cornuthaum") >= 0 or n.find("hat") >= 0:
			col = Color(0.16, 0.18, 0.34)
			metal = 0.05
		var m := _mat(col, metal, 0.4)
		var dome := SphereMesh.new()
		dome.radius = 0.15
		dome.height = 0.3
		dome.is_hemisphere = true
		dome.radial_segments = 14
		dome.rings = 6
		h3.add_child(_mi(dome, m, Vector3(0, 0.12, 0)))
		h3.add_child(_cyl(0.2, 0.2, 0.028, m, Vector3(0, 0.12, 0), Vector3.ZERO, 16))
		if n.find("cornuthaum") >= 0 or n.find("dunce") >= 0 or n.find("hat") >= 0:
			h3.add_child(_cyl(0.0, 0.14, 0.26, m, Vector3(0, 0.36, 0), Vector3.ZERO, 14))
		return h3
	if n.find("cloak") >= 0 or n.find("petticoat") >= 0 or n.find("apron") >= 0 or n.find("smock") >= 0 or n.find("wrapping") >= 0:
		var h4 := Node3D.new()
		var col2 := Color(0.22, 0.24, 0.34)
		if n.find("mummy") >= 0:
			col2 = Color(0.68, 0.64, 0.56)
		elif n.find("oilskin") >= 0:
			col2 = Color(0.28, 0.26, 0.16)
		elif n.find("apron") >= 0:
			col2 = Color(0.62, 0.56, 0.46)
		elif n.find("alchemy") >= 0:
			col2 = Color(0.2, 0.36, 0.22)
		var cloth := _mat(col2, 0.02, 0.85)
		h4.add_child(_cyl(0.09, 0.23, 0.44, cloth, Vector3(0, 0.22, 0), Vector3.ZERO, 12))
		h4.add_child(_cyl(0.1, 0.1, 0.06, _mat(col2.lightened(0.15), 0.02, 0.8), Vector3(0, 0.42, 0), Vector3.ZERO, 12))
		return h4
	if n.find("gauntlet") >= 0 or n.find("glove") >= 0:
		var h5 := Node3D.new()
		var m5 := _mat(Color(0.36, 0.36, 0.4), 0.5, 0.45)
		for sx in [-0.07, 0.07]:
			h5.add_child(_box(Vector3(0.09, 0.14, 0.11), m5, Vector3(sx, 0.09, 0)))
			h5.add_child(_box(Vector3(0.09, 0.07, 0.13), m5, Vector3(sx, 0.19, 0.01)))
		return h5
	# body armor
	var file := "q_ArmorLeather.glb"
	if n.find("golden") >= 0:
		file = "q_ArmorGolden.glb"
	elif n.find("plate") >= 0 or n.find("splint") >= 0 or n.find("banded") >= 0 or n.find("mail") >= 0:
		file = "q_ArmorMetal.glb"
	elif n.find("ring") >= 0 or n.find("scale") >= 0:
		file = "q_ArmorLeather.glb"
	var v := _from_scene(file, 0.6)
	if v != null:
		return v
	var h6 := Node3D.new()
	h6.add_child(_box(Vector3(0.26, 0.38, 0.16), _mat(Color(0.5, 0.5, 0.54), 0.6, 0.4), Vector3(0, 0.2, 0)))
	h6.add_child(_box(Vector3(0.36, 0.1, 0.16), _mat(Color(0.5, 0.5, 0.54), 0.6, 0.4), Vector3(0, 0.37, 0)))
	return h6


## A wooden chest (or a flat-lidded crate for a large box) resting on its feet at
## y = 0: body, rounded lid, iron bands, corner plates, feet and a brass latch.
static func _make_chest(is_box: bool) -> Node3D:
	var h := Node3D.new()
	var iron := _mat(Color(0.19, 0.19, 0.21), 0.75, 0.45)
	var foot_h := 0.045
	if is_box:
		var w := 0.76
		var d := 0.62
		var body_h := 0.6
		var crate := _mat(Color(0.44, 0.32, 0.19), 0.03, 0.85)
		var slat := _mat(Color(0.34, 0.24, 0.14), 0.03, 0.88)
		h.add_child(_box(Vector3(w - 0.06, body_h - 0.06, d - 0.06), crate, Vector3(0, foot_h + body_h * 0.5, 0)))
		for sy in [-0.18, 0.0, 0.18]:
			h.add_child(_box(Vector3(w, 0.075, 0.03), slat, Vector3(0, foot_h + body_h * 0.5 + sy, d * 0.5 - 0.015)))
			h.add_child(_box(Vector3(w, 0.075, 0.03), slat, Vector3(0, foot_h + body_h * 0.5 + sy, -d * 0.5 + 0.015)))
			h.add_child(_box(Vector3(0.03, 0.075, d), slat, Vector3(w * 0.5 - 0.015, foot_h + body_h * 0.5 + sy, 0)))
			h.add_child(_box(Vector3(0.03, 0.075, d), slat, Vector3(-w * 0.5 + 0.015, foot_h + body_h * 0.5 + sy, 0)))
		h.add_child(_box(Vector3(w + 0.05, 0.06, d + 0.05), slat, Vector3(0, foot_h + body_h - 0.01, 0)))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				h.add_child(_box(Vector3(0.07, foot_h + body_h, 0.07), iron, Vector3(sx * (w * 0.5 - 0.035), foot_h + body_h * 0.5, sz * (d * 0.5 - 0.035))))
		h.add_child(_box(Vector3(0.13, 0.11, 0.035), iron, Vector3(0, foot_h + body_h - 0.08, d * 0.5 + 0.006)))
		return h
	var w2 := 0.84
	var d2 := 0.5
	var body_h2 := 0.42
	var wood := _mat(Color(0.34, 0.2, 0.1), 0.03, 0.82)
	var wood_top := _mat(Color(0.41, 0.25, 0.12), 0.03, 0.76)
	var brass := _mat(Color(0.8, 0.62, 0.26), 0.85, 0.3)
	# body
	h.add_child(_box(Vector3(w2 - 0.08, body_h2, d2 - 0.04), wood, Vector3(0, foot_h + body_h2 * 0.5, 0)))
	# rounded lid: a cylinder lying along X, half sunk into the body top
	var lid_r := d2 * 0.5 - 0.005
	h.add_child(_cyl(lid_r, lid_r, w2 - 0.02, wood_top, Vector3(0, foot_h + body_h2, 0), Vector3(0, 0, PI * 0.5), 18))
	# iron bands around the lid and down the front and back
	for sx in [-0.26, 0.26]:
		h.add_child(_torus(lid_r - 0.03, lid_r + 0.025, iron, Vector3(sx, foot_h + body_h2, 0), Vector3(0, 0, PI * 0.5), 20, 6))
		h.add_child(_box(Vector3(0.075, body_h2, 0.03), iron, Vector3(sx, foot_h + body_h2 * 0.5, d2 * 0.5 - 0.02)))
		h.add_child(_box(Vector3(0.075, body_h2, 0.03), iron, Vector3(sx, foot_h + body_h2 * 0.5, -d2 * 0.5 + 0.02)))
	# corner plates
	for sx2 in [-1.0, 1.0]:
		for sz2 in [-1.0, 1.0]:
			h.add_child(_box(Vector3(0.08, body_h2 + 0.02, 0.08), iron, Vector3(sx2 * (w2 * 0.5 - 0.07), foot_h + body_h2 * 0.5, sz2 * (d2 * 0.5 - 0.035))))
	# feet: the chest stands on the floor, nothing floats
	for sx3 in [-1.0, 1.0]:
		for sz3 in [-1.0, 1.0]:
			h.add_child(_box(Vector3(0.11, foot_h, 0.11), iron, Vector3(sx3 * (w2 * 0.5 - 0.11), foot_h * 0.5, sz3 * (d2 * 0.5 - 0.09))))
	# brass lock plate and latch
	h.add_child(_box(Vector3(0.16, 0.14, 0.035), brass, Vector3(0, foot_h + body_h2 - 0.02, d2 * 0.5 + 0.02)))
	h.add_child(_box(Vector3(0.07, 0.07, 0.045), iron, Vector3(0, foot_h + body_h2 + 0.01, d2 * 0.5 + 0.03)))
	return h


static func _make_blob(n: String) -> Node3D:
	var h := Node3D.new()
	var col := Color(0.3, 0.55, 0.25, 0.9)
	if n.find("blood") >= 0:
		col = Color(0.6, 0.08, 0.08, 0.92)
	elif n.find("slime") >= 0 or n.find("green") >= 0:
		col = Color(0.35, 0.62, 0.2, 0.9)
	elif n.find("acid") >= 0 or n.find("yellow") >= 0:
		col = Color(0.7, 0.75, 0.2, 0.9)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.0
	m.roughness = 0.08
	m.albedo_texture = _tex_tex("food")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(2.0, 2.0, 2.0)
	m.emission_enabled = true
	m.emission = Color(col.r, col.g, col.b)
	m.emission_energy_multiplier = 0.15
	var s := SphereMesh.new()
	s.radius = 0.17
	s.height = 0.16
	s.radial_segments = 14
	s.rings = 6
	var mi := _mi(s, m, Vector3(0, 0.06, 0))
	mi.scale = Vector3(1.2, 1.0, 1.1)
	h.add_child(mi)
	return h


## '`' boulder (angular rock, fitted to 1.5 m: it fills a corridor square and
## is nearly as tall as the hero), '`' statue, '0' iron ball, small rock.
static func _make_rock_or_statue(cls: String, n: String) -> Node3D:
	var h := Node3D.new()
	if n.find("statue") >= 0:
		var stone := _mat_kind(Color(0.6, 0.6, 0.58), 0.05, 0.8, 0.0, "stone")
		var dark := _mat_kind(Color(0.45, 0.45, 0.44), 0.05, 0.85, 0.0, "stone")
		h.add_child(_box(Vector3(0.56, 0.14, 0.56), dark, Vector3(0, 0.07, 0)))
		h.add_child(_box(Vector3(0.4, 0.3, 0.4), stone, Vector3(0, 0.29, 0)))
		h.add_child(_cyl(0.13, 0.2, 0.62, stone, Vector3(0, 0.75, 0), Vector3.ZERO, 12))
		h.add_child(_box(Vector3(0.46, 0.13, 0.2), stone, Vector3(0, 1.02, 0)))
		h.add_child(_sphere(0.11, stone, Vector3(0, 1.18, 0), 12, 6))
		h.add_child(_cyl(0.0, 0.13, 0.1, stone, Vector3(0, 1.31, 0), Vector3.ZERO, 10))
		h.add_child(_box(Vector3(0.09, 0.36, 0.09), stone, Vector3(0.28, 0.86, 0.04), Vector3(0.0, 0.0, -0.22)))
		h.add_child(_box(Vector3(0.05, 0.62, 0.02), dark, Vector3(0.35, 0.5, 0.06), Vector3(0.0, 0.0, -0.05)))
		h.add_child(_cyl(0.16, 0.16, 0.035, dark, Vector3(-0.24, 0.78, 0.06), Vector3(PI * 0.5, 0.3, 0.0), 10))
		return h
	if cls == "0":
		# iron ball
		h.add_child(_sphere(0.2, _mat_kind(Color(0.2, 0.2, 0.23), 0.85, 0.4, 0.0, "metal"), Vector3(0, 0.2, 0), 16, 8))
		return h
	if n.find("boulder") >= 0:
		# angular grey boulder (NetHack boulder colour HI_MINERAL = gray): a
		# cluster of tilted seven-/six-sided rock blocks, fitted to 1.5 m
		var col := Color(0.40, 0.40, 0.42)
		var mat := _mat_kind(col, 0.02, 0.96, 0.0, "stone")
		var mat2 := _mat_kind(col.darkened(0.16), 0.02, 0.96, 0.0, "stone")
		h.add_child(_cyl(0.50, 0.62, 0.86, mat, Vector3(0.0, 0.47, 0.0), Vector3(0.18, 0.4, 0.10), 7))
		h.add_child(_cyl(0.30, 0.46, 0.56, mat2, Vector3(0.28, 0.36, 0.10), Vector3(-0.35, 0.2, 0.45), 6))
		h.add_child(_cyl(0.26, 0.40, 0.50, mat, Vector3(-0.30, 0.32, -0.12), Vector3(0.30, 0.9, -0.40), 6))
		h.add_child(_cyl(0.16, 0.28, 0.32, mat2, Vector3(0.04, 0.84, -0.02), Vector3(0.5, 0.3, 0.2), 5))
		return h
	# small rock / pebble
	var s := _sphere(0.2, _mat_kind(Color(0.5, 0.46, 0.36), 0.05, 0.95, 0.0, "stone"), Vector3(0, 0.16, 0), 8, 5)
	s.scale = Vector3(1.15, 0.85, 1.0)
	h.add_child(s)
	return h
