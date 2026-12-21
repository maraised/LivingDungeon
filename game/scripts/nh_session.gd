class_name NHSession
extends RefCounted
## Runs the real NetHack 3.6.7 engine (nethack/port/nh_host.c, GDExtension
## class NHHost) and keeps the frontend in sync:
##   - terminal output -> NHTerm (80x24 screen emulation)
##   - probe file      -> NHState (level, hero, monsters, items, stats)
##   - key input       -> NetHack's stdin (inside a pseudo terminal)
##
## NetHack's data files (nhdat with all dungeon levels, sysconf) are bundled
## inside the game as res:// resources and unpacked once into user://nethack/,
## which becomes NetHack's HACKDIR (nhdat, sysconf, perm, record, probe.txt).
##
## Saving: NetHack keeps a game in HACKDIR/save/<uid><name> (written by its
## own save command "S") and loads it again when a game with that name starts.
## The frontend copies that file into user://saves/<slot>/ (see NHSaves). Bones
## files (bonD0.<depth> ...) and the score files stay in HACKDIR.

signal screen_updated
signal state_updated(state: NHState)
signal session_exited

## [source file in res://nethack/data, file name NetHack expects in HACKDIR].
## The ".txt" names make sure the exports include them (include_filter *.txt).
const DATA_FILES: Array = [["nhdat.txt", "nhdat"], ["sysconf.txt", "sysconf"]]
const SAVE_FILES: Array[String] = ["perm", "record", "logfile", "xlogfile"]
## No "name:" here: on a new game the player types the character name at
## NetHack's own "Who are you?" prompt (whoami() is skipped by clearing the
## USER / LOGNAME environment before the child starts). A restored game gets
## "name:<character>" appended in start_load().
## color: NetHack's own colour option (iflags.use_color). The tty map then
## gets real CLR_* colours from mapglyph(), which the probe passes to the ASCII
## map; the termcap backend has no colour strings, so the tty text is unchanged.
const BASE_OPTIONS := "number_pad:0,!hitpointbar,showexp,time,autopickup,pickup_types:$,travel,autodescribe,color,altmeta"
const DEFAULT_OPTIONS := BASE_OPTIONS
const ENV_NAMES: Array[String] = ["USER", "LOGNAME", "USERNAME"]

var host = null
var term := NHTerm.new()
var state := NHState.new()
var hackdir := ""
var save_dir := ""            # HACKDIR/save: NetHack's own save files
var probe_path := ""
var options := DEFAULT_OPTIONS
var running := false
var start_error := ""
var launched_once := false

var _last_probe := ""
var _exit_emitted := true


static func available() -> bool:
	return ClassDB.class_exists("NHHost")


func prepare_dir() -> bool:
	hackdir = ProjectSettings.globalize_path("user://nethack").simplify_path()
	if DirAccess.make_dir_recursive_absolute(hackdir) != OK and not DirAccess.dir_exists_absolute(hackdir):
		start_error = "cannot create " + hackdir
		return false
	for entry in DATA_FILES:
		var res_path := "res://nethack/data/" + str(entry[0])
		var name_out := str(entry[1])
		if not FileAccess.file_exists(res_path):
			start_error = "missing " + res_path
			return false
		var src := FileAccess.get_file_as_bytes(res_path)
		var dst_path := hackdir + "/" + name_out
		var same := false
		if FileAccess.file_exists(dst_path):
			var old := FileAccess.get_file_as_bytes(dst_path)
			same = old.size() == src.size() and old == src
		if not same:
			var f := FileAccess.open(dst_path, FileAccess.WRITE)
			if f == null:
				start_error = "cannot write " + dst_path
				return false
			f.store_buffer(src)
			f.close()
	# Remove stale lock files that NetHack leaves behind when a game process is
	# stopped without a clean exit: "alock.0" ... (too many of them make NetHack
	# refuse to start: "Too many hacks running now.") and the per-character lock
	# "<uid><name>.0" (otherwise the next game with that name stops at "There is
	# already a game in progress under your name.  Destroy old game? [yn]").
	# Only one game runs in this folder at a time, so any lock file here is stale.
	var level_lock := RegEx.new()
	level_lock.compile("^[0-9]+[A-Za-z0-9_]*\\.[0-9]+$")
	var hdir := DirAccess.open(hackdir)
	if hdir != null:
		for f in hdir.get_files():
			var is_alock: bool = f.find("lock.") >= 0 and f.length() > 0 and f[f.length() - 1] >= "0" and f[f.length() - 1] <= "9"
			if is_alock or level_lock.search(f) != null:
				hdir.remove(f)
	# lock_file(HLOCK=\"perm\") hard-links perm to perm_lock. A killed process
	# leaves perm_lock behind and the next start waits 10 s and gives up.
	var perm_lock := hackdir + "/perm_lock"
	if FileAccess.file_exists(perm_lock):
		DirAccess.remove_absolute(perm_lock)
	for name in SAVE_FILES:
		var p := hackdir + "/" + name
		if not FileAccess.file_exists(p):
			var f2 := FileAccess.open(p, FileAccess.WRITE)
			if f2 != null:
				f2.close()
	# NetHack writes a save file as save/<uid><name>; the folder must exist or
	# the save command fails ("Cannot create save file").
	save_dir = hackdir + "/save"
	if DirAccess.make_dir_recursive_absolute(save_dir) != OK and not DirAccess.dir_exists_absolute(save_dir):
		start_error = "cannot create " + save_dir
		return false
	probe_path = hackdir + "/probe.txt"
	return true


