class_name NHSaves
extends RefCounted
## Save slots for real NetHack games.
##
## NetHack itself writes a save file into HACKDIR/save/<uid><name> when the
## player saves (command S -> "Really save? [yn]") and deletes it after the
## next restore. The frontend keeps the bytes of that file in a slot here:
##   user://saves/<id>/save.bin    the NetHack save file (byte for byte)
##   user://saves/<id>/meta.json   name, level, turns, stats, time stamps
## A slot belongs to one character name (id = lower case name), so several
## named characters = several saves. Loading a slot copies save.bin back into
## HACKDIR/save under the name NetHack expects on this device and starts
## NetHack with "name:<character>"; NetHack restores the game by itself.
## Bones files (bonD0.<depth> ...) and the score files live in HACKDIR
## (user://nethack) and stay there: a later character can find the bones.

const ROOT := "user://saves"
const BLOB := "save.bin"
const META := "meta.json"


## Slot id of a character name: lower case, only a-z 0-9 _ @ (anything else
## becomes "_"), so it is a safe folder name on every platform.
static func id_for(name: String) -> String:
	var out := ""
	for i in name.length():
		var ch := name[i]
		var c := ch.unicode_at(0)
		var okc: bool = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch == "_" or ch == "@"
		out += ch if okc else "_"
	out = out.to_lower()
	if out == "":
		out = "adventurer"
	return out


static func slot_dir(id: String) -> String:
	return ROOT + "/" + id


static func _read_meta(id: String) -> Dictionary:
	var p := slot_dir(id) + "/" + META
	if not FileAccess.file_exists(p):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(p))
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = parsed
	d["id"] = id
	return d


## True when the slot is a NetHack debug (wizard) mode save. New slots carry
## an explicit "wizard" flag; older wizard slots are recognised by their name
## because NetHack always names a wizard-mode hero "wizard".
static func is_wizard_slot(slot: Dictionary) -> bool:
	if slot.is_empty():
		return false
	if slot.has("wizard"):
		return bool(slot.get("wizard", false))
	return str(slot.get("name", "")).to_lower() == "wizard"


## The slot with this id, or {} when it does not exist (meta and save bytes).
static func find(id: String) -> Dictionary:
	if id == "" or id.find("/") >= 0 or id.find("\\") >= 0 or id.find("..") >= 0:
		return {}
	var d := _read_meta(id)
	if d.is_empty() or not FileAccess.file_exists(slot_dir(id) + "/" + BLOB):
		return {}
	return d


static func read_blob(id: String) -> PackedByteArray:
	var p := slot_dir(id) + "/" + BLOB
	if not FileAccess.file_exists(p):
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(p)


## All usable slots, newest first.
static func list() -> Array:
	var out: Array = []
	var da := DirAccess.open(ROOT)
	if da == null:
		return out
	for d in da.get_directories():
		var m := find(str(d))
		if not m.is_empty():
			out.append(m)
	out.sort_custom(func(a, b): return float(a.get("updated", 0)) > float(b.get("updated", 0)))
	return out


## Most recently saved slot, or {} when there is no save.
static func latest() -> Dictionary:
	var all := list()
	if all.is_empty():
		return {}
	return all[0]


## Store the NetHack save file (bytes + its name in HACKDIR/save) as the slot
## of character `name`. `info` carries display data (depth, branch, moves, hp,
## max_hp, gold, xp, title). Returns the stored slot dictionary.
## Returns the stored slot dictionary, or {} when the files could not be
## written (the old slot is kept intact in that case).
static func store(name: String, file_name: String, blob: PackedByteArray, info: Dictionary) -> Dictionary:
	var id := id_for(name)
	var dir_abs := ProjectSettings.globalize_path(slot_dir(id)).simplify_path()
	var mk := DirAccess.make_dir_recursive_absolute(dir_abs)
	if mk != OK and not DirAccess.dir_exists_absolute(dir_abs):
		return {}
	var old := _read_meta(id)
	var now := Time.get_unix_time_from_system()
	# Write both files under temp names first, then swap them in. A crash
	# mid-write never leaves a half written save or meta file behind.
	var tmp := dir_abs + "/" + BLOB + ".tmp"
	var dst := dir_abs + "/" + BLOB
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return {}
	f.store_buffer(blob)
	f.close()
	if FileAccess.get_file_as_bytes(tmp).size() != blob.size():
		DirAccess.remove_absolute(tmp)
		return {}
	var meta := {
		"name": name,
		"file": file_name,
		"wizard": bool(info.get("wizard", false)),
		"title": str(info.get("title", name)),
		"depth": int(info.get("depth", 1)),
		"branch": int(info.get("branch", 0)),
		"moves": int(info.get("moves", 0)),
		"hp": int(info.get("hp", 0)),
		"max_hp": int(info.get("max_hp", 0)),
		"gold": int(info.get("gold", 0)),
		"xp": int(info.get("xp", 1)),
		"size": blob.size(),
		"created": float(old.get("created", now)),
		"updated": now,
	}
	var meta_tmp := dir_abs + "/" + META + ".tmp"
	var mf := FileAccess.open(meta_tmp, FileAccess.WRITE)
	if mf == null:
		DirAccess.remove_absolute(tmp)
		return {}
	mf.store_string(JSON.stringify(meta, "\t"))
	mf.close()
	if FileAccess.file_exists(dst):
		DirAccess.remove_absolute(dst)
	if DirAccess.rename_absolute(tmp, dst) != OK:
		return {}
	var meta_dst := dir_abs + "/" + META
	if FileAccess.file_exists(meta_dst):
		DirAccess.remove_absolute(meta_dst)
	if DirAccess.rename_absolute(meta_tmp, meta_dst) != OK:
		return {}
	meta["id"] = id
	return meta