## Names of the files in HACKDIR/save (empty when there is none).
func save_files() -> Array[String]:
	var out: Array[String] = []
	if save_dir == "":
		return out
	var sd := DirAccess.open(save_dir)
	if sd == null:
		return out
	for f in sd.get_files():
		if f != "" and not f.ends_with(".tmp"):
			out.append(f)
	out.sort()
	return out


## Remove every save file NetHack left in HACKDIR/save (a new game must not
## pick up an old save; a load writes the wanted save itself).
func clear_save_dir() -> void:
	if save_dir == "":
		return
	var sd := DirAccess.open(save_dir)
	if sd == null:
		return
	for f in sd.get_files():
		sd.remove(f)


## Start a fresh NetHack game: the child process starts at NetHack's character
## creation ("Who are you?" when `name` is empty, else that name is used).
## `wizard` starts NetHack's own debug / wizard mode (option playmode:debug,
## set by the main menu switch "Wizard mode"; the shipped sysconf lists
## WIZARDS=*). NetHack names the hero "wizard" itself in this mode.
func start_new(name := "", wizard := false) -> bool:
	start_error = ""
	if not available():
		start_error = "NHHost extension not loaded"
		return false
	if host == null:
		host = ClassDB.instantiate("NHHost")
		if host == null:
			start_error = "cannot create NHHost"
			return false
	if running:
		host.stop()
		running = false
	if not prepare_dir():
		return false
	clear_save_dir()
	if wizard:
		_allow_wizard_for_test()
		return _launch(BASE_OPTIONS + ",playmode:debug")
	if name == "":
		# NetHack's whoami() falls back to $USER / $LOGNAME / getlogin(); with
		# none of them set it asks "Who are you?" so the player names the hero.
		for ev in ENV_NAMES:
			OS.unset_environment(ev)
		return _launch(BASE_OPTIONS)
	return _launch(BASE_OPTIONS + ",name:" + name)


## Safety net for the "Wizard mode" switch: make sure the unpacked sysconf
## allows debug mode (the shipped file already has WIZARDS=*; prepare_dir()
## rewrites sysconf from res://nethack/data/sysconf.txt on every start).
func _allow_wizard_for_test() -> void:
	var p := hackdir + "/sysconf"
	if not FileAccess.file_exists(p):
		return
	var txt := FileAccess.get_file_as_string(p)
	if txt.find("WIZARDS=*") < 0:
		txt = txt.replace("WIZARDS=root games", "WIZARDS=*")
		if txt.find("WIZARDS=*") < 0:
			txt += "\nWIZARDS=*\n"
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f != null:
			f.store_string(txt)
			f.close()


## Restore a saved game: the save file bytes (from a NHSaves slot) are put
## into HACKDIR/save under `file_name` and NetHack starts with `name:<name>`;
## its restore_saved_game() finds the file and prints "Restoring save file...".
## A wizard-mode save also starts with `playmode:debug`, so NetHack is in
## debug mode from the first frame and looks for the hero name "wizard".
func start_load(name: String, file_name: String, data: PackedByteArray, wizard := false) -> bool:
	start_error = ""
	if not available():
		start_error = "NHHost extension not loaded"
		return false
	if host == null:
		host = ClassDB.instantiate("NHHost")
		if host == null:
			start_error = "cannot create NHHost"
			return false
	if running:
		host.stop()
		running = false
	if not prepare_dir():
		return false
	clear_save_dir()
	var dst := save_dir + "/" + file_name
	var f := FileAccess.open(dst, FileAccess.WRITE)
	if f == null:
		start_error = "cannot write " + dst
		return false
	f.store_buffer(data)
	f.close()
	if wizard:
		_allow_wizard_for_test()
		return _launch(BASE_OPTIONS + ",playmode:debug,name:" + name)
	return _launch(BASE_OPTIONS + ",name:" + name)


func _launch(opts: String) -> bool:
	options = opts
	if FileAccess.file_exists(probe_path):
		DirAccess.remove_absolute(probe_path)
	term = NHTerm.new()
	state = NHState.new()
	_last_probe = ""
	screen_updated.emit()
	var ok: bool = host.start(hackdir, probe_path, options)
	running = ok
	launched_once = launched_once or ok
	_exit_emitted = not ok
	if not ok:
		start_error = "NetHack host failed to start"
	return ok


func feed(text: String) -> void:
	if host == null or not running:
		return
	host.feed(text)


func stop() -> void:
	if host != null:
		host.stop()
	running = false
	_exit_emitted = true


## Call once per frame. Reads terminal output and the probe file.
func pump() -> void:
	if host == null or not launched_once:
		return
	var out: String = host.poll()
	if out != "":
		term.feed(out)
		screen_updated.emit()
	var alive: bool = host.alive()
	if not FileAccess.file_exists(probe_path):
		pass
	else:
		var text := FileAccess.get_file_as_string(probe_path)
		if text != _last_probe and text.ends_with("end\n"):
			var st := NHState.new()
			if st.parse(text):
				_last_probe = text
				state = st
				state_updated.emit(state)
	if running and not alive:
		# one more frame to drain output, then report the exit
		var tail: String = host.poll()
		if tail != "":
			term.feed(tail)
			screen_updated.emit()
		else:
			running = false
			if not _exit_emitted:
				_exit_emitted = true
				session_exited.emit()