static func delete(id: String) -> bool:
	var d := _read_meta(id)
	if d.is_empty() and not FileAccess.file_exists(slot_dir(id) + "/" + BLOB):
		return false
	if id == "" or id.find("/") >= 0 or id.find("\\") >= 0 or id.find("..") >= 0:
		return false
	var dir_abs := ProjectSettings.globalize_path(slot_dir(id)).simplify_path()
	for f in [BLOB, BLOB + ".tmp", META]:
		if FileAccess.file_exists(dir_abs + "/" + f):
			DirAccess.remove_absolute(dir_abs + "/" + f)
	DirAccess.remove_absolute(dir_abs)
	return true


## Numeric user id of this process, read from /proc/self/status (Linux and
## Android). NetHack names its save files save/<uid><name>; "" when unknown.
static func current_uid() -> String:
	if not FileAccess.file_exists("/proc/self/status"):
		return ""
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return ""
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("Uid:"):
			var t := line.replace("\t", " ").split(" ", false)
			if t.size() >= 2:
				return str(t[1]).strip_edges()
			break
	return ""


## File name NetHack looks for in HACKDIR/save when it starts with
## "name:<slot.name>" on this device: <current uid><name>.
static func restore_file_name(slot: Dictionary) -> String:
	var nm := str(slot.get("name", ""))
	var uid := current_uid()
	if uid != "" and nm != "":
		return uid + nm
	return str(slot.get("file", nm))


## "just now", "3 min ago", "2 h ago", "4 d ago"
static func ago_text(updated: float) -> String:
	var secs: int = int(maxf(0.0, Time.get_unix_time_from_system() - updated))
	if secs < 45:
		return "just now"
	if secs < 3600:
		return "%d min ago" % maxi(1, secs / 60)
	if secs < 86400:
		return "%d h ago" % (secs / 3600)
	return "%d d ago" % (secs / 86400)


## NetHack 3.6.7 branch number (dungeon.def order): 0 Dungeons of Doom,
## 1 Gehennom, 2 Mines, 3 Quest, 4 Sokoban, 5 Fort Ludios, 6 Vlad's Tower,
## 7 Elemental Planes.
static func branch_name(branch: int) -> String:
	match branch:
		1: return "Gehennom"
		2: return "Mines"
		3: return "Quest"
		4: return "Sokoban"
		5: return "Fort Ludios"
		6: return "Vlad's Tower"
		7: return "Elemental Planes"
	return "Dungeons of Doom"


## One text line for a slot:
## "Zed the Footpad  ·  Dlvl 3  ·  292 turns  ·  12/14 HP  ·  saved 2 min ago"
static func describe(slot: Dictionary) -> String:
	var title := str(slot.get("title", ""))
	if title == "":
		title = str(slot.get("name", "?"))
	var where := "Dlvl %d" % int(slot.get("depth", 1))
	var br := int(slot.get("branch", 0))
	if br != 0:
		where = "%s %d" % [branch_name(br), int(slot.get("depth", 1))]
	var parts: Array = [title, where, "%d turns" % int(slot.get("moves", 0))]
	if int(slot.get("max_hp", 0)) > 0:
		parts.append("HP %d/%d" % [int(slot.get("hp", 0)), int(slot.get("max_hp", 0))])
	parts.append("saved " + ago_text(float(slot.get("updated", 0))))
	return "  ·  ".join(PackedStringArray(parts))
