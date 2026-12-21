extends Node3D
## Living Dungeon: 3D frontend for the real NetHack 3.6.7 codebase.
##
## NetHack runs in-process (nethack/port/nh_host.c, GDExtension NHHost) inside
## a pseudo terminal. NHSession feeds its 80x24 tty screen into NHTerm and reads
## the probe file (src/nh_sonde.c) into NHState. Everything in 3D - the level
## geometry, doors, stairs, monsters, items and the minimap/map - is built from
## that real NetHack state; every move and command is resolved by NetHack.
##
## Two movement modes (F2 or the Mode button switches any time):
##   VoxHack (default) . free, seamless movement: hold the arrow keys or the touch
##                       joystick, or click / tap a square in the 3D view. Up/Down walk
##                       along the view, Left/Right strafe; the mouse looks around. No
##                       centre dots and no highlight. The body moves freely (not tied
##                       to the grid) at 5.2 m/s (about 0.46 s per 2.4 m cell); the
##                       NetHack hero square follows the body one step at a time: the
##                       step key goes out as the body crosses a cell border and NetHack
##                       answers while the body walks on, and a refused step stops the
##                       body at the border. A partial stick tilt walks slower and
##                       letting go stops on the spot. Time stands still completely
##                       while you stand still: NetHack only takes a turn when you move.
##   Turn-based ........ one step per tap (8-way pad / Up), click / tap a square to
##                       walk there, Left/Right aim 45 deg, centre dots and the gold
##                       highlight on the aimed square; time stands still while you wait.
##
## Controls (desktop)
##   F2 ................ switch VoxHack <-> turn-based (touch: Mode button)
##   Arrows ............ VoxHack: hold Up/Down to walk, Left/Right to strafe (mouse
##                       turns); turn-based: Up/Down step, Left/Right aim 45 deg (free)
##   Left click ........ walk to the square under the crosshair (with a free mouse
##                       pointer: under the pointer); a monster next to the hero is
##                       attacked. Touch: a tap on the 3D view moves there too
##   W A S D ........... go straight to NetHack as its own commands: w wield, a apply,
##                       s search, d drop; Shift+W wear, Shift+A take off all armor,
##                       Shift+S save, Shift+D drop item type
##   Mouse ............. look / aim (turn-based: aim snaps to the nearest of 8 squares)
##   Tab ............... first person <-> third person
##   M ................. pull-up map (minimap is always in the corner)
##   F1 ................ command menu (touch: Commands button)
##   ;  and  _ ......... farlook / travel: the map opens with a cursor that you
##                       move with the stick, arrows or a tap
##   All other keys .... go straight to NetHack (h j k l y u b n, e eat, i inventory, ...).
##                       Ctrl+letter sends the control code (^D kick, ^O overview,
##                       ^P previous messages, ^R redraw, ^T teleport, ^X attributes),
##                       Alt+letter sends NetHack's meta key (ESC+letter), Esc is sent
##                       to NetHack when no panel is open.
##   Touch ............. VoxHack: drag the lower left as a joystick (hold = walk,
##                       tilt = speed), tap a square to walk there, drag elsewhere to
##                       look. Turn-based: 8-way pad, one step per tap, tap a square
##                       to walk there. Quick command chips, View / Map /
##                       Mode / Attack / Keys / More / Menu / Commands buttons.
##                       The app opens on the main menu: Continue, New character
##                       (own "Who are you?" name page), saved characters
##                       (Load / Delete), Sound, Quit. Saves are loaded and deleted
##                       there only. The Menu button saves quietly (NetHack's own
##                       save command) and comes back to the main menu; the game
##                       must be left to save, like in NetHack itself. The app
##                       saves the same way when it goes to the background or
##                       the window closes, and continues from that save when
##                       it comes back. Nothing saves by itself while you play.
##                       "Keys" opens the popup command keyboard (qwerty / symbols /
##                       Meta / Ctrl like gurr's Android port); every Ctrl / Meta
##                       key sends its NetHack key and the Commands menu lists all
##                       of them (Kick ^D first, ...). NetHack's prompts and menus
##                       are tappable (yes/no buttons, direction pad, item and menu
##                       entries, multi-select pick-up lists); lists scroll with a
##                       finger drag. Plain NetHack messages never open a popup;
##                       tap the message log for history. Android Back closes the
##                       topmost panel first and leaves the app when none is open.
##   Map ............... shows the whole 79x21 level (dark squares = unexplored) with
##                       an ASCII button for NetHack-style symbols. Stays open while
##                       you walk; tap a cell, then "Look here" or "Travel here".
##                       The corner minimap has -/+ zoom buttons (mouse wheel works).
##
## If the NHHost extension is missing (e.g. a platform without the engine
## binary) the app falls back to the look test scene (res://main.tscn).

const DIR_KEYS := {
	Vector2i(-1, 0): "h", Vector2i(0, -1): "k", Vector2i(1, -1): "u", Vector2i(1, 0): "l",
	Vector2i(1, 1): "n", Vector2i(0, 1): "j", Vector2i(-1, 1): "b", Vector2i(-1, -1): "y",
}
const SECTOR := PI * 0.25
const WALKABLE_CHARS := ".#<>+oD_{}\\G^=TIs"

const PACE_CURSOR_MS := 130.0    # cursor mode: time between two cursor moves
const AUTO_STEP_MS := 130.0      # turn-based click / tap to move: pause between two steps
const STICK_DEAD := 0.18         # joystick: below this the stick does not walk
const STICK_DIAG := 0.38         # joystick: both axes above this = diagonal walk
const WALK_SPEED := 5.2          # VoxHack body speed (m/s): a 2.4 m cell in about 0.46 s
const WALK_RADIUS := 0.34        # body collision radius (m)
const WALK_MAX_FRAME := 0.05     # longest movement step per frame (slow frames never tunnel)
const WALK_INFLIGHT_MS := 450.0  # no probe answer in this time: the step was lost or refused
# Terrain the body can walk into: floor, corridor, stairs/ladder, doorway, open door,
# altar, grave, throne, trap, drawbridge, ice, fountain, sink, and liquid (pool,
# water, lava: NetHack itself decides whether the hero can enter it; if not, the
# step is refused and the body stops). Closed doors (D) are asked open; walls,
# rock, unexplored blank, trees and bars stop the body.
const WALK_OPEN_CHARS := ".#<>+o_G\\^=I{s~}L"

const NAME_MAX := 16             # longest hero name typed on the "Who are you?" page

# NetHack's status line condition words (src/botl.c) -> readable names for the
# HUD status panel. NetHack's own save is save-and-exit (S -> "Really save?"
# -> y): it writes the save file, prints "Be seeing you..." and exits. The
# frontend only uses it to leave the game (Menu button, app background, window
# close) and never while the player is walking, so play is never interrupted.
const CONDITION_NAMES := {
	"Stone": "Turning to stone", "Slime": "Turning to slime", "Strngl": "Strangled",
	"FoodPois": "Food poisoned", "TermIll": "Terminally ill", "Satiated": "Satiated",
	"Hungry": "Hungry", "Weak": "Weak", "Fainting": "Fainting", "Fainted": "Fainted",
	"Starved": "Starving", "Burdened": "Burdened", "Stressed": "Stressed",
	"Strained": "Strained", "Overloaded": "Overloaded", "Blind": "Blinded",
	"Deaf": "Deaf", "Stun": "Stunned", "Conf": "Confused",
	"Hallu": "Hallucinating", "Lev": "Levitating", "Fly": "Flying", "Ride": "Riding",
}

var dungeon: Dungeon
var fx: Fx
var player: Player
var hud: NHud
var camera: Camera3D
var monsters: Array = []

var turn_based := false         # false = VoxHack (hold to walk, time stands still when idle), true = turn-based
var map_open := false
var commands_open := false
var dead := false
var wizard_mode := false         # NetHack debug mode for new characters (main menu switch, kept in user://settings.cfg)
var touch_controls := true       # on-screen touch UI: on for touch devices, off on a computer unless switched on
var player_hp := 0
var player_max_hp := 1

var session := NHSession.new()
var nh_state := NHState.new()
var nh_theme_key := "doom"
var nh_started := false
var _level_key := ""
var _map_sig := ""
var _struct_sig := ""
var _items_root: Node3D
var _items: Dictionary = {}          # "x,y,cls,name" -> ItemProp on the floor
var _map_sel := Vector2i(-999, -999) # cell selected on the pull-up map
var _mini_open_ms := 0               # time a tap on the minimap opened the map
var _mini_open_pos := Vector2.ZERO   # ... and where (to swallow the emulated click)
var _cursor_mode := ""               # "" | "look" (farlook ;) | "travel" (_)
var _cursor_cell := Vector2i(-999, -999)
var _travel_dest := Vector2i(-999, -999)
var _pick_menu_was := false
var _pick_labels: Array = []
var _multi_titles: Dictionary = {}   # menu titles that stay open after a tap (PICK_ANY lists)
var _tap_title := ""                 # menu title tapped in _answer (multi check)
var _tap_sig := ""
var _tap_entries := 0
var _tap_ms := 0
var _typing_prefix := ""             # active NetHack text prompt (getlin) prefix
var _typing_base := ""               # row text when that prompt was first seen (nothing typed yet)
var _typing_seq0 := -1               # _probe_seq when that prompt was first seen
var _q_cand_dead := false            # the question line was a plain message (a probe followed it)
var _pick_line := ""                 # getpos line on row 0 ("Move cursor to ...")
var _pick_line_seq := -1             # _probe_seq when that getpos line appeared
var _pick_block := false             # getpos was cancelled: do not re-enter on its leftover line
var _cursor_probe_seq := -1          # _probe_seq when the getpos cursor started
var _ext_cmd := ""                   # extended (#) command the frontend types for you
var _ext_cmd_active := false         # "#..." is being typed on NetHack's command line
var _ext_cmd_ms := 0                 # time of the last key sent for it
var _ext_cmd_typed := ""             # last extended command typed this way (tests)
var _ext_cmd_tries := 0              # extra "#" keys sent when a page swallowed the first one
var _ext_cmd_done_row := ""         # command line row that Enter was just sent on
var _walk_pad_dir := Vector2i.ZERO   # VoxHack: 8-way world direction currently held
var _walk_inflight := false          # a step key was sent; waiting for NetHack's answer
var _walk_pred := Vector2i(-999, -999)  # cell of the in-flight step (body cell / door cell)
var _walk_door := false              # the in-flight step asked to open a closed door
var _walk_refused_cell := Vector2i(-999, -999)  # cell NetHack refused: do not enter until the input changes
var _walk_refused_char := ""         # terrain of that cell when it was refused
var _walk_resync := false            # the hero moved by something else (travel, trap): follow it
var _walk_was_held := false          # the walk input was held on the last tick
var _walk_sent_hero := Vector2i(-1, -1)
var _walk_sent_moves := -1
var _walk_sent_seq := 0
var _walk_send_ms := 0
var _walk_latency_ms := 30.0         # measured key -> probe delay (EMA)
var _state_seq := 0                  # counts probe updates
var _cursor_last_pad := Vector2i.ZERO
var _next_cursor_ms := 0
var _auto_target := Vector2i(-999, -999)   # click / tap to move: destination cell
var _auto_path: Array[Vector2i] = []       # VoxHack: path cells still ahead of the body
var _auto_prev := Vector2i(-999, -999)     # VoxHack: path cell the body was last in
var _auto_turn_moves := -1                 # turn-based: moves counter when the step was sent
var _auto_turn_from := Vector2i(-999, -999) # turn-based: hero cell when the step was sent
var _auto_turn_ms := 0                     # turn-based: time the step was sent
var _last_page_sig := ""             # --More-- page already written to the message log
var _auto_more_sig := ""             # --More-- page that was auto-dismissed
var _auto_more_ms := 0
var _kb_auto := false                # popup keyboard was opened by a NetHack prompt
var _kb_manual_hide := false         # player hid the keyboard during this prompt
var _kb_prompt_title := ""           # prompt the auto-open keyboard belongs to
var test_walk_input := Vector2i.ZERO  # selftest hook: x = strafe right, y = forward
var _hero_cell := Vector2i(-1, -1)
var _last_hp := -1
var _ended := false
var _prompt_data: Dictionary = {"visible": false}
var _probe_seq := 0                  # probe updates seen (NetHack is ready for a command)
var _q_cand := ""                    # message-row line ending in ? or : that may be a prompt
var _q_cand_seq := -1                # _probe_seq when that line first appeared
var _q_cand_ms := 0                  # time when that line first appeared
var _probe_frame := -1               # process frame of the last probe update
var _menu_re: RegEx
var _prompt_re: RegEx
var _paging_re: RegEx
var _shadow_tex: Texture2D
var _map_prev_captured := false
var _selftest_started := false
var _fallback_done := false
# ---- saves (see NHSaves)
var _saves: Array = []              # save slots, newest first (NHSaves.list())
var _save_name := ""                # character name NetHack shows in its picker
var _saving := false                # save handshake with NetHack is running
var _save_stage := 0                # 0 idle, 1 "S" sent, 2 "y" sent (wait for exit)
var _save_overwrite_answered := false  # answered NetHack's "Overwrite the old file?" once
var _save_start_ms := 0
var _save_sent_ms := 0
var _save_reason := ""              # "menu" (Menu button), "app" (background), "close" (window close)
var _save_pending := ""             # reason of a requested save that waits for a clear turn
var _save_esc_ms := 0               # last Esc / Space sent to close a NetHack prompt before saving
var _resume_slot := ""              # save stored when the app went to the background: reload on resume
var _exit_saved := false            # save stored on the way out (window close)
var _menu_name := ""                # text typed on the main menu's "Who are you?" page
var _menu_name_active := false      # name entry page is open: keys edit the name
var sfx: NhSfx                      # small sound effects (step, pickup, hit, ...)
var _sfx_last_msg := ""             # last message the sound hook looked at
var _sfx_step_ms := 0               # last step sound (rate limit)
var _restoring := false             # a saved game is being restored
var _restore_ms := 0
var _restored_msg := ""             # HUD message pushed when the restore is done
var _game_wizard := false           # the running / loading game is a NetHack wizard (debug) game
var _auto_keep_save := false        # answer NetHack's wizard "keep the save file?" prompt with No
var _keep_prompt_answered := false  # sent that "n"; keep the stale prompt line hidden until it leaves the screen


func _ready() -> void:
	randomize()
	if not NHSession.available():
		_fallback_to_look_test()
		return
	_setup_environment()
	_shadow_tex = TexUtil.load_image_texture("res://assets/textures/contact_shadow.png")
	_menu_re = RegEx.new()
	_menu_re.compile("(?:^|\\s)([A-Za-z0-9$:]) ([+\\-*|#]) (\\S.*)$")
	_prompt_re = RegEx.new()
	_prompt_re.compile("\\[[^\\[\\]]{1,24}\\](?:\\s*\\([^()]{1,8}\\))?\\s*$")
	_paging_re = RegEx.new()
	_paging_re.compile("\\(\\d+ of \\d+\\)")

	dungeon = Dungeon.new()
	dungeon.name = "Dungeon"
	dungeon.auto_test_map = false
	add_child(dungeon)

	_items_root = Node3D.new()
	_items_root.name = "Items"
	add_child(_items_root)

	fx = Fx.new()
	fx.name = "Fx"
	add_child(fx)

	sfx = NhSfx.new()
	sfx.name = "Sfx"
	add_child(sfx)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 78.0
	camera.near = 0.05
	camera.far = 90.0
	add_child(camera)
	camera.make_current()

	player = Player.new()
	player.name = "Player"
	player.game = self
	player.dungeon = dungeon
	player.cam = camera
	player.nh_mode = true
	add_child(player)

	hud = NHud.new()
	hud.name = "Hud"
	hud.nh_main = self
	hud.player = player
	hud.dungeon = dungeon
	add_child(hud)
	player.hud = hud
	player.nh_place(Vector2i(0, 0), true)

	hud.view_pressed.connect(player.toggle_view)
	hud.mode_pressed.connect(toggle_move_mode)
	hud.attack_pressed.connect(func(): player_attack())
	hud.pad_pressed.connect(_on_pad_pressed)
	hud.pad_released.connect(nh_pad_release)
	hud.map_pressed.connect(toggle_map)
	hud.commands_pressed.connect(func(): toggle_commands(true))
	hud.commands_closed.connect(func(): toggle_commands(false))
	hud.more_pressed.connect(func(): _answer(" "))
	hud.menu_pressed.connect(return_to_menu)
	hud.main_menu_continue.connect(_menu_continue)
	hud.main_menu_new.connect(_menu_new_character)
	hud.main_menu_load.connect(load_game)
	hud.main_menu_delete.connect(delete_save)
	hud.main_menu_quit.connect(func(): get_tree().quit())
	hud.main_menu_sound.connect(toggle_sound)
	hud.main_menu_wizard.connect(toggle_wizard_mode)
	hud.main_menu_touch.connect(toggle_touch_controls)
	hud.prompt_dir_pressed.connect(_on_prompt_dir_pressed)
	hud.name_start.connect(_menu_name_confirm)
	hud.name_cancel.connect(_menu_name_cancel)
	hud.name_field_pressed.connect(_on_name_field_pressed)
	hud.answer_pressed.connect(_answer)
	hud.command_chosen.connect(_on_command_chosen)
	hud.quick_pressed.connect(_on_quick_pressed)
	hud.keys_pressed.connect(toggle_keyboard)
	hud.keyboard_key.connect(_on_keyboard_key)
	hud.keyboard_hidden.connect(_on_keyboard_hidden)
	hud.map_action.connect(_on_map_action)
	hud.map_cell_tapped.connect(_on_map_cell_tapped)
	hud.set_move_mode(turn_based)
	hud.set_menu_sound(sfx.enabled)
	_load_wizard_setting()
	hud.set_menu_wizard(wizard_mode)
	hud.set_wizard_commands(wizard_mode)
	_load_touch_setting()
	hud.set_touch_controls(touch_controls)
	hud.set_menu_touch(touch_controls)

	session.state_updated.connect(_on_state)
	session.session_exited.connect(_on_session_exited)

	# closing the window must save the running game first (NetHack's save is
	# save-and-exit): _on_close_requested does that, then quits
	get_tree().auto_accept_quit = false

	var args := OS.get_cmdline_user_args()
	if "--selftest" in args:
		_start_selftest.call_deferred()
	elif "--shot" in args:
		var idx := args.find("--shot")
		var out_dir: String = args[idx + 1] if idx + 1 < args.size() else "user://shots"
		_start_shot_tour.call_deferred(out_dir)
	else:
		_show_main_menu.call_deferred()


func _fallback_to_look_test() -> void:
	if _fallback_done:
		return
	_fallback_done = true
	print("NHHost extension not available: loading the look test scene instead.")
	get_tree().change_scene_to_file.call_deferred("res://main.tscn")


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.01, 0.016)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.5, 0.68)
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.25
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.045, 0.055, 0.085)
	env.fog_density = 0.014
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.06
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)


# ------------------------------------------------------------------ NetHack session

## Main menu: stop any running game, clear the 3D world and the HUD, hide the
## in-game controls and show the main menu with all saves of this device.
## `notice` is a status line (saved, deleted, error ...).
func _show_main_menu(notice := "") -> void:
	if session.running:
		session.stop()
	_reset_for_start()
	_resume_slot = ""
	_exit_saved = false
	_menu_name = ""
	_menu_name_active = false
	_saves = NHSaves.list()
	hud.set_playing(false)
	hud.set_main_menu(true, _saves, notice)


## Main menu "Continue": load the most recent save.
func _menu_continue() -> void:
	_saves = NHSaves.list()
	if _saves.is_empty():
		hud.set_main_menu(true, _saves, "No saved game to continue.")
		return
	load_game(str((_saves[0] as Dictionary).get("id", "")))


## Main menu "New character": open the "Who are you?" name page.
func _menu_new_character() -> void:
	_menu_name = ""
	_menu_name_active = true
	hud.set_name_entry(true, _menu_name, "")


## "Who are you?" page "Start game": check the typed name and start the new
## character. The name goes to NetHack as the `name:` option, so NetHack's own
## screen after this is the character picker (NetHack never asks its own
## "Who are you?" prompt, which Android's getlogin() skipped anyway).
func _menu_name_confirm() -> void:
	if not _menu_name_active:
		return
	var nm := _menu_name
	if nm == "":
		hud.set_name_entry(true, _menu_name, "Type a name first.")
		return
	if nm.length() > NAME_MAX:
		nm = nm.substr(0, NAME_MAX)
	if wizard_mode and not NHSaves.find("wizard").is_empty():
		hud.set_name_entry(true, _menu_name, "A wizard-mode save already exists. Load it or delete it first.")
		return
	if not NHSaves.find(NHSaves.id_for(nm)).is_empty():
		hud.set_name_entry(true, _menu_name, "A save named %s already exists. Load it from the list or type another name." % nm)
		return
	new_game(nm)


## Name entry "Back": return to the main menu home page.
func _menu_name_cancel() -> void:
	if not _menu_name_active:
		return
	_menu_name_active = false
	_menu_name = ""
	hud.set_name_entry(false)
	_saves = NHSaves.list()
	hud.set_main_menu(true, _saves, "")


func _on_name_field_pressed() -> void:
	if _menu_name_active and not hud.keyboard_open:
		hud.set_keyboard_open(true)


## One key on the name entry page: letters, digits and _ (max NAME_MAX), DEL
## removes the last letter, Enter starts the game, Esc / Back returns.
func _menu_name_input(text: String) -> void:
	if not _menu_name_active:
		return
	if text == "\r" or text == "\n":
		_menu_name_confirm()
		return
	if text == "\u001b":
		_menu_name_cancel()
		return
	if text == "\u007f" or text == "\b":
		if _menu_name.length() > 0:
			_menu_name = _menu_name.substr(0, _menu_name.length() - 1)
			hud.set_name_entry(true, _menu_name, "")
		return
	var msg := ""
	for i in text.length():
		var ch := text[i]
		var c := ch.unicode_at(0)
		var okc: bool = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch == "_"
		if not okc:
			continue
		if _menu_name.length() >= NAME_MAX:
			msg = "Names can be up to %d characters." % NAME_MAX
			break
		_menu_name += ch
	hud.set_name_entry(true, _menu_name, msg)


## Sound on / off (main menu button). The choice is kept in user://settings.cfg.
func toggle_sound() -> void:
	sfx.enabled = not sfx.enabled
	sfx.save_setting()
	hud.set_menu_sound(sfx.enabled)
	var note := "Sound effects: %s." % ("on" if sfx.enabled else "off")
	if hud.main_menu_open:
		hud.set_main_menu(true, _saves, note)
	else:
		hud.push_message(note)


## Wizard (debug) mode on / off (main menu button, kept in user://settings.cfg).
## New characters then start with NetHack's own debug mode (option
## playmode:debug): Ctrl+W wishes for any item, Ctrl+T teleports, the #wiz...
## commands exist and death asks "Die? [yn]" first. The shipped sysconf lists
## WIZARDS=*, so the switch works on every device.
func toggle_wizard_mode() -> void:
	wizard_mode = not wizard_mode
	_save_wizard_setting()
	hud.set_menu_wizard(wizard_mode)
	hud.set_wizard_commands(wizard_mode)
	var note := ("Wizard mode: on. New characters start in NetHack's debug mode (Ctrl+W wish, Ctrl+T teleport, #wiz... commands)." if wizard_mode \
			else "Wizard mode: off. New characters start as normal NetHack games.")
	if hud.main_menu_open:
		hud.set_main_menu(true, _saves, note)
	else:
		hud.push_message(note)


func _load_wizard_setting() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		wizard_mode = bool(cfg.get_value("debug", "wizard_mode", false))


func _save_wizard_setting() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("debug", "wizard_mode", wizard_mode)
	cfg.save("user://settings.cfg")


## True for a desktop display (Windows, Linux, macOS) with a real window: the
## touch UI is off there by default. Headless (the self tests) counts as touch,
## so the tests always see the full on-screen controls.
static func _is_desktop_display(ds_name: String, mobile: bool, web: bool) -> bool:
	return not mobile and not web and ds_name != "headless"


func _default_touch_controls() -> bool:
	return not _is_desktop_display(DisplayServer.get_name(), OS.has_feature("mobile"), OS.has_feature("web"))


## On-screen touch controls on / off (main menu switch "On-screen controls").
## On a computer they start off: the keyboard does everything. The switch shows
## the quick chips, bottom button bar, joystick layer and 8-way pad again (and
## the popup keyboard) and remembers the choice in user://settings.cfg.
func toggle_touch_controls() -> void:
	if touch_controls and OS.has_feature("mobile"):
		# A phone has no hardware keyboard: turning the on-screen controls off
		# would leave the player with no way to type or open panels.
		hud.set_menu_touch(true)
		if hud.main_menu_open:
			hud.set_main_menu(true, _saves, "On-screen controls stay on: a phone needs them to play.")
		else:
			hud.push_message("On-screen controls stay on: a phone needs them to play.")
		return
	touch_controls = not touch_controls
	_save_touch_setting()
	hud.set_touch_controls(touch_controls)
	hud.set_menu_touch(touch_controls)
	var note := ("On-screen controls: on. The touch buttons, joystick and popup keyboard show again." if touch_controls \
			else "On-screen controls: off. The keyboard does everything: F1 Commands, F2 mode, M map, Tab view, Esc back, arrow keys walk in VoxHack.")
	if hud.main_menu_open:
		hud.set_main_menu(true, _saves, note)
	else:
		hud.push_message(note)


func _load_touch_setting() -> void:
	touch_controls = _default_touch_controls()
	if DisplayServer.get_name() == "headless":
		return                      # self tests: always the full on-screen controls
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		touch_controls = bool(cfg.get_value("display", "touch_controls", touch_controls))
	if OS.has_feature("mobile"):
		touch_controls = true      # a phone always needs the on-screen controls


func _save_touch_setting() -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("display", "touch_controls", touch_controls)
	cfg.save("user://settings.cfg")


## NetHack direction key for a prompt direction-pad button (or an arrow key):
## `pad` is screen-relative (x = right, y = up / ahead on screen), the same way
## the walk controls read the stick. The camera follows the hero, so the pad
## must use the camera angle: "Up" is the square ahead on screen, not map north.
func prompt_dir_key(pad: Vector2i) -> String:
	if pad == Vector2i.ZERO:
		return "."                  # Here: your own square
	var d: Vector2i = player._world_dir_from_input(pad)
	if d == Vector2i.ZERO:
		return ""
	return str(DIR_KEYS.get(d, ""))


## A button of a prompt's 3x3 direction pad (prompt_dir_pressed): answer
## NetHack's direction question with the map direction pointed at on screen.
func _on_prompt_dir_pressed(pad: Vector2i) -> void:
	if not bool(_prompt_data.get("visible", false)) or not bool(_prompt_data.get("directions", false)):
		return
	var key := prompt_dir_key(pad)
	if key != "":
		_answer(key)


## Start a new game with the hero name `character_name` (from the name entry
## page of the main menu). With no name it opens that name entry instead.
func new_game(character_name := "") -> void:
	if character_name == "":
		_show_main_menu()
		_menu_new_character()
		return
	_reset_for_start()
	hud.set_main_menu(false)
	hud.set_playing(true)
	_start_new_session(character_name)


## Reset the frontend for a game start (fresh character, restored save or
## New game): clears the 3D world, the HUD and the walk / save state.
func _reset_for_start() -> void:
	map_open = false
	commands_open = false
	hud.set_map_open(false)
	hud.set_commands_open(false)
	_restore_mouse_capture()
	dead = false
	_ended = false
	nh_started = false
	_level_key = ""
	_map_sig = ""
	_struct_sig = ""
	_hero_cell = Vector2i(-1, -1)
	_last_hp = -1
	_cursor_mode = ""
	_cursor_cell = Vector2i(-999, -999)
	_cursor_probe_seq = -1
	_map_sel = Vector2i(-999, -999)
	_travel_dest = Vector2i(-999, -999)
	_mini_open_ms = 0
	_walk_reset()
	_cursor_last_pad = Vector2i.ZERO
	_next_cursor_ms = 0
	_typing_prefix = ""
	_ext_cmd = ""
	_ext_cmd_active = false
	_ext_cmd_typed = ""
	hud.set_look_bar(false)
	_q_cand = ""
	_q_cand_seq = -1
	_q_cand_ms = 0
	_q_cand_dead = false
	_probe_frame = -1
	_typing_base = ""
	_typing_seq0 = -1
	_pick_line = ""
	_pick_line_seq = -1
	_pick_block = false
	_pick_menu_was = false
	_pick_labels.clear()
	_multi_titles.clear()
	_tap_title = ""
	_last_page_sig = ""
	_auto_more_sig = ""
	_auto_more_ms = 0
	_kb_auto = false
	_kb_manual_hide = false
	_kb_prompt_title = ""
	_menu_name_active = false
	_sfx_last_msg = ""
	_sfx_step_ms = 0
	_game_wizard = false
	_auto_keep_save = false
	_keep_prompt_answered = false
	test_walk_input = Vector2i.ZERO
	_saving = false
	_save_stage = 0
	_save_overwrite_answered = false
	_save_reason = ""
	_save_pending = ""
	_restoring = false
	_restored_msg = ""
	hud.close_history()
	hud.set_map_ascii(false)
	nh_state = NHState.new()
	nh_theme_key = "doom"
	for m in monsters:
		if is_instance_valid(m):
			m.queue_free()
	monsters.clear()
	for key in _items.keys():
		var it: Node = _items[key]
		if is_instance_valid(it):
			it.queue_free()
	_items.clear()
	fx.clear_splats()
	dungeon.level_signature = ""
	if dungeon.level_root != null:
		dungeon._clear_level()
	hud.set_dead(false)
	hud.clear_messages()
	hud.set_keyboard_open(false)
	hud.set_map_bar("", [])
	_prompt_data = {"visible": false}
	hud.set_prompt(_prompt_data)
	hud.refresh_from_state()
	player.snap_to_cell()


## Start NetHack with the hero name (option `name:<name>`): NetHack skips
## "Who are you?" and goes straight to the character picker.
func _start_new_session(character_name: String) -> void:
	_game_wizard = wizard_mode
	_save_name = "wizard" if _game_wizard else character_name
	_saves = NHSaves.list()
	if not session.start_new(character_name, wizard_mode):
		_prompt_data = {"visible": true, "title": "NetHack could not start",
			"info_lines": [session.start_error, "Check the nhdat data files and try again from the main menu."],
			"entries": [], "answers": [], "need_input": false, "item_prompt": false,
			"more": false, "start": true, "main_menu": true}
		hud.set_prompt(_prompt_data)
	else:
		_prompt_data = {"visible": false}
		hud.set_prompt(_prompt_data)
		hud.set_more_hint(false)


func _answer(text: String) -> void:
	# #chat: NetHack's dochat() says nothing when no creature stands in the
	# chosen direction (sounds.c), which looks like a dead button. Tell the
	# player, using the probe's full monster list for that square.
	if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)) \
			and str(_prompt_data.get("title", "")).find("Talk to whom") >= 0 \
			and nh_state != null and nh_state.valid:
		var dvec := {"h": Vector2i(-1, 0), "j": Vector2i(0, 1), "k": Vector2i(0, -1), "l": Vector2i(1, 0),
			"y": Vector2i(-1, -1), "u": Vector2i(1, -1), "b": Vector2i(-1, 1), "n": Vector2i(1, 1)}
		if dvec.has(text):
			var tc: Vector2i = nh_state.hero + (dvec[text] as Vector2i)
			var there := false
			for m in nh_state.monsters:
				if int(m.x) == tc.x and int(m.y) == tc.y:
					there = true
					break
			if not there:
				hud.push_message("Nothing happens: there is no creature in that direction to talk to.")
	# a tap on a menu entry: remember the menu so _analyze_screen can tell that
	# it stays open with a toggled mark (a multi-select PICK_ANY menu)
	if bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("multi", false)):
		var t := str(_prompt_data.get("title", ""))
		var ents: Array = _prompt_data.get("entries", [])
		if t != "" and not ents.is_empty() and not bool(_prompt_data.get("more", false)) \
				and text.length() == 1 and text != "\r" and text != "\u001b":
			_tap_title = t
			_tap_sig = str(ents)
			_tap_entries = ents.size()
			_tap_ms = Time.get_ticks_msec()
	nh_send(text)


## Switch between VoxHack (free movement, time stands still when you stop)
## and turn-based movement (one step per tap, dots + aim highlight).
func toggle_move_mode() -> void:
	_set_move_mode(not turn_based)


func _set_move_mode(turn_mode: bool) -> void:
	if turn_based == turn_mode:
		hud.set_move_mode(turn_based)
		return
	turn_based = turn_mode
	_walk_reset()
	_cursor_last_pad = Vector2i.ZERO
	_next_cursor_ms = 0
	if dungeon != null:
		dungeon.set_turn_mode(turn_based)
	if turn_based:
		player.snap_aim_to_sector()
		if nh_started and nh_state.valid and not dead:
			player.nh_settle_to(dungeon.cell_center(nh_state.hero), 0.09)
	player.cancel_joystick()
	hud.set_move_mode(turn_based)
	if nh_started and not dead:
		hud.show_message("Movement: turn-based (dots and highlight, one step per tap)" if turn_based else "Movement: VoxHack (free walk, time stands still when you stop)")


## Commands overlay entry: the NetHack keys to send. ";" and "_" start the
## map cursor modes right away so the map opens with the cursor on it.
func _on_command_chosen(keys: String) -> void:
	toggle_commands(false)
	nh_keys(keys)


func _on_quick_pressed(keys: String) -> void:
	nh_keys(keys)


## Keys chosen by a command button / quick chip: ";" (farlook) and "_" (travel)
## start their cursor modes, "#name\r" and the other extended commands are typed
## onto NetHack's "#" command line for you (see _ext_cmd_send), everything else
## goes straight to NetHack.
func nh_keys(keys: String) -> void:
	if keys == ";":
		nh_start_look()
	elif keys == "_":
		nh_start_travel()
	elif keys.length() >= 3 and keys.begins_with("#") and keys.ends_with("\r"):
		_ext_cmd_send(keys.substr(1, keys.length() - 2))
	else:
		nh_send(keys)


## Extended command ("#name", "#chat", "#loot", ...): the Commands menu sends
## "#name\r" as one string, but NetHack reads the command name letter by letter
## on its message row (tty getline, with its own autocomplete). The frontend
## types it like a player: send "#", read the command line NetHack shows on row
## 0, send the next letter, until the whole name is there, then Enter. Works for
## every extended command, with or without autocomplete.
func _ext_cmd_send(cmd: String) -> void:
	if cmd == "" or not session.running:
		return
	_ext_cmd = cmd
	_ext_cmd_active = true
	_ext_cmd_ms = Time.get_ticks_msec()
	_ext_cmd_tries = 0
	nh_send("#")


## Per-frame step of the extended command typing (see _ext_cmd_send).
func _ext_cmd_tick() -> void:
	if not _ext_cmd_active:
		return
	var now := Time.get_ticks_msec()
	if not session.running or _ended or dead:
		_ext_cmd_active = false
		return
	if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
		# a --More-- page stalls the command line: dismiss it
		nh_send(" ")
		_ext_cmd_ms = now
		return
	var r0 := session.term.row_text(0).strip_edges()
	if not r0.begins_with("#") or not _ext_cmd_text(r0):
		# NetHack has not put the command line on row 0 yet (or has left it).
		# A text page that is still closing can swallow the "#": send it again
		# when the screen is quiet and nothing showed up.
		if now - _ext_cmd_ms > 400 and _ext_cmd_tries < 4 and not bool(_prompt_data.get("visible", false)) and not map_open:
			_ext_cmd_tries += 1
			_ext_cmd_ms = now
			nh_send("#")
			return
		if now - _ext_cmd_ms > 1500:
			_ext_cmd_active = false
		return
	var typed := r0.substr(1, r0.length() - 1).replace(" ", "").replace("_", "-")
	if typed.length() > _ext_cmd.length() or not _ext_cmd.begins_with(typed):
		# autocomplete filled in something else: drop the line
		nh_send("\u001b")
		_ext_cmd_active = false
		return
	if typed == _ext_cmd:
		_ext_cmd_typed = _ext_cmd
		_ext_cmd_active = false
		_ext_cmd_done_row = r0      # the row becomes a question one frame later
		nh_send("\r")
		return
	nh_send(_ext_cmd.substr(typed.length(), 1))
	_ext_cmd_ms = now


## All keyboard input (physical keys and the popup keyboard) ends up here, so
## ";" and "_" start the map cursor modes as well.
func nh_type(key: String) -> void:
	# ";" and "_" start the map cursor modes only when it is the player's
	# turn. While NetHack waits for an answer (a wish, a name, a genocide
	# choice ...) they are normal typed characters, like in a terminal.
	if (key == ";" or key == "_") and can_player_act() and _cursor_mode == "" \
			and not bool(_prompt_data.get("visible", false)) and _typing_prefix == "":
		if key == ";":
			nh_start_look()
		else:
			nh_start_travel()
		return
	nh_send(key)
	if _cursor_mode != "" and key.length() == 1:
		_cursor_track_key(key)


## NetHack runs with altmeta on. In the top-level command loop a single ESC is
## a Meta prefix that waits for the next key (NetHack itself says "For ESC, type
## it twice."), so there a standalone Esc must be sent twice or the next command
## becomes an M- key (Esc then S was "Unknown command M-S"). Open prompts,
## menus and getlin lines read the tty directly and cancel on one ESC; sending
## two there left the second ESC for the next command. `prompt_open` picks the
## right count. An ESC immediately followed by a non-ESC key stays a Meta pair.
static func _altmeta_keys(keys: String, prompt_open: bool = false) -> String:
	var cancel: String = "\u001b" if prompt_open else "\u001b\u001b"
	var out := ""
	var i := 0
	while i < keys.length():
		if keys.unicode_at(i) == 27:
			if i + 1 >= keys.length():
				out += cancel
				i += 1
			elif keys.unicode_at(i + 1) == 27:
				out += "\u001b\u001b"
				i += 2
			else:
				out += "\u001b" + keys[i + 1]
				i += 2
		else:
			out += keys[i]
			i += 1
	return out


func nh_send(keys: String) -> void:
	if not session.running:
		return
	# a key we send starts a new screen interaction: a question seen before it
	# (row 0, ending in "?" or ":") is stale, even when the same text shows up
	# again ("In what direction?" twice in a row)
	_q_cand = ""
	_q_cand_seq = -1
	_q_cand_dead = false
	var prompt_open: bool = bool(_prompt_data.get("visible", false)) or _typing_prefix != "" or _cursor_mode != "" or _ext_cmd_active
	session.feed(_altmeta_keys(keys, prompt_open))


## Send a move / attack wish in world direction `dir` (x right/east, y down/south).
func nh_step_dir(dir: Vector2i) -> void:
	var key: String = str(DIR_KEYS.get(dir, ""))
	if key != "":
		nh_send(key)


func nh_aim_cell() -> Vector2i:
	return player.aim_cell()


## 8-way pad: direction relative to where the camera looks (up = forward).
## One immediate step in the direction (also used by the selftest).
func nh_pad_input(input: Vector2i) -> void:
	if input == Vector2i.ZERO or dead or commands_open or not nh_started:
		return
	if _cursor_mode != "":
		_cursor_step_input(input)
		return
	var dir: Vector2i = player._world_dir_from_input(input)
	if dir == Vector2i.ZERO:
		return
	nh_step_dir(dir)


## Pad press (turn-based and map-cursor modes only: in VoxHack the 8-way pad is
## replaced by the touch joystick): one single step per tap, holding does not
## repeat.
func _on_pad_pressed(dir: Vector2i) -> void:
	if dir == Vector2i.ZERO or dead or commands_open or not nh_started:
		return
	if bool(_prompt_data.get("visible", false)):
		return
	_auto_stop()
	if _cursor_mode != "" or turn_based:
		nh_pad_input(dir)


func nh_pad_release(_dir: Vector2i) -> void:
	pass


## Click / Attack button: attack the monster standing in the aimed square.
func player_attack() -> void:
	if dead or commands_open or not nh_started:
		return
	var tcell: Vector2i = player.aim_cell()
	if nh_state.seen_monster_at(tcell) != null:
		nh_step_dir(player.aim_dir())   # stepping into a monster attacks it
	else:
		hud.show_message("No monster in the aimed square.")


func can_player_act() -> bool:
	return not dead and not commands_open and nh_started


# ------------------------------------------------------------------ hold to walk (VoxHack)

## Direction and strength currently held on the arrow keys and the touch
## joystick (x = strafe right, y = forward, relative to the view). Length 0..1:
## a partial stick tilt is shorter, so the hero walks slower. Only VoxHack uses
## held directions; turn-based mode steps once per tap (arrow Up/Down). W A S D
## are never read here: they go to NetHack as its own commands.
func _held_walk_vec() -> Vector2:
	if dead or commands_open or not nh_started or hud.history_open or hud.main_menu_open:
		return Vector2.ZERO
	if _saving or _restoring or _save_pending != "":
		return Vector2.ZERO          # a save is on its way: no more steps
	if test_walk_input != Vector2i.ZERO:
		return Vector2(test_walk_input.x, test_walk_input.y).limit_length(1.0)
	if bool(_prompt_data.get("visible", false)):
		return Vector2.ZERO          # a NetHack prompt / menu owns the input
	if turn_based:
		return Vector2.ZERO
	var v := Vector2.ZERO
	# the arrows walk only without a command modifier: Ctrl+arrow and Alt+arrow
	# are not walk keys
	if not (Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_ALT) or Input.is_key_pressed(KEY_META)):
		if Input.is_key_pressed(KEY_UP):
			v.y += 1.0
		if Input.is_key_pressed(KEY_DOWN):
			v.y -= 1.0
		if Input.is_key_pressed(KEY_RIGHT):
			v.x += 1.0
		if Input.is_key_pressed(KEY_LEFT):
			v.x -= 1.0
	if v != Vector2.ZERO:
		return v.normalized()
	if player.joy_index != -1 and player.joy_vec.length() > STICK_DEAD:
		return player.joy_vec.limit_length(1.0)
	return Vector2.ZERO


## 8-way pad input from an analog stick / key vector: one axis, or a diagonal
## when both axes pass STICK_DIAG (the 45 degree wedges of a round stick).
func _walk_pad_input(v: Vector2) -> Vector2i:
	var ix := 0
	var iy := 0
	if absf(v.x) >= STICK_DIAG:
		ix = 1 if v.x > 0.0 else -1
	if absf(v.y) >= STICK_DIAG:
		iy = 1 if v.y > 0.0 else -1
	if ix == 0 and iy == 0:
		if absf(v.x) > absf(v.y):
			ix = 1 if v.x > 0.0 else -1
		else:
			iy = 1 if v.y > 0.0 else -1
	return Vector2i(ix, iy)


## True while a walk input is held in VoxHack or a click / tap-to-move walk is
## running (the walk controller owns the body).
func _walk_holding() -> bool:
	if turn_based or _cursor_mode != "" or not nh_started or dead or commands_open or hud.main_menu_open:
		return false
	return _auto_target.x > -900 or _held_walk_vec() != Vector2.ZERO


## Full stop of the VoxHack walk controller and of click / tap to move.
func _walk_reset() -> void:
	_auto_stop()
	_walk_reset_body()


## Clear the free walk body state (a running click / tap-to-move target stays).
func _walk_reset_body() -> void:
	var was_active: bool = _walk_was_held or _walk_inflight
	_walk_pad_dir = Vector2i.ZERO
	_walk_inflight = false
	_walk_pred = Vector2i(-999, -999)
	_walk_door = false
	_walk_refused_cell = Vector2i(-999, -999)
	_walk_refused_char = ""
	_walk_resync = false
	_walk_was_held = false
	_walk_sent_hero = Vector2i(-1, -1)
	_walk_sent_moves = -1
	if player != null:
		player.nh_walk_moving = false
		if was_active:
			player.nh_freeze()


## The player let go of the stick / key: the body stops on the same frame. A step
## that was already sent to NetHack still resolves (see _walk_answered).
func _walk_release() -> void:
	_walk_was_held = false
	_walk_pad_dir = Vector2i.ZERO
	_walk_refused_cell = Vector2i(-999, -999)
	_walk_refused_char = ""
	if player != null:
		player.nh_walk_moving = false


## World direction of the held walk input relative to the view (x = strafe right,
## y = forward). Length 0..1: a gentle stick tilt gives a shorter vector.
func _walk_world_vec(inp: Vector2) -> Vector3:
	var fwd := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	var right := Vector3(cos(player.yaw), 0.0, -sin(player.yaw))
	var v: Vector3 = fwd * inp.y + right * inp.x
	if v.length() > 1.0:
		v = v.normalized()
	return v


func _walk_open_terrain(ch: String) -> bool:
	return ch.length() > 0 and WALK_OPEN_CHARS.find(ch) >= 0


## Can the body step from `from` into `from + d`? Known open terrain only (an
## unexplored dark square shows as blank and waits until NetHack's next probe
## shows it), no seen hostile monster, not the cell NetHack just refused, and
## NetHack's diagonal rule (not between two closed side squares). A tame pet
## does not block the cell: stepping into it swaps places with the pet.
func _walk_cell_ok(from: Vector2i, d: Vector2i) -> bool:
	var to: Vector2i = from + d
	if not _walk_open_terrain(nh_state.terrain_at(to)):
		return false
	var mon = nh_state.seen_monster_at(to)
	if mon != null and not bool(mon.tame):
		return false
	if to == _walk_refused_cell:
		return false
	if d.x != 0 and d.y != 0:
		if not _walk_open_terrain(nh_state.terrain_at(from + Vector2i(d.x, 0))) \
				and not _walk_open_terrain(nh_state.terrain_at(from + Vector2i(0, d.y))):
			return false
	return true


## A door or doorway cell is narrower than the cell: stone jambs sit on the two
## sides of the wall it is set in. Passage runs along the map axis that has open
## cells on both sides (left/right = east-west passage, up/down = north-south
## passage), so the body must pass near the door centre across that passage or
## it bumps the jambs. Returns true when the body circle at `cand` hits a jamb.
func _walk_door_jamb_blocked(c: Vector2i, cand: Vector3, r: float, half: float) -> bool:
	var lr_open: bool = _walk_open_terrain(nh_state.terrain_at(c + Vector2i(-1, 0))) \
			and _walk_open_terrain(nh_state.terrain_at(c + Vector2i(1, 0)))
	var ud_open: bool = _walk_open_terrain(nh_state.terrain_at(c + Vector2i(0, -1))) \
			and _walk_open_terrain(nh_state.terrain_at(c + Vector2i(0, 1)))
	var lim: float = half - 0.30 - r
	if lr_open and not ud_open:
		# east-west passage: jambs north and south of the opening
		var zc: float = (float(c.y) + 0.5) * Dungeon.CELL
		return absf(cand.z - zc) > lim
	if ud_open and not lr_open:
		# north-south passage: jambs east and west of the opening
		var xc: float = (float(c.x) + 0.5) * Dungeon.CELL
		return absf(cand.x - xc) > lim
	return false


## Body collision with walls, closed doors, liquid and door jambs: returns true
## when the body circle at `cand` would overlap a cell the body cannot enter.
func _walk_body_blocked(cand: Vector3) -> bool:
	var r: float = WALK_RADIUS
	var half: float = Dungeon.CELL * 0.5
	for off in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		var c: Vector2i = dungeon.cell_of(Vector3(cand.x + off.x, 0.0, cand.z + off.y))
		var ch := nh_state.terrain_at(c)
		if not _walk_open_terrain(ch):
			return true
		if (ch == "o" or ch == "+") and _walk_door_jamb_blocked(c, cand, r, half):
			return true
	return false


## May the body centre move into cell `nc`? It may roam the 3x3 block around the
## reference cell (the pending step's cell while one is in flight, else the
## NetHack hero cell) so the hero can follow it one step at a time.
func _walk_can_enter_cell(nc: Vector2i) -> bool:
	var ref: Vector2i = _walk_pred if _walk_inflight else nh_state.hero
	if nc == ref:
		return true
	var d: Vector2i = nc - ref
	if absi(d.x) > 1 or absi(d.y) > 1:
		return false
	if nc == _walk_refused_cell:
		return false
	return _walk_cell_ok(ref, d)


## One axis of the free body movement (sliding along a wall when the other axis
## is blocked). The body may only cross a cell border into a cell it may enter.
func _walk_try_axis(d: Vector3) -> bool:
	var cand: Vector3 = player.position + d
	if _walk_body_blocked(cand):
		return false
	var nc: Vector2i = dungeon.cell_of(cand)
	if nc != dungeon.cell_of(player.position) and not _walk_can_enter_cell(nc):
		return false
	player.position = cand
	return true


## Move the body for the held input (x/z axes separately, so it slides along
## walls). Returns true when the body moved this frame.
func _walk_move_body(inp: Vector2, delta: float) -> bool:
	var dirv: Vector3 = _walk_world_vec(inp)
	if dirv.length() < 0.01:
		return false
	var speed: float = WALK_SPEED * clampf(inp.length(), 0.35, 1.0)
	var step: Vector3 = dirv.normalized() * speed * delta
	var moved := false
	if absf(step.x) > 0.00001:
		moved = _walk_try_axis(Vector3(step.x, 0.0, 0.0))
	if absf(step.z) > 0.00001:
		moved = _walk_try_axis(Vector3(0.0, 0.0, step.z)) or moved
	if not moved:
		moved = _walk_door_funnel(step)
	return moved


## Pushing into a door or doorway while off its centreline: the narrow opening
## (the stone jambs) stops the body a little before the gap, and pushing straight
## on never moves it (the side wall blocks the other axis): the hero got stuck
## in doorways. Feet slide along a jamb into the gap: move the body sideways
## toward the door's centreline, at most the step length, while the player keeps
## pushing along the passage. Returns true when the body moved.
func _walk_door_funnel(step: Vector3) -> bool:
	var slen: float = step.length()
	if slen < 0.00001:
		return false
	var dirv: Vector3 = step / slen
	var pos: Vector3 = player.position
	# the cell just ahead of the body along the push direction
	var fc: Vector2i = dungeon.cell_of(pos + dirv * (Dungeon.CELL * 0.5 + 0.12))
	var fch := nh_state.terrain_at(fc)
	if fch != "o" and fch != "+":
		return false
	var cc: Vector3 = dungeon.cell_center(fc)
	var lr_open: bool = _walk_open_terrain(nh_state.terrain_at(fc + Vector2i(-1, 0))) \
			and _walk_open_terrain(nh_state.terrain_at(fc + Vector2i(1, 0)))
	var ud_open: bool = _walk_open_terrain(nh_state.terrain_at(fc + Vector2i(0, -1))) \
			and _walk_open_terrain(nh_state.terrain_at(fc + Vector2i(0, 1)))
	var off := Vector3.ZERO
	if lr_open and not ud_open and absf(dirv.x) >= absf(dirv.z):
		off = Vector3(0.0, 0.0, cc.z - pos.z)      # east-west passage: centre on z
	elif ud_open and not lr_open and absf(dirv.z) >= absf(dirv.x):
		off = Vector3(cc.x - pos.x, 0.0, 0.0)      # north-south passage: centre on x
	else:
		return false
	var dist: float = off.length()
	if dist < 0.004:
		return false
	var mv: Vector3 = off / dist * minf(dist, slen * 1.6)
	return _walk_try_axis(mv)


## Send the step key for world direction `d` (from the hero cell) and remember
## the cell NetHack is expected to move the hero to.
func _walk_send_step(d: Vector2i, door_step := false) -> void:
	nh_step_dir(d)
	_walk_inflight = true
	_walk_pred = nh_state.hero + d
	_walk_door = door_step
	_walk_sent_hero = nh_state.hero
	_walk_sent_moves = nh_state.moves
	_walk_sent_seq = _state_seq
	_walk_send_ms = Time.get_ticks_msec()


## Pushing the walk input toward a closed door: ask NetHack to open it (it
## opens, or reports that it is locked). `pad` is the 8-way walk direction
## (x = right, y = forward relative to the view); the door is the cell in that
## direction from the body cell, so it works straight and diagonal.
func _walk_try_door(pad: Vector2i, exact_dir := Vector2i.ZERO) -> void:
	if pad == Vector2i.ZERO:
		return
	var hero: Vector2i = nh_state.hero
	var bc: Vector2i = dungeon.cell_of(player.position)
	var d: Vector2i = exact_dir if exact_dir != Vector2i.ZERO else player._world_dir_from_input(pad)
	if d == Vector2i.ZERO:
		return
	var dc: Vector2i = bc + d
	if nh_state.terrain_at(dc) != "D":
		return
	if dc == _walk_refused_cell:
		return
	var dd: Vector2i = dc - hero
	if maxi(absi(dd.x), absi(dd.y)) != 1:
		return
	if dd.x != 0 and dd.y != 0:
		if not _walk_open_terrain(nh_state.terrain_at(hero + Vector2i(dd.x, 0))) \
				and not _walk_open_terrain(nh_state.terrain_at(hero + Vector2i(0, dd.y))):
			return
	_walk_send_step(dd, true)


## NetHack answered the step we sent (the next probe write after the key).
func _walk_answered(now: int) -> void:
	_walk_inflight = false
	var h := nh_state.hero
	var pred := _walk_pred
	var door_step := _walk_door
	_walk_pred = Vector2i(-999, -999)
	_walk_door = false
	if h == pred:
		# confirmed: the hero is now in the cell the body walked into
		if not door_step:
			var lat: float = float(maxi(0, now - _walk_send_ms))
			_walk_latency_ms = lerpf(_walk_latency_ms, lat, 0.25)
		return
	if door_step:
		if nh_state.terrain_at(pred) != "D":
			return                  # the door opened: the body walks in next
		_walk_refuse(pred)          # locked: stop at the door until the input changes
		return
	if h != _walk_sent_hero:
		# the hero ended up somewhere else (teleport, trap, travel ...): follow it
		_walk_refused_cell = Vector2i(-999, -999)
		_walk_sync_to_hero(0.12)
		return
	if nh_state.moves == _walk_sent_moves:
		# no turn passed: this probe write was not the answer to our step yet
		_walk_inflight = true
		_walk_pred = pred
		_walk_sent_seq = _state_seq
		return
	_walk_refuse(pred)


## NetHack refused the step into `cell` (locked door, unseen monster, boulder):
## latch the cell and pull the body back into the hero cell. The latch clears
## when the input direction changes, the input is released or the cell changes.
func _walk_refuse(cell: Vector2i) -> void:
	_walk_refused_cell = cell
	_walk_refused_char = nh_state.terrain_at(cell)
	_walk_pull_back()


func _walk_pull_back() -> void:
	var hero: Vector2i = nh_state.hero
	var hc: Vector3 = dungeon.cell_center(hero)
	if dungeon.cell_of(player.position) == hero:
		return
	var pos: Vector3 = player.position
	if pos.distance_to(hc) > Dungeon.CELL * 1.75:
		player.nh_place(hero, true)
		player.nh_walk_moving = false
		return
	# stop just inside the hero cell border (the body circle stays inside)
	var half: float = Dungeon.CELL * 0.5 - WALK_RADIUS - 0.02
	var tgt := Vector3(clampf(pos.x, hc.x - half, hc.x + half), pos.y, clampf(pos.z, hc.z - half, hc.z + half))
	if tgt.distance_to(pos) > 0.01:
		player.nh_settle_to(tgt, 0.09)


## Quick pull onto the hero cell centre (or an instant snap when it is far away).
func _walk_sync_to_hero(dur := 0.12) -> void:
	var hc: Vector3 = dungeon.cell_center(nh_state.hero)
	var d: float = player.position.distance_to(hc)
	if d > Dungeon.CELL * 1.75:
		player.nh_place(nh_state.hero, true)
	elif d > 0.02:
		player.nh_settle_to(hc, dur)


# ------------------------------------------------------------------ click / tap to move

## Stop the click / tap-to-move walk (the free walk body is not touched).
func _auto_stop() -> void:
	_auto_target = Vector2i(-999, -999)
	_auto_path.clear()
	_auto_prev = Vector2i(-999, -999)
	_auto_turn_moves = -1
	_auto_turn_from = Vector2i(-999, -999)


## Manual input hook (keys, arrow steps, pad taps): a manual action stops a
## running click / tap-to-move walk.
func nh_stop_auto() -> void:
	_auto_stop()


## Can the walk path use cell `c`? Known open terrain and closed doors (the
## hero pushes them open), never a square with a seen hostile monster. Tame
## pets may be crossed: the hero swaps places with them.
func _auto_cell_ok(c: Vector2i) -> bool:
	if not _valid_map_cell(c):
		return false
	var mon = nh_state.seen_monster_at(c)
	if mon != null and not bool(mon.tame):
		return false
	var ch := nh_state.terrain_at(c)
	return _walk_open_terrain(ch) or ch == "D"


## 4-way path over the known map from `from` to `to`: the cells to step into,
## in order, ending with `to` (empty when `to` cannot be reached or is `from`).
## The caller checks that `to` itself is a valid target; walls, dark squares
## and seen hostile monsters block the way (tame pets do not).
func _auto_path_bfs(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if from == to or not _valid_map_cell(to):
		return out
	var prev: Dictionary = {}
	var seen: Dictionary = {from: true}
	var queue: Array[Vector2i] = [from]
	var head := 0
	var found := false
	while head < queue.size() and not found:
		var c: Vector2i = queue[head]
		head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n):
				continue
			if n == to:
				prev[n] = c
				found = true
				break
			if _auto_cell_ok(n):
				seen[n] = true
				prev[n] = c
				queue.append(n)
	if not found:
		return out
	var cur: Vector2i = to
	while cur != from:
		out.push_front(cur)
		cur = prev[cur]
	return out


## VoxHack: next cell to walk toward from body cell `bc`, (-999, -999) when
## the rest of the path is blocked. Plans the path again when the body leaves it.
func _auto_next_cell(bc: Vector2i) -> Vector2i:
	if bc == _auto_target:
		_auto_path.clear()
		_auto_prev = bc
		return _auto_target
	if bc != _auto_prev:
		var idx: int = _auto_path.find(bc)
		if idx >= 0:
			_auto_path = _auto_path.slice(idx + 1)
		else:
			_auto_path = _auto_path_bfs(bc, _auto_target)
		_auto_prev = bc
	if _auto_path.is_empty():
		return Vector2i(-999, -999)
	return _auto_path[0]


## VoxHack click / tap to move: view-relative walk input (x = strafe right,
## y = forward) that heads the body for the next cell of the path. Stops the
## walk on arrival at the clicked square, on a NetHack prompt, on a refused
## step, or when the path is blocked.
func _auto_walk_input() -> Vector2:
	if bool(_prompt_data.get("visible", false)) or commands_open or hud.history_open or hud.main_menu_open \
			or not nh_started or dead or _cursor_mode != "" or turn_based:
		_auto_stop()
		return Vector2.ZERO
	if _walk_refused_cell.x != -999:
		_auto_stop()                 # NetHack refused the step: stop here
		return Vector2.ZERO
	var bc: Vector2i = dungeon.cell_of(player.position)
	var wp: Vector2i = _auto_next_cell(bc)
	if wp.x < -900:
		_auto_stop()
		return Vector2.ZERO
	var center: Vector3 = dungeon.cell_center(wp)
	var dx: float = center.x - player.position.x
	var dz: float = center.z - player.position.z
	var dist: float = sqrt(dx * dx + dz * dz)
	if wp == _auto_target and bc == _auto_target and dist < 0.12:
		_auto_stop()                 # arrived at the clicked square
		return Vector2.ZERO
	if dist < 0.001:
		return Vector2.ZERO
	var dirv := Vector3(dx / dist, 0.0, dz / dist)
	var fwd := Vector3(-sin(player.yaw), 0.0, -cos(player.yaw))
	var right := Vector3(cos(player.yaw), 0.0, -sin(player.yaw))
	return Vector2(dirv.dot(right), dirv.dot(fwd))


## Start click / tap to move to cell `cell`: VoxHack walks the free body there
## along the path, turn-based mode steps there along the path.
func _auto_start(cell: Vector2i) -> void:
	if dead or not nh_started or cell.x < 0 or cell.y < 0 or cell.x > 78 or cell.y > 20:
		return
	var from: Vector2i = nh_state.hero if turn_based else dungeon.cell_of(player.position)
	_auto_stop()
	if from == cell:
		return
	var path: Array[Vector2i] = _auto_path_bfs(from, cell)
	if path.is_empty():
		hud.show_message("No path to that square.")
		return
	_auto_target = cell
	if turn_based:
		_auto_turn_moves = -1
		return
	_auto_path = path
	_auto_prev = from
	_walk_refused_cell = Vector2i(-999, -999)
	_walk_refused_char = ""


## Turn-based click / tap to move: send one NetHack step along the path at a
## time, wait for each answer, and stop when the hero reaches the cell. Manual
## input, a prompt or a blocked step stops the walk too.
func _auto_tick_turn() -> void:
	if _auto_target.x <= -900:
		return
	if dead or not nh_started or commands_open or hud.history_open or _cursor_mode != "" \
			or bool(_prompt_data.get("visible", false)) or not turn_based:
		_auto_stop()
		return
	var now := Time.get_ticks_msec()
	if _auto_turn_moves >= 0:
		if nh_state.moves == _auto_turn_moves and nh_state.hero == _auto_turn_from:
			if float(now - _auto_turn_ms) > 700.0:
				_auto_stop()         # the step was refused (locked door, wall ...)
			return
		_auto_turn_moves = -1
		if float(now - _auto_turn_ms) < AUTO_STEP_MS:
			return                   # pace the steps so the token can follow
	var hero: Vector2i = nh_state.hero
	if hero == _auto_target:
		_auto_stop()
		return
	var path: Array[Vector2i] = _auto_path_bfs(hero, _auto_target)
	if path.is_empty():
		_auto_stop()
		return
	var d: Vector2i = path[0] - hero
	_auto_turn_from = hero
	_auto_turn_moves = nh_state.moves
	_auto_turn_ms = now
	nh_step_dir(d)


## VoxHack / turn-based: walk to the square under a screen point of the 3D view.
## On PC with a captured mouse the click point is the screen centre (the
## crosshair); a free mouse pointer and a touch use their real position.
## A seen hostile monster is attacked (stepped into) when it stands next to the
## hero; a farther monster is approached up to the square beside it. A tame pet
## is not attacked: the walk goes onto its square and swaps places with it. A
## click / tap on the hero's own square stops a running walk.
func player_click(pos: Vector2) -> void:
	if dead or commands_open or not nh_started or hud.history_open \
			or hud.main_menu_open or bool(_prompt_data.get("visible", false)):
		return
	if _cursor_mode != "":
		# farlook / getpos / travel cursor: a click or tap on the 3D view moves
		# the cursor to that square (any cell, also walls and dark squares)
		if map_open or _cursor_mode == "travel":
			return
		var cc: Vector2i = _screen_to_cell_any(pos)
		if cc.x >= 0:
			_getpos_move_to(cc)
		return
	var cell: Vector2i = _screen_to_cell(pos)
	if cell.x < -900:
		return
	var hero: Vector2i = nh_state.hero
	var bc: Vector2i = hero if turn_based else dungeon.cell_of(player.position)
	if cell == bc:
		_auto_stop()
		return
	var mon = nh_state.seen_monster_at(cell)
	if mon != null and not bool(mon.tame):
		var dd: Vector2i = cell - hero
		if maxi(absi(dd.x), absi(dd.y)) == 1:
			_auto_stop()
			nh_step_dir(dd)              # step into the monster: NetHack attacks it
			return
		var mp: Array[Vector2i] = _auto_path_bfs(bc, cell)
		if mp.size() < 2:
			return
		_auto_start(mp[mp.size() - 2])
		return
	var ch := nh_state.terrain_at(cell)
	if not (_walk_open_terrain(ch) or ch == "D"):
		return
	_auto_start(cell)


## Cell under a screen point of the 3D view, or (-999, -999). A ray from the
## camera through `pos` marches over the level and returns the cell where the
## ray meets the floor, or the first cell along it that holds a seen monster or
## a closed door. The ray stops with no target at the first wall, rock, liquid
## or unknown square (you clicked at a wall or into the dark).
func _screen_to_cell(pos: Vector2) -> Vector2i:
	if camera == null or dungeon == null or nh_state == null or not nh_state.valid:
		return Vector2i(-999, -999)
	var origin: Vector3 = camera.project_ray_origin(pos)
	var dir: Vector3 = camera.project_ray_normal(pos)
	if dir.length() < 0.0001:
		return Vector2i(-999, -999)
	dir = dir.normalized()
	var max_d := 30.0
	if dir.y < -0.0001:
		max_d = minf(max_d, maxf(0.0, -origin.y / dir.y) + 0.05)
	var t := 0.0
	var last := Vector2i(-999, -999)
	while t <= max_d:
		var p: Vector3 = origin + dir * t
		if p.y <= 0.02:
			break
		var c: Vector2i = dungeon.cell_of(p)
		if c != last:
			if nh_state.seen_monster_at(c) != null:
				return c
			var ch := nh_state.terrain_at(c)
			if ch == "D":
				return c
			if not _walk_open_terrain(ch):
				return Vector2i(-999, -999)
			last = c
		t += 0.15
	return last


## Cell under a screen point for the farlook cursor: any square of the level,
## also walls, dark and unexplored squares. Marches the camera ray to the
## first cell that is not open floor, or to the floor cell where the ray lands.
func _screen_to_cell_any(pos: Vector2) -> Vector2i:
	if camera == null or dungeon == null or nh_state == null or not nh_state.valid:
		return Vector2i(-999, -999)
	var origin: Vector3 = camera.project_ray_origin(pos)
	var dir: Vector3 = camera.project_ray_normal(pos)
	if dir.length() < 0.0001:
		return Vector2i(-999, -999)
	dir = dir.normalized()
	var max_d := 30.0
	if dir.y < -0.0001:
		max_d = minf(max_d, maxf(0.0, -origin.y / dir.y) + 0.05)
	var t := 0.0
	var last := Vector2i(-999, -999)
	while t <= max_d:
		var p: Vector3 = origin + dir * t
		if p.y <= 0.02:
			break
		var c: Vector2i = dungeon.cell_of(p)
		if c != last and _valid_map_cell(c):
			if not _walk_open_terrain(nh_state.terrain_at(c)):
				return c
			last = c
		t += 0.15
	return last


## VoxHack walk: the token is a free-walking body, like VoxHack's player model. It
## moves smoothly in any direction relative to the view, at a constant speed and
## with no stops at cell borders. The NetHack hero square follows the body cell
## by cell: when the body crosses into another cell the step key goes out, the
## body walks on while NetHack answers, and the next step follows at once (the
## body may roam the 3x3 block around the predicted cell meanwhile). A refused
## step (locked door, unseen monster, boulder ...) stops the body at the cell
## border and latches that cell until the input changes. Letting go stops the
## body on the same frame. Nothing is sent while a prompt is open or while the
## body stands still, so time stands still completely. In cursor mode the same
## inputs move the farlook / travel cursor instead. A click / tap-to-move walk
## steers the same body along a path until the clicked cell and stops on arrival.
func _walk_tick(delta: float) -> void:
	var inp := _held_walk_vec()
	if _cursor_mode != "":
		_auto_stop()
		if _walk_was_held:
			_walk_release()
		var cpad: Vector2i = _walk_pad_input(inp) if inp != Vector2.ZERO else Vector2i.ZERO
		if cpad != _cursor_last_pad:
			_cursor_last_pad = cpad
			_next_cursor_ms = 0
		if cpad == Vector2i.ZERO:
			return
		var now0 := Time.get_ticks_msec()
		if now0 < _next_cursor_ms:
			return
		_next_cursor_ms = now0 + PACE_CURSOR_MS
		_cursor_step_input(cpad)
		return
	if not nh_started or dead:
		_walk_reset()
		return
	if turn_based:
		_walk_reset_body()
		_auto_tick_turn()
		return
	if _auto_target.x > -900:
		if inp != Vector2.ZERO:
			_auto_stop()             # arrows / stick: the player takes over
		else:
			inp = _auto_walk_input()
	player.nh_walk_moving = false
	var now := Time.get_ticks_msec()
	# resolve the pending step first
	if _walk_inflight:
		if _state_seq != _walk_sent_seq:
			_walk_answered(now)
		elif float(now - _walk_send_ms) > WALK_INFLIGHT_MS and not bool(_prompt_data.get("visible", false)):
			var lost := _walk_pred
			_walk_inflight = false
			_walk_pred = Vector2i(-999, -999)
			_walk_door = false
			if lost.x > -900:
				_walk_refused_cell = lost
				_walk_refused_char = nh_state.terrain_at(lost)
			_walk_pull_back()
	# the hero moved by something else (travel, trap ...): glide the body after it
	if _walk_resync:
		_walk_resync = false
		_walk_refused_cell = Vector2i(-999, -999)
		player.nh_place(nh_state.hero, false)
	if inp == Vector2.ZERO:
		if _walk_was_held:
			_walk_release()
		return
	var pad := _walk_pad_input(inp)
	var dir: Vector2i = player._world_dir_from_input(pad)
	if dir != _walk_pad_dir:
		_walk_pad_dir = dir
		_walk_refused_cell = Vector2i(-999, -999)   # new direction: try refused cells again
	_walk_was_held = true
	if bool(_prompt_data.get("visible", false)):
		return                           # a prompt or menu is open: the body stands still
	if _walk_refused_cell.x != -999 and nh_state.terrain_at(_walk_refused_cell) != _walk_refused_char:
		_walk_refused_cell = Vector2i(-999, -999)   # the cell changed (door opened ...): go on
	if player.nh_busy():
		return                           # a glide (travel) or pull-back is still running
	var moved: bool = _walk_move_body(inp, minf(delta, WALK_MAX_FRAME))
	player.nh_walk_moving = moved
	if _walk_inflight or player.nh_busy():
		return
	var hero: Vector2i = nh_state.hero
	var bc: Vector2i = dungeon.cell_of(player.position)
	if bc == hero:
		# click / tap to move: use the exact path direction for a door, so the
		# door opens at any camera angle (manual walk uses the 8-way pad)
		var auto_door := Vector2i.ZERO
		if _auto_target.x > -900 and not _auto_path.is_empty():
			var ad: Vector2i = _auto_path[0] - bc
			if absi(ad.x) <= 1 and absi(ad.y) <= 1:
				auto_door = ad
		_walk_try_door(pad, auto_door)
		return
	var d: Vector2i = bc - hero
	if maxi(absi(d.x), absi(d.y)) != 1:
		_walk_sync_to_hero()
		return
	if not _walk_cell_ok(hero, d):
		if d != _walk_refused_cell:
			_walk_refuse(bc)
		return
	_walk_send_step(d)


# ------------------------------------------------------------------ map cursor: farlook ; and travel _

## Cursor cell of the farlook / travel cursor, or (-999, -999) when inactive.
func cursor_cell() -> Vector2i:
	return _cursor_cell if _cursor_mode != "" else Vector2i(-999, -999)


## Cell selected on the pull-up map, or (-999, -999).
func map_selected_cell() -> Vector2i:
	return _map_sel


func _valid_map_cell(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x <= 78 and c.y <= 20


## Farlook: NetHack's getpos ("Pick an object."). The cursor starts on the hero
## (or on `at`); move it with the stick / arrows, a tap on the 3D view, a tap on
## the map or "Ahead" (the square in front of the hero). The look bar (map
## closed) or the map footer shows NetHack's own farlook description live; the
## map opens only when it was already open or with "Open map".
func nh_start_look(at := Vector2i(-999, -999)) -> void:
	if not can_player_act() or _cursor_mode != "" or not nh_state.valid:
		return
	_cursor_mode = "look"
	_cursor_cell = nh_state.hero
	_cursor_probe_seq = _probe_seq
	_map_sel = Vector2i(-999, -999)
	nh_send(";")
	if _valid_map_cell(at):
		_getpos_move_to(at)
	_cursor_last_pad = Vector2i.ZERO


## Generic getpos prompt from another NetHack command (#name -> a monster,
## #jump, ...): the look bar appears and the cursor starts on the hero. The
## map stays closed; "Open map" shows it with the cursor.
func _cursor_enter_pick() -> void:
	if _cursor_mode != "" or not nh_started or dead:
		return
	_cursor_mode = "pick"
	_cursor_cell = nh_state.hero
	_cursor_probe_seq = _probe_seq
	_cursor_last_pad = Vector2i.ZERO
	_next_cursor_ms = 0
	# '@' is NetHack's getpos "cursor to the hero" key (NHKF_GETPOS_SELF): it
	# makes NetHack's cursor match the tracked _cursor_cell = hero, so later
	# relative moves (and the description line) are always about the right cell
	nh_send("@")


## Travel: NetHack's travel command "_" with the map open. Pick the target with
## the cursor (or tap the map), confirm, and the hero travels there while the
## map stays open so you can watch and steer.
func nh_start_travel(at := Vector2i(-999, -999)) -> void:
	if not can_player_act() or _cursor_mode != "" or not nh_state.valid:
		return
	_cursor_mode = "travel"
	# NetHack's dotravel() starts its cursor at iflags.travelcc - the last
	# travel destination, which stays cached after an interrupted travel
	# (cmd.c) - not at the hero. '@' (NHKF_GETPOS_SELF, do_name.c getpos)
	# puts NetHack's cursor back on the hero, so the tracked cursor cell and
	# every relative move below match the real NetHack cursor.
	_cursor_cell = nh_state.hero
	_cursor_probe_seq = _probe_seq
	_map_sel = Vector2i(-999, -999)
	nh_send("_")
	nh_send("@")
	if _valid_map_cell(at):
		_getpos_move_to(at)
	if not map_open:
		toggle_map()
	_cursor_last_pad = Vector2i.ZERO


func _getpos_move_to(target: Vector2i) -> void:
	target = Vector2i(clampi(target.x, 0, 78), clampi(target.y, 0, 20))
	var dx: int = target.x - _cursor_cell.x
	var dy: int = target.y - _cursor_cell.y
	var keys := ""
	if dx > 0:
		keys += "l".repeat(dx)
	elif dx < 0:
		keys += "h".repeat(-dx)
	if dy > 0:
		keys += "j".repeat(dy)
	elif dy < 0:
		keys += "k".repeat(-dy)
	if keys != "":
		nh_send(keys)
	_cursor_cell = target


## One cursor move from a view-relative input (stick, arrows, pad).
func _cursor_step_input(inp: Vector2i) -> void:
	if _cursor_mode == "":
		return
	var dir: Vector2i = player._world_dir_from_input(inp)
	if dir == Vector2i.ZERO:
		return
	var key := str(DIR_KEYS.get(dir, ""))
	if key == "":
		return
	var nc: Vector2i = _cursor_cell + dir
	if not _valid_map_cell(nc):
		return
	_cursor_cell = nc
	nh_send(key)


## Track keys typed on a keyboard while the cursor is active.
func _cursor_track_key(key: String) -> void:
	var dirs := {"h": Vector2i(-1, 0), "j": Vector2i(0, 1), "k": Vector2i(0, -1), "l": Vector2i(1, 0),
		"y": Vector2i(-1, -1), "u": Vector2i(1, -1), "b": Vector2i(-1, 1), "n": Vector2i(1, 1)}
	if dirs.has(key):
		var nc: Vector2i = _cursor_cell + (dirs[key] as Vector2i)
		_cursor_cell = Vector2i(clampi(nc.x, 0, 78), clampi(nc.y, 0, 20))
	elif key == "\u001b":
		_cursor_mode = ""
		_cursor_last_pad = Vector2i.ZERO
	elif key == "." or key == "," or key == ";" or key == ":":
		_cursor_confirm()


## Confirm the cursor cell: NetHack's getpos pick key "." (ends farlook or
## starts the travel). The map stays open afterwards.
func _cursor_confirm() -> void:
	if _cursor_mode == "":
		return
	var kind := _cursor_mode
	_cursor_mode = ""
	_cursor_probe_seq = -1
	nh_send(".")
	if kind == "travel":
		_travel_dest = _cursor_cell
	_map_sel = Vector2i(-999, -999)
	_cursor_last_pad = Vector2i.ZERO
	_next_cursor_ms = 0


## Cancel the cursor mode with Esc (NetHack leaves getpos). The map stays open.
func _cursor_cancel() -> void:
	if _cursor_mode == "":
		return
	# NetHack's getpos line may stay on row 0 after Esc: remember it so the
	# same line does not start cursor mode again (a new getpos changes the row)
	_pick_block = true
	_pick_line = session.term.row_text(0).strip_edges()
	_pick_line_seq = _probe_seq
	# send while _cursor_mode is still set: getpos reads the tty directly and
	# cancels on ONE Esc, so nh_send must not apply the top-level double-Esc
	# rule (the leftover Esc would combine with the next command as M-key)
	nh_send("\u001b")
	_cursor_mode = ""
	_cursor_probe_seq = -1
	_cursor_last_pad = Vector2i.ZERO
	_next_cursor_ms = 0


func _on_map_cell_tapped(cell: Vector2i) -> void:
	if not nh_started or dead:
		return
	if _cursor_mode != "":
		_getpos_move_to(cell)
		return
	if nh_state.terrain_at(cell) == " ":
		_map_sel = Vector2i(-999, -999)
		return
	_map_sel = cell


func _on_map_action(action: String) -> void:
	match action:
		"look_cell":
			if _valid_map_cell(_map_sel):
				nh_start_look(_map_sel)
		"look_ahead":
			# the square in front of the hero (his aim / facing direction)
			if _cursor_mode != "" and nh_state.valid:
				_getpos_move_to(nh_state.hero + player.aim_dir())
		"look_map":
			if _cursor_mode != "" and not map_open:
				toggle_map()
		"travel_cell":
			if _valid_map_cell(_map_sel):
				nh_start_travel(_map_sel)
		"clear":
			_map_sel = Vector2i(-999, -999)
		"cursor_select":
			_cursor_confirm()
		"cursor_cancel":
			_cursor_cancel()
		"toggle_ascii":
			hud.set_map_ascii(not hud.big_map.ascii)


## NetHack's own farlook description of a map cell: the probe "look" rows,
## made with NetHack's do_screen_description() (the text getpos()/autodescribe
## prints, e.g. "a trap (arrow trap)", "a fountain", "a doorway or the floor of
## a room or ice (floor of a room)"). Falls back to a plain reading of the
## terrain when the probe has no text for the cell.
func _describe_cell(cell: Vector2i) -> String:
	if nh_state.valid:
		var look := nh_state.look_text(cell)
		if look != "":
			return look
		# NetHack's do_screen_description has no text for a monster seen in the
		# dark (infravision) on a square that was never seen: name it from the probe
		var mm = nh_state.seen_monster_at(cell)
		if mm != null:
			var mn := str(mm.get("name", "")).replace("_", " ")
			if mn != "":
				var article := "an" if mn.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u"] else "a"
				return ("your %s" if bool(mm.get("tame", false)) else article + " " + mn)
	match nh_state.terrain_at(cell):
		".": return "floor of a room"
		"#": return "corridor"
		"+": return "doorway"
		"o": return "open door"
		"D": return "closed door"
		"<": return "stairs up"
		">": return "stairs down"
		"|", "-", "c", "B": return "wall"
		"L": return "pool of lava"
		"~", "}": return "pool of water"
		"I": return "ice"
		"{": return "fountain"
		"_": return "altar"
		"\\": return "throne"
		"G": return "grave"
		"T": return "tree"
		"^": return "trap"
		"=": return "drawbridge"
		" ": return "unexplored"
	return "terrain"


## Cursor UI: NetHack's live farlook description in the map footer (map open)
## or in the compact look bar above the chips (map closed: farlook and generic
## getpos prompts). Without a cursor: the selected map cell with Look here /
## Travel here, or the map hint.
func _update_map_bar() -> void:
	if not nh_started or dead:
		hud.set_look_bar(false)
		return
	if _cursor_mode != "":
		var desc := _cursor_desc()
		if map_open:
			var acts: Array = []
			acts.append({"id": "cursor_select", "label": ("Travel here  [.]" if _cursor_mode == "travel" else "Select here  [.]"), "accent": true})
			acts.append({"id": "cursor_cancel", "label": "Cancel  [Esc]"})
			hud.set_map_bar(desc, acts)
			hud.set_look_bar(false)
			return
		var title := "Look around  ·  tap a square, use the stick or arrows, or Ahead"
		var sel := "Look here  [.]"
		if _cursor_mode == "pick":
			title = "NetHack asks for a square  ·  tap it, use the stick or arrows, or Ahead"
			sel = "Select here  [.]"
		elif _cursor_mode == "travel":
			title = "Travel  ·  pick a square"
			sel = "Travel here  [.]"
		var acts2: Array = [
			{"id": "look_ahead", "label": "Ahead"},
			{"id": "cursor_select", "label": sel, "accent": true},
			{"id": "look_map", "label": "Open map"},
			{"id": "cursor_cancel", "label": "Cancel  [Esc]"},
		]
		hud.set_look_bar(true, title, desc, acts2)
		return
	hud.set_look_bar(false)
	if not map_open:
		return
	if _valid_map_cell(_map_sel):
		var ch := nh_state.terrain_at(_map_sel)
		var acts3: Array = []
		if ch != " ":
			acts3.append({"id": "look_cell", "label": "Look here", "accent": true})
			if _map_sel != nh_state.hero and (_walk_open_terrain(ch) or ch == "D"):
				acts3.append({"id": "travel_cell", "label": "Travel here", "accent": true})
		acts3.append({"id": "clear", "label": "Clear"})
		hud.set_map_bar(_describe_cell(_map_sel), acts3)
		return
	hud.set_map_bar("Tap any cell on the full map: Look here or Travel here. Dark squares are unexplored.", [])


## Description of the cursor square: NetHack's own farlook text for the cell
## (probe "look" rows), or NetHack's live autodescribe line on row 0.
func _cursor_desc() -> String:
	if nh_state.valid:
		var look := nh_state.look_text(_cursor_cell)
		if look != "":
			return look
	var r := session.term.row_text(0).replace("--More--", "").replace("(For instructions type a '?')", "").strip_edges()
	# getpos's own lines ("Pick an object.", "Move cursor to ...", "Where do you
	# want to jump?") are not a description: show the cell's description instead
	if r == "" or r == "Pick an object." or r == "Where do you want to travel to?" \
			or r.begins_with("Where do you want to ") or r.begins_with("Move cursor to "):
		return _describe_cell(_cursor_cell)
	return r


# ------------------------------------------------------------------ popup keyboard

func toggle_keyboard() -> void:
	var open_it: bool = not hud.keyboard_open
	if open_it:
		_kb_manual_hide = false
	elif bool(_prompt_data.get("need_input", false)):
		_kb_manual_hide = true       # the player chose to hide it for this prompt
	hud.set_keyboard_open(open_it)


## "Hide keys" / swipe down closed the popup keyboard.
func _on_keyboard_hidden() -> void:
	_kb_auto = false
	if bool(_prompt_data.get("need_input", false)):
		_kb_manual_hide = true


func _on_keyboard_key(text: String) -> void:
	if _menu_name_active:
		_menu_name_input(text)
		return
	nh_type(text)


func _restore_mouse_capture() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile") or OS.has_feature("web"):
		return
	# The map never needs the mouse cursor: the pad, chips and keys work while
	# it is open, and mouse look stays active in the 3D view behind the dim.
	if commands_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The pull-up map does NOT pause play: pad, chips, keyboard, arrows and the
## stick keep working while it is open. Closing the map cancels an active
## farlook / travel cursor first.
func toggle_map() -> void:
	if map_open:
		if _cursor_mode != "":
			_cursor_cancel()
		_map_sel = Vector2i(-999, -999)
		map_open = false
	else:
		if commands_open:
			_set_commands_open(false)
		hud.close_history()
		map_open = true
		player.look_index = -1
		hud.set_map_bar("", [])
	hud.set_map_open(map_open)
	_restore_mouse_capture()


func toggle_commands(on: bool) -> void:
	_set_commands_open(on)


func _set_commands_open(on: bool) -> void:
	if on == commands_open:
		hud.set_commands_open(on)
		return
	commands_open = on
	if on:
		_auto_stop()
		player.cancel_joystick()
		hud.close_history()
		if map_open:
			map_open = false
			hud.set_map_open(false)
	hud.set_commands_open(on)
	_restore_mouse_capture()


func _input(event: InputEvent) -> void:
	if event is InputEventMagnifyGesture:
		# pinch on the pull-up map or the corner minimap: zoom in / out (touch, trackpads)
		var mg := event as InputEventMagnifyGesture
		if map_open and hud.map_panel != null and hud.map_panel.get_global_rect().has_point(mg.position):
			if mg.factor > 1.04:
				hud.zoom_map(1)
			elif mg.factor < 0.96:
				hud.zoom_map(-1)
			get_viewport().set_input_as_handled()
			return
		if hud.minimap != null and not map_open and not commands_open and not hud.history_open \
				and hud.minimap.get_global_rect().has_point(mg.position):
			if mg.factor > 1.04:
				hud.zoom_minimap(1)
			elif mg.factor < 0.96:
				hud.zoom_minimap(-1)
			get_viewport().set_input_as_handled()
		return
	# a click / tap on the minimap opens the big map (mouse and touch; runs
	# before the GUI so it also works when another control sits on top)
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		var mpos := Vector2(-1, -1)
		var mpress := false
		var memulated := false
		if event is InputEventScreenTouch:
			mpress = (event as InputEventScreenTouch).pressed
			mpos = (event as InputEventScreenTouch).position
		else:
			var mb := event as InputEventMouseButton
			mpress = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
			mpos = mb.position
			memulated = mb.device == InputEvent.DEVICE_ID_EMULATION
		if memulated:
			# Android sends a touch, then Godot adds a mouse click at the same
			# point (emulate_mouse_from_touch). That click would land on the
			# map overlay that the touch just opened and close the map again:
			# swallow it when the map was opened by a tap right here.
			if mpress and map_open and _mini_open_ms > 0 \
					and Time.get_ticks_msec() - _mini_open_ms <= 600 \
					and mpos.distance_to(_mini_open_pos) <= 48.0:
				get_viewport().set_input_as_handled()
				return
			return
		if mpress and nh_started and not dead and not map_open and not commands_open \
				and hud.minimap != null and hud.minimap.visible and not hud.main_menu_open \
				and not hud.history_open and not hud.tutorial_open \
				and not bool(_prompt_data.get("visible", false)) \
				and hud.minimap.get_global_rect().has_point(mpos):
			_mini_open_ms = Time.get_ticks_msec()
			_mini_open_pos = mpos
			get_viewport().set_input_as_handled()
			toggle_map()
			return
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if hud.tutorial_open:
		if k.keycode == KEY_ESCAPE or k.keycode == KEY_ENTER:
			hud.close_tutorial()
		get_viewport().set_input_as_handled()
		return
	if hud.history_open:
		if k.keycode == KEY_ESCAPE or k.keycode == KEY_ENTER or k.keycode == KEY_M:
			hud.close_history()
		get_viewport().set_input_as_handled()
		return
	if hud.main_menu_open:
		# the main menu owns the keyboard: name entry typing (physical keyboard),
		# Enter starts the game, Esc goes back to the menu
		if _menu_name_active:
			_menu_key(k)
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_F2:
		toggle_move_mode()
		get_viewport().set_input_as_handled()
		return
	if k.keycode == KEY_M and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed \
			and not bool(_prompt_data.get("need_input", false)):
		toggle_map()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F1:
		_set_commands_open(not commands_open)
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE:
		if _cursor_mode != "":
			_cursor_cancel()
			get_viewport().set_input_as_handled()
		elif commands_open:
			_set_commands_open(false)
			get_viewport().set_input_as_handled()
		elif map_open:
			toggle_map()
			get_viewport().set_input_as_handled()
		elif hud.keyboard_open:
			hud.set_keyboard_open(false)
			get_viewport().set_input_as_handled()


## Physical keyboard on the main menu's name entry page.
func _menu_key(k: InputEventKey) -> void:
	if k.keycode == KEY_ESCAPE:
		_menu_name_cancel()
	elif k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER:
		_menu_name_confirm()
	elif k.keycode == KEY_BACKSPACE:
		_menu_name_input("\u007f")
	elif not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
		var uni := k.unicode
		if uni > 0 and uni < 128:
			_menu_name_input(String.chr(uni))


## NetHack key bytes for a physical key press. Returns "" for keys that belong
## to the player (view, map, menu, hold-to-walk arrow keys), else the bytes a
## real terminal would send. Every letter key goes to NetHack as typed: w
## wield, a apply, s search, d drop; Shift+W wear, Shift+A take off all armor,
## Shift+S save, Shift+D drop item type. Ctrl+letter gives the control code
## (^D kick, ^O overview, ^P previous messages, ^R redraw, ^T teleport,
## ^X attributes); Alt+letter gives NetHack's meta command (ESC + letter).
func _key_to_nh(k: InputEventKey) -> String:
	if k.ctrl_pressed and not k.alt_pressed and k.keycode >= KEY_A and k.keycode <= KEY_Z:
		return String.chr(k.keycode - KEY_A + 1)
	if k.alt_pressed and not k.ctrl_pressed and k.keycode >= KEY_A and k.keycode <= KEY_Z:
		var letter: int = k.keycode if k.shift_pressed else k.keycode + 32
		return "\u001b" + String.chr(letter)
	match k.keycode:
		KEY_F2, KEY_TAB, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_F1:
			return ""
	if k.keycode == KEY_ESCAPE:
		return "\u001b"
	var uni := k.unicode
	if uni == 9:
		return ""
	if uni > 0 and uni < 128:
		return String.chr(uni)
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if not k.pressed or k.echo:
		return
	if hud.main_menu_open or commands_open or hud.history_open:
		return
	# arrow keys on a direction question: the arrow points at the direction on
	# the screen (same mapping as the prompt's 3x3 direction pad)
	if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)) \
			and not bool(_prompt_data.get("need_input", false)):
		var apad := Vector2i.ZERO
		match k.keycode:
			KEY_UP: apad = Vector2i(0, 1)
			KEY_DOWN: apad = Vector2i(0, -1)
			KEY_LEFT: apad = Vector2i(-1, 0)
			KEY_RIGHT: apad = Vector2i(1, 0)
		if apad != Vector2i.ZERO:
			_auto_stop()
			_on_prompt_dir_pressed(apad)
			get_viewport().set_input_as_handled()
			return
	_auto_stop()                    # any key stops a click / tap-to-move walk
	# every key goes straight to NetHack, like a real terminal keyboard: W A S D
	# are NetHack's own commands (w wield, a apply, s search, d drop, Shift+W /
	# A / S / D wear, take off all armor, save, drop item type); the arrows, Tab,
	# M, F1 and F2 belong to the frontend (the map may stay open meanwhile)
	var keys := _key_to_nh(k)
	if keys != "":
		nh_type(keys)


## Android Back button and app life cycle:
##  - Back closes the topmost open panel first; with nothing open the game is
##    saved and the app leaves (project.godot turns automatic quit off).
##  - The app going to the background saves the game the same way (low-key,
##    the player sees nothing); coming back reloads that save. Closing the
##    window saves and quits.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_on_app_paused()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_on_app_resumed()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_on_close_requested()


func _on_back_pressed() -> void:
	if hud == null:
		get_tree().quit()
		return
	if hud.tutorial_open:
		hud.close_tutorial()
	elif hud.main_menu_open:
		if _menu_name_active:
			_menu_name_cancel()
		else:
			get_tree().quit()
	elif hud.history_open:
		hud.close_history()
	elif commands_open:
		_set_commands_open(false)
	elif _cursor_mode != "":
		_cursor_cancel()
	elif map_open:
		toggle_map()
	elif hud.keyboard_open:
		hud.set_keyboard_open(false)
		if bool(_prompt_data.get("need_input", false)):
			_kb_manual_hide = true
			_kb_auto = false
	elif bool(_prompt_data.get("visible", false)):
		# a NetHack prompt (wish, name, menu ...) is open: Back cancels it
		# with Esc instead of saving and leaving the game
		_cancel_prompt()
	else:
		_exit_with_save()


## Cancel NetHack's open prompt / menu with Esc and close its panel.
func _cancel_prompt() -> void:
	_auto_stop()
	nh_send("\u001b")
	_typing_prefix = ""
	_typing_base = ""
	_q_cand_dead = true
	_kb_manual_hide = false
	_kb_auto = false
	hud.set_keyboard_open(false)
	_prompt_data = {"visible": false}
	hud.set_prompt(_prompt_data)


# ------------------------------------------------------------------ state -> 3D world

func _on_state(st: NHState) -> void:
	var prev_gold: int = nh_state.gold if nh_state.valid else st.gold
	var hero_moved := false
	nh_state = st
	_state_seq += 1
	_probe_seq += 1
	_probe_frame = Engine.get_process_frames()
	var branch_theme := Themes.key_for_branch(st.branch)
	if not nh_started or branch_theme != nh_theme_key:
		nh_theme_key = branch_theme
	var first := not nh_started
	if _travel_dest.x >= 0 and st.hero == _travel_dest:
		_travel_dest = Vector2i(-999, -999)
	var new_level_key := st.level_key()
	var level_changed := new_level_key != _level_key
	var struct_sig := st.structure_signature()
	var full_sig := st.map_signature()
	var rebuilt := false
	if struct_sig != _struct_sig:
		# terrain changed: build the level again (geometry, doors, lights, items)
		_struct_sig = struct_sig
		_map_sig = full_sig
		dungeon.load_nethack_map(st.rows, nh_theme_key, full_sig, st.lit_rows)
		dungeon.set_turn_mode(turn_based)
		rebuilt = true
	elif full_sig != _map_sig:
		# only the door open / closed state changed: swing the built doors in place
		_map_sig = full_sig
		dungeon.sync_door_states(st.rows)
	if level_changed:
		_level_key = new_level_key
		fx.clear_splats()
		for m in monsters:
			if is_instance_valid(m):
				m.queue_free()
		monsters.clear()
		for key in _items.keys():
			var itn: Node = _items[key]
			if is_instance_valid(itn):
				itn.queue_free()
		_items.clear()
		_hero_cell = Vector2i(-1, -1)
		_cursor_mode = ""
		_cursor_cell = Vector2i(-999, -999)
		_map_sel = Vector2i(-999, -999)
		_travel_dest = Vector2i(-999, -999)
		_walk_reset()
	if first or level_changed:
		player.nh_place(st.hero, true)
		if first:
			player.yaw = _best_initial_yaw(st.hero, st)
			player.pitch = -0.14
		nh_started = true
		if first:
			if _restoring:
				_restoring = false
				if _restored_msg != "":
					hud.push_message(_restored_msg)
					_restored_msg = ""
	elif st.hero != _hero_cell:
		var hero_c: Vector3 = dungeon.cell_center(st.hero)
		var far_away: bool = player.position.distance_to(hero_c) > Dungeon.CELL * 2.5
		if _walk_holding() or _walk_inflight:
			if far_away:
				# teleport, trap, level change: snap the body there
				_walk_reset()
				player.nh_place(st.hero, true)
			elif not (_walk_inflight and st.hero == _walk_pred):
				# the hero moved by something else (travel ...): the body follows
				_walk_resync = true
		else:
			player.nh_place(st.hero, false)
		hero_moved = true
	_hero_cell = st.hero
	_sync_monsters(st)
	_sync_items(st)
	player_hp = st.hp
	player_max_hp = st.max_hp
	if _last_hp >= 0 and st.hp < _last_hp and not dead:
		player.add_shake(0.35)
		hud.flash_damage()
		sfx.play("hurt", -4.0, randf_range(0.94, 1.06))
	_last_hp = st.hp
	# ---- sound effects: a footstep for a new hero cell, coins when gold grows
	# (autopickup); hits, picks, doors are in _sfx_for_message, damage taken
	# above, death in _mark_dead. No sound for a new level (none fits well).
	if not first and not dead:
		if hero_moved and not level_changed:
			var now_s := Time.get_ticks_msec()
			if now_s - _sfx_step_ms >= 90:
				_sfx_step_ms = now_s
				sfx.play("step", -8.0, randf_range(0.95, 1.06))
		if not level_changed and st.gold > prev_gold:
			sfx.play("coin", -5.0, randf_range(0.96, 1.05))
	if rebuilt or first or level_changed:
		_update_map_title()
	hud.refresh_from_state()


## Floor items of the probe (seen = 1) as 3D props: each new (cell, class, name,
## appearance descr, NetHack colour) gets an ItemProp (model from ItemModels);
## items that vanished are removed.
func _sync_items(st: NHState) -> void:
	if _items_root == null:
		return
	var wanted: Dictionary = {}
	for it in st.items:
		if not bool(it.seen):
			continue
		var c := Vector2i(int(it.x), int(it.y))
		if dungeon.type_at(c) == Dungeon.T.ROCK:
			continue
		var key := "%d,%d,%s,%s,%s,%s" % [c.x, c.y, str(it.cls), str(it.name), str(it.get("descr", "")), str(it.get("color", ""))]
		wanted[key] = [c, str(it.cls), str(it.name), str(it.get("descr", "")), str(it.get("color", ""))]
	for key in _items.keys():
		if not wanted.has(key):
			var n: Node = _items[key]
			if is_instance_valid(n):
				n.queue_free()
			_items.erase(key)
	for key in wanted.keys():
		if _items.has(key):
			continue
		var w: Array = wanted[key]
		var c2: Vector2i = w[0]
		var h := 0
		for i in str(key).length():
			h = (h * 31 + str(key).unicode_at(i)) & 0xffff
		var off := Vector3.ZERO
		if h % 3 == 1:
			off = Vector3(0.42, 0.0, 0.3)
		elif h % 3 == 2:
			off = Vector3(-0.4, 0.0, -0.34)
		var prop := ItemProp.new()
		prop.name = "Item_" + str(key)
		_items_root.add_child(prop)
		prop.build(str(w[1]), str(w[2]), c2, dungeon.cell_center(c2) + off, _shadow_tex, str(w[3]), str(w[4]))
		_items[key] = prop


func _update_map_title() -> void:
	var st := nh_state
	if st == null or not st.valid:
		return
	var theme_name: String = str(Themes.get_theme(nh_theme_key).name)
	hud.map_title.text = "MAP  ·  NetHack 3.6.7  ·  Dlvl %d  ·  %s" % [st.depth, theme_name]


func _best_initial_yaw(hero: Vector2i, st: NHState) -> float:
	var best_k := 0
	var best_score := -1
	for k in 8:
		var dir := Vector2i(roundi(-sin(float(k) * SECTOR)), roundi(-cos(float(k) * SECTOR)))
		if dir == Vector2i.ZERO:
			continue
		var score := 0
		for step in range(1, 4):
			var ch := st.terrain_at(hero + dir * step)
			if ch != " " and WALKABLE_CHARS.find(ch) >= 0:
				score += 4 - step
		if score > best_score:
			best_score = score
			best_k = k
	return float(best_k) * SECTOR


func _tint_for_letter(letter: String) -> Color:
	match letter:
		"a": return Color(0.42, 0.3, 0.2)
		"b", "j", "P": return Color(0.32, 0.5, 0.3)
		"c": return Color(0.36, 0.3, 0.22)
		"d", "f", "q", "Z": return Color(0.5, 0.32, 0.2)
		"e", "y", "I": return Color(0.6, 0.62, 0.72)
		"g": return Color(0.3, 0.45, 0.35)
		"h", "k": return Color(0.5, 0.3, 0.24)
		"i": return Color(0.55, 0.25, 0.2)
		"l": return Color(0.3, 0.55, 0.4)
		"m": return Color(0.45, 0.42, 0.3)
		"n": return Color(0.6, 0.42, 0.55)
		"o", "T": return Color(0.3, 0.42, 0.24)
		"p": return Color(0.4, 0.36, 0.3)
		"r", "R": return Color(0.45, 0.36, 0.28)
		"s": return Color(0.25, 0.25, 0.3)
		"t": return Color(0.4, 0.3, 0.26)
		"u": return Color(0.72, 0.7, 0.82)
		"v": return Color(0.55, 0.55, 0.7)
		"w": return Color(0.4, 0.48, 0.28)
		"x": return Color(0.4, 0.34, 0.5)
		"A", "a_": return Color(0.78, 0.78, 0.86)
		"B": return Color(0.3, 0.26, 0.34)
		"C": return Color(0.5, 0.46, 0.38)
		"D": return Color(0.36, 0.46, 0.52)
		"E": return Color(0.6, 0.55, 0.4)
		"F": return Color(0.4, 0.5, 0.6)
		"G": return Color(0.36, 0.5, 0.36)
		"H": return Color(0.52, 0.5, 0.44)
		"K": return Color(0.5, 0.46, 0.36)
		"L": return Color(0.5, 0.4, 0.3)
		"M": return Color(0.55, 0.48, 0.34)
		"N": return Color(0.48, 0.42, 0.34)
		"O": return Color(0.36, 0.4, 0.3)
		"Q": return Color(0.52, 0.5, 0.42)
		"S": return Color(0.3, 0.36, 0.3)
		"V": return Color(0.48, 0.48, 0.36)
		"W": return Color(0.4, 0.42, 0.5)
		"X": return Color(0.48, 0.4, 0.34)
		"Y": return Color(0.5, 0.36, 0.32)
	return Color(0.44, 0.26, 0.24)


## Species definition for one monster of the probe. `monster_name` is
## NetHack's mtmp->data->mname (spaces written as '_') and `letter` the map
## letter the probe reports. NetHack writes unique monsters with a capital
## first letter in monst.c ("Angel", "Archon", "Aleax", "Ki-rin" is lower
## case, "Death", "Orcus", "Wizard of Yendor", ...), the SpeciesData keys are
## lower case: the lookup folds the name, so every one of the 390 NetHack
## monsters finds its WeAreHack model (before, the 62 capitalised uniques
## missed it and fell back to the plain capsule stand-in). A human-form
## werecreature (map letter '@' instead of the animal letter) gets its humanoid
## NH_At_Wer*.glb model from WERECREATURE_HUMAN.
static func species_def_for_probe(monster_name: String, letter: String) -> Dictionary:
	var nm := monster_name.replace("_", " ").to_lower()
	var def: Dictionary = SpeciesData.SPECIES.get(nm, {})
	if letter == "@" and SpeciesData.WERECREATURE_HUMAN.has(nm):
		def = def.duplicate()
		var wdef: Dictionary = SpeciesData.WERECREATURE_HUMAN[nm]
		def["file"] = str(wdef.get("file", def.get("file", "")))
		if wdef.has("tilt"):
			def["tilt"] = wdef["tilt"]
		# the SpeciesData size class and hop belong to the animal form; the
		# humanoid model of WERECREATURE_HUMAN is a person: NetHack's human
		# (medium) size class, 1.80 m (tilt is the WeAreHack topple correction,
		# e.g. [6.25, 0.00, -1.00] for the werewolf)
		def["size"] = "medium"
		def["height"] = float(SpeciesData.SIZE_HEIGHT["medium"])
		def["hop"] = 0.22
	return def


func _spawn_nh_monster(pm: Dictionary, cell: Vector2i) -> LivingMonster:
	var nm := str(pm.name).replace("_", " ")
	var def: Dictionary = species_def_for_probe(str(pm.name), str(pm.letter))
	var d := {
		"key": str(pm.name),
		"name": nm,
		"file": str(def.get("file", "")),
		"hp": int(pm.hp),
		"size": str(def.get("size", "medium")),
		"height": float(def.get("height", SpeciesData.SIZE_HEIGHT["medium"])),
		"hop": float(def.get("hop", 0.2)),
		"hop_dur": 0.46,
		"float": bool(def.get("float", false)),
		"jelly": bool(def.get("jelly", false)),
		"tilt": def.get("tilt", [0.0, 0.0, 0.0]),
		"tint": _tint_for_letter(str(pm.letter)),
	}
	var m := LivingMonster.new()
	m.name = "Monster_" + str(pm.name)
	add_child(m)
	m.build(d, cell, dungeon, _shadow_tex)
	m.player_pos = player.position
	monsters.append(m)
	return m


## Match the seen monsters of the probe to the 3D monsters: same species nearby
## hops there, new ones spawn, vanished ones either die (when NetHack's last
## message says so) or quietly leave the view.
func _sync_monsters(st: NHState) -> void:
	var seen: Array = st.seen_monsters()
	var claimed := {}
	for pm in seen:
		var cell := Vector2i(int(pm.x), int(pm.y))
		var nm := str(pm.name)
		var best: LivingMonster = null
		var best_d := 1e9
		for m in monsters:
			if not is_instance_valid(m) or not m.alive or claimed.has(m):
				continue
			if m.key != nm:
				continue
			var d: int = absi(m.cell.x - cell.x) + absi(m.cell.y - cell.y)
			if d < best_d:
				best_d = float(d)
				best = m
			if d == 0:
				break
		if best != null and best_d <= 6:
			claimed[best] = true
			best.hp = int(pm.hp)
			best.max_hp = int(pm.maxhp)
			best.player_pos = player.position
			if best.cell != cell:
				best.start_hop(cell, dungeon)
		else:
			var nm2 := _spawn_nh_monster(pm, cell)
			claimed[nm2] = true
	var msg := session.term.row_text(0)
	var death_fx: bool = msg.find("kill") >= 0 or msg.find("destroy") >= 0 or msg.find("turns to") >= 0 or msg.find("disappear") >= 0 or msg.find("freeze") >= 0 or msg.find("shatter") >= 0
	for m in monsters.duplicate():
		if not is_instance_valid(m):
			monsters.erase(m)
			continue
		if not m.alive or claimed.has(m):
			continue
		monsters.erase(m)
		if death_fx:
			var dir: Vector3 = m.position - player.position
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 0.001 else Vector3(0, 0, -1)
			var res: Dictionary = m.take_hit(m.hp, dir, fx)
			if bool(res.dead):
				hud.show_message(msg if msg != "" else "You kill the %s!" % m.display_name)
		else:
			m.fade_out()


# ------------------------------------------------------------------ screen -> prompt panel

func _bracket_info(row0: String) -> Dictionary:
	var out := {"answers": [], "item_prompt": false, "letters": [], "labels": {}, "default": ""}
	var open_i := row0.rfind("[")
	var close_i := row0.rfind("]")
	if open_i < 0 or close_i < open_i + 1:
		var low := row0.to_lower()
		if low.find("(y/n)") >= 0 or low.find("(yes/no)") >= 0 or low.find("[y/n]") >= 0:
			out["answers"] = ["y", "n"]
			out["labels"] = {"y": "Yes", "n": "No"}
		return out
	var inner := row0.substr(open_i + 1, close_i - open_i - 1)
	# NetHack shows its default answer after the bracket: "Pick it up? [ynq] (n)"
	var tail := row0.substr(close_i + 1).strip_edges()
	if tail.length() == 3 and tail.begins_with("(") and tail.ends_with(")"):
		out["default"] = tail.substr(1, 1).to_lower()
	if inner == "":
		return out
	# NetHack text-prompt hints: "[type the name]", "[type the name or symbol]",
	# "[5 notes, A-G]" are instructions for a typed answer, not item choices.
	var low_inner := inner.to_lower()
	if low_inner.find("type the") >= 0 or low_inner.find("notes,") >= 0:
		return out
	# item choice prompts like "[b or ?*]", "[abcde or ?*]", "[a-i or ?*]"
	if inner.find(" or ") >= 0 or inner.find("-") >= 0 or inner.find("*") >= 0 or inner.find("?") >= 0:
		var letters: Array = []
		var head := inner
		var oi := head.find(" or ")
		if oi >= 0:
			head = head.substr(0, oi)
		head = head.strip_edges()
		# the gold selector '$' can sit before or after the letters ("$a-m", "a-m$")
		var gold := false
		var clean := ""
		for hi in head.length():
			if head[hi] == "$":
				gold = true
			else:
				clean += head[hi]
		head = clean.strip_edges()
		# NetHack compacts the inventory letters: "f-jp" is f,g,h,i,j,p and
		# "a-ci-k" is a,b,c,i,j,k (letter ranges and single letters mixed).
		var ok := true
		var hi2 := 0
		while hi2 < head.length():
			if hi2 + 2 < head.length() and head[hi2 + 1] == "-":
				var c0 := head.unicode_at(hi2)
				var c1 := head.unicode_at(hi2 + 2)
				if c0 >= 97 and c1 >= c0 and c1 <= 122:
					for cc in range(c0, c1 + 1):
						if not letters.has(String.chr(cc)):
							letters.append(String.chr(cc))
					hi2 += 3
					continue
				ok = false
				break
			var ch: String = head[hi2]
			if ch >= "a" and ch <= "z":
				if not letters.has(ch):
					letters.append(ch)
				hi2 += 1
			else:
				ok = false
				break
		if not ok:
			letters = []
		var star_only := head == "?*" or head == "*" or inner.strip_edges() == "?*" or inner.strip_edges() == "*"
		if letters.is_empty() and not star_only:
			# bracket text that is neither item letters nor [*] (a prose hint):
			# leave it to the typed-answer path (need_input) instead of
			# showing an empty item picker.
			return out
		if gold and not letters.is_empty():
			letters.push_front("$")
		out["item_prompt"] = true
		out["letters"] = letters
		if not letters.is_empty():
			out["default"] = ""
		return out
	var ans: Array = []
	for i in inner.length():
		var c := inner[i]
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or (c >= "0" and c <= "9") or c == "*" or c == "#":
			ans.append(c.to_lower())
		else:
			ans = []
			break
	if ans.is_empty():
		# not a yes/no/choice bracket (for example "[type the name]"): the
		# answer is free text, so the text prompt path handles it
		return out
	if str(out["default"]) != "" and not ans.has(out["default"]):
		out["default"] = ""
	out["answers"] = ans
	var labels := {}
	for a in ans:
		var key := str(a)
		match key:
			"y": labels[key] = "Yes"
			"n": labels[key] = "No"
			"q": labels[key] = "Quit"
			"a": labels[key] = "All"
			_: labels[key] = key.to_upper()
	out["labels"] = labels
	return out


## NetHack menus that always stay open after a tap (PICK_ANY multi-select).
func _multi_title(title: String) -> bool:
	for pre in ["Pick up what", "Take out what", "Put in what", "Loot which containers",
			"What would you like to identify", "What would you like to drop",
			"Drop what type of items", "What type of things do you want to take off",
			"What do you want to take off"]:
		if title.begins_with(pre):
			return true
	return false


## One menu line of NetHack, written anywhere on the screen (start menus and
## inventory lists sit next to other text in the tty port). Returns
## {key, label, col, selected} or {}.
func _menu_in_row(t: String) -> Dictionary:
	var m := _menu_re.search(t)
	if m == null:
		return {}
	var marker := m.get_string(2)
	return {"key": m.get_string(1), "label": m.get_string(3).strip_edges(), "col": m.get_start(1),
		"selected": marker == "+" or marker == "#"}


## A menu window's category heading ("Weapons", "Gems/Stones", "Tools").
## Map fragments never pass: only letters, digits, space and a few name
## characters, 3..24 characters long, starting with a letter.
func _menu_heading(t: String) -> String:
	const ALLOWED := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 /&'-"
	var out := ""
	for i in t.length():
		var ch := t[i]
		if ALLOWED.find(ch) >= 0:
			out += ch
		else:
			break
	out = out.strip_edges()
	if out.length() < 3 or out.length() > 24:
		return ""
	var c0 := out.unicode_at(0)
	if not ((c0 >= 65 and c0 <= 90) or (c0 >= 97 and c0 <= 122)):
		return ""
	return out


## Item class headings of NetHack's inventory window (src/objects.c order:
## "Coins", "Amulets", "Weapons", ... plus "Iron balls").
const INV_HEADINGS := ["Coins", "Amulets", "Weapons", "Armor", "Comestibles", "Food",
	"Scrolls", "Spellbooks", "Wands", "Rings", "Potions", "Gems/Stones", "Rocks",
	"Tools", "Containers", "Iron balls"]


## True when the menu window on the screen is NetHack's inventory: the menu
## column holds at least one inventory class heading ("Coins", "Weapons", ...).
func _is_inventory_window(rows: Array[String], menu_col: Dictionary, scan_last: int) -> bool:
	if menu_col.is_empty():
		return false
	var mcol := 1 << 30
	var first_r := 1 << 30
	var last_r := -1
	for yy in menu_col.keys():
		mcol = mini(mcol, int(menu_col[yy]))
		first_r = mini(first_r, int(yy))
		last_r = maxi(last_r, int(yy))
	for yy in range(maxi(0, first_r - 3), mini(scan_last, last_r + 3) + 1):
		if menu_col.has(yy):
			continue
		var raw: String = rows[yy]
		if mcol >= raw.length():
			continue
		if INV_HEADINGS.has(_menu_heading(raw.substr(mcol))):
			return true
	return false


## Inventory entries in screen order with the class headings between the items:
## [{"heading": true, "label": "Coins"}, {"key": "$", "label": ...}, ...].
func _entries_with_headings(entries: Array, rows: Array[String], menu_col: Dictionary, menu_rows: Dictionary, scan_last: int, title: String) -> Array:
	var mcol := 1 << 30
	var first_r := 1 << 30
	var last_r := -1
	for yy in menu_col.keys():
		mcol = mini(mcol, int(menu_col[yy]))
		first_r = mini(first_r, int(yy))
		last_r = maxi(last_r, int(yy))
	var out: Array = []
	for yy in range(0, scan_last + 1):
		if menu_rows.has(yy):
			out.append(menu_rows[yy])
			continue
		if menu_col.has(yy) or yy < first_r - 3 or yy > last_r + 3:
			continue
		var raw: String = rows[yy]
		if mcol >= raw.length():
			continue
		var head := _menu_heading(raw.substr(mcol))
		if head == "" or head == title:
			continue
		if not out.is_empty():
			var prev: Dictionary = out[out.size() - 1]
			if bool(prev.get("heading", false)) and str(prev.get("label", "")) == head:
				continue
		out.append({"heading": true, "label": head, "key": "", "selected": false})
	return out if not out.is_empty() else entries


## Screen rows of the drawn map peek out behind NetHack's windows; they are
## not prose and should not show up as prompt info text. Rows like
## "---------## Tools" or "#------ Gems/Stones" are map, not menu text.
## True when a tty text row is NetHack's status line (row 22 of the 24-row
## screen, e.g. "Se the Plunderess St:18 Dx:18 Co:17 In:8 Wi:8 Ch:6 Chaotic" or
## "Dlvl:3 $:36 HP:30(30) Pw:6(6) AC:8 Xp:3/59 T:1232"). A --More-- text page
## never contains it: it is the live status of the hero and must not show up
## in the message log.
static func _is_status_row(t: String) -> bool:
	var s := t.strip_edges()
	if s == "":
		return false
	var stats := 0
	for k in ["St:", "Dx:", "Co:", "In:", "Wi:", "Ch:"]:
		if s.find(k) >= 0:
			stats += 1
	if stats >= 4:
		return true
	var fields := 0
	for k in ["Dlvl:", "HP:", "Pw:", "AC:", "Xp:", "T:", "Gold:", "$:"]:
		if s.find(k) >= 0:
			fields += 1
	return (s.find("Dlvl:") >= 0 or s.find("HP:") >= 0) and fields >= 3


func _looks_like_map(t: String) -> bool:
	var stripped := t.strip_edges()
	if stripped == "":
		return true
	if stripped.find("@") >= 0 or stripped.find("|") >= 0:
		return true
	var map_chars := 0
	var map_run := 0
	var run := 0
	var letters := 0
	for i in stripped.length():
		var c := stripped[i]
		if (c >= "a" and c <= "z") or (c >= "A" and c <= "Z"):
			letters += 1
			run = 0
		elif ".#<>+_-~}{=^\"*%!?$&:;,".find(c) >= 0 or c == "o":
			map_chars += 1
			run += 1
			map_run = maxi(map_run, run)
		else:
			run = 0
	if map_run >= 3:
		return true
	if map_chars >= 3 and letters < 6:
		return true
	return letters < 3


## True when `t` is NetHack's extended command line while it is typed: "#"
## followed by letters, spaces, '_' or '-' only ("#", "# loot", "#pray").
func _ext_cmd_text(t: String) -> bool:
	if not t.begins_with("#"):
		return false
	for i in range(1, t.length()):
		var ch := t[i]
		if not ((ch >= "a" and ch <= "z") or ch == " " or ch == "_" or ch == "-"):
			return false
	return true


## Read NetHack's 80x24 screen and turn whatever it waits for into prompt panel
## data: menu entries, bracket answers [ynq], "--More--" pages, item questions,
## typed text (also the "#" extended command line) and direction questions.
## NetHack's tty port does not put prompts in a fixed row, so the prompt line is
## the last question-like line above the two status rows.
func _analyze_screen() -> void:
	var term := session.term
	if _ended or hud.main_menu_open:
		hud.set_more_hint(false)
		hud.set_conditions([])
		hud.set_nh_status("", "")
		return
	var rows: Array[String] = []
	for y in NHTerm.ROWS:
		rows.append(term.row_text(y))

	# status effects: NetHack's second status row (row 23) ends with its
	# condition words ("Hungry Conf Blind ..."); show them in the HUD panel.
	# A full-screen window (the paged inventory, the death tombstone) covers
	# rows 22/23: a row that is not status text is ignored and the panel keeps
	# the last real status instead of showing window text as "status".
	var status_ok := false
	if nh_started:
		var st22: String = rows[22] if _is_status_row(rows[22]) else ""
		var st23: String = rows[23] if _is_status_row(rows[23]) else ""
		status_ok = st22 != "" or st23 != ""
		if status_ok:
			hud.set_nh_status(st22, st23)
			hud.set_conditions(condition_names(st23))

	# character creation: NetHack's picker shows "name: <hero>" (the final
	# NetHack player name, after any role suffix was split off)
	if not nh_started:
		for y in range(0, 22):
			var tr: String = rows[y].strip_edges()
			if tr.begins_with("name:"):
				# the row is "name: <hero>       Is this ok? [ynaq]" on the roll screen
				var nm := tr.substr(5).strip_edges()
				var cut := nm.find("  ")
				if cut > 0:
					nm = nm.substr(0, cut).strip_edges()
				if nm != "":
					_save_name = nm
				break

	# --- menu entries ("y + Yes; start game", "a - long sword", "a + 37 +0 ya")
	# Row 0 with text in column 0 is NetHack's message line, never a menu:
	# "a - a +1 long sword." (single item picked up), "You drop a +1 long
	# sword.", "$ - 2 gold pieces." must not become menu entries / popups.
	# (Real menu windows start at column 1 or further right, or their row
	# begins with the space a menu prints before the selector.)
	var entries: Array = []
	var menu_col := {}          # row -> column where the menu part starts
	var menu_rows := {}         # row -> the entry dict built from that row
	var msg_line: bool = rows[0].length() > 0 and rows[0][0] != " "
	# a full-screen window (paged inventory) also uses rows 22 and 23; while
	# NetHack's status rows are on screen the menu scan stops at row 21
	var scan_last: int = 21 if status_ok else 23
	for y in range(0, scan_last + 1):
		if y == 0 and msg_line:
			continue
		var mi := _menu_in_row(rows[y])
		if mi.is_empty():
			continue
		menu_col[y] = int(mi.col)
		if str(mi.label) != "":
			var en := {"key": mi.key, "label": mi.label, "selected": bool(mi.selected)}
			entries.append(en)
			menu_rows[y] = en
	var has_end := term.has_text("(end)")
	var more_flag := term.has_text("--More--")
	if not more_flag:
		# paged menus / text windows: "xx (1 of 2)" - NetHack waits for Space
		# like --More-- (the page indicator sits on the last row, 23)
		for y in NHTerm.ROWS:
			if _paging_re.search(rows[y]) != null:
				more_flag = true
				break
	if has_end and entries.is_empty() and not more_flag:
		more_flag = true

	# --- text prompt in progress (getlin): the prompt line stays and the typed
	# characters follow it on the same row, so the panel title shows the live text
	var typing_row := -1
	if _typing_prefix != "" and not more_flag and entries.is_empty():
		# the prompt row can be anywhere on the screen (NetHack's askname
		# "Who are you?" sits on row 7, getlin prompts usually on row 0)
		for y in range(0, 22):
			var typed_row := rows[y].strip_edges()
			if not typed_row.begins_with(_typing_prefix):
				continue
			# the "#" extended command line lives on row 0 only: a map row that
			# happens to start with '#' must never look like typed input
			if _typing_prefix == "#" and (y != 0 or not _ext_cmd_text(typed_row)):
				continue
			typing_row = y
			break
		if typing_row < 0:
			_typing_prefix = ""
			_typing_base = ""
		elif _typing_base != "" and _probe_seq != _typing_seq0 and rows[typing_row].strip_edges() == _typing_base:
			# NetHack wrote the probe for its next command while nothing was
			# typed into the prompt: the "question" on row 0 was a plain message
			# that ends in "?" or ":" ("Huh, What?  Where am I?"). Drop the
			# typing row too, so the message is not taken as a prompt again.
			_typing_prefix = ""
			_typing_base = ""
			typing_row = -1
			typing_row = -1
		else:
			# an answered text prompt that stays on screen ("Who are you? Zed")
			# while NetHack asks its next question further down with a bracket
			# prompt ("Shall I pick ... [ynaq]") is finished: the new prompt wins
			for y2 in range(typing_row + 1, 22):
				if menu_col.has(y2):
					continue
				var below: String = rows[y2].strip_edges()
				if below != "" and _prompt_re.search(below) != null:
					typing_row = -1
					_typing_prefix = ""
					_typing_base = ""
					break

	# --- prompt line: bracket prompt ([ynq], [abcde or ?*]) or a line ending in ? or :
	var prompt_row := -1
	var title := ""
	var title_col := 0
	var has_prompt := false
	var q_now := Time.get_ticks_msec()
	var typed_text := ""
	if typing_row >= 0:
		prompt_row = typing_row
		var typed_row_full: String = rows[typing_row].strip_edges()
		title = typed_row_full
		if _typing_prefix != "" and _typing_prefix != "#" and typed_row_full.begins_with(_typing_prefix):
			title = _typing_prefix
			typed_text = typed_row_full.substr(_typing_prefix.length())
			if typed_text.begins_with(" "):
				typed_text = typed_text.substr(1)
		elif _typing_prefix == "#" and typed_row_full.begins_with("#"):
			typed_text = typed_row_full.substr(1).strip_edges()
		title_col = 0
		has_prompt = true
	else:
		var q_seen := false
		for y in range(21, -1, -1):
			if menu_col.has(y):
				continue
			var t: String = rows[y]
			if t == "":
				continue
			var stripped := t.strip_edges()
			if stripped == "":
				continue
			# "[ynq] (n)" at the end of the line, or a line ending in ? or :
			var has_bracket: bool = _prompt_re.search(stripped) != null
			var qmark: bool = stripped.ends_with("?")
			var colon: bool = stripped.ends_with(":") and not more_flag
			# getdir prompts can end in ")": NetHack's "#chat" asks
			# "Talk to whom? (in what direction)" - still waits for a direction
			var dirq: bool = stripped.to_lower().ends_with("(in what direction)") \
				or stripped.to_lower().ends_with("in what direction")
			var is_prompt: bool = has_bracket
			if not is_prompt and (qmark or colon or dirq):
				if y == 0 and t[0] != " ":
					# The message row also holds plain messages that end in "?" or
					# ":" ("Huh, What?  Where am I?"). NetHack writes the probe
					# just before it reads a command: a message printed while a
					# turn resolves is followed by a probe at once, a prompt that
					# waits for an answer (getlin, getdir, getpos) is not.
					# A new question starts a new candidate; a probe that arrives
					# afterwards marks it as a plain message.
					if stripped != _q_cand or _q_cand_seq < 0:
						_q_cand = stripped
						_q_cand_seq = _probe_seq
						_q_cand_ms = q_now
						# If the probe arrived in this very frame, the message came with
						# the end of a command / turn ("Huh, What?  Where am I?" after
						# quaffing a potion of confusion) and NetHack is not waiting
						# for an answer; a real getlin prompt follows player input, not
						# a probe. Without this a message printed together with the
						# probe was mistaken for a text prompt and blocked the game.
						_q_cand_dead = (_probe_frame == Engine.get_process_frames())
					q_seen = true
					if not _q_cand_dead:
						if _probe_seq != _q_cand_seq:
							# a probe followed the line: plain message, stays a message
							_q_cand_dead = true
						elif not more_flag and q_now - _q_cand_ms >= 180:
							is_prompt = true
				elif _looks_like_map(t):
					# a map row can end in "?" or ":" (a scroll, wand or ring at the
					# edge of the explored map: "|..?"): never a prompt line
					pass
				else:
					is_prompt = true
			if is_prompt:
				prompt_row = y
				title = stripped
				title_col = maxi(0, t.find(stripped))
				has_prompt = true
				break
		if not q_seen:
			# the message row no longer holds a question: the next question with
			# the same text is a new candidate (the old one was a plain message)
			_q_cand = ""
			_q_cand_seq = -1
			_q_cand_dead = false
		if not has_prompt and entries.is_empty() and not more_flag and not _ext_cmd_active \
				and rows[0].strip_edges() != _ext_cmd_done_row:
			# NetHack's extended command being typed: the message row shows "#"
			# plus the command name (autocomplete fills it: "# loot")
			var ex := rows[0].strip_edges()
			if ex != "" and ex.length() <= 40 and _ext_cmd_text(ex):
				prompt_row = 0
				title = ex
				title_col = 0
				has_prompt = true
	var answers: Array = []
	var item_prompt := false
	var labels := {}
	var default_ans := ""
	var directions := false
	var inline_item_list := false   # inline item prompt [a or ?*] -> one tap picks
	if typing_row < 0 and not more_flag:
		var bi := _bracket_info(title)
		answers = bi.answers
		item_prompt = bi.item_prompt
		labels = bi.labels
		default_ans = str(bi.default)
		var letters: Array = bi.letters
		# item prompts like "What do you want to drop? [abcde or ?*]" list the real
		# inventory names from the probe "inv" rows as tappable entries. These
		# inline prompts take one key press, so a tap on an entry picks it at once
		# (no menu checkboxes and no extra confirmation step).
		if item_prompt and not letters.is_empty():
			var inv_entries: Array = []
			for L in letters:
				var nm := nh_state.inv_name(str(L))
				if nm != "":
					inv_entries.append({"key": str(L), "label": "%s  %s" % [str(L), nm.replace("_", " ")], "selected": false})
			if inv_entries.size() > 0 and inv_entries.size() == letters.size():
				entries = inv_entries
				item_prompt = false
				answers = []
				inline_item_list = true
			else:
				answers = letters.duplicate()
				var ll := {}
				for a2 in answers:
					ll[str(a2)] = str(a2).to_upper()
				labels = ll
		if entries.is_empty() and answers.is_empty() and not item_prompt:
			var low_t := title.to_lower()
			if low_t.find("direction") >= 0 or low_t.find("jump") >= 0:
				directions = true
	# multi-select checkbox menu (NetHack's PICK_ANY windows: "Pick up what?",
	# "Take out what?", "Put in what?" ... with category headings and "(end)"); an
	# inline item prompt is a single-tap list instead. A title that stays open with
	# a toggled mark after a tap is learned as multi too, so every PICK_ANY list
	# (chest take out / put in, drop with menus, take off ...) gets checkboxes,
	# "Select all" and "Take all selected [Enter]".
	var now_tap := Time.get_ticks_msec()
	if _tap_title != "" and (title != _tap_title or more_flag or entries.is_empty() or now_tap - _tap_ms > 800):
		_tap_title = ""
		_tap_sig = ""
	var tap_toggled: bool = _tap_title != "" and title == _tap_title and not more_flag \
		and entries.size() == _tap_entries and str(entries) != _tap_sig
	if tap_toggled and not entries.is_empty() and not inline_item_list:
		_multi_titles[title] = true
		_tap_title = ""
		_tap_sig = ""
	var multi: bool = not entries.is_empty() and not inline_item_list \
		and (_multi_title(title) or _multi_titles.has(title))
	var waiting: bool = more_flag or not entries.is_empty() or not answers.is_empty() or item_prompt or has_prompt

	# --- NetHack's getpos prompt (cursor pick for #name -> a monster, #jump,
	# farlook ...): its own lines on the message row. When no cursor mode is
	# active yet, start the generic pick mode: look bar on (no map), cursor on
	# the hero, tap / stick / arrows move it, Select here confirms.
	if _ext_cmd_done_row != "" and rows[0].strip_edges() != _ext_cmd_done_row:
		_ext_cmd_done_row = ""
	if _cursor_mode == "" and nh_started and not dead and not more_flag:
		var g0 := rows[0].strip_edges()
		# (getpos puts its hint on the same line: "Where do you want to jump?
		#  (For instructions type a '?')")
		var gp: bool = g0.find("(For instructions type a '") >= 0 or g0.begins_with("Pick an object") \
				or g0.begins_with("Move cursor to ") or g0 == "Where do you want to travel to?"
		if gp:
			if g0 != _pick_line or _pick_line_seq < 0:
				_pick_line = g0
				_pick_line_seq = _probe_seq
				_pick_block = false
			# the getpos line stays on row 0 after getpos ends (Esc): a probe since
			# the line appeared means NetHack has left getpos, so do not re-enter
			if _probe_seq == _pick_line_seq and not _pick_block:
				_cursor_enter_pick()
		else:
			_pick_line = ""
			_pick_line_seq = -1

	# --- pickup result: remember the selected items of "Pick up what?" and add
	# a clear "You pick up: ..." line to the log when the menu closes
	if _pick_menu_was and not (waiting and title.begins_with("Pick up")):
		if not _pick_labels.is_empty() and not dead:
			hud.push_message("You pick up: " + ", ".join(PackedStringArray(_pick_labels)))
		_pick_labels.clear()
		_pick_menu_was = false
	if waiting and title.begins_with("Pick up") and not entries.is_empty():
		_pick_menu_was = true
		var sel: Array = []
		for e in entries:
			if bool(e.get("selected", false)):
				sel.append(str(e.label))
		_pick_labels = sel

	var data := {"visible": false}
	if waiting:
		var no_question: bool = title == ""
		if title == "":
			# a real menu without a question line (e.g. the inventory window);
			# message lines like "a - a +1 long sword." never get here
			title = "Menu" if not entries.is_empty() else ("NetHack" if more_flag else "Continue")
		# inventory window: no question line, "(end)" or a page indicator, and
		# NetHack's item class headings ("Coins", "Weapons", ...). The headings
		# become small labels between the item rows, in screen order, and the
		# title is "Inventory" (before, every heading piled up as text above all
		# buttons). A long inventory is paged by NetHack ("(1 of 2)" on row 23)
		# and fills rows 22/23 too, which the status-row filter lets through.
		var inv_window := false
		if nh_started and no_question and not entries.is_empty() and (has_end or more_flag):
			inv_window = _is_inventory_window(rows, menu_col, scan_last)
		if inv_window:
			title = "Inventory"
		var info_lines: Array = []
		if nh_started:
			if inv_window:
				entries = _entries_with_headings(entries, rows, menu_col, menu_rows, scan_last, title)
			elif not entries.is_empty() and not more_flag:
				# menu window: show only the category headings, read from the menu
				# column, so map fragments left of the window never show up
				var mcol := 1 << 30
				var first_r := 1 << 30
				var last_r := -1
				for yy in menu_col.keys():
					mcol = mini(mcol, int(menu_col[yy]))
					first_r = mini(first_r, int(yy))
					last_r = maxi(last_r, int(yy))
				for yy in range(maxi(0, first_r - 3), mini(22, last_r + 3)):
					if menu_col.has(yy):
						continue
					var raw: String = rows[yy]
					if mcol >= raw.length():
						continue
					var head := _menu_heading(raw.substr(mcol))
					if head != "" and head != title and not info_lines.has(head):
						info_lines.append(head)
			elif more_flag:
				# text page (--More--): show its prose, never map fragments; a text
				# window uses the last map row too (the page indicator is on row 23)
				for yy in range(0, 23):
					var raw2: String = rows[yy]
					if menu_col.has(yy):
						raw2 = raw2.substr(0, int(menu_col[yy]))
					if yy == prompt_row:
						raw2 = raw2.substr(0, mini(raw2.length(), title_col))
					raw2 = raw2.replace("--More--", "").replace("(end)", "").strip_edges()
					if raw2 == "" or raw2 == title:
						continue
					if _paging_re.search(raw2) != null:
						continue
					# "You die..." is prose even though its three dots look like map
					if (_looks_like_map(raw2) and raw2.find("You die") < 0) or _is_status_row(raw2):
						continue
					info_lines.append(raw2)
					if info_lines.size() >= 50:
						break
			# simple questions (yes/no, direction, typed text): title says it all
		else:
			# character picker / intro text (before the map exists): show the prose
			for yy in range(0, 22):
				var t2: String = rows[yy]
				if menu_col.has(yy):
					t2 = t2.substr(0, int(menu_col[yy]))
				if yy == prompt_row:
					t2 = t2.substr(0, mini(t2.length(), title_col))
				t2 = t2.replace("--More--", "").replace("(end)", "").strip_edges()
				if t2 == "" or t2 == title:
					continue
				if _looks_like_map(rows[yy]) or _is_status_row(t2):
					continue
				info_lines.append(t2)
				if info_lines.size() >= 50:
					break
		if multi and _pick_labels.is_empty():
			info_lines.append("Tap the items you want (they show [x]), then Take all selected.")
		elif typing_row >= 0:
			info_lines.append("Type your answer with the Keys keyboard (or your keyboard), then Enter.")
		elif has_end and not entries.is_empty() and not multi:
			info_lines.append("Tap an entry to choose it; Esc closes the window.")
		if directions and title.find("Talk to whom") >= 0:
			info_lines.append("Tap the direction of a creature beside you. No creature there: nothing happens (NetHack rule). Here [.]: talk to yourself.")
		var need_input: bool = (not item_prompt) and answers.is_empty() and entries.is_empty() and not more_flag and not directions and has_prompt
		data = {
			"visible": true,
			"title": title,
			"info_lines": info_lines,
			"entries": entries,
			"multi": multi,
			"answers": answers,
			"labels": labels,
			"default": default_ans,
			"directions": directions,
			"need_input": need_input,
			"item_prompt": item_prompt,
			"typed": typed_text,
			"more": more_flag,
			"start": not nh_started,
			"name_prompt": (not nh_started) and need_input and title.to_lower().begins_with("who are you"),
		}
		if need_input and _typing_prefix == "" and _cursor_mode == "":
			_typing_prefix = "#" if _ext_cmd_text(title) else title
			_typing_base = title
			_typing_seq0 = _probe_seq
		# ---- plain --More-- text pages (no menu, no question)
		# Every page is written to the message log / history once, so the start
		# story and all later text stay readable. Before the game starts, in
		# cursor mode and for the welcome page the page stays open until the
		# player taps More / presses Space (so the intro can be read in full).
		# Any other plain message page (pick-up result, "Things that are here",
		# a combat message) does NOT open a popup: NetHack gets its Space at
		# once and the text stays in the message log. Walking and menus go on.
		var prose_page: bool = more_flag and entries.is_empty() and answers.is_empty() \
			and not item_prompt and not directions and not need_input
		if prose_page:
			var page_lines: Array = []
			if title != "" and title != "NetHack" and title != "Continue":
				page_lines.append(title)
			for ln in info_lines:
				if str(ln) != "":
					page_lines.append(str(ln))
			# a restored save: NetHack's own pages ("Restoring save file...--More--"
			# and, in wizard mode, its "welcome back" --More-- page) go on at
			# once (no tap): the player already asked for this save, and the
			# lines stay in the message log
			var restore_page: bool = _restoring and not nh_started
			if restore_page and term.has_text("Restoring save file") and not ("Restoring save file..." in page_lines):
				page_lines.insert(0, "Restoring save file...")
			var page_sig := "\n".join(PackedStringArray(page_lines))
			if page_sig != "" and page_sig != _last_page_sig:
				_last_page_sig = page_sig
				for ln in page_lines:
					hud.push_message(str(ln))
			var keep_open: bool = not nh_started or _cursor_mode != "" or _typing_prefix != "" or dead \
				or page_sig.find("welcome to NetHack") >= 0 or page_sig.find("You die") >= 0 \
				or page_sig.find("Do you want your possessions identified") >= 0
			if restore_page:
				keep_open = false
			if not keep_open:
				data = {"visible": false}
				var nowm := Time.get_ticks_msec()
				if page_sig != _auto_more_sig and nowm >= _auto_more_ms:
					_auto_more_sig = page_sig
					_auto_more_ms = nowm + 120
					nh_send(" ")
	else:
		_last_page_sig = ""
	if not more_flag:
		_last_page_sig = ""
		_auto_more_sig = ""
	# farlook / travel cursor: NetHack waits in getpos; the map footer shows the
	# live description, so the prompt panel stays hidden (except --More--)
	if _cursor_mode != "" and not more_flag:
		if not entries.is_empty() or has_end:
			_cursor_mode = ""      # another NetHack list appeared: getpos ended
			_cursor_probe_seq = -1
		elif _cursor_probe_seq >= 0 and _probe_seq != _cursor_probe_seq:
			# NetHack wrote a new probe: getpos is over (answered or left), so
			# the cursor mode ends too
			_cursor_mode = ""
			_cursor_probe_seq = -1
			_cursor_last_pad = Vector2i.ZERO
			_next_cursor_ms = 0
		else:
			data = {"visible": false}
	# the save handshake (S -> "Really save?" -> y) runs without a panel:
	# NetHack's own question must not flash up or open the keyboard
	if _saving and not dead:
		data = {"visible": false}
	_prompt_data = data
	hud.set_prompt(data)
	hud.set_more_hint(more_flag and bool(data.get("visible", false)))
	var want_kb: bool = (nh_started or bool(data.get("name_prompt", false))) and bool(data.get("need_input", false)) and not dead
	var kb_title := str(data.get("title", ""))
	if want_kb and kb_title != _kb_prompt_title:
		# a new typed prompt: forget an earlier tap on "Hide keys"
		_kb_prompt_title = kb_title
		_kb_manual_hide = false
	if not want_kb:
		_kb_prompt_title = ""
		_kb_manual_hide = false
	if want_kb and not hud.keyboard_open and not _kb_manual_hide:
		hud.set_keyboard_open(true)
		_kb_auto = true
	elif _kb_auto and hud.keyboard_open and not want_kb:
		# the typed prompt ended: close the keyboard we opened for it
		hud.set_keyboard_open(false)
		_kb_auto = false
	if not hud.keyboard_open:
		_kb_auto = false
	# Death is final only when NetHack is not waiting for the hero's answer to
	# its death question. In wizard and explore modes NetHack prints
	# "You die...--More--" and then asks "Die? [yn]" (default No): "No" revives
	# the hero ("OK, so you don't die." / "You survived that attempt on your
	# life."). So the "You die..." page and the "Die?" question never set the
	# death state; only the death itself (tombstone, disclosure prompts, or the
	# end of the session) does. A hero who was answered "No" gets the death
	# banner and the red tint cleared again.
	var die_offer: bool = waiting and not more_flag and str(title).strip_edges().begins_with("Die?")
	if not dead:
		var die_page: bool = more_flag and term.has_text("You die")
		if not die_offer and not die_page \
				and (term.has_text("You die") or term.has_text("Do you want your possessions identified")):
			_mark_dead("You die...")
	elif session.running and not _ended and (die_offer or term.has_text("OK, so you don't die") \
			or term.has_text("You survived that attempt on your life")):
		_revive()
	# NetHack's message line: the top row while the map is on screen (menu
	# windows draw their own text there, so the last message stays meanwhile)
	if nh_started and not waiting and _cursor_mode == "":
		var m0 := rows[0].replace("--More--", "").strip_edges()
		if m0 != "":
			hud.set_nh_message(m0)
			_sfx_for_message(m0)
	elif not nh_started:
		hud.set_nh_message("")


func refresh_nh_message() -> void:
	hud.set_nh_message(session.term.row_text(0).replace("--More--", "").strip_edges())


## Status condition tokens of NetHack's status row: "Dlvl:3 $:40 HP:14(16)
## Pw:5(5) AC:8 Xp:2/12 T:120 Hungry Conf" -> ["Hungry", "Conf"].
static func status_conditions(status_row: String) -> Array:
	var out: Array = []
	for tok in status_row.strip_edges().split(" ", false):
		if CONDITION_NAMES.has(tok):
			out.append(tok)
	return out


## Readable condition names for the HUD ("Conf" -> "Confused", ...).
static func condition_names(status_row: String) -> Array:
	var out: Array = []
	for tok in status_conditions(status_row):
		out.append(str(CONDITION_NAMES.get(tok, tok)))
	return out


## Sound effects from NetHack's message line. Picking up a single item prints
## "a - a +1 long sword." (gold, "$ - 2 gold pieces.", is played from the gold
## counter); hits print "You hit ...", doors "The door opens." and so on.
## Each message plays once.
func _sfx_for_message(m: String) -> void:
	if m == _sfx_last_msg or dead:
		return
	_sfx_last_msg = m
	var low := m.to_lower()
	if m.length() > 5 and m[0] != "$" and m.find(" - ") == 1 and m.ends_with("."):
		sfx.play("pickup", -5.0, randf_range(0.94, 1.06))
		return
	if low.begins_with("you pick up"):
		sfx.play("pickup", -5.0, randf_range(0.94, 1.06))
	elif low.begins_with("you hit ") or low.begins_with("you strike ") or low.begins_with("you slash ") \
			or low.begins_with("you pierce ") or low.begins_with("you crush ") or low.begins_with("you bash ") \
			or low.begins_with("you kick ") or low.begins_with("you bite ") or low.begins_with("you kill ") \
			or low.begins_with("you destroy ") or low.begins_with("you miss "):
		sfx.play("hit", -4.0, randf_range(0.94, 1.06))
	elif low.find("door") >= 0 and (low.find("open") >= 0 or low.find("close") >= 0 \
			or low.find("creak") >= 0 or low.find("unlock") >= 0):
		sfx.play("door", -5.0, randf_range(0.95, 1.05))


func _mark_dead(text: String) -> void:
	if dead:
		return
	dead = true
	_cursor_mode = ""
	_walk_reset()
	test_walk_input = Vector2i.ZERO
	_typing_prefix = ""
	_typing_base = ""
	hud.close_history()
	dungeon.clear_highlight()
	# a compact banner in the free band under the message log; NetHack's own
	# death pages and questions stay readable in the prompt panel below it
	hud.set_dead(true, text)
	# a dead character cannot be loaded again: the save slot of this character
	# (the last "save and leave" save) is removed, and no pending resume reloads it
	_resume_slot = ""
	_exit_saved = false
	if _save_name != "":
		NHSaves.delete(NHSaves.id_for(_save_name))
	_saves = NHSaves.list()
	sfx.play("death", -3.0)


## NetHack's death question ("Die? [yn]" in wizard and explore mode) was
## answered "No": the hero lives on. Take back the death banner and the red
## tint; `dead` is false again, so walking, the pad and every prompt work.
func _revive() -> void:
	if not dead:
		return
	dead = false
	hud.set_dead(false)


## After a wizard save is restored NetHack asks "Do you want to keep the save
## file? [yn]". The slot in user://saves already holds the save, so answer No
## automatically: a kept copy in HACKDIR/save would make the next save ask
## "Overwrite the old file?" and fail. Send the single "n" once: a repeated
## "n" would reach the game as a move command after the prompt is gone.
## NetHack leaves the prompt line on the tty screen until the next redraw, so
## the stale "keep the save file?" line stays hidden from the prompt panel
## until its text leaves the screen.
func _auto_keep_tick() -> void:
	if _auto_keep_save:
		if not session.running:
			_auto_keep_save = false
		elif session.term.has_text("keep the save file"):
			_auto_keep_save = false
			_keep_prompt_answered = true
			nh_send("n")
	if _keep_prompt_answered:
		if not session.running or not session.term.has_text("keep the save file"):
			_keep_prompt_answered = false
		elif bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).find("keep the save file") >= 0:
			_prompt_data = {"visible": false}
			hud.set_prompt(_prompt_data)


func _on_session_exited() -> void:
	if _ended:
		return
	_ended = true
	if _saving:
		_finish_save()          # NetHack saved and exited: store the save file
		return
	if _restoring:
		return                  # handled in _save_tick: the restore did not start
	if not dead and not session.save_files().is_empty():
		_adopt_nethack_save()   # NetHack's own save command (Shift+S then y)
		return
	if not dead:
		_mark_dead("Game over")
	_prompt_data = {"visible": true, "title": "NetHack has ended.",
		"info_lines": ["This character's game is over. Open the main menu to start a new character."],
		"entries": [], "answers": [], "need_input": false, "item_prompt": false,
		"more": false, "start": false, "main_menu": true}
	hud.set_prompt(_prompt_data)


# ------------------------------------------------------------------ saves

## In-game "Menu" button (and the Main menu button of the end prompt): save the
## running game with NetHack's own save command and open the main menu. The
## save runs quietly without a panel; the menu opens as soon as the save file
## is stored. When nothing runs any more (dead, ended) the main menu opens at
## once. Tapping Menu while a walk is running or a prompt is open stops the
## walk / closes the prompt first, so the button always works.
func return_to_menu() -> void:
	if hud.main_menu_open or _restoring:
		return
	if _saving:
		return                      # the running save opens the main menu itself
	if dead or _ended or not nh_started or not session.running:
		_show_main_menu()
		return
	_prepare_menu_save()


## Stop the walk, close panels and ask for a save (`reason`: "menu", "app" or
## "close"). The save itself starts at the next clear turn (see
## _try_pending_save).
func _prepare_menu_save(reason := "menu") -> void:
	_save_pending = reason
	_save_esc_ms = 0
	_auto_stop()
	test_walk_input = Vector2i.ZERO
	player.cancel_joystick()
	_walk_reset()
	if _cursor_mode != "":
		_cursor_cancel()
	if map_open:
		toggle_map()
	if commands_open:
		_set_commands_open(false)
	hud.close_history()
	hud.set_keyboard_open(false)
	_try_pending_save()


## Start a pending save when the turn is clear. A NetHack prompt or --More--
## page in the way is closed first (Space for a page, Esc for a question); a
## step already sent to NetHack is allowed to finish (a few frames at most).
func _try_pending_save() -> void:
	if _save_pending == "" or _saving or _restoring:
		return
	if not session.running or not nh_started or dead or _ended:
		var r0 := _save_pending
		_save_pending = ""
		if r0 == "menu":
			_show_main_menu()
		return
	if bool(_prompt_data.get("visible", false)) or _typing_prefix != "":
		var nowp := Time.get_ticks_msec()
		if nowp - _save_esc_ms >= 140:
			_save_esc_ms = nowp
			var page_only: bool = bool(_prompt_data.get("more", false)) \
					and (_prompt_data.get("answers", []) as Array).is_empty() \
					and (_prompt_data.get("entries", []) as Array).is_empty() \
					and not bool(_prompt_data.get("item_prompt", false))
			nh_send(" " if page_only else "\u001b")
		return
	if _walk_inflight or player.nh_busy() or _walk_holding() or _auto_target.x > -900:
		return                      # let the last step / glide finish
	var reason := _save_pending
	if _begin_save(reason):
		_save_pending = ""


## Load the save slot `slot_id` from the main menu: stop the running game, put
## the slot's save file back into NetHack's save folder and start NetHack with
## that name. NetHack restores the level, stats, inventory and turn counter.
## `quiet` (resume after the app was in the background) skips the "Loaded ..."
## note in the HUD log.
func load_game(slot_id: String, quiet := false) -> void:
	var slot := NHSaves.find(slot_id)
	var blob: PackedByteArray = NHSaves.read_blob(slot_id) if not slot.is_empty() else PackedByteArray()
	if slot.is_empty() or blob.is_empty():
		_saves = NHSaves.list()
		if hud.main_menu_open:
			hud.set_main_menu(true, _saves, "That save could not be found.")
		else:
			hud.push_message("That save could not be found.")
		return
	var nm := str(slot.get("name", ""))
	_reset_for_start()
	hud.set_main_menu(false)
	hud.set_playing(true)
	var is_wizard := NHSaves.is_wizard_slot(slot)
	_save_name = nm
	_game_wizard = is_wizard
	_restoring = true
	_restore_ms = Time.get_ticks_msec()
	_restored_msg = "" if quiet else "Loaded %s (turn %d)." % [nm, int(slot.get("moves", 0))]
	# The frontend keeps the save in its own slot. Tell NetHack not to keep a
	# second copy in HACKDIR/save: a kept copy makes the next save stop at
	# "There seems to be an old save file. Overwrite the old file?" unseen.
	_auto_keep_save = is_wizard
	_keep_prompt_answered = false
	var fname: String = NHSaves.restore_file_name(slot)
	if not session.start_load(nm, fname, blob, is_wizard):
		_restoring = false
		_restored_msg = ""
		_show_main_menu("Save could not be loaded: " + session.start_error)
	else:
		_prompt_data = {"visible": false}
		hud.set_prompt(_prompt_data)
		hud.set_more_hint(false)


## Delete a save slot from the main menu list (the menu stays open with the
## updated list and a note). Saves are never deleted inside a running game.
func delete_save(slot_id: String) -> void:
	var slot := NHSaves.find(slot_id)
	var nm := str(slot.get("name", ""))
	NHSaves.delete(slot_id)
	_saves = NHSaves.list()
	var notice := ("Deleted the save of %s." % nm) if nm != "" else "Deleted."
	hud.set_main_menu(true, _saves, notice)


## Can a save handshake start right now? Only at a clean player turn (no
## prompt, menu, overlay, cursor mode or half-walked step).
func _save_allowed() -> bool:
	if not nh_started or dead or _ended or _saving or _restoring or not session.running:
		return false
	if commands_open or map_open or hud.history_open or hud.main_menu_open or _cursor_mode != "":
		return false
	if bool(_prompt_data.get("visible", false)) or _typing_prefix != "":
		return false
	if _walk_inflight or player.nh_busy() or _auto_target.x > -900 or _walk_holding():
		return false
	if _save_name == "":
		return false
	return true


## Save the game now: NetHack's own save command S -> "Really save? [yn]" -> y.
## NetHack writes HACKDIR/save/<uid><name>, prints "Be seeing you..." and exits;
## _on_session_exited then stores that file in the character's slot. The save
## is only used to leave the game (reason "menu" opens the main menu, "app"
## waits for the app to come back, "close" quits). Finishes immediately at a
## clear turn; when a prompt is open, _try_pending_save clears it first.
func _begin_save(reason: String) -> bool:
	if not _save_allowed():
		return false
	_saving = true
	_save_stage = 1
	_save_overwrite_answered = false
	_save_start_ms = Time.get_ticks_msec()
	_save_sent_ms = _save_start_ms
	_save_reason = reason
	nh_send("S")
	return true


## The save handshake did not finish. The game keeps running (nothing is lost):
## say so quietly for the Menu button, stay silent for background / close.
func _save_failed() -> void:
	var reason := _save_reason
	_saving = false
	_save_stage = 0
	_save_overwrite_answered = false
	_save_reason = ""
	_save_pending = ""
	if reason == "menu":
		hud.push_message("Could not save right now. Your game is still running.")


## Per frame: drives the save handshake and the restore check. There is no
## autosave while playing: NetHack's save is save-and-exit, so saving during
## play would stop and restart the game ("Be seeing you...", level rebuilt).
func _save_tick(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _restoring:
		if nh_started:
			return
		# the restore failed when NetHack shows its character creation instead
		# of the map (save not found / damaged), or when nothing arrives
		var scr: NHTerm = session.term
		# a prompt that waits for the player is not a failed restore: wizard
		# mode asks "Do you want to keep the save file? [yn]" after a wizard save
		var waiting_player: bool = bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false))
		var failed: bool = not session.running or scr.has_text("Shall I pick") or scr.has_text("Who are you?") or scr.has_text("Is this ok?") \
			or (now - _restore_ms > 12000 and not waiting_player)
		if failed:
			_restoring = false
			_restored_msg = ""
			session.stop()
			_show_main_menu("The save of %s could not be loaded. It may be damaged or from another version." % _save_name)
		return
	if _saving:
		if _save_stage == 1:
			if session.term.has_text("Really save?"):
				nh_send("y")
				_save_stage = 2
				_save_sent_ms = now
			elif not session.running or now - _save_start_ms > 3000:
				_save_failed()
		elif _save_stage == 2:
			# NetHack shows "Saving..." with a --More-- page before it exits
			if not _save_overwrite_answered and (session.term.has_text("Overwrite the old file?") or session.term.has_text("old save file")):
				# A save file is still in HACKDIR/save (for example a kept wizard
				# save): overwrite it with this new save. Answer once; the prompt
				# line stays on the tty until NetHack redraws.
				_save_overwrite_answered = true
				nh_send("y")
			if session.term.has_text("--More--") and now - _save_sent_ms > 120:
				nh_send(" ")
				_save_sent_ms = now
			elif now - _save_start_ms > 9000 and not _ended:
				_save_failed()
		return
	if _save_pending != "":
		_try_pending_save()


## Take the save file NetHack wrote into HACKDIR/save and store it in the
## character's slot (user://saves/<id>/). Returns the stored slot, or {} when
## NetHack wrote no save file.
func _store_nethack_save() -> Dictionary:
	var blob := PackedByteArray()
	var file_name := ""
	for f in session.save_files():
		var b := FileAccess.get_file_as_bytes(session.save_dir + "/" + f)
		if not b.is_empty():
			blob = b
			file_name = f
			break
	if blob.is_empty():
		return {}
	var nm := "wizard" if _game_wizard else _save_name
	if nm == "":
		nm = "Adventurer"
	# character line of NetHack's status row: "Zed the Footpad     St:12 ..."
	var title := nm
	var row22 := session.term.row_text(22)
	var sp := row22.find("  ")
	if sp > 0:
		var t := row22.substr(0, sp).strip_edges()
		if t != "":
			title = t
	var info := {"depth": nh_state.depth, "branch": nh_state.branch, "moves": nh_state.moves,
		"hp": nh_state.hp, "max_hp": nh_state.max_hp, "gold": nh_state.gold, "xp": nh_state.xp, "title": title,
		"wizard": _game_wizard}
	var slot := NHSaves.store(nm, file_name, blob, info)
	_saves = NHSaves.list()
	return slot


## NetHack exited after "S" / "y": take the save file it wrote in HACKDIR/save
## and store it in the character's slot (user://saves/<id>/). A save for the
## main menu ("menu") opens the main menu; a save for the background ("app")
## is reloaded when the app comes back (see _on_app_resumed); a save on the way
## out ("close") is simply stored before the app quits.
func _finish_save() -> void:
	var reason := _save_reason
	_saving = false
	_save_stage = 0
	_save_overwrite_answered = false
	_save_reason = ""
	var slot := _store_nethack_save()
	if slot.is_empty():
		# NetHack exited without a save file: nothing to store, back to the menu
		_show_main_menu("The game ended before the save finished.")
		return
	var nm := str(slot.get("name", _save_name))
	if reason == "menu":
		_show_main_menu("Saved %s at turn %d." % [nm, int(slot.get("moves", 0))])
	elif reason == "app":
		_resume_slot = str(slot.get("id", ""))
	else:
		_exit_saved = true


## NetHack's own save command typed by the player (Shift+S then y, or NetHack's
## own quit that saved): store the save file it wrote and open the main menu,
## exactly as the Menu button does.
func _adopt_nethack_save() -> void:
	var slot := _store_nethack_save()
	if slot.is_empty():
		_show_main_menu("The game ended.")
		return
	_show_main_menu("Saved %s at turn %d." % [str(slot.get("name", _save_name)), int(slot.get("moves", 0))])


## Save for the app going to the background or the window closing, where the
## per-frame handshake cannot run: the same S -> y handshake is driven here
## frame by frame (pump, analyze, save tick) with a time limit. Returns true
## when the save file was stored (NetHack then has exited).
func _save_now_blocking(reason: String) -> bool:
	if _saving or _restoring or not nh_started or dead or _ended or not session.running:
		return false
	_prepare_menu_save(reason)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		session.pump()
		_analyze_screen()
		if _save_pending != "" and not _saving:
			_try_pending_save()
		if _saving:
			_save_tick(0.016)
		if _resume_slot != "" or _exit_saved:
			break
		if not session.running or (not _saving and _save_pending == ""):
			break
		OS.delay_msec(12)
	if _saving:
		_saving = false
		_save_stage = 0
		_save_overwrite_answered = false
		_save_reason = ""
		_save_pending = ""
		return false
	return _resume_slot != "" or _exit_saved


## The app went to the background (Android home / app switch): save quietly so
## the progress is safe even if Android stops the app. The game is reloaded
## from that save when the app comes back.
func _on_app_paused() -> void:
	if hud == null or hud.main_menu_open or dead or _ended or not nh_started or not session.running:
		return
	_save_now_blocking("app")


## The app came back to the foreground: continue from the save stored on pause.
func _on_app_resumed() -> void:
	if _resume_slot == "":
		return
	var id := _resume_slot
	_resume_slot = ""
	load_game(id, true)


## Save the running game and leave the app (window close, Android Back with no
## panel open). Nothing runs on the main menu, so it just quits then.
func _exit_with_save() -> void:
	if hud != null and not hud.main_menu_open and nh_started and not dead and not _ended and session.running:
		_save_now_blocking("close")
	get_tree().quit()


func _on_close_requested() -> void:
	_exit_with_save()


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	session.pump()
	_auto_keep_tick()
	_ext_cmd_tick()
	_analyze_screen()
	_auto_keep_tick()
	_walk_tick(delta)
	_save_tick(delta)
	_update_map_bar()
	# monsters face the hero: hand them the player's real position every frame
	if nh_state.valid and nh_started and not dead:
		for m in monsters:
			if is_instance_valid(m) and m.alive:
				m.player_pos = player.position
	if turn_based and nh_state.valid and nh_started and not dead:
		# turn-based: centre dots + gold highlight on the aimed square
		var tcell: Vector2i = player.aim_cell()
		if dungeon.type_at(tcell) == Dungeon.T.ROCK:
			dungeon.clear_highlight()
		else:
			var col := Color(1.0, 0.82, 0.45)
			if dungeon.type_at(tcell) == Dungeon.T.STAIRS:
				col = Color(0.55, 0.75, 1.0)
			elif nh_state.seen_monster_at(tcell) != null:
				col = Color(1.0, 0.36, 0.28)
			dungeon.set_highlight(tcell, col)
	else:
		# VoxHack: no dots and no highlight
		dungeon.clear_highlight()


func _exit_tree() -> void:
	session.stop()
	if fx != null:
		pass
	ModelUtil.clear_cache()
	TexUtil.clear_cache()


# ------------------------------------------------------------------ helpers for tests / shots

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _sleep(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _wait_until(cond: Callable, timeout_ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_ms:
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())


## Selftest helper: a terminal screen built from text rows (for parser checks
## with real NetHack menus captured from the tty port).
func _st_screen(lines: Array) -> NHTerm:
	var t := NHTerm.new()
	for i in lines.size():
		t.feed("\u001b[%d;1H%s" % [i + 1, str(lines[i])])
	return t


## Selftest helper: a probe state built from a few terrain cells on a 79x21
## grid ({Vector2i: char}), for collision checks without a rolled level.
func _st_terrain_state(cells: Dictionary, mons: Array = [], hero := Vector2i(1, 1)) -> NHState:
	var grid: Array = []
	for y in 21:
		grid.append(" ".repeat(79))
	for k in cells.keys():
		var c: Vector2i = k
		var row: String = grid[c.y]
		grid[c.y] = row.substr(0, c.x) + str(cells[k]) + row.substr(c.x + 1)
	var txt := "level depth 1 branch 0 hp 10 maxhp 10 moves 1 ac 5 xp 1 exp 0 gold 0 energy 1 1 hunger 0 dark 0 poly 0\nhero %d %d\n" % [hero.x, hero.y]
	for y in 21:
		txt += "karte %d %s\n" % [y, grid[y]]
	for m in mons:
		var md: Dictionary = m
		txt += "monster %d %d %d %d %d %s %d %d %d %d %s\n" % [int(md.get("x", 0)), int(md.get("y", 0)),
			int(md.get("idx", 1)), int(md.get("hp", 10)), int(md.get("maxhp", 10)), str(md.get("letter", "d")),
			int(md.get("awake", 1)), int(md.get("tame", 0)), int(md.get("peaceful", 1)), int(md.get("seen", 1)),
			str(md.get("name", "little dog"))]
	txt += "end\n"
	var st := NHState.new()
	st.parse(txt)
	return st


## Selftest helper: a cell 2..4 steps (dmin..dmax) from the hero reachable over
## the known map (open cells and doors, no monster), for click / tap-to-move
## checks. (-999, -999) when the rolled level has none.
func _st_path_target(dmin := 2, dmax := 4) -> Vector2i:
	var hero: Vector2i = nh_state.hero
	var dist: Dictionary = {hero: 0}
	var queue: Array[Vector2i] = [hero]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		var d: int = int(dist[c])
		if d >= dmin and d <= dmax and c != hero and _walk_open_terrain(nh_state.terrain_at(c)) \
				and nh_state.seen_monster_at(c) == null:
			return c
		if d >= dmax:
			continue
		for side in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + side
			if dist.has(n) or not _auto_cell_ok(n):
				continue
			dist[n] = d + 1
			queue.append(n)
	return Vector2i(-999, -999)


## Selftest helper: dismiss NetHack's --More-- pages. A fight on the rolled
## level can interrupt a walk with a "...--More--" message.
func _st_clear_more(max_steps := 6) -> void:
	for i in max_steps:
		if not bool(_prompt_data.get("visible", false)) or not bool(_prompt_data.get("more", false)):
			return
		hud.more_pressed.emit()
		await _frames(2)
		await _sleep(0.12)


## Selftest helper: wait for `cond` and dismiss --More-- pages meanwhile.
func _st_wait_until_clear(cond: Callable, timeout_ms: int) -> bool:
	var t0 := Time.get_ticks_msec()
	var last_more := 0
	while Time.get_ticks_msec() - t0 < timeout_ms:
		if cond.call():
			return true
		if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			var now := Time.get_ticks_msec()
			if now - last_more > 140:
				last_more = now
				hud.more_pressed.emit()
		await get_tree().process_frame
	return bool(cond.call())


## Drives NetHack's character picker and intro text (--More--) until the map
## appears. Uses the same key sends as a player. Returns true when in game.
func _auto_start_game(timeout_ms := 15000, player_name := "") -> bool:
	var t0 := Time.get_ticks_msec()
	var last_sent := -1000
	var name_sent := false
	while Time.get_ticks_msec() - t0 < timeout_ms:
		await get_tree().process_frame
		if nh_started:
			return true
		if not session.running:
			return false
		var now := Time.get_ticks_msec()
		if now - last_sent < 220:
			continue
		var term := session.term
		var line := term.row_text(0)
		if player_name != "" and not name_sent and term.has_text("Who are you?"):
			nh_send(player_name + "\r")     # NetHack's name prompt
			name_sent = true
			last_sent = now
		elif term.has_text("--More--"):
			nh_send(" ")
			last_sent = now
		elif line.find("Hit space to continue") >= 0:
			nh_send(" ")
			last_sent = now
		elif term.has_text("Is this ok?") or term.has_text("Shall I pick"):
			nh_send("y")
			last_sent = now
		elif term.has_text("Yes; start game"):
			nh_send("y")
			last_sent = now
	return nh_started


## First free walkable direction from the hero (for tests and camera setup).
func _free_dir_from_hero() -> Vector2i:
	var h := nh_state.hero
	for k in 8:
		var dir := Vector2i(roundi(-sin(float(k) * SECTOR)), roundi(-cos(float(k) * SECTOR)))
		if dir == Vector2i.ZERO:
			continue
		var t := h + dir
		var ch := nh_state.terrain_at(t)
		if ".#<>".find(ch) < 0:
			continue
		if nh_state.seen_monster_at(t) != null:
			continue
		var blocked := false
		for m in nh_state.monsters:
			if int(m.x) == t.x and int(m.y) == t.y:
				blocked = true
				break
		if blocked:
			continue
		return dir
	return Vector2i.ZERO


func _dir_to_yaw(dir: Vector2i) -> float:
	for k in 8:
		var d := Vector2i(roundi(-sin(float(k) * SECTOR)), roundi(-cos(float(k) * SECTOR)))
		if d == dir:
			return float(k) * SECTOR
	return 0.0


func _count_meshes(node: Node) -> int:
	var c := 1 if node is MeshInstance3D else 0
	for ch in node.get_children():
		c += _count_meshes(ch)
	return c


## BFS over known room floor '.' from the hero (or its floor neighbours) to a
## target dmin..dmax steps away with no monster and no item on it. Used by the
## selftest and the shot tour to pick a reliable farlook / travel target.
func _selftest_travel_target(hero: Vector2i, dmin := 2, dmax := 8) -> Vector2i:
	var st := nh_state
	var dist := {}
	var step0 := {}          # first cell entered when walking to this cell
	var queue: Array = []
	for side in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var s0: Vector2i = hero + side
		if st.terrain_at(s0) == "." and not dist.has(s0):
			dist[s0] = 0
			step0[s0] = s0
			queue.append(s0)
	while not queue.is_empty():
		var q: Vector2i = queue.pop_front()
		var d: int = dist[q]
		if d >= dmin and d <= dmax and st.seen_monster_at(q) == null:
			var has_item := false
			for it in st.items:
				if int(it.x) == q.x and int(it.y) == q.y:
					has_item = true
					break
			# the first step must be free too, or travel stops before moving at all
			var first: Vector2i = step0[q]
			if not has_item and st.seen_monster_at(first) == null and not (first == q and st.terrain_at(hero) != "."):
				return q
		if d >= dmax:
			continue
		for side in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = q + side
			if dist.has(n):
				continue
			if st.terrain_at(n) != ".":
				continue
			dist[n] = d + 1
			var f: Vector2i = step0[q]
			step0[n] = f if dist[q] > 0 else n
			queue.append(n)
	return Vector2i(-999, -999)


# ------------------------------------------------------------------ headless self test

## Selftest: will holding forward walk the VoxHack body two cells in `dir` and
## will NetHack allow both steps? (open floor / corridor, no monster, no wall
## corner in the way of the 3D body; the body moves axis by axis).
func _st_walk_run_ok(dir: Vector2i) -> bool:
	for stp in [1, 2]:
		var c: Vector2i = nh_state.hero + dir * stp
		if ".#".find(nh_state.terrain_at(c)) < 0 or nh_state.seen_monster_at(c) != null:
			return false
		if not _walk_cell_ok(nh_state.hero + dir * (stp - 1), dir):
			return false
	var p0: Vector3 = dungeon.cell_center(nh_state.hero)
	var p1: Vector3 = dungeon.cell_center(nh_state.hero + dir)
	for t in [0.3, 0.5, 0.7]:
		if _walk_body_blocked(p0.lerp(p1, t)):
			return false
	return true


func _st_check(fails: Array, ok: bool, label: String) -> void:
	if ok:
		print("SELFTEST pass: ", label)
	else:
		fails.append(label)
		print("SELFTEST FAIL: ", label)


## Selftest helper: does the message history hold a line that starts with `prefix`?
func _st_hist_starts(hist: Array, prefix: String) -> bool:
	for h in hist:
		if str(h).begins_with(prefix):
			return true
	return false


func _start_selftest() -> void:
	if _selftest_started:
		return
	_selftest_started = true
	var fails: Array = []
	print("SELFTEST begin (NetHack 3.6.7)")
	await _frames(2)

	# ---- extension + session
	_st_check(fails, ClassDB.class_exists("NHHost"), "GDExtension class NHHost is registered")
	_st_check(fails, session.available(), "NHSession sees the NetHack host")
	var name1 := "St%d" % randi_range(1000, 9999)
	var name2 := name1 + "b"

	# ---- main menu at launch: no game runs yet; saves live on the main menu only
	_show_main_menu()
	await _frames(3)
	_st_check(fails, hud.main_menu_open and hud.menu_overlay.visible and not session.running and not nh_started and not nh_state.valid, "main menu is shown at launch: no NetHack process runs yet")
	_st_check(fails, not hud.info_panel.visible and not hud.button_bar.visible and not hud.quick_bar.visible and not hud.minimap.visible, "in-game controls (status, buttons, quick chips, minimap) are hidden behind the main menu")
	var bar_labels: Array = []
	for ch in hud.button_bar.get_children():
		if ch is Button:
			bar_labels.append((ch as Button).text)
	_st_check(fails, not ("Save" in bar_labels) and ("Menu" in bar_labels) and not ("Saves" in bar_labels) and not ("New game" in bar_labels), "in-game button bar has Menu, no Save / Saves / New game (%s)" % str(bar_labels))
	var n_saves0: int = NHSaves.list().size()
	_st_check(fails, hud.menu_saves_list.get_child_count() == maxi(1, n_saves0) and (n_saves0 > 0) == hud.menu_continue_b.visible, "main menu lists the saves on this device (%d): Continue only with a save (%d rows)" % [n_saves0, hud.menu_saves_list.get_child_count()])
	# tutorial: every control, gesture and rule lives in this scrollable page
	_st_check(fails, hud.menu_tutorial_b != null and hud.menu_tutorial_b.visible and hud.menu_tutorial_b.text == "Tutorial", "main menu has a Tutorial button")
	# wizard (debug) mode switch: toggles, explains itself, keeps the choice
	var wiz_btn_ok: bool = hud.menu_wizard_b != null and hud.menu_wizard_b.visible and hud.menu_wizard_b.text == "Wizard mode: off" and not wizard_mode
	hud.menu_wizard_b.pressed.emit()
	await _frames(1)
	var wiz_on: bool = wizard_mode and hud.menu_wizard_b.text == "Wizard mode: on" and str(hud.menu_status.text).find("Wizard mode: on") >= 0
	var wcfg := ConfigFile.new()
	var wcfg_on: bool = wcfg.load("user://settings.cfg") == OK and bool(wcfg.get_value("debug", "wizard_mode", false))
	hud.menu_wizard_b.pressed.emit()
	await _frames(1)
	wcfg = ConfigFile.new()
	var wcfg_off: bool = wcfg.load("user://settings.cfg") == OK and not bool(wcfg.get_value("debug", "wizard_mode", true))
	_st_check(fails, wiz_btn_ok and wiz_on and wcfg_on and not wizard_mode and hud.menu_wizard_b.text == "Wizard mode: off" and wcfg_off, "main menu has a Wizard mode (NetHack debug mode) switch: it toggles, explains what it does and keeps the choice in user://settings.cfg")
	# wizard mode commands in the Commands menu: hidden while the switch is off,
	# shown below the normal commands while it is on (^W wish, ^G create a
	# monster, ... NetHack 3.6.7 cmd.c WIZMODECMD commands)
	var wiz_cmd_names: Array = []
	for c in NHud.WIZARD_COMMANDS:
		wiz_cmd_names.append("%s   [%s]" % [str(c.label), hud._keys_shown(str(c.keys))])
	var cw_off_ok: bool = hud.commands_grid.get_child_count() == NHud.COMMANDS.size() and not hud.commands_wizard_label.visible
	hud.menu_wizard_b.pressed.emit()
	await _frames(2)
	var cw_btn_texts: Array = []
	for ch in hud.commands_grid.get_children():
		if ch is Button:
			cw_btn_texts.append((ch as Button).text)
	var cw_on_ok: bool = wizard_mode and hud.commands_wizard_label.visible and hud.commands_grid.get_child_count() == NHud.COMMANDS.size() + NHud.WIZARD_COMMANDS.size() \
			and ("Wish for something   [^W]" in cw_btn_texts) and ("Create a monster   [^G]" in cw_btn_texts) and ("Map the level   [^F]" in cw_btn_texts) \
			and ("Reveal hidden things (detect)   [^E]" in cw_btn_texts) and ("Teleport to another level   [^V]" in cw_btn_texts) and ("Identify all items   [^I]" in cw_btn_texts) \
			and cw_btn_texts.slice(NHud.COMMANDS.size()) == wiz_cmd_names and cw_btn_texts.size() == NHud.COMMANDS.size() + NHud.WIZARD_COMMANDS.size()
	hud.menu_wizard_b.pressed.emit()
	await _frames(2)
	var cw_off_again: bool = not wizard_mode and not hud.commands_wizard_label.visible and hud.commands_grid.get_child_count() == NHud.COMMANDS.size()
	_st_check(fails, cw_off_ok and cw_on_ok and cw_off_again, "the Commands menu lists NetHack's %d wizard-mode commands below the normal %d while Wizard mode is on (^W Wish for something, ^G Create a monster, ^I Identify all items, ^E detect, ^F Map the level, ^V Teleport to another level, #wiz... commands), and only the normal commands while it is off" % [NHud.WIZARD_COMMANDS.size(), NHud.COMMANDS.size()])
	# on-screen controls switch: hides / shows the touch UI (a computer keeps it
	# off by default; the headless self test counts as a touch screen: it is on)
	var tc_btn_ok: bool = hud.menu_touch_b != null and hud.menu_touch_b.visible and hud.menu_touch_b.text == "On-screen controls: on" and touch_controls
	hud.menu_touch_b.pressed.emit()
	await _frames(1)
	var tcfg := ConfigFile.new()
	var tc_off: bool = not touch_controls and hud.menu_touch_b.text == "On-screen controls: off" and str(hud.menu_status.text).find("On-screen controls: off") >= 0 \
			and tcfg.load("user://settings.cfg") == OK and not bool(tcfg.get_value("display", "touch_controls", true))
	hud.menu_touch_b.pressed.emit()
	await _frames(1)
	tcfg = ConfigFile.new()
	var tc_on: bool = touch_controls and hud.menu_touch_b.text == "On-screen controls: on" and tcfg.load("user://settings.cfg") == OK and bool(tcfg.get_value("display", "touch_controls", false))
	_st_check(fails, tc_btn_ok and tc_off and tc_on, "main menu has an On-screen controls switch: it turns the touch UI off and on again, says so, and keeps the choice in user://settings.cfg")
	_st_check(fails, _is_desktop_display("Windows", false, false) and _is_desktop_display("macOS", false, false) and _is_desktop_display("X11", false, false) \
			and not _is_desktop_display("Android", true, false) and not _is_desktop_display("iOS", true, false) and not _is_desktop_display("Web", false, true) and not _is_desktop_display("headless", false, false), \
			"the touch UI starts hidden on a desktop window (Windows, Linux, macOS) and on for touch devices and the headless tests")
	hud.menu_tutorial_b.pressed.emit()
	await _frames(2)
	var tut_body := ""
	for ch in hud.tutorial_overlay.find_children("*", "Label", true, false):
		tut_body += (ch as Label).text + "\n"
	_st_check(fails, hud.tutorial_open and hud.tutorial_overlay.visible and tut_body.find("VoxHack") >= 0 and tut_body.find("Open map") >= 0 and tut_body.find("F1") >= 0 and tut_body.find("farlook") >= 0 and tut_body.find("Here [.]") >= 0, "Tutorial button opens the scrollable controls tutorial (movement, map, look, commands, prompts)")
	_on_back_pressed()
	await _frames(2)
	_st_check(fails, not hud.tutorial_open and not hud.tutorial_overlay.visible and hud.main_menu_open and not session.running, "Back closes the tutorial and stays on the main menu")
	hud.main_menu_new.emit()
	await _frames(2)
	_st_check(fails, hud.name_entry_open and hud.keyboard_open and hud.name_box.visible and not hud.menu_home.visible and str(hud.name_title.text) == "Who are you?", "New character opens the 'Who are you?' page with the popup keyboard")
	hud.name_start.emit()
	await _frames(2)
	_st_check(fails, _menu_name_active and str(hud.name_msg_label.text).find("name") >= 0 and not session.running, "Start game with an empty name asks for a name and does not start a game ('%s')" % str(hud.name_msg_label.text))
	hud.keyboard_key.emit(name1)
	await _sleep(0.2)
	_st_check(fails, _menu_name == name1 and hud.name_typed_label.text.find(name1) >= 0, "the typed name shows in the name field ('%s')" % hud.name_typed_label.text)
	hud.keyboard_key.emit("\u007f")
	await _frames(2)
	var del_ok: bool = _menu_name == name1.substr(0, name1.length() - 1)
	hud.keyboard_key.emit(name1.substr(name1.length() - 1))
	await _frames(2)
	hud.keyboard_key.emit("!")
	hud.keyboard_key.emit(" ")
	hud.keyboard_key.emit("\u00e9")
	await _frames(2)
	_st_check(fails, del_ok and _menu_name == name1, "DEL removes the last letter; only letters, digits and _ are accepted ('%s')" % _menu_name)
	# physical keyboard: key events go to the name field while the menu is open
	var ev_a := InputEventKey.new()
	ev_a.keycode = KEY_A
	ev_a.unicode = 97
	ev_a.pressed = true
	get_viewport().push_input(ev_a)
	var ev_bksp := InputEventKey.new()
	ev_bksp.keycode = KEY_BACKSPACE
	ev_bksp.pressed = true
	get_viewport().push_input(ev_bksp)
	await _frames(2)
	_st_check(fails, _menu_name == name1, "physical keyboard: a letter key types into the name field, Backspace deletes ('%s')" % _menu_name)
	# physical Enter starts the game from the name entry
	var ev_enter := InputEventKey.new()
	ev_enter.keycode = KEY_ENTER
	ev_enter.pressed = true
	get_viewport().push_input(ev_enter)
	await _frames(3)
	_st_check(fails, session.running and not hud.main_menu_open and not hud.keyboard_open and hud.playing and hud.info_panel.visible and hud.button_bar.visible, "Enter on the name entry starts the game: main menu hidden, keyboard closed, in-game controls shown")
	_st_check(fails, FileAccess.file_exists(session.hackdir + "/nhdat"), "nhdat data file unpacked to user://nethack")
	_st_check(fails, NHSession.BASE_OPTIONS.find("altmeta") >= 0, "NetHack starts with altmeta on, so the Meta keys (M-a adjust, M-c chat ...) reach NetHack")
	_st_check(fails, DirAccess.dir_exists_absolute(session.save_dir) and session.save_dir.ends_with("/save"), "NetHack's save folder HACKDIR/save exists for the save command")

	# ---- character creation: NetHack got the name as option `name:<name>`, so it
	# never asks "Who are you?" and its first question becomes tappable buttons
	var got_prompt: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and ("a" in (_prompt_data.get("answers", []) as Array)) and str(_prompt_data.get("title", "")).find("pick character") >= 0, 8000)
	_st_check(fails, got_prompt, "the new game goes straight to the character question (%s)" % str(_prompt_data.get("title", "")).substr(0, 60))
	_st_check(fails, not session.term.has_text("Who are you?") and _save_name == name1, "NetHack's own 'Who are you?' prompt is skipped: the name came from the page (name option = '%s')" % _save_name)
	_st_check(fails, hud.prompt_panel.visible, "prompt panel is visible")
	_st_check(fails, not hud.keyboard_open, "the popup keyboard is closed during character creation")
	_st_check(fails, ("y" in (_prompt_data.get("answers", []) as Array)) and ("n" in (_prompt_data.get("answers", []) as Array)), "answer buttons y / n offered")
	# answer through the same signal the buttons emit
	hud.answer_pressed.emit("y")
	var got_ok: bool = await _wait_until(func(): return session.term.has_text("Is this ok?") or nh_started, 5000)
	_st_check(fails, got_ok, "NetHack accepted the answer and shows the rolled character")
	await _sleep(0.3)
	_st_check(fails, _save_name == name1, "NetHack took the typed character name '%s' (the roll screen shows 'name: %s')" % [name1, _save_name])
	var entries_ok := false
	for e in _prompt_data.get("entries", []):
		if str(e.get("key", "")) == "y" and str(e.get("label", "")).find("Yes") >= 0:
			entries_ok = true
	_st_check(fails, entries_ok, "character menu entries are tappable (%d entries)" % (_prompt_data.get("entries", []) as Array).size())
	var started: bool = await _auto_start_game(15000)
	_st_check(fails, started and nh_started, "game started, level arrived through the probe")
	_st_check(fails, nh_state.valid and nh_state.rows.size() == 21, "probe state parsed (21 map rows)")
	# ---- on-screen controls off (a computer without the touch UI): the quick
	# bar, the bottom button bar, the joystick layer, the 8-way pad and the
	# popup keyboard hide; status panel, message log and prompt panel stay
	hud.set_touch_controls(false)
	await _frames(2)
	var tc_hid: bool = not hud.quick_bar.visible and not hud.button_bar.visible and not hud.overlay.visible and hud.info_panel.visible and hud.msg_box.visible
	hud.set_keyboard_open(true)
	var tc_kb_off: bool = not hud.keyboard_open and not hud.keyboard.visible
	hud.set_touch_controls(true)
	await _frames(2)
	var tc_shown: bool = hud.quick_bar.visible and hud.button_bar.visible and hud.overlay.visible
	if not turn_based:
		toggle_move_mode()
	await _frames(2)
	var tc_pad_on: bool = turn_based and hud.pad.visible
	hud.set_touch_controls(false)
	await _frames(1)
	var tc_pad_hid: bool = not hud.pad.visible
	hud.set_touch_controls(true)
	await _frames(1)
	var tc_pad_back: bool = hud.pad.visible
	if turn_based:
		toggle_move_mode()
	await _frames(2)
	_st_check(fails, tc_hid and tc_kb_off and tc_shown and tc_pad_on and tc_pad_hid and tc_pad_back and not turn_based, "On-screen controls off hides the quick bar, button bar, joystick layer, turn pad and popup keyboard; on shows them again (status panel, message log and prompt panel stay)")

	# ---- real map drove the 3D dungeon
	var st: NHState = nh_state
	_st_check(fails, dungeon.cells.size() >= 4, "3D cells built from NetHack's map (%d)" % dungeon.cells.size())
	var walkable_hero := dungeon.type_at(st.hero) != Dungeon.T.ROCK
	_st_check(fails, walkable_hero, "hero stands on a built cell (%s, %s)" % [str(st.hero), dungeon.type_at(st.hero)])
	_st_check(fails, dungeon.cell_of(player.position) == st.hero, "player token at NetHack's hero cell")
	_st_check(fails, nh_theme_key == Themes.key_for_branch(st.branch), "branch %d selects theme '%s'" % [st.branch, nh_theme_key])
	_st_check(fails, dungeon.theme_key_at(st.hero) == nh_theme_key, "level cells use the branch theme")
	var has_floor := false
	var has_wall_neighbour := false
	for c in dungeon.cells:
		if int(dungeon.cells[c].t) == Dungeon.T.FLOOR:
			has_floor = true
		for side in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if dungeon.type_at(c + side) == Dungeon.T.ROCK:
				has_wall_neighbour = true
	_st_check(fails, has_floor and has_wall_neighbour, "floor cells and wall (rock boundary) cells exist")
	_st_check(fails, dungeon.torches.size() > 0, "wall torches placed on the real level (%d)" % dungeon.torches.size())
	_st_check(fails, hud.minimap.visible and hud.minimap.nh_main == self and hud.minimap.map_size.x > 20.0, "minimap is live and draws the NetHack map (%dx%d)" % [int(hud.minimap.map_size.x), int(hud.minimap.map_size.y)])
	var st_text: String = hud.status_label.text
	_st_check(fails, st_text.find("Dlvl:%d" % st.depth) >= 0 and st_text.find("HP:%d(%d)" % [st.hp, st.max_hp]) >= 0 and st_text.find("T:%d" % st.moves) >= 0 and st_text.find("AC:%d" % st.ac) >= 0, "status panel shows NetHack's own status lines (Dlvl, HP, AC, turns): %s" % st_text.replace("\n", " | ").substr(0, 100))
	_st_check(fails, st_text.find("LIVING DUNGEON") < 0 and st_text.find("Weapon:") < 0 and st_text.find("View:") < 0 and st_text.find("Movement:") < 0 and st_text.find("VoxHack") < 0 and hud.info_panel.get_child_count() == 1, "status panel shows only NetHack's stats: no title, weapon or controls text (all of it is in the tutorial)")
	var seen_count: int = st.seen_monsters().size()
	var alive_count := 0
	for m in monsters:
		if is_instance_valid(m) and m.alive:
			alive_count += 1
	_st_check(fails, alive_count == seen_count, "3D monsters match the seen monsters of the probe (%d)" % seen_count)
	await _st_clear_more()
	var quiet_turn: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 1500)
	_st_check(fails, quiet_turn, "prompt panel hides while it is the player's turn")

	# ---- real pickup: drop an inventory item and pick it up with ','. NetHack
	# prints "a - a +1 long sword." (one item: column 0, a message); the item is
	# back in the pack and no popup / "Choose an entry" menu appears
	nh_send("d")
	var drop_open: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).to_lower().find("drop") >= 0, 3000)
	var drop_key := ""
	if drop_open:
		# a worn or wielded item cannot be dropped ("You cannot drop something
		# you are wearing."): take the first free item of the pack
		var drop_keys: Array = []
		for e in _prompt_data.get("entries", []):
			if str(e.get("key", "")) != "$":
				drop_keys.append(str(e.get("key", "")))
		if drop_keys.is_empty():
			for a in _prompt_data.get("answers", []):
				if str(a) != "$":
					drop_keys.append(str(a))
		for k in drop_keys:
			# the probe writes spaces as underscores: "(being_worn)", "(wielded)"
			var nm_low: String = nh_state.inv_name(str(k)).replace("_", " ").to_lower()
			if nm_low.find("being worn") < 0 and nm_low.find("wielded") < 0 and nm_low.find("in hand") < 0:
				drop_key = str(k)
				break
		if drop_key == "":
			hud.answer_pressed.emit("\u001b")
			await _frames(2)
	var drop_name: String = nh_state.inv_name(drop_key).replace("_", " ") if drop_key != "" else ""
	if drop_name.find(" (") >= 0:
		drop_name = drop_name.substr(0, drop_name.find(" ("))     # without "(weapon in hand)"
	var inv_before: int = nh_state.inventory.size()
	if drop_key == "":
		print("SELFTEST note: every pack item is worn or wielded; drop/pickup check skipped")
	else:
		hud.answer_pressed.emit(drop_key)
		if bool(_prompt_data.get("multi", false)):
			await _sleep(0.3)
			hud.answer_pressed.emit("\r")
		var drop_moves: int = nh_state.moves
		var dropped: bool = await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and nh_state.moves > drop_moves, 3000)
		await _st_clear_more()
		var pick_moves: int = nh_state.moves
		nh_send(",")
		# NetHack asks "Pick up what?" when more than one thing lies on the
		# square (a menu that ends with NetHack's own --More-- line at the end
		# of the page); with a single item ',' picks it up at once
		var pick_menu := ""
		var t_pick := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t_pick < 2500:
			await get_tree().process_frame
			if bool(_prompt_data.get("visible", false)):
				var pt := str(_prompt_data.get("title", ""))
				if pt.begins_with("Pick up") and not (_prompt_data.get("entries", []) as Array).is_empty():
					pick_menu = pt
					var keys_all := ""
					for e in _prompt_data.get("entries", []):
						if not bool(e.get("selected", false)):
							keys_all += str(e.get("key", ""))
					if keys_all != "":
						hud.answer_pressed.emit(keys_all)
						await _sleep(0.3)
					hud.answer_pressed.emit("\r")
					break
			if nh_state.moves > pick_moves and not bool(_prompt_data.get("visible", true)):
				break
		var picked: bool = await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and nh_state.moves > pick_moves, 4000)
		await _frames(2)
		var back_in_pack := false
		for it in nh_state.inventory:
			if str(it.name).replace("_", " ").find(drop_name) >= 0:
				back_in_pack = true
		var pick_line := ""
		for hline in hud.history:
			var hs := str(hline)
			if hs.length() > 5 and hs[1] == " " and hs.substr(2, 2) == "- " and hs.find(drop_name) >= 0:
				pick_line = hs
		var no_popup: bool = not bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")) != "Choose an entry"
		_st_check(fails, drop_open and dropped and drop_name != "", "drop prompt: the first free inventory item ('%s %s') is dropped and takes a turn" % [drop_key, drop_name])
		if not (picked and back_in_pack and nh_state.inventory.size() >= inv_before and no_popup):
			print("SELFTEST debug pickup: picked=", picked, " back=", back_in_pack, " inv=", nh_state.inventory.size(), "/", inv_before, " no_popup=", no_popup, " menu='", pick_menu, "' picked_moves=", nh_state.moves, " pick_moves=", pick_moves, " row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data, " cursor='", _cursor_mode, " probe_seq=", _probe_seq, " hist=", hud.history.slice(maxi(0, hud.history.size() - 5)), " term:\n", session.term.screen_text())
		_st_check(fails, picked and back_in_pack and nh_state.inventory.size() >= inv_before and no_popup, "picking up with ',' puts the item back in the pack; no popup opens (pickup menu: '%s')" % pick_menu)
		_st_check(fails, pick_line.begins_with(drop_key + " - ") or (pick_line.length() > 5 and pick_line[1] == " " and pick_line.substr(2, 2) == "- "), "NetHack's pickup message '%s' is a plain message line, not a menu" % (pick_line if pick_line != "" else "(missing)"))
	await _st_clear_more()

	# ---- VoxHack pet swap (real engine): at the game start the pet stands next
	# to the hero. Holding forward toward it walks the free body into the pet's
	# cell and sends the step; NetHack swaps the hero and the pet ("You swap
	# places with your little dog.")
	var pet_pick: Dictionary = {}
	var pet_dir := Vector2i.ZERO
	var pet_best := 1 << 30
	for pm2 in nh_state.seen_monsters():
		if not bool(pm2.tame):
			continue
		var pd2 := Vector2i(int(pm2.x), int(pm2.y)) - nh_state.hero
		# only a pet right next to the hero in a straight line: the free body
		# slides off sideways on a diagonal run beside a wall corner
		if absi(pd2.x) + absi(pd2.y) != 1:
			continue
		if not _walk_cell_ok(nh_state.hero, pd2):
			continue
		if absi(pd2.x) + absi(pd2.y) < pet_best:
			pet_best = absi(pd2.x) + absi(pd2.y)
			pet_pick = pm2
			pet_dir = pd2
	if not pet_pick.is_empty():
		var pet_from: Vector2i = nh_state.hero
		var pet_cell := Vector2i.ZERO
		var pet_moves0: int = nh_state.moves
		var pet_yaw0: float = player.yaw
		var swap_line := ""
		var pet_tries := 0
		# NetHack refuses the swap at random now and then (1 in 7: "You stop.
		# <pet> is in the way!", or "<pet> doesn't seem to move!"): the hero
		# then stays on its cell and a turn passes. The pet can step to another
		# cell on that turn, so the pet is looked up again for every try and
		# forward is held toward its current cell.
		for pet_try in 4:
			pet_tries = pet_try + 1
			swap_line = ""
			pet_from = nh_state.hero
			var pp_best := 1 << 30
			var pp_dir := Vector2i.ZERO
			var pp_cell := Vector2i.ZERO
			for pm3 in nh_state.seen_monsters():
				if not bool(pm3.tame):
					continue
				var pd3 := Vector2i(int(pm3.x), int(pm3.y)) - pet_from
				if absi(pd3.x) + absi(pd3.y) != 1:
					continue
				if not _walk_cell_ok(pet_from, pd3):
					continue
				if absi(pd3.x) + absi(pd3.y) < pp_best:
					pp_best = absi(pd3.x) + absi(pd3.y)
					pp_dir = pd3
					pp_cell = Vector2i(int(pm3.x), int(pm3.y))
			if pp_dir == Vector2i.ZERO:
				break
			pet_cell = pp_cell
			var hist0: int = hud.history.size()
			var pm0: int = nh_state.moves
			var tried_step := false
			var refused := false
			player.nh_place(pet_from, true)
			player.yaw = _dir_to_yaw(pp_dir)
			await _frames(2)
			test_walk_input = Vector2i(0, 1)
			var t0p := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t0p < 4000:
				await get_tree().process_frame
				if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
					hud.more_pressed.emit()
				var refused_msg := false
				for hi in range(hist0, hud.history.size()):
					var hs2 := str(hud.history[hi])
					if hs2.find("swap places") >= 0:
						swap_line = hs2
					elif hs2.find("is in the way") >= 0 or hs2.find("doesn't seem to move") >= 0:
						refused_msg = true
				# the free body leads the hero by up to one cell: let go as soon as
				# the body is in the pet's square (the step key is already sent), so
				# it never walks on into the next cell while the answer is pending
				if test_walk_input != Vector2i.ZERO and dungeon.cell_of(player.position) == pp_cell:
					test_walk_input = Vector2i.ZERO
					tried_step = true
				if nh_state.hero == pp_cell and swap_line != "":
					break
				if tried_step and (refused_msg or nh_state.moves > pm0) and not _walk_inflight and nh_state.hero == pet_from and dungeon.cell_of(player.position) == pet_from:
					refused = true
					break
			test_walk_input = Vector2i.ZERO
			if (nh_state.hero == pp_cell and swap_line != "") or not refused:
				break
			await _sleep(0.4)
			await _st_clear_more()
		await _sleep(0.3)
		player.yaw = pet_yaw0      # the camera faced the pet only for this walk
		var pet_done: bool = pet_cell != Vector2i.ZERO and nh_state.hero == pet_cell and nh_state.moves > pet_moves0 and swap_line != "" and dungeon.cell_of(player.position) == pet_cell
		if not pet_done:
			print("SELFTEST debug pet: tries=", pet_tries, " history=", hud.history.slice(maxi(0, hud.history.size() - 6)), " row0='", session.term.row_text(0).strip_edges(), "' pet_cell=", str(pet_cell), " terrain_pet='", nh_state.terrain_at(pet_cell), "' terrain_hero='", nh_state.terrain_at(pet_from), "'")
		await _st_clear_more()
		_st_check(fails, pet_done, "VoxHack: walking onto the pet's square swaps places with it (%s -> %s, '%s')" % [str(pet_from), str(pet_cell), swap_line.substr(0, 48)])
		if not pet_done:
			print("SELFTEST debug pet swap: from=", pet_from, " hero=", nh_state.hero, " pet_cell=", pet_cell, " dir=", pet_dir, " moves=", nh_state.moves, " pet_moves0=", pet_moves0, " body_cell=", dungeon.cell_of(player.position), " prompt=", _prompt_data)
			print(session.term.screen_text())
	else:
		print("SELFTEST note: no tame pet next to the hero; VoxHack pet-swap walk check skipped")
	st = nh_state

	# ---- movement modes: VoxHack is the default (no dots, no highlight, pad
	# hidden for touch joystick, time stands still completely while idle)
	_st_check(fails, not turn_based and not dungeon.squares_root.visible and dungeon.highlight_cell() == Vector2i(-999, -999), "VoxHack mode starts with no centre dots and no aim highlight")
	_st_check(fails, hud.mode_button.text.find("VoxHack") >= 0 and hud.status_label.text.find("VoxHack") < 0, "HUD shows the VoxHack mode on the Mode button (the status box holds only NetHack's stats)")
	_st_check(fails, not hud.pad.visible, "VoxHack: the 8-way pad is hidden (touch drags the joystick instead)")
	# start messages are kept in full in the message history (not cut off)
	var hist_ok := false
	for hline in hud.history:
		var hs := str(hline)
		if hs.find("welcome to NetHack") >= 0 or hs.find("Book of") >= 0:
			hist_ok = true
	_st_check(fails, hud.history.size() >= 3 and hist_ok, "message history keeps the start messages in full (%d entries)" % hud.history.size())
	var hist_n: int = hud.history.size()   # a message may arrive while the list opens
	hud.open_history()
	await _frames(2)
	_st_check(fails, hud.history_open and hud.history_overlay.visible and hud.history_list.get_child_count() >= hist_n, "the full message history opens as a scrollable list")
	hud.close_history()
	await _frames(1)
	_st_check(fails, not hud.history_open and not hud.history_overlay.visible, "the message history closes again")
	# minimap zoom (buttons / wheel / pinch): same footprint, bigger cells
	var mini_px0: float = hud.minimap.cell_px
	var mini_size0: Vector2 = hud.minimap.map_size
	hud.zoom_minimap(1)
	await _frames(3)
	_st_check(fails, hud.minimap.zoom > 1.4 and hud.minimap.cell_px > mini_px0 * 1.3 and hud.minimap_zoom_label.text == "x1.5" and absf(hud.minimap.map_size.x - mini_size0.x) < 8.0, "minimap zoom: + zooms in (%s, cell %.1f -> %.1f px) and keeps its footprint" % [hud.minimap_zoom_label.text, mini_px0, hud.minimap.cell_px])
	hud.zoom_minimap(1)
	hud.zoom_minimap(1)
	await _frames(3)
	_st_check(fails, absf(hud.minimap.zoom - 2.5) < 0.01, "minimap zoom stops at the closest level (x2.5)")
	hud.zoom_minimap(-1)
	hud.zoom_minimap(-1)
	hud.zoom_minimap(-1)
	await _frames(3)
	_st_check(fails, absf(hud.minimap.zoom - 1.0) < 0.01 and absf(hud.minimap.cell_px - mini_px0) < 0.01, "minimap zoom: − returns to the normal view")
	# time stands still completely while the hero stands still
	var moves_idle0 := nh_state.moves
	var hero_idle0 := nh_state.hero
	await _sleep(2.6)
	await _frames(3)
	_st_check(fails, nh_state.moves == moves_idle0 and nh_state.hero == hero_idle0, "VoxHack: time stands still while the hero stands still (NetHack turn stays %d, hero stays %s)" % [nh_state.moves, str(nh_state.hero)])
	var facing_ok := true
	for m in monsters:
		if is_instance_valid(m) and m.alive and m.player_pos.distance_to(player.position) > 0.05:
			facing_ok = false
	_st_check(fails, facing_ok, "monster models track the player position for facing (%d models)" % alive_count)
	# switch to turn-based for the deterministic step tests below
	toggle_move_mode()
	await _frames(3)
	_st_check(fails, turn_based and dungeon.squares_root.visible and dungeon.highlight_cell() == player.aim_cell() and hud.mode_button.text.find("Turn-based") >= 0 and hud.pad.visible, "Mode switch: turn-based shows centre dots, the 8-way pad and highlights the aimed square; Mode button relabels")

	# ---- models: all WeAreHack species, item models, props on the floor
	var pet_def: Dictionary = SpeciesData.SPECIES.get("little dog", {})
	_st_check(fails, not pet_def.is_empty() and ResourceLoader.exists("res://assets/models/" + str(pet_def.get("file", ""))), "little dog model is registered and present (%s)" % str(pet_def.get("file", "")))
	var glb_count := 0
	for f in DirAccess.get_files_at("res://assets/models"):
		# count the .import files: an exported build ships the same .glb.import
		# entries (with the imported scene packed under .godot/imported/), not
		# the raw .glb files
		if f.ends_with(".glb.import"):
			glb_count += 1
	_st_check(fails, glb_count >= 400, "all WeAreHack monster models present (%d GLB models)" % glb_count)
	var species_ok := true
	var species_files := {}
	for sp_key in SpeciesData.SPECIES.keys():
		var sp: Dictionary = SpeciesData.SPECIES[sp_key]
		var sp_file := str(sp.get("file", ""))
		species_files[sp_file] = true
		if sp_file == "" or not ResourceLoader.exists("res://assets/models/" + sp_file):
			species_ok = false
	_st_check(fails, species_ok and SpeciesData.SPECIES.size() >= 399 and species_files.size() >= 388, "SpeciesData maps every NetHack species to a real model (%d species, %d files)" % [SpeciesData.SPECIES.size(), species_files.size()])
	# NetHack's unique monsters carry a capital first letter in monst.c ("Angel",
	# "Archon", "Aleax", "Death", "Orcus", ...) and the probe sends mname as it
	# is: the species lookup folds the name, so they get their real WeAreHack
	# model instead of the fallback capsule (the "floating blobs" for angels,
	# archons and the other 60 capitalised uniques)
	var cap_ok := true
	for cap_nm in ["Angel", "Archon", "Aleax", "Death", "Famine", "Pestilence", "Orcus", "Demogorgon",
			"Asmodeus", "Wizard of Yendor", "Mordor orc", "King Arthur", "Medusa", "Vlad the Impaler",
			"Keystone Kop", "Nazgul", "Croesus", "Charon", "Arch Priest", "Goblin King"]:
		var cap_def: Dictionary = species_def_for_probe(cap_nm.replace(" ", "_"), "A")
		var cap_file := str(cap_def.get("file", ""))
		if cap_file == "" or not ResourceLoader.exists("res://assets/models/" + cap_file):
			cap_ok = false
			print("SELFTEST debug species lookup: ", cap_nm, " -> ", cap_def)
	var arch_def: Dictionary = species_def_for_probe("Archon", "A")
	var ange_def: Dictionary = species_def_for_probe("Angel", "A")
	var ki_def: Dictionary = species_def_for_probe("ki-rin", "A")
	_st_check(fails, cap_ok and str(arch_def.get("file", "")) == "NH_A_Archon.glb" and str(ange_def.get("file", "")) == "NH_A_Engel.glb" \
			and str(SpeciesData.SPECIES.get("angel", {}).get("file", "")) == str(ange_def.get("file", "")) and str(ki_def.get("file", "")) == "NH_A_KiRin.glb", \
			"NetHack's capitalised unique monsters find their real models (probe 'Archon' -> %s, 'Angel' -> %s, 'ki-rin' -> %s; Death, Orcus, Wizard of Yendor, King Arthur and the other uniques too)" % [str(arch_def.get("file", "")), str(ange_def.get("file", "")), str(ki_def.get("file", ""))])
	var were_h: Dictionary = species_def_for_probe("werewolf", "@")
	var were_a: Dictionary = species_def_for_probe("werewolf", "d")
	var were_rat: Dictionary = species_def_for_probe("wererat", "@")
	_st_check(fails, str(were_h.get("file", "")) == "NH_At_Werwolf.glb" and (were_h.get("tilt", []) as Array).size() == 3 \
			and absf(float(were_h.get("height", 0.0)) - float(SpeciesData.SIZE_HEIGHT["medium"])) < 0.001 \
			and str(were_a.get("file", "")) != str(were_h.get("file", "")) and str(were_a.get("file", "")) != "" and str(were_rat.get("file", "")) == "NH_At_Werratte.glb", \
			"human-form werecreatures (probe letter '@') use the humanoid models: werewolf '@' -> %s, wererat '@' -> %s, animal-form werewolf -> %s" % [str(were_h.get("file", "")), str(were_rat.get("file", "")), str(were_a.get("file", ""))])
	# NetHack's monster size classes decide the model heights: every species has
	# its class from monst.c (tiny < 2 ft, small 2-4 ft, medium/human 4-7 ft,
	# large 7-12 ft, huge 12-25 ft, gigantic off the scale) and the height of
	# that class, so all monsters are to scale with each other and the 1.8 m
	# hero (Archon 2.70 m, Angel 1.80 m, gnome 0.95 m, red dragon 3.45 m).
	var size_tbl_ok := true
	var size_counts := {}
	var height_min := 99.0
	var height_max := 0.0
	for sp_key2 in SpeciesData.SPECIES.keys():
		var sp2: Dictionary = SpeciesData.SPECIES[sp_key2]
		var szk := str(sp2.get("size", ""))
		var sph := float(sp2.get("height", 0.0))
		if not SpeciesData.SIZE_HEIGHT.has(szk) or sph < 0.349 or sph > 3.001:
			size_tbl_ok = false
			print("SELFTEST debug species height: ", sp_key2, " ", sp2)
		height_min = minf(height_min, sph)
		height_max = maxf(height_max, sph)
		size_counts[szk] = int(size_counts.get(szk, 0)) + 1
	# heights are WeAreHack's curated sizes, not one value per NetHack size class
	var sz_probe: Array = [["newt", ":"], ["killer bee", "a"], ["gnome", "G"], ["goblin", "o"], ["kobold", "k"],
		["hobgoblin", "h"], ["Angel", "A"], ["Wizard of Yendor", "@"], ["Archon", "A"], ["ki-rin", "A"],
		["knight", "@"], ["werewolf", "d"], ["storm giant", "H"], ["Orcus", "&", ""], ["red dragon", "D"], ["long worm tail", "w"]]
	var sz_expect: Array = [[0.40], [0.80], [1.50], [1.30], [1.20], [1.60], [1.80], [1.80], [2.60], [2.60],
		[2.40], [1.00], [3.00], [3.00], [3.00], [2.00]]
	var sz_probe_ok := true
	var sz_seen: Array = []
	for i in sz_probe.size():
		var sd: Dictionary = species_def_for_probe(str(sz_probe[i][0]), str(sz_probe[i][1]))
		sz_seen.append("%s %.2f m" % [str(sz_probe[i][0]), float(sd.get("height", 0.0))])
		if absf(float(sd.get("height", 0.0)) - float(sz_expect[i][0])) > 0.001:
			sz_probe_ok = false
	var were_human_ok := true
	for wname in SpeciesData.WERECREATURE_HUMAN.keys():
		if absf(float(SpeciesData.WERECREATURE_HUMAN[wname].get("height", 0.0)) - 1.80) > 0.001:
			were_human_ok = false
	_st_check(fails, size_tbl_ok and sz_probe_ok and were_human_ok and absf(height_min - 0.35) < 0.011 and absf(height_max - 3.00) < 0.011 and int(size_counts.get("tiny", 0)) > 0 and int(size_counts.get("gigantic", 0)) > 0, "monster models use WeAreHack's curated sizes (GROESSE_PETER > NH_ROGUE_GROESSE > MONSTER_GROESSE > list size capped at 3.0 m, minimum 0.8 m): heights %.2f..%.2f m, baby crocodile 0.35, newt 0.40, killer bee 0.80, goblin 1.30, gnome 1.50, kobold 1.20, hobgoblin 1.60, Angel 1.80, knight 2.40, Archon / ki-rin 2.60, red dragon / storm giant / Orcus 3.00 m, long worm tail 2.00 m, human-form werecreatures 1.80 m; NetHack size classes %s, %s" % [height_min, height_max, str(size_counts), ", ".join(PackedStringArray(sz_seen))])
	_st_check(fails, str(SpeciesData.SPECIES.get("knight", {}).get("file", "")) == "NH_At_Ritter.glb" and not SpeciesData.SPECIES.get("jackal", {}).is_empty() and not SpeciesData.SPECIES.get("little dog", {}).is_empty(), "jackal, little dog and knight (hero) are in SpeciesData")
	var avatar_meshes := _count_meshes(player.avatar) if player.avatar != null else 0
	_st_check(fails, avatar_meshes > 0, "hero avatar is the WeAreHack knight model (%d meshes)" % avatar_meshes)
	var avatar_body_ok: bool = player.avatar_idle != null and player.avatar_idle.get_child_count() > 0 and absf((player.avatar_idle.get_child(0) as Node3D).scale.x - Player.AVATAR_BODY_SCALE) < 0.001
	_st_check(fails, avatar_body_ok, "hero avatar body is scaled to 1.8 m up to the helmet (x%.3f), so the 1.68 m first-person eye height sits inside the head" % Player.AVATAR_BODY_SCALE)
	var item_samples: Array = [["\u0029", "long sword"], ["\u0029", "dagger"], ["\u005b", "leather armor"], ["\u005b", "small shield"], ["\u005b", "helm of brilliance"], ["%", "food ration"], ["!", "potion of healing"], ["?", "scroll of identify"], ["/", "wand of striking"], ["*", "ruby"], ["=", "ring of protection"], ["\u0022", "amulet of ESP"], ["$", "gold piece"], ["(", "sack"], ["`", "boulder"], ["_", "green slime"]]
	var item_ok := 0
	for smp in item_samples:
		var node := ItemModels.make(str(smp[0]), str(smp[1]))
		if node != null and node.get_child_count() > 0 and _count_meshes(node) > 0:
			item_ok += 1
		if node != null:
			node.free()
	_st_check(fails, item_ok == item_samples.size(), "item models build for every item class (%d/%d)" % [item_ok, item_samples.size()])
	# real item sizes: big things are big and everything rests on the floor (y = 0)
	var big_items_ok := true
	for big_smp in [["`", "boulder", 1.55, 1.95], ["(", "chest", 1.0, 1.3], ["(", "large box", 0.9, 1.2], ["`", "statue", 1.5, 1.95]]:
		var big_node := ItemModels.make(str(big_smp[0]), str(big_smp[1]))
		var big_box := ModelUtil.combined_aabb(big_node)
		var big_sz: float = maxf(big_box.size.x, maxf(big_box.size.y, big_box.size.z))
		if big_sz < float(big_smp[2]) or big_sz > float(big_smp[3]) or absf(big_box.position.y) > 0.03:
			big_items_ok = false
			print("SELFTEST debug big item: ", big_smp[1], " size=", big_sz, " min_y=", big_box.position.y)
		big_node.free()
	_st_check(fails, big_items_ok, "big items are big and rest on the floor (boulder ~1.75 m, chest ~1.15 m, large box ~1.05 m, statue ~1.75 m, lowest point y = 0)")
	var small_items_ok := true
	for small_smp in [["=", "ring of protection", 0.16, 0.30], ["!", "potion of healing", 0.28, 0.46], [")", "long sword", 1.1, 1.5], ["(", "sack", 0.45, 0.75],
			["\"", "circular amulet", 0.16, 0.32], ["/", "long wand", 0.42, 0.72], ["?", "scroll labeled ZELGO MER", 0.32, 0.56],
			["*", "white gem", 0.14, 0.28], ["*", "gray stone", 0.16, 0.3], ["(", "towel", 0.3, 0.52]]:
		var small_node := ItemModels.make(str(small_smp[0]), str(small_smp[1]))
		var small_box := ModelUtil.combined_aabb(small_node)
		var small_sz: float = maxf(small_box.size.x, maxf(small_box.size.y, small_box.size.z))
		if small_sz < float(small_smp[2]) or small_sz > float(small_smp[3]) or absf(small_box.position.y) > 0.03:
			small_items_ok = false
			print("SELFTEST debug small item: ", small_smp[1], " size=", small_sz, " min_y=", small_box.position.y)
		small_node.free()
	_st_check(fails, small_items_ok, "small floor items are enlarged enough to see from a few cells away (ring ~0.22 m, potion ~0.38 m, long sword ~1.3 m, sack ~0.62 m, amulet ~0.24 m, long wand ~0.64 m, scroll ~0.46 m, gem ~0.20 m, gray stone ~0.22 m, towel ~0.42 m) and rest on the floor")
	# weapons and projectiles: every NetHack weapon gets an explicit model; a
	# single dart is a dart (never a sword, never a bundle of arrows), a single
	# arrow is an arrow, and floor-stack plurals and unknown-weapon descriptions
	# resolve to the same model as the singular type.
	var wpn_ok := true
	var wpn_no_fallback := true
	var wpn_notes: Array = []
	var wpn_keys: Dictionary = {}
	for wn in ItemModels.NETHACK_WEAPONS:
		var wname := str(wn)
		var wkey: String = ItemModels.weapon_key(wname)
		if wkey == "" or not ItemModels.WEAPON_MODELS.has(wkey):
			wpn_ok = false
			wpn_notes.append("no key: " + wname)
			continue
		var wnode := ItemModels.make(")", wname, "")
		var winfo: Dictionary = ItemModels.model_info(wnode)
		if int(winfo.meshes) < 1 or int(winfo.verts) < 8 or absf((winfo.aabb as AABB).position.y) > 0.04:
			wpn_ok = false
			wpn_notes.append("bad mesh: " + wname)
		if str(ItemModels.WEAPON_MODELS[wkey]) == "" and int(winfo.meshes) < 4:
			wpn_no_fallback = false
			wpn_notes.append("procedural but simple: " + wname)
		wpn_keys[wkey] = true
		wnode.free()
	_st_check(fails, ItemModels.NETHACK_WEAPONS.size() == 67 and ItemModels.referenced_files().has("sword_1handed.gltf") and wpn_keys.size() == ItemModels.NETHACK_WEAPONS.size() and wpn_ok and wpn_no_fallback, "all %d NetHack weapons, projectiles and weapon-tools (58 + 6 + 3) resolve to an explicit model and rest on the floor (no sword fallback, no unknown weapon) %s" % [ItemModels.NETHACK_WEAPONS.size(), str(wpn_notes)])
	var dart_sig := ""
	var arrow_sig := ""
	var sword_sig := ""
	var bundle_sig := ""
	var wpn_checks_ok := true
	var dart_node := ItemModels.make(")", "dart", "")
	var dart_info: Dictionary = ItemModels.model_info(dart_node)
	var dart_box: AABB = dart_info.aabb
	var dart_dim: float = maxf(dart_box.size.x, maxf(dart_box.size.y, dart_box.size.z))
	dart_sig = "%d/%d/%s/%.2f" % [int(dart_info.meshes), int(dart_info.verts), str(dart_info.cols), dart_dim]
	dart_node.free()
	for wspec in [["arrow", "arrow"], ["long sword", "sword"], ["bow", ""]]:
		var wl := str(wspec[0])
		var tag := str(wspec[1])
		if tag == "":
			continue
		var wn2 := ItemModels.make(")", wl, "")
		var wi2: Dictionary = ItemModels.model_info(wn2)
		var wb2: AABB = wi2.aabb
		var wsig := "%d/%d/%s/%.2f" % [int(wi2.meshes), int(wi2.verts), str(wi2.cols), maxf(wb2.size.x, maxf(wb2.size.y, wb2.size.z))]
		if tag == "arrow":
			arrow_sig = wsig
		else:
			sword_sig = wsig
		wn2.free()
	# the old arrow bundle model, loaded directly: the dart must not look like it
	var bundle_node: Node3D = ItemModels._from_scene("arrow_bundle.gltf", 0.85)
	if bundle_node != null:
		var bi: Dictionary = ItemModels.model_info(bundle_node)
		var bb: AABB = bi.aabb
		bundle_sig = "%d/%d/%s/%.2f" % [int(bi.meshes), int(bi.verts), str(bi.cols), maxf(bb.size.x, maxf(bb.size.y, bb.size.z))]
		bundle_node.free()
	if bundle_sig == "" or dart_sig == arrow_sig or dart_sig == sword_sig or dart_sig == bundle_sig or arrow_sig == sword_sig or dart_dim < 0.45 or dart_dim > 0.65:
		wpn_checks_ok = false
	if (ItemModels.WEAPON_MODELS.values() as Array).has("arrow_bundle.gltf") or not (ItemModels.REPLACED_MODELS as Array).has("arrow_bundle.gltf"):
		wpn_checks_ok = false
	_st_check(fails, wpn_checks_ok, "a dart is a single dart: 0.55 m long, its own slim shaft/point/flights model, not a sword (1.30 m), not the old arrow bundle model and not the arrow model (0.85 m); arrow_bundle.gltf is a listed replaced spare %s vs arrow %s vs sword %s vs bundle %s" % [dart_sig, arrow_sig, sword_sig, bundle_sig])
	# plurals (floor stacks) and unidentified descriptions map to the real weapon
	var wpn_alias_ok := true
	var wpn_alias_notes: Array = []
	for wt in [["darts", "", "dart"], ["arrows", "", "arrow"], ["worm teeth", "", "worm tooth"], ["bolts", "", "crossbow bolt"], ["short swords", "", "short sword"], ["battle-axes", "", "battle-axe"], ["rubber hoses", "", "rubber hose"], ["throwing star", "", "shuriken"], ["bamboo arrow", "", "ya"], ["runed broadsword", "", "broadsword"], ["double-headed axe", "", "battle-axe"], ["broad pick", "", "dwarvish mattock"], ["vulgar polearm", "", "partisan"], ["thonged club", "", "aklys"], ["iron hook", "", "grappling hook"], ["a cursed rusty long sword", "", "long sword"], ["mystery stick", "", ""]]:
		var wk2: String = ItemModels.weapon_key(str(wt[0]), str(wt[1]))
		if wk2 != str(wt[2]):
			wpn_alias_ok = false
			wpn_alias_notes.append("%s -> '%s' (want '%s')" % [str(wt[0]), wk2, str(wt[2])])
	_st_check(fails, wpn_alias_ok, "weapon plurals and NetHack appearance descriptions resolve to the real weapon type (darts, arrows, worm teeth, bolts, short swords, battle-axes, rubber hoses, throwing star, bamboo arrow, runed broadsword, double-headed axe, broad pick, vulgar polearm, thonged club, iron hook; an unknown name has no key) %s" % str(wpn_alias_notes))
	var dart_plural := ItemModels.make(")", "darts", "")
	var dart_plural_info: Dictionary = ItemModels.model_info(dart_plural)
	var dart_plural_box: AABB = dart_plural_info.aabb
	var dart_plural_sig := "%d/%d/%s/%.2f" % [int(dart_plural_info.meshes), int(dart_plural_info.verts), str(dart_plural_info.cols), maxf(dart_plural_box.size.x, maxf(dart_plural_box.size.y, dart_plural_box.size.z))]
	dart_plural.free()
	_st_check(fails, dart_plural_sig == dart_sig, "a floor stack of darts ('darts', the singular name from the probe) shows the same single-dart model as 'dart' (%s)" % dart_plural_sig)
	# appearance models: built from what the player sees (name / descr / colour),
	# so look-alikes share one look and identification is never spoiled
	var app_ok := true
	var app_notes: Array = []
	# white potion is white, ruby potion is red, black potion is black; an
	# identified potion keeps the look of its description
	var pw := ItemModels.make("!", "white potion", "white", "f")
	var pw_known := ItemModels.make("!", "potion of acid", "white", "f")
	var pr := ItemModels.make("!", "ruby potion", "ruby", "1")
	var pb := ItemModels.make("!", "black potion", "black", "0")
	var iw: Dictionary = ItemModels.model_info(pw)
	var iwk: Dictionary = ItemModels.model_info(pw_known)
	var ir: Dictionary = ItemModels.model_info(pr)
	var i_pb: Dictionary = ItemModels.model_info(pb)
	var white_s := "%.2f,%.2f,%.2f,1.00" % [DungeonMapView.nh_color("f").r, DungeonMapView.nh_color("f").g, DungeonMapView.nh_color("f").b]
	if not (iw.cols as Array).has(white_s) or iw.cols != iwk.cols or iw.meshes != iwk.meshes:
		app_ok = false
		app_notes.append("white potion %s vs identified %s" % [str(iw.cols), str(iwk.cols)])
	if ir.cols == iw.cols or i_pb.cols == iw.cols or ir.cols == i_pb.cols:
		app_ok = false
		app_notes.append("ruby/black/white potions share a colour")
	# worthless glass looks exactly like a real gem of the same colour
	var gw := ItemModels.make("*", "white gem", "white", "f")
	var gw_d := ItemModels.make("*", "diamond", "white", "f")
	var gw_w = ItemModels.make("*", "worthless piece of white glass", "white", "f")
	var gw_r := ItemModels.make("*", "red gem", "red", "1")
	if ItemModels.model_info(gw).cols != ItemModels.model_info(gw_d).cols or ItemModels.model_info(gw).cols != ItemModels.model_info(gw_w).cols or ItemModels.model_info(gw).cols == ItemModels.model_info(gw_r).cols:
		app_ok = false
		app_notes.append("gems/glass colours differ")
	var gst := ItemModels.make("*", "gray stone", "gray", "7")
	if ItemModels.model_info(gst).cols == ItemModels.model_info(gw).cols or ItemModels.model_info(gst).meshes != 1:
		app_ok = false
		app_notes.append("gray stone looks like a cut gem")
	# all bags look the same (identified or not)
	var b1 := ItemModels.make("(", "bag", "bag", "3")
	var b2 := ItemModels.make("(", "bag of holding", "bag", "3")
	var b3 := ItemModels.make("(", "sack", "bag", "3")
	if ItemModels.model_info(b1).cols != ItemModels.model_info(b2).cols or ItemModels.model_info(b1).cols != ItemModels.model_info(b3).cols or ItemModels.model_info(b1).meshes != ItemModels.model_info(b3).meshes:
		app_ok = false
		app_notes.append("bags differ")
	# towel is a flat folded cloth, not a key; key is tall and narrow
	var tw := ItemModels.make("(", "towel", "", "5")
	var tw_info: Dictionary = ItemModels.model_info(tw)
	var ky := ItemModels.make("(", "skeleton key", "key", "6")
	var ky_info: Dictionary = ItemModels.model_info(ky)
	var tw_aabb: AABB = tw_info.aabb
	var ky_aabb: AABB = ky_info.aabb
	if not (tw_aabb.size.y < tw_aabb.size.x * 0.65 and tw_aabb.size.z > tw_aabb.size.y * 1.1 and ky_aabb.size.y > ky_aabb.size.z * 2.0):
		app_ok = false
		app_notes.append("towel %s key %s" % [str(tw_aabb.size), str(ky_aabb.size)])
	# wand: colour and shape word come from the wand's description
	var w_oak := ItemModels.make("/", "oak wand", "oak", "3")
	var w_ice := ItemModels.make("/", "crystal wand", "crystal", "e")
	var w_short := ItemModels.make("/", "short wand", "short", "6")
	var w_long := ItemModels.make("/", "long wand", "long", "6")
	if ItemModels.model_info(w_oak).cols == ItemModels.model_info(w_ice).cols:
		app_ok = false
		app_notes.append("wand colours equal")
	if (ItemModels.model_info(w_long).aabb as AABB).size.z <= (ItemModels.model_info(w_short).aabb as AABB).size.z * 1.2:
		app_ok = false
		app_notes.append("long wand not longer than short wand")
	# amulet shapes follow the description; ring band/gem follow the stone word
	var a_circ := ItemModels.make("\"", "circular amulet", "circular", "6")
	var a_hex := ItemModels.make("\"", "hexagonal amulet", "hexagonal", "6")
	var a_pyr := ItemModels.make("\"", "pyramidal amulet", "pyramidal", "6")
	var ac_v: int = int(ItemModels.model_info(a_circ).verts)
	var ah_v: int = int(ItemModels.model_info(a_hex).verts)
	var ap_v: int = int(ItemModels.model_info(a_pyr).verts)
	if ItemModels.model_info(a_circ).meshes != 2 or ItemModels.model_info(a_hex).meshes != 2 or ItemModels.model_info(a_pyr).meshes != 2 or ac_v == ah_v or ac_v == ap_v or ah_v == ap_v:
		app_ok = false
		app_notes.append("amulet shapes equal (%d/%d/%d verts)" % [ac_v, ah_v, ap_v])
	var r_gold := ItemModels.make("=", "gold ring", "gold", "b")
	var r_silv := ItemModels.make("=", "silver ring", "silver", "7")
	if ItemModels.model_info(r_gold).cols == ItemModels.model_info(r_silv).cols:
		app_ok = false
		app_notes.append("gold/silver rings equal")
	# scrolls: same label = same ribbon colour
	var s1 := ItemModels.make("?", "scroll labeled ZELGO MER", "ZELGO MER", "f")
	var s2 := ItemModels.make("?", "scroll of identify", "ZELGO MER", "f")
	if ItemModels.model_info(s1).cols != ItemModels.model_info(s2).cols:
		app_ok = false
		app_notes.append("same scroll label differs")
	# comestibles: every food is its own model; the slime mold is not the corpse
	var food_names: Array = ["corpse", "slime mold", "tripe ration", "egg", "meatball", "meat stick", "apple", "orange", "pear", "melon",
		"banana", "carrot", "clove of garlic", "strawberry", "cream pie", "candy bar", "fortune cookie", "pancake", "lembas wafer",
		"cram ration", "food ration", "K-ration", "C-ration", "tin", "tin of spinach"]
	var food_sigs: Dictionary = {}
	var food_nodes: Array = []
	var food_ok := true
	for fn in food_names:
		var fnode := ItemModels.make("%", fn, "", "3")
		var finfo: Dictionary = ItemModels.model_info(fnode)
		var fsig: String = "%d/%d/%s" % [int(finfo.meshes), int(finfo.verts), str(finfo.cols)]
		if int(finfo.meshes) < 1 or int(finfo.verts) < 8:
			food_ok = false
			app_notes.append("food '%s' has no mesh" % fn)
		if fn != "tin of spinach" and food_sigs.has(fsig):
			food_ok = false
			app_notes.append("food '%s' looks like '%s'" % [fn, str(food_sigs[fsig])])
		food_sigs[fsig] = fn
		food_nodes.append(fnode)
	var sm_info: Dictionary = ItemModels.model_info(food_nodes[1])
	var co_info: Dictionary = ItemModels.model_info(food_nodes[0])
	if str(sm_info.cols) == str(co_info.cols) or str(sm_info.verts) == str(co_info.verts):
		food_ok = false
		app_notes.append("slime mold = corpse")
	if absf((sm_info.aabb as AABB).position.y) > 0.03 or absf((co_info.aabb as AABB).position.y) > 0.03:
		food_ok = false
		app_notes.append("food not on the floor")
	_st_check(fails, food_ok, "every comestible has its own model: the slime mold is not the corpse, and all %d foods look different %s" % [food_names.size(), str(app_notes)])
	# built (procedural) models carry a surface texture: no flat single-colour filler
	var tex_ok := true
	for tn in [["%", "slime mold"], ["%", "corpse"], ["%", "food ration"], ["`", "boulder"], ["(", "towel"], ["/", "long wand"], ["!", "white potion"]]:
		var tnode := ItemModels.make(str(tn[0]), str(tn[1]))
		var tinfo: Dictionary = ItemModels.model_info(tnode)
		if int(tinfo.get("tex", 0)) < 1:
			tex_ok = false
			app_notes.append("no texture on " + str(tn[1]))
		tnode.free()
	_st_check(fails, tex_ok, "procedural item models use textured, detailed materials (slime mold, corpse, food ration, boulder, towel, wand, potion) %s" % str(app_notes))
	for fn2 in food_nodes:
		(fn2 as Node).free()
	for n in [pw, pw_known, pr, pb, gw, gw_d, gw_w, gw_r, gst, b1, b2, b3, tw, ky, w_oak, w_ice, w_short, w_long, a_circ, a_hex, a_pyr, r_gold, r_silv, s1, s2]:
		(n as Node).free()
	_st_check(fails, app_ok, "item models follow the NetHack appearance (white potion is white, look-alikes match, worthless glass = real gem, all bags alike, towel is cloth not a key, wand/ring/amulet/scroll by description) %s" % str(app_notes))
	var floating_props := 0
	for prop_key in _items.keys():
		var prop_node: Node = _items[prop_key]
		if not is_instance_valid(prop_node):
			continue
		var prop_box := ModelUtil.combined_aabb(prop_node)
		if absf(prop_box.position.y) > 0.04 or (prop_node as Node3D).position.y != 0.0:
			floating_props += 1
	_st_check(fails, floating_props == 0, "floor item props stand on the floor, none floats (%d props, %d floating)" % [_items.size(), floating_props])
	var seen_items := 0
	for it in st.items:
		if bool(it.seen) and dungeon.type_at(Vector2i(int(it.x), int(it.y))) != Dungeon.T.ROCK:
			seen_items += 1
	_st_check(fails, seen_items == 0 or _items.size() > 0, "seen floor items have 3D props (%d props, %d seen probe items)" % [_items.size(), seen_items])

	# ---- lighting: every lit area is covered evenly by ceiling fill lights
	var fill_cells: Array[Vector2i] = []
	for t in dungeon.torches:
		if int(t.pulse) == 2:
			fill_cells.append(dungeon.cell_of((t.light as OmniLight3D).position))
	var uncovered_lit := 0
	for c in dungeon.cells:
		if not dungeon._lit_cells.has(c):
			continue
		var near := false
		for fc in fill_cells:
			if absi(fc.x - c.x) + absi(fc.y - c.y) <= 4:
				near = true
				break
		if not near:
			uncovered_lit += 1
	# only explored cells are built: a hero who starts in a dark room sees a few
	# cells while the lit rooms of the level are still unexplored
	var lit_built := 0
	for c in dungeon.cells:
		if dungeon._lit_cells.has(c):
			lit_built += 1
	_st_check(fails, (lit_built == 0 and fill_cells.size() == 0) or (lit_built > 0 and fill_cells.size() > 0 and uncovered_lit == 0), "lit explored cells are covered by ceiling fill lights, dark cells get none (%d fill lights, %d explored lit cells of %d lit, %d uncovered)" % [fill_cells.size(), lit_built, dungeon._lit_cells.size(), uncovered_lit])
	var fill_bright := true
	for t in dungeon.torches:
		if int(t.pulse) == 2:
			var fl := t.light as OmniLight3D
			# light_energy breathes with the torch animation: check the set brightness
			if float(t.base) < 3.0 or fl.omni_range < 17.0:
				fill_bright = false
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	var lantern_ok: bool = player.lantern != null and player.lantern.light_energy >= 1.8 and player.lantern.omni_range >= 11.0
	_st_check(fails, fill_bright and we != null and we.environment.ambient_light_energy >= 0.8 and lantern_ok, "lit rooms are bright: fill lights energy 3.1 / range 17 m, ambient %.2f, lantern energy %.2f / range %.1f m" % [we.environment.ambient_light_energy if we != null else 0.0, player.lantern.light_energy if player.lantern != null else 0.0, player.lantern.omni_range if player.lantern != null else 0.0])

	# ---- doors: hinged across the passage, doorway '+' has no leaf, in-place sync
	var door_info_ok := true
	var door_sync_ok := true
	var door_tested := false
	for c in dungeon.doors.keys():
		var cell: Vector2i = c
		var dch := st.terrain_at(cell)
		var d: Door = dungeon.doors[cell]
		var along_x: bool = dungeon.type_at(cell + Vector2i(1, 0)) != Dungeon.T.ROCK or dungeon.type_at(cell + Vector2i(-1, 0)) != Dungeon.T.ROCK
		if dungeon.type_at(cell + Vector2i(0, 1)) != Dungeon.T.ROCK or dungeon.type_at(cell + Vector2i(0, -1)) != Dungeon.T.ROCK:
			if dungeon.type_at(cell + Vector2i(1, 0)) == Dungeon.T.ROCK and dungeon.type_at(cell + Vector2i(-1, 0)) == Dungeon.T.ROCK:
				along_x = false
		var want_rot := 0.0 if along_x else PI * 0.5
		if absf(d.rotation.y - want_rot) > 0.01 or bool(d.get("_doorway")) != (dch == "+") or d.is_open != (dch != "D"):
			door_info_ok = false
		if not door_tested and dch == "D":
			door_tested = true
			var rows2 := PackedStringArray(st.rows)
			rows2[cell.y] = rows2[cell.y].substr(0, cell.x) + "o" + rows2[cell.y].substr(cell.x + 1)
			dungeon.sync_door_states(rows2)
			if not (d.is_open and bool(dungeon.cells[cell].open)):
				door_sync_ok = false
			rows2[cell.y] = rows2[cell.y].substr(0, cell.x) + "D" + rows2[cell.y].substr(cell.x + 1)
			dungeon.sync_door_states(rows2)
			if d.is_open or bool(dungeon.cells[cell].open):
				door_sync_ok = false
	if not dungeon.doors.is_empty():
		_st_check(fails, door_info_ok, "doors: hinged across the passage, doorway '+' has no leaf, closed 'D' has one (%d doors)" % dungeon.doors.size())
		if door_tested:
			_st_check(fails, door_sync_ok, "door open / close syncs in place without rebuilding the level")
		else:
			print("SELFTEST note: no closed door on this level; open/close sync check skipped")
	_st_check(fails, hud.quick_buttons.size() == NHud.QUICK.size() and NHud.QUICK.size() == 16, "quick command chips are built (%d chips)" % hud.quick_buttons.size())
	_st_check(fails, sfx.has_sound("step") and sfx.variant_count("step") == 10 and sfx.variant_count("pickup") == 3 and sfx.variant_count("coin") == 2 and sfx.variant_count("hit") == 3 and sfx.variant_count("hurt") == 3 and sfx.variant_count("door") == 5 and sfx.variant_count("death") == 3, "sound effects: recorded Ogg Vorbis variants are loaded (step x%d, pickup x%d, coin x%d, hit x%d, hurt x%d, door x%d, death x%d)" % [sfx.variant_count("step"), sfx.variant_count("pickup"), sfx.variant_count("coin"), sfx.variant_count("hit"), sfx.variant_count("hurt"), sfx.variant_count("door"), sfx.variant_count("death")])

	# ---- prompt parsing: yes/no answers, labels, default answer, direction prompts
	var bi_ynq := _bracket_info("Pick it up? [ynq] (n)")
	var bi_yn := _bracket_info("Really attack the little dog? [yn]")
	var bi_food := _bracket_info("What do you want to eat? [gh or ?*]")
	_st_check(fails, bi_ynq.answers == ["y", "n", "q"] and bi_ynq.default == "n" and bi_ynq.labels.get("y", "") == "Yes" and bi_ynq.labels.get("q", "") == "Quit" and not bool(bi_ynq.item_prompt), "bracket prompt [ynq] (n) gives Yes / No / Quit buttons with default n")
	_st_check(fails, bi_yn.answers == ["y", "n"] and bi_yn.default == "" and not bool(bi_yn.item_prompt), "bracket prompt [yn] gives Yes / No buttons")
	_st_check(fails, bool(bi_food.item_prompt) and bi_food.letters == ["g", "h"], "item prompt [gh or ?*] lists the letters g and h")
	var bi_eat_r := _bracket_info("What do you want to eat? [f-jp or ?*]")
	_st_check(fails, bool(bi_eat_r.item_prompt) and bi_eat_r.letters == ["f", "g", "h", "i", "j", "p"], "item prompt [f-jp or ?*] expands NetHack's letter range f..j plus p (%s)" % str(bi_eat_r.letters))
	var bi_mix := _bracket_info("Drop what? [$a-ci-k or ?*]")
	_st_check(fails, bi_mix.letters == ["$", "a", "b", "c", "i", "j", "k"], "item prompt [$a-ci-k or ?*] expands the gold selector and mixed ranges (%s)" % str(bi_mix.letters))
	var bi_drop := _bracket_info("What do you want to drop? [$a-m or ?*]")
	_st_check(fails, bool(bi_drop.item_prompt) and bi_drop.letters.size() == 14 and str(bi_drop.letters[0]) == "$" and str(bi_drop.letters[1]) == "a" and str(bi_drop.letters[13]) == "m", "item prompt [$a-m or ?*] lists the gold selector and the letters a..m (%s)" % str(bi_drop.letters))
	var bi_type := _bracket_info("Call it what? [type the name]")
	var bi_type2 := _bracket_info("What do you want to name this? [type the name or symbol]")
	var bi_notes := _bracket_info("Add a note? [5 notes, A-G]")
	var bi_prose := _bracket_info("Choose a direction [see the map below]")
	_st_check(fails, not bool(bi_type.item_prompt) and not bool(bi_type2.item_prompt) and not bool(bi_notes.item_prompt) and not bool(bi_prose.item_prompt) and bi_type.answers.is_empty() and bi_type2.answers.is_empty() and bi_notes.answers.is_empty(), "text-prompt hints ('[type the name]', '[type the name or symbol]', '[5 notes, A-G]') and prose brackets are not mistaken for item choice prompts")
	var br_ok: bool = NHSaves.branch_name(0) == "Dungeons of Doom" and NHSaves.branch_name(1) == "Gehennom" and NHSaves.branch_name(2) == "Mines" and NHSaves.branch_name(3) == "Quest" and NHSaves.branch_name(4) == "Sokoban" and NHSaves.branch_name(5) == "Fort Ludios" and NHSaves.branch_name(6) == "Vlad's Tower" and NHSaves.branch_name(7) == "Elemental Planes"
	_st_check(fails, br_ok, "save-slot branch names follow NetHack 3.6.7's dungeon.def order (0 Dungeons of Doom, 1 Gehennom, 2 Mines, 3 Quest, 4 Sokoban, 5 Fort Ludios, 6 Vlad's Tower, 7 Elemental Planes)")
	var mi_look := _menu_in_row("                                      : - Look inside the chest")
	var mi_gold := _menu_in_row("                                         $ - 138 gold pieces")
	var mi_sel := _menu_in_row("                                       a + All types")
	var mi_cnt := _menu_in_row("                                       a # 12 gold pieces")
	_st_check(fails, str(mi_look.get("key", "")) == ":" and str(mi_look.get("label", "")) == "Look inside the chest" and not bool(mi_look.get("selected", true)), "chest menu row ': - Look inside the chest' is a tappable entry")
	_st_check(fails, str(mi_gold.get("key", "")) == "$" and str(mi_gold.get("label", "")) == "138 gold pieces" and not bool(mi_gold.get("selected", true)), "chest menu row '$ - 138 gold pieces' is a tappable entry")
	_st_check(fails, bool(mi_sel.get("selected", false)) and bool(mi_cnt.get("selected", false)), "menu markers '+' and '#' both count as selected")
	_st_check(fails, _multi_title("Take out what?") and _multi_title("Take out what type of objects?") and _multi_title("Put in what?") and _multi_title("Pick up what?") and not _multi_title("Do what with the chest?"), "PICK_ANY menus (take out, put in, pick up) are multi-select; 'Do what with the chest?' is a one-tap menu")
	# real NetHack 3.6.7 chest screens (captured from the tty port): the prompt
	# parser must make every row tappable and the PICK_ANY lists multi-select
	var real_term: NHTerm = session.term
	var keep_cursor := _cursor_mode
	_typing_prefix = ""
	_cursor_mode = ""
	session.term = _st_screen([
		"                                      Do what with the chest?",
		"                                      : - Look inside the chest",
		"                                      o - take something out",
		"                                      i - put something in",
		"                                      b - both; take out, then put in",
		"                                      r - both reversed; put in, then take out",
		"                                      s - stash one item into the chest",
		"                                      q + do nothing",
		"                                      (end)"])
	_analyze_screen()
	var chest_keys: Array = []
	for e in _prompt_data.get("entries", []):
		chest_keys.append(str(e.get("key", "")))
	_st_check(fails, bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")) == "Do what with the chest?" and chest_keys == [":", "o", "i", "b", "r", "s", "q"] and not bool(_prompt_data.get("multi", true)) and bool((_prompt_data.get("entries", []) as Array)[6].get("selected", false)), "chest menu 'Do what with the chest?' becomes tappable one-tap rows, ': - Look inside the chest' included (%s)" % str(chest_keys))
	session.term = _st_screen([
		"                                       Take out what type of objects?",
		"                                       A - Auto-select every item",
		"                                       a + All types",
		"                                       b - Coins",
		"                                       c - Spellbooks",
		"                                       d - Gems/Stones",
		"                                       U - Items known to be Uncursed",
		"                                       X - Items of unknown Bless/Curse status",
		"                                       (end)"])
	_analyze_screen()
	_st_check(fails, bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("multi", false)) and str(_prompt_data.get("title", "")) == "Take out what type of objects?" and (_prompt_data.get("entries", []) as Array).size() == 7 and bool((_prompt_data.get("entries", []) as Array)[1].get("selected", false)), "chest menu 'Take out what type of objects?' is a multi-select list (checkboxes, Select all, Take all selected) with the chosen 'a + All types' marked")
	session.term = _st_screen([
		"                                         Take out what?",
		"                                         Coins",
		"                                         $ - 138 gold pieces",
		"                                         Spellbooks",
		"                                         a - a dark blue spellbook",
		"                                         Gems/Stones",
		"                                         b - a blue gem",
		"                                         c - a red gem",
		"                                         (end)"])
	_analyze_screen()
	var take_keys: Array = []
	for e in _prompt_data.get("entries", []):
		take_keys.append(str(e.get("key", "")))
	_st_check(fails, bool(_prompt_data.get("multi", false)) and str(_prompt_data.get("title", "")) == "Take out what?" and take_keys == ["$", "a", "b", "c"] and str((_prompt_data.get("entries", []) as Array)[0].get("label", "")) == "138 gold pieces", "chest menu 'Take out what?' is a multi-select list with '$ - 138 gold pieces' and the item rows (%s)" % str(take_keys))
	# an unknown PICK_ANY menu (title not on the list) is learned from a tap that
	# leaves the menu open with a changed mark
	session.term = _st_screen([
		"                                         Put which in the sack?",
		"                                         a - a dagger",
		"                                         b - a food ration",
		"                                         (end)"])
	_analyze_screen()
	var learn0: bool = not bool(_prompt_data.get("multi", true)) and (_prompt_data.get("entries", []) as Array).size() == 2
	_tap_title = str(_prompt_data.get("title", ""))
	_tap_sig = str(_prompt_data.get("entries", []))
	_tap_entries = (_prompt_data.get("entries", []) as Array).size()
	_tap_ms = Time.get_ticks_msec()
	session.term = _st_screen([
		"                                         Put which in the sack?",
		"                                         a + a dagger",
		"                                         b - a food ration",
		"                                         (end)"])
	_analyze_screen()
	_st_check(fails, learn0 and bool(_prompt_data.get("multi", false)) and _multi_titles.has("Put which in the sack?"), "a multi-select menu with an unknown title is learned as soon as a tap toggles a row and the menu stays open")
	# messages that look like inventory lines are NOT menus: NetHack prints
	# "a - a +1 long sword." when a single item is picked up and "$ - 2 gold
	# pieces." for gold; they start in column 0 and never open a popup
	session.term = _st_screen(["a - a +1 long sword.", "", "", "  ###", "  #@#", "  ###"])
	_analyze_screen()
	var pick_msg_ok: bool = not bool(_prompt_data.get("visible", true)) and str(_prompt_data.get("title", "")) != "Choose an entry"
	session.term = _st_screen(["$ - 2 gold pieces.", "", "", "  ###", "  #@#", "  ###"])
	_analyze_screen()
	var gold_msg_ok: bool = not bool(_prompt_data.get("visible", true))
	session.term = _st_screen(["You drop a +1 long sword.", "", "", "  ###", "  #@#", "  ###"])
	_analyze_screen()
	var drop_msg_ok: bool = not bool(_prompt_data.get("visible", true))
	session.term = _st_screen(["You hit the jackal.", "", "", "  ###", "  #@#", "  ###"])
	_analyze_screen()
	var hit_msg_ok: bool = not bool(_prompt_data.get("visible", true))
	_st_check(fails, pick_msg_ok and gold_msg_ok and drop_msg_ok and hit_msg_ok, "message lines in column 0 ('a - a +1 long sword.', '$ - 2 gold pieces.', 'You drop a +1 long sword.') are messages, not menus: no popup opens")
	# a real menu is indented: the inventory window (no question line) becomes
	# a tappable list titled 'Inventory' with its category headings as small
	# labels between the items, in screen order (never 'Choose an entry')
	session.term = _st_screen([
		"                                 Weapons",
		"                                 a - a +1 long sword (weapon in hand)",
		"                                 Armor",
		"                                 b - a leather armor (being worn)",
		"                                 (end)"])
	_analyze_screen()
	var inv_flat: Array = []
	for e in _prompt_data.get("entries", []):
		inv_flat.append(("H:" + str(e.get("label", ""))) if bool(e.get("heading", false)) else (str(e.get("key", "")) + ":" + str(e.get("label", ""))))
	_st_check(fails, bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")) == "Inventory" and inv_flat == ["H:Weapons", "a:a +1 long sword (weapon in hand)", "H:Armor", "b:a leather armor (being worn)"], "the inventory window (no question line) is a list titled 'Inventory' with its category headings between the items in screen order (%s)" % str(inv_flat))
	# a long inventory is paged by NetHack ('(1 of 2)' on row 23) and fills rows
	# 22/23 too: the item on row 22 is listed and the status box keeps the
	# hero's real status (window text never shows up as 'status')
	var st_syn_before: Array = hud.nh_status_lines.duplicate()
	session.term = _st_screen([
		"                            Coins",
		"                            $ - 275 gold pieces",
		"                            Amulets",
		"                            n - a cursed amulet of restful sleep",
		"                            Weapons",
		"                            a - a corroded +0 battle-axe (weapon in hands)",
		"                            b - a +0 orcish short sword",
		"                            j - 5 +0 daggers (at the ready)",
		"                            w - a blessed +1 elven dagger",
		"                            Armor",
		"                            c - a blessed +0 orcish ring mail",
		"                            Comestibles",
		"                            d - a food ration",
		"                            Scrolls",
		"                            e - a scroll labeled ZELGO MER",
		"                            Wands",
		"                            f - a wand of striking",
		"                            Rings",
		"                            g - an engagement ring",
		"                            Potions",
		"                            h - a white potion",
		"                            Tools",
		"                            I - a light blue spellbook",
		"                            (1 of 2)"])
	_analyze_screen()
	var pg_e: Array = _prompt_data.get("entries", [])
	var pg_keys: Array = []
	var pg_heads: Array = []
	for e in pg_e:
		if bool(e.get("heading", false)):
			pg_heads.append(str(e.get("label", "")))
		else:
			pg_keys.append(str(e.get("key", "")))
	var pg_order_ok: bool = pg_e.size() == 23 and bool(pg_e[0].get("heading", false)) and str(pg_e[0].get("label", "")) == "Coins" and str(pg_e[1].get("key", "")) == "$" and not bool(pg_e[22].get("heading", false)) and str(pg_e[22].get("key", "")) == "I"
	_st_check(fails, bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")) == "Inventory" and bool(_prompt_data.get("more", false)) and pg_order_ok and pg_keys == ["$", "n", "a", "b", "j", "w", "c", "d", "e", "f", "g", "h", "I"] and pg_heads == ["Coins", "Amulets", "Weapons", "Armor", "Comestibles", "Scrolls", "Wands", "Rings", "Potions", "Tools"] and str(_prompt_data.get("info_lines", [])).find("Coins") < 0 and hud.nh_status_lines == st_syn_before, "a paged inventory ('(1 of 2)' on row 23, items on rows 22/23 too): every item of the page is listed under its heading in screen order, headings are not info text, and the status box keeps the real status (%d entries, keys %s)" % [pg_e.size(), str(pg_keys)])
	_multi_titles.erase("Put which in the sack?")
	_tap_title = ""
	_tap_sig = ""
	session.term = real_term
	_cursor_mode = keep_cursor
	_prompt_data = {"visible": false}
	_typing_prefix = ""
	_last_page_sig = ""
	_auto_more_sig = ""
	hud.set_prompt(_prompt_data)
	_st_check(fails, _looks_like_map("---------## Tools") and _looks_like_map("##") and _looks_like_map("#------ Gems/Stones") and not _looks_like_map("You see here a jackal corpse.") and not _looks_like_map("Tools"), "map fragments like '---------## Tools' are recognized as map and not as prompt text")
	# the hero's status line never leaks into a --More-- text page / the message log
	var st_row1 := "Se the Plunderess    St:18 Dx:18 Co:17 In:8 Wi:8 Ch:6 Chaotic"
	var st_row2 := "Dlvl:3 $:36 HP:30(30) Pw:6(6) AC:8 Xp:3/59 T:1232"
	var st_row3 := "Se the Pillager St:18 Dx:18 Co:17 In:8 Wi:8 Ch:6 Chaotic  Hungry"
	var st_row4 := "Dlvl:1 $:0 HP:12(12) Pw:2(2) AC:9 Xp:1/0 T:1"
	var st_neg := not _is_status_row("You feel a strange mental acuity.") and not _is_status_row("With great effort you move the boulder.") and not _is_status_row("a - a +1 long sword.") and not _is_status_row("St: the stairs lead down.")
	_st_check(fails, _is_status_row(st_row1) and _is_status_row(st_row2) and _is_status_row(st_row3) and _is_status_row(st_row4) and st_neg, "NetHack's status rows (stats and Dlvl/HP/Pw/AC/Xp/T) are recognized and filtered out of --More-- text pages, ordinary messages are kept")
	_st_check(fails, _menu_heading("Tools") == "Tools" and _menu_heading("Gems/Stones") == "Gems/Stones" and _menu_heading("---------## Tools") == "" and _menu_heading("##") == "", "menu headings are read at the menu column only (no map fragments)")
	# direction prompts (kick ^D, throw, zap ...) and the "#" extended command line
	session.term = _st_screen(["In what direction?"])
	_typing_prefix = ""
	_q_cand = ""
	_analyze_screen()
	_q_cand_ms -= 200                   # the prompt has been waiting: no probe followed
	_analyze_screen()
	var dir_answer: bool = bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)) and str(_prompt_data.get("title", "")) == "In what direction?" and not bool(_prompt_data.get("need_input", true))
	# a message ending in "?" is not a prompt: the probe follows the message at once
	session.term = _st_screen(["Huh, What?  Where am I?"])
	_typing_prefix = ""
	_q_cand = ""
	_analyze_screen()
	_probe_seq += 1                     # NetHack wrote the probe for the next command
	_q_cand_ms -= 200
	_analyze_screen()
	var msg_q_ok: bool = not bool(_prompt_data.get("visible", true)) and _typing_prefix == ""
	# a getlin prompt waits for an answer: it becomes a text prompt
	session.term = _st_screen(["For what do you wish?"])
	_typing_prefix = ""
	_q_cand = ""
	_analyze_screen()
	_q_cand_ms -= 200
	_analyze_screen()
	var wish_ok: bool = bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("need_input", false)) and str(_prompt_data.get("title", "")) == "For what do you wish?" and _typing_prefix == "For what do you wish?"
	session.term = _st_screen(["# loot"])
	_typing_prefix = ""
	_analyze_screen()
	var ext_ok: bool = bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("need_input", false)) and str(_prompt_data.get("title", "")) == "# loot" and _typing_prefix == "#"
	_typing_prefix = ""
	session.term = _st_screen(["You feel hungry.", "", "", "###"])
	_analyze_screen()
	var map_hash_ok: bool = not bool(_prompt_data.get("visible", true))
	_st_check(fails, dir_answer, "direction prompt 'In what direction?' (kick, throw, zap ...) becomes the 3x3 direction pad")
	_st_check(fails, msg_q_ok, "a message ending in '?' ('Huh, What?  Where am I?') does not open a typing prompt")
	_st_check(fails, wish_ok, "a getlin prompt ('For what do you wish?') becomes a text prompt")
	_st_check(fails, ext_ok, "extended command line '# loot' becomes a text prompt: NetHack's autocomplete shows the typed command live")
	_st_check(fails, map_hash_ok, "a map row that starts with '#' is not mistaken for the extended command line")
	# status effects on NetHack's status row (row 23) -> HUD status names
	var sc_row := "Dlvl:2 $:40 HP:14(16) Pw:5(5) AC:8 Xp:2/12 T:120 Hungry Conf Blind Hallu Lev"
	var sc_names: Array = condition_names(sc_row)
	_st_check(fails, status_conditions(sc_row) == ["Hungry", "Conf", "Blind", "Hallu", "Lev"] and sc_names == ["Hungry", "Confused", "Blinded", "Hallucinating", "Levitating"] and status_conditions("Dlvl:1 $:0 HP:16(16) Pw:4(4) AC:9 Xp:1/0 T:12").is_empty(), "status row conditions are read for the HUD: Hungry, Conf -> Confused, Blind -> Blinded, Hallu -> Hallucinating, Lev -> Levitating (%s)" % str(sc_names))
	session.term = real_term
	_prompt_data = {"visible": false}
	_typing_prefix = ""
	_q_cand = ""
	_last_page_sig = ""
	_auto_more_sig = ""
	# door jambs: a door in a horizontal wall (north-south passage, the common
	# room door) and a door in a vertical wall (east-west passage) are both open
	# for the body in the middle of the opening and solid at their sides
	var keep_state: NHState = nh_state
	var dcell := Vector2i(5, 5)
	var ns_cells := {dcell: "o", Vector2i(4, 5): "-", Vector2i(6, 5): "-",
		Vector2i(5, 4): ".", Vector2i(5, 6): ".", Vector2i(4, 4): ".", Vector2i(6, 4): ".",
		Vector2i(4, 6): ".", Vector2i(6, 6): "."}
	var ew_cells := {dcell: "o", Vector2i(5, 4): "|", Vector2i(5, 6): "|",
		Vector2i(4, 5): ".", Vector2i(6, 5): ".", Vector2i(4, 4): ".", Vector2i(6, 4): ".",
		Vector2i(4, 6): ".", Vector2i(6, 6): "."}
	var dc0: Vector3 = dungeon.cell_center(dcell)
	nh_state = _st_terrain_state(ns_cells)
	var ns_pass: bool = not _walk_body_blocked(dc0) and not _walk_body_blocked(dc0 + Vector3(0.0, 0.0, 0.8))
	var ns_jamb: bool = _walk_body_blocked(dc0 + Vector3(0.8, 0.0, 0.0))
	nh_state = _st_terrain_state(ew_cells)
	var ew_pass: bool = not _walk_body_blocked(dc0) and not _walk_body_blocked(dc0 + Vector3(0.8, 0.0, 0.0))
	var ew_jamb: bool = _walk_body_blocked(dc0 + Vector3(0.0, 0.0, 0.8))
	nh_state = keep_state
	_st_check(fails, ns_pass and ns_jamb, "door in a horizontal wall (north-south passage): the body walks through the opening and bumps the side jambs")
	_st_check(fails, ew_pass and ew_jamb, "door in a vertical wall (east-west passage): the body walks through the opening and bumps the side jambs")
	# pushing into a doorway while off the centreline: the jamb stops the body at
	# the cell border and the side wall blocks the other axis; the doorway funnel
	# slides the body along the jamb into the opening (it never gets stuck)
	var funnel_cells := {Vector2i(2, 0): ".", Vector2i(2, 1): "+", Vector2i(2, 2): ".", Vector2i(2, 3): ".",
		Vector2i(1, 1): "|", Vector2i(3, 1): "|", Vector2i(1, 2): "|", Vector2i(3, 2): "|", Vector2i(1, 3): "|", Vector2i(3, 3): "|"}
	nh_state = _st_terrain_state(funnel_cells, [], Vector2i(2, 2))
	_walk_reset_body()
	player.yaw = 0.0
	player.nh_place(Vector2i(2, 2), true)
	var funnel_cc: Vector3 = dungeon.cell_center(Vector2i(2, 2))
	player.position = funnel_cc + Vector3(0.80, 0.0, 0.0)
	var funnel_start: Vector3 = player.position
	for i in 90:
		_walk_move_body(Vector2(0.0, 1.0), 0.05)
	var funnel_cell: Vector2i = dungeon.cell_of(player.position)
	var funnel_stuck: Vector3 = player.position
	# off-centre: the plain body test is blocked by the jamb on the straight line
	var funnel_blocked_raw: bool = _walk_body_blocked(funnel_cc + Vector3(0.80, 0.0, -0.90))
	nh_state = session.state if session.state != null else keep_state
	_walk_reset_body()
	if nh_state != null and nh_state.valid:
		player.nh_place(nh_state.hero, true)
	else:
		player.nh_place(Vector2i(0, 0), true)
	_st_check(fails, funnel_blocked_raw and funnel_cell == Vector2i(2, 1) and funnel_stuck.z < funnel_start.z - 0.5, "pushing into a doorway off the centreline: the jamb blocks the straight line, the funnel slides the body into the opening (body %s -> %s, cell %s)" % [str(funnel_start), str(funnel_stuck), str(funnel_cell)])
	# pet swap: a tame pet does not block the free walk (the hero swaps places
	# with it); a hostile monster still blocks the cell and the path
	var pet_cells := {Vector2i(1, 1): ".", Vector2i(2, 1): ".", Vector2i(3, 1): ".", Vector2i(1, 2): ".", Vector2i(2, 2): ".", Vector2i(3, 2): "."}
	nh_state = _st_terrain_state(pet_cells, [{"x": 2, "y": 1, "tame": 1, "name": "little dog"}])
	var pet_walk_ok: bool = _walk_cell_ok(Vector2i(1, 1), Vector2i(1, 0)) and _auto_cell_ok(Vector2i(2, 1))
	var pet_path: Array[Vector2i] = _auto_path_bfs(Vector2i(1, 1), Vector2i(3, 1))
	nh_state = _st_terrain_state(pet_cells, [{"x": 2, "y": 1, "tame": 0, "name": "grid bug"}])
	var foe_blocked: bool = not _walk_cell_ok(Vector2i(1, 1), Vector2i(1, 0)) and not _auto_cell_ok(Vector2i(2, 1))
	var foe_path: Array[Vector2i] = _auto_path_bfs(Vector2i(1, 1), Vector2i(3, 1))
	nh_state = session.state if session.state != null else keep_state
	_st_check(fails, pet_walk_ok and pet_path.size() == 2 and pet_path[0] == Vector2i(2, 1) and pet_path[1] == Vector2i(3, 1), "pet swap: a tame pet's square does not block the free walk or the tap-to-move path (path %s)" % str(pet_path))
	_st_check(fails, foe_blocked and foe_path.size() == 4 and not (Vector2i(2, 1) in foe_path), "a hostile monster still blocks the free walk and the path walks around it (%s)" % str(foe_path))
	hud.set_prompt({"visible": true, "title": "Pick it up? [ynq] (n)", "info_lines": [], "entries": [], "answers": ["y", "n", "q"], "labels": {"y": "Yes", "n": "No", "q": "Quit"}, "default": "n", "directions": false, "need_input": false, "item_prompt": false, "more": false, "start": false})
	var answer_labels: Array = []
	for ch in hud.prompt_flow.get_children():
		var ab := ch as Button
		if ab != null and not ab.is_queued_for_deletion():
			answer_labels.append(ab.text)
	_st_check(fails, answer_labels.slice(0, 3) == ["Yes", "No", "Quit"] and hud.prompt_dim.visible, "HUD shows Yes / No / Quit buttons and dims the screen behind a yes/no prompt (%s)" % str(answer_labels))
	_st_check(fails, not ("Esc" in answer_labels) and not ("Enter" in answer_labels), "a yes/no prompt with a No answer needs no extra Esc / Enter buttons (%s)" % str(answer_labels))
	hud.set_prompt({"visible": true, "title": "What do you want to eat? [gh or ?*]", "info_lines": [], "entries": [{"key": "g", "label": "a food ration"}, {"key": "h", "label": "a pear"}], "multi": false, "answers": [], "labels": {}, "default": "", "directions": false, "need_input": false, "item_prompt": true, "more": false, "start": false})
	await _frames(1)
	var inline_labels: Array = []
	for ch in hud.prompt_flow.get_children():
		var ib := ch as Button
		if ib != null and not ib.is_queued_for_deletion():
			inline_labels.append(ib.text)
	_st_check(fails, hud.prompt_list.get_child_count() == 2 and not ("Take all selected  [Enter]" in inline_labels) and not ("Enter" in inline_labels) and ("Esc" in inline_labels), "inline item prompt is a one-tap list of items, not a multi-select confirm (%d rows, buttons %s)" % [hud.prompt_list.get_child_count(), str(inline_labels)])
	hud.set_prompt({"visible": true, "title": "In what direction?", "info_lines": [], "entries": [], "answers": [], "labels": {}, "default": "", "directions": true, "need_input": false, "item_prompt": false, "more": false, "start": false})
	var dir_btns: Array = []
	var dir_arrows := 0
	var dir_center_ok := false
	for ch in hud.prompt_dirs.get_children():
		if ch is NHud.PromptDirButton:
			dir_arrows += 1
			dir_btns.append((ch as Button).tooltip_text)
		elif ch is Button:
			dir_btns.append((ch as Button).text)
			if (ch as Button).text == "Here  [.]":
				dir_center_ok = true
	_st_check(fails, hud.prompt_dirs.visible and dir_arrows == 8 and dir_center_ok and dir_btns == ["Ahead-left on your screen", "Ahead on your screen", "Ahead-right on your screen", "Left on your screen", "Here  [.]", "Right on your screen", "Behind-left on your screen", "Behind on your screen", "Behind-right on your screen"], "HUD shows the 3x3 direction pad for direction prompts as drawn arrows (no text labels), relative to the view (up arrow = ahead on screen) with Here [.] for your own square in the centre (%s)" % str(dir_btns))
	# the centre button answers NetHack's getdir with '.' (your own square)
	var here_answer := [""]
	var here_cb := func(t: String): here_answer[0] = t
	hud.answer_pressed.connect(here_cb)
	for ch in hud.prompt_dirs.get_children():
		var hb := ch as Button
		if hb != null and hb.text == "Here  [.]":
			hb.pressed.emit()
	await _frames(1)
	hud.answer_pressed.disconnect(here_cb)
	_st_check(fails, str(here_answer[0]) == ".", "the Here button sends NetHack's self direction '.' (%s)" % str(here_answer[0]))
	await _frames(2)
	# the direction pad follows the view (the camera turns with the hero in
	# VoxHack): with the camera turned, the Up button answers the map direction
	# ahead on screen; #chat toward a creature there does not say "no creature"
	var yaw_keep: float = player.yaw
	var state_keep2 = nh_state
	player.yaw = 0.7
	var ahead_d: Vector2i = player._world_dir_from_input(Vector2i(0, 1))
	var chat_t: String = "Talk to whom? (in what direction)"
	var chat_p: Dictionary = {"visible": true, "title": chat_t, "info_lines": [], "entries": [], "answers": [], "labels": {}, "default": "", "directions": true, "need_input": false, "item_prompt": false, "more": false}
	hud.set_prompt(chat_p)
	await _frames(2)
	_prompt_data = chat_p
	var up_btn: Button = null
	for ch in hud.prompt_dirs.get_children():
		var ub := ch as Button
		if ub is NHud.PromptDirButton and not ub.is_queued_for_deletion() and ub.tooltip_text == "Ahead on your screen":
			up_btn = ub
	var dir_pad_got: Array = []
	var dpad_cb := func(p: Vector2i): dir_pad_got.append(p)
	hud.prompt_dir_pressed.connect(dpad_cb)
	nh_state = _st_terrain_state({Vector2i(1, 1): ".", Vector2i(1, 1) + ahead_d: "."}, [{"x": 1 + ahead_d.x, "y": 1 + ahead_d.y, "tame": 1, "name": "little dog"}], Vector2i(1, 1))
	if up_btn != null:
		up_btn.pressed.emit()
	await _frames(1)
	hud.prompt_dir_pressed.disconnect(dpad_cb)
	var prompt_up_key: String = prompt_dir_key(Vector2i(0, 1))
	var pad_rot_ok: bool = up_btn != null and dir_pad_got == [Vector2i(0, 1)] and ahead_d != Vector2i(0, -1) \
			and prompt_up_key == str(DIR_KEYS.get(ahead_d, "")) and prompt_up_key != "k"
	var no_chat_note_dog: bool = not hud.history.has("Nothing happens: there is no creature in that direction to talk to.")
	# no creature on the screen-ahead square: the note explains that nothing happened
	nh_state = _st_terrain_state({Vector2i(1, 1): ".", Vector2i(1, 1) + ahead_d: "."}, [], Vector2i(1, 1))
	hud.set_prompt({"visible": false})
	hud.set_prompt(chat_p)
	await _frames(2)
	_prompt_data = chat_p
	for ch in hud.prompt_dirs.get_children():
		var ub2 := ch as Button
		if ub2 is NHud.PromptDirButton and not ub2.is_queued_for_deletion() and ub2.tooltip_text == "Ahead on your screen":
			up_btn = ub2
	if up_btn != null:
		up_btn.pressed.emit()
	await _frames(1)
	var chat_note_nodog: bool = hud.history.has("Nothing happens: there is no creature in that direction to talk to.")
	nh_state = state_keep2
	player.yaw = yaw_keep
	hud.set_prompt({"visible": false})
	_prompt_data = {"visible": false}
	_st_check(fails, pad_rot_ok and no_chat_note_dog and chat_note_nodog, "the prompt direction pad follows the view: with the camera turned, the up arrow sends the map direction ahead on screen (%s -> key '%s'); #chat toward the dog there gives no 'no creature' note, an empty square does" % [str(ahead_d), prompt_up_key])
	await _frames(2)

	# ---- step keys: arrows/pad -> NetHack keys -> probe moves the hero
	_st_check(fails, str(DIR_KEYS[Vector2i(1, 0)]) == "l" and str(DIR_KEYS[Vector2i(0, -1)]) == "k" and str(DIR_KEYS[Vector2i(-1, -1)]) == "y" and str(DIR_KEYS[Vector2i(1, 1)]) == "n", "8 direction keys match NetHack number_pad:0 (h j k l y u b n)")
	var dir: Vector2i = _free_dir_from_hero()
	var hero_before := nh_state.hero
	var moves_before := nh_state.moves
	if dir != Vector2i.ZERO:
		# a glide still in flight leaves the player token on the old square:
		# wait until it sits on the hero cell before the aim is read. The hero
		# can also be carried off by a trap or a teleport: retry from the new
		# square (up to 3 free directions) and require one clean step.
		var aim_now: Vector2i = Vector2i.ZERO
		var aim_seen := false
		var aim_ok := false
		var moved := false
		var tries := 0
		while tries < 3 and not (aim_ok and moved):
			tries += 1
			dir = _free_dir_from_hero()
			if dir == Vector2i.ZERO:
				break
			hero_before = nh_state.hero
			moves_before = nh_state.moves
			await _st_wait_until_clear(func(): return dungeon.cell_of(player.position) == nh_state.hero, 2500)
			player.yaw = _dir_to_yaw(dir)
			await _frames(2)
			aim_now = player.aim_cell()
			aim_ok = dungeon.highlight_cell() == aim_now
			aim_seen = aim_seen or aim_ok
			# step through the same path the pad uses (forward = pad up)
			nh_pad_input(Vector2i(0, 1))
			moved = await _st_wait_until_clear(func(): return nh_state.hero == hero_before + dir, 4000)
			if not moved:
				print("SELFTEST debug step blocked: try=", tries, " dir=", dir, " hero=", hero_before, " now=", nh_state.hero, " terrain=", nh_state.terrain_at(hero_before), "/", nh_state.terrain_at(hero_before + dir), "/", nh_state.terrain_at(hero_before + dir * 2), " history=", hud.history.slice(maxi(0, hud.history.size() - 3)), " prompt=", _prompt_data, " turn_based=", turn_based, " pad_dir=", player._world_dir_from_input(Vector2i(0, 1)), " vyaw=", player.yaw)
				await _st_wait_until_clear(func(): return dungeon.cell_of(player.position) == nh_state.hero, 2500)
		_st_check(fails, aim_seen, "aim highlight sits on the aimed cell (%s)" % str(aim_now))
		_st_check(fails, moved, "pad up sends the direction key; NetHack moves the hero %s -> %s" % [str(hero_before), str(nh_state.hero)])
		# a "Fast" hero (Monk, Samurai, Archeologist at level 1) gets a free action
		# now and then: the step moves the hero but takes no turn. One rest (.)
		# after it always takes a turn (a free action never comes twice in a row).
		if moved and nh_state.moves <= moves_before:
			nh_send(".")
			await _st_wait_until_clear(func(): return nh_state.moves > moves_before, 2500)
		_st_check(fails, nh_state.moves > moves_before, "NetHack turn counter advanced (%d -> %d)" % [moves_before, nh_state.moves])
		if nh_state.moves <= moves_before:
			print("SELFTEST debug step: dir=", dir, " hero=", hero_before, "->", nh_state.hero, " moves=", nh_state.moves, " history=", hud.history.slice(maxi(0, hud.history.size() - 3)), " prompt=", _prompt_data)
		await _sleep(0.5)
		_st_check(fails, dungeon.cell_of(player.position) == nh_state.hero, "player token glided to the new hero cell")
		# fast stepping: two keys in one burst both reach NetHack
		var h2 := nh_state.hero
		var dir2: Vector2i = _free_dir_from_hero()
		if dir2 != Vector2i.ZERO and dir2 == dir:
			nh_send(str(DIR_KEYS[dir]))
			nh_send(str(DIR_KEYS[dir]))
			var moved2: bool = await _st_wait_until_clear(func(): return nh_state.hero != h2, 4000)
			await _sleep(0.25)
			_st_check(fails, moved2, "rapid keys in one burst are processed by NetHack (%s -> %s)" % [str(h2), str(nh_state.hero)])
	else:
		print("SELFTEST note: hero has no free neighbour to step into; movement check skipped")

	# ---- hold-to-walk (VoxHack free walk, real-time): holding forward walks
	# several NetHack turns in a row; the body walks smoothly with no stops
	_set_move_mode(false)
	await _frames(2)
	var hold_ok := false
	var hold_ran := false
	var hold_turns := 0
	var hold_from := nh_state.hero
	var hold_smooth := false
	var hold_stop := false
	var hold_stalls := 0
	var hold_step := 0.0
	var hold_stop_dist := 0.0
	var hold_walked := 0.0
	for attempt in 2:
		# a monster or pet can block the way on a random level: try twice
		var run_dir := Vector2i.ZERO
		for k in 8:
			var dk := Vector2i(roundi(-sin(float(k) * SECTOR)), roundi(-cos(float(k) * SECTOR)))
			# the 3D body must really be able to walk straight (diagonal runs
			# beside a wall corner slide off sideways and never take the
			# diagonal cells), see _st_walk_run_ok
			if dk != Vector2i.ZERO and _st_walk_run_ok(dk):
				run_dir = dk
				break
		if run_dir == Vector2i.ZERO:
			break
		hold_ran = true
		player.yaw = _dir_to_yaw(run_dir)
		await _frames(2)
		await _st_wait_until_clear(func(): return not player.nh_busy(), 2000)
		var hm0 := nh_state.hero
		var mm0 := nh_state.moves
		var start_pos: Vector3 = player.position
		test_walk_input = Vector2i(0, 1)
		var t0 := Time.get_ticks_msec()
		var reached := false
		var moving_started := false
		var stalls := 0
		var max_step := 0.0
		var last_pos: Vector3 = player.position
		while Time.get_ticks_msec() - t0 < 4000:
			await get_tree().process_frame
			if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
				hud.more_pressed.emit()
			var moved_now: float = player.position.distance_to(last_pos)
			last_pos = player.position
			max_step = maxf(max_step, moved_now)
			if moved_now > 0.0005:
				moving_started = true
			elif moving_started and not reached:
				# held input but the body did not move this frame: a stall
				stalls += 1
			# keep holding until the body has walked the measured distance too:
			# a fast NetHack answer can arrive before the body is 0.24 m into the
			# second cell, and the check measures the walked distance at the stop.
			# A "Fast" hero (Monk, Samurai, Archeologist at level 1) gets a free
			# action now and then: the two cells can then take one turn only, so
			# one passed turn is enough.
			if nh_state.moves >= mm0 + 1 and nh_state.hero == hm0 + run_dir * 2 \
					and player.position.distance_to(start_pos) >= Dungeon.CELL * 1.6:
				reached = true
				break
		# release: the body must stop at once (no slide) and stay put while the last step resolves
		var stop_from: Vector3 = player.position
		test_walk_input = Vector2i.ZERO
		await _frames(1)
		var stop_pos: Vector3 = player.position
		var stop_dist: float = stop_pos.distance_to(stop_from)
		await _sleep(0.3)
		var stop_extra: float = player.position.distance_to(stop_pos)
		hold_turns = nh_state.moves - mm0
		hold_from = hm0
		hold_stalls = stalls
		hold_step = max_step
		hold_stop_dist = stop_dist
		hold_walked = player.position.distance_to(start_pos)
		hold_smooth = reached and stalls == 0 and hold_walked >= Dungeon.CELL * 1.6
		hold_stop = reached and stop_dist < 0.35 and stop_extra < 0.02 and not player.nh_busy()
		if reached and hold_turns >= 1 and nh_state.hero != hm0:
			hold_ok = true
		if hold_ok and hold_smooth and hold_stop:
			break
		await _frames(2)
		await _st_clear_more()
	if hold_ran:
		_st_check(fails, hold_ok, "hold-to-walk: holding forward walks the hero two cells on while NetHack turns pass (%d turns, %s -> %s)" % [hold_turns, str(hold_from), str(nh_state.hero)])
		_st_check(fails, hold_smooth, "VoxHack free walk is continuous: the body never stops between the start cell and the second cell (%d stall frames, largest frame step %.3f m, walked %.1f m)" % [hold_stalls, hold_step, hold_walked])
		_st_check(fails, hold_stop, "releasing the walk input stops the body at once (moved %.3f m after release, then stayed put for 0.3 s)" % hold_stop_dist)
	else:
		print("SELFTEST note: no 2-cell free run from the hero; hold-to-walk check skipped")
	# ---- click / tap to move (VoxHack): tap and click on the 3D view walk to a cell
	await _sleep(0.3)
	await _st_wait_until_clear(func(): return not _walk_inflight and not player.nh_busy() and dungeon.cell_of(player.position) == nh_state.hero, 2500)
	# path planning goes around walls (no rolled level needed)
	var real_state: NHState = nh_state
	nh_state = _st_terrain_state({Vector2i(1, 1): ".", Vector2i(2, 1): "|", Vector2i(3, 1): ".", Vector2i(1, 2): ".", Vector2i(2, 2): ".", Vector2i(3, 2): "."})
	var detour: Array[Vector2i] = _auto_path_bfs(Vector2i(1, 1), Vector2i(3, 1))
	nh_state = session.state if session.state != null else real_state
	_st_check(fails, detour.size() == 4 and detour[detour.size() - 1] == Vector2i(3, 1) and not (Vector2i(2, 1) in detour), "click / tap to move: the walk path goes around a wall instead of through it (%s)" % str(detour))
	var tap_dir := Vector2i.ZERO
	for k in 8:
		var dk3 := Vector2i(roundi(-sin(float(k) * SECTOR)), roundi(-cos(float(k) * SECTOR)))
		if dk3 == Vector2i.ZERO:
			continue
		var c1: Vector2i = nh_state.hero + dk3
		if _walk_open_terrain(nh_state.terrain_at(c1)) and nh_state.seen_monster_at(c1) == null:
			tap_dir = dk3
			break
	if tap_dir != Vector2i.ZERO:
		var tap_from := nh_state.hero
		var tap_cell: Vector2i = tap_from + tap_dir
		player.nh_place(nh_state.hero, true)      # body on the hero cell centre for the ray check
		player.pitch = -0.6
		player.yaw = _dir_to_yaw(tap_dir)
		await _frames(3)
		var tap_center: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var ray_cell: Vector2i = _screen_to_cell(tap_center)
		_st_check(fails, ray_cell == tap_cell, "click / tap on the 3D view maps the crosshair ray to the floor square in front (%s, expected %s)" % [str(ray_cell), str(tap_cell)])
		var t_down := InputEventScreenTouch.new()
		t_down.index = 0
		t_down.position = tap_center
		t_down.pressed = true
		var t_up := InputEventScreenTouch.new()
		t_up.index = 0
		t_up.position = tap_center
		t_up.pressed = false
		player._touch(t_down)
		player._touch(t_up)
		var tap_started: bool = _auto_target == tap_cell
		var tap_moved: bool = await _st_wait_until_clear(func(): return nh_state.hero == tap_cell, 4000)
		await _sleep(0.45)
		_st_check(fails, tap_started and tap_moved and _auto_target.x < -900, "tap to move: a tap on a floor square starts the walk, the hero walks there and the walk stops (%s -> %s)" % [str(tap_from), str(nh_state.hero)])
		player.pitch = -0.14
	else:
		print("SELFTEST note: no free neighbour square for the tap-to-move check; skipped")

	# back to turn-based for the deterministic aim / highlight checks below
	_set_move_mode(true)
	await _frames(3)

	# ---- click / tap to move (turn-based): the hero steps there along the path
	await _st_clear_more()
	var tb_tgt := _st_path_target(2, 4)
	if tb_tgt.x >= 0:
		var tb_from := nh_state.hero
		var tb_moves0 := nh_state.moves
		_auto_start(tb_tgt)
		var tb_started: bool = _auto_target == tb_tgt
		var tb_moved: bool = await _st_wait_until_clear(func(): return nh_state.hero == tb_tgt, 5000)
		# let the token finish gliding to the hero cell before the aim checks
		await _st_wait_until_clear(func(): return not player.nh_busy() and dungeon.cell_of(player.position) == nh_state.hero, 3000)
		await _frames(2)
		_st_check(fails, tb_started and tb_moved and _auto_target.x < -900 and nh_state.moves > tb_moves0, "click / tap to move (turn-based): the hero steps along the path to the cell and the walk stops (%s -> %s, %d turns)" % [str(tb_from), str(nh_state.hero), nh_state.moves - tb_moves0])
	else:
		print("SELFTEST note: no reachable square 2..4 steps away for the turn-based move check; skipped")

	# ---- aim turn (Left arrow) changes the highlighted cell without a turn
	var mv_before := nh_state.moves
	var yaw_before: float = player.yaw
	player.aim_turn(1)
	await _sleep(0.25)
	await _frames(2)
	_st_check(fails, absf(player.yaw - yaw_before) > 0.1 and nh_state.moves == mv_before, "turning the aim is free and does not use a NetHack turn")
	var acur: Vector2i = player.aim_cell()
	if dungeon.type_at(acur) != Dungeon.T.ROCK:
		_st_check(fails, dungeon.highlight_cell() == acur, "highlight follows the turned aim (%s)" % str(acur))

	# ---- command menu -> NetHack inventory (text window -> prompt panel)
	await _st_clear_more()
	hud.commands_button.pressed.emit()
	await _frames(2)
	_st_check(fails, commands_open and hud.commands_overlay.visible, "Commands button opens the NetHack command menu")
	_st_check(fails, hud.commands_grid.get_child_count() == NHud.COMMANDS.size() and hud.commands_grid.get_child_count() >= 30, "command menu lists %d NetHack commands" % hud.commands_grid.get_child_count())
	var inv_btn: Button = null
	for ch in hud.commands_grid.get_children():
		var b := ch as Button
		if b != null and b.text.find("Inventory") >= 0:
			inv_btn = b
	_st_check(fails, inv_btn != null, "inventory button exists")
	if inv_btn != null:
		inv_btn.pressed.emit()
	var inv_shown: bool = await _wait_until(func(): return not commands_open and bool(_prompt_data.get("visible", false)) and not ((_prompt_data.get("entries", []) as Array).is_empty() and not bool(_prompt_data.get("more", false))), 4000)
	_st_check(fails, inv_shown and hud.prompt_panel.visible, "inventory opens NetHack's window; prompt panel appears (%s)" % str(_prompt_data.get("title", "")).substr(0, 50))
	var inv_entries: Array = _prompt_data.get("entries", [])
	if inv_entries.is_empty():
		print("SELFTEST debug inventory: prompt=", _prompt_data, " cursor=", _cursor_mode, " screen:\n", session.term.screen_text())
	_st_check(fails, inv_entries.size() >= 1, "inventory items become tappable entries (%d)" % inv_entries.size())
	hud.answer_pressed.emit("\u001b")
	var inv_closed: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 4000)
	_st_check(fails, inv_closed, "Esc closes the inventory window")

	# ---- #name menu (real NetHack menu) -> annotation -> typed text prompt (getlin)
	await _st_clear_more()
	nh_send("C")
	var name_menu: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and not (_prompt_data.get("entries", []) as Array).is_empty() and str(_prompt_data.get("title", "")).find("name") >= 0, 4000)
	_st_check(fails, name_menu, "#name opens a NetHack menu as tappable entries (%d)" % (_prompt_data.get("entries", []) as Array).size())
	var ann_key := ""
	for e in _prompt_data.get("entries", []):
		if str(e.get("label", "")).find("annotation") >= 0:
			ann_key = str(e.get("key", ""))
	_st_check(fails, ann_key != "", "menu entry 'record an annotation' offered")
	if ann_key != "":
		hud.answer_pressed.emit(ann_key)
	var text_prompt: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("need_input", false)), 4000)
	_st_check(fails, text_prompt, "text prompt asks for typed input (%s)" % str(_prompt_data.get("title", "")).substr(0, 60))
	if text_prompt:
		_st_check(fails, hud.keyboard_open and hud.keyboard.visible, "popup keyboard opens when NetHack asks for typed text")
		hud.keyboard_key.emit("Fido")
		await _sleep(0.3)
		var live_title := str(_prompt_data.get("title", ""))
		var live_typed := str(_prompt_data.get("typed", ""))
		_st_check(fails, live_typed.find("Fido") >= 0 and hud.prompt_entry.visible and hud.prompt_entry_label.text.find("Fido") >= 0, "the text prompt shows the typed text live in its input field (%s / %s)" % [live_title.substr(0, 40), str(hud.prompt_entry_label.text)])
		hud.keyboard_key.emit("\r")
		var text_closed: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 4000)
		_st_check(fails, text_closed and not hud.keyboard_open, "typed text is accepted by NetHack; the prompt and the auto-opened keyboard close")
		if not text_closed:
			nh_send("\u001b")
			await _sleep(0.3)
		hud.set_keyboard_open(false)
		await _frames(2)
	else:
		nh_send("\u001b")
		await _sleep(0.3)

	# ---- extended commands are typed on NetHack's "#" line for you (#attributes)
	await _st_clear_more()
	_ext_cmd_typed = ""
	var attr_seq0: int = _probe_seq
	nh_keys("#attributes\r")
	var attr_shown: bool = await _wait_until(func(): return _ext_cmd_typed == "attributes" and _st_hist_starts(hud.history, "Your strength is ") and (hud.history.has("Current Characteristics:") or hud.history.has("Current Attributes:")), 5000)
	# the next probe means NetHack has closed its text window and reads commands again
	var attr_ready: bool = attr_shown and await _wait_until(func(): return _probe_seq > attr_seq0 and not bool(_prompt_data.get("visible", true)) and _cursor_mode == "" and not _ext_cmd_active and not hud.keyboard_open, 4000)
	_st_check(fails, attr_shown and attr_ready, "#attributes from the command list is typed on NetHack's command line and its attribute lines land in the message log")

	# ---- #chat: its direction prompt ends in ")" and still gets the direction pad
	await _st_clear_more()
	_ext_cmd_typed = ""
	nh_keys("#chat\r")
	var chat_prompt: bool = await _wait_until(func(): return _ext_cmd_typed == "chat" and bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)) and str(_prompt_data.get("title", "")).find("direction") >= 0, 5000)
	var here_btn: Button = null
	for ch in hud.prompt_dirs.get_children():
		var hb2 := ch as Button
		if hb2 != null and hb2.text.find("Here") >= 0:
			here_btn = hb2
	if not chat_prompt:
		print("SELFTEST debug chat: typed='", _ext_cmd_typed, "' active=", _ext_cmd_active, " cmd='", _ext_cmd, "' pv=", _prompt_data.get("visible", false), " title='", str(_prompt_data.get("title", "")), "' row0='", session.term.row_text(0).strip_edges(), "' cursor='", _cursor_mode, "' kb=", hud.keyboard_open, " seq=", _probe_seq, " screen=[", session.term.screen_text().substr(0, 300).replace("\n", "|"), "]")
	_st_check(fails, chat_prompt and here_btn != null and hud.prompt_dirs.visible and not hud.keyboard_open and str(_prompt_data.get("info_lines", [])).find("creature") >= 0, "#chat opens its direction prompt (%s) with the direction pad, a Here [.] button and a hint that a direction needs a creature" % str(_prompt_data.get("title", "")))
	if here_btn != null:
		here_btn.pressed.emit()
	var chat_self: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)) and session.term.row_text(0).find("Talking to yourself") >= 0, 4000)
	_st_check(fails, chat_self, "#chat + Here [.] talks to your own square ('%s')" % session.term.row_text(0).strip_edges().substr(0, 60))
	# #chat into a direction with no creature: NetHack's dochat() prints nothing
	# (sounds.c); the HUD adds a note so the button never looks dead
	var chat_dirs := {"h": Vector2i(-1, 0), "j": Vector2i(0, 1), "k": Vector2i(0, -1), "l": Vector2i(1, 0), "y": Vector2i(-1, -1), "u": Vector2i(1, -1), "b": Vector2i(-1, 1), "n": Vector2i(1, 1)}
	var chat_empty_dir := ""
	for dk in chat_dirs.keys():
		var tc4: Vector2i = nh_state.hero + (chat_dirs[dk] as Vector2i)
		if not _valid_map_cell(tc4):
			continue
		var mon_there := false
		for m in nh_state.monsters:
			if int(m.x) == tc4.x and int(m.y) == tc4.y:
				mon_there = true
				break
		if not mon_there:
			chat_empty_dir = str(dk)
			break
	if chat_empty_dir != "":
		await _st_clear_more()
		_ext_cmd_typed = ""
		nh_keys("#chat\r")
		var chat_p2: bool = await _wait_until(func(): return _ext_cmd_typed == "chat" and bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)), 5000)
		if chat_p2:
			hud.answer_pressed.emit(chat_empty_dir)
			var chat_note: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)) and hud.history.has("Nothing happens: there is no creature in that direction to talk to."), 4000)
			_st_check(fails, chat_note, "#chat into a direction with no creature: NetHack stays silent and the HUD explains that nothing happened")
		else:
			_st_check(fails, false, "#chat opens its direction prompt again for the empty-direction check")
	else:
		print("SELFTEST note: a creature stands on every neighbour square; #chat empty-direction note check skipped")
	for i in 4:
		if not bool(_prompt_data.get("visible", false)):
			break
		if bool(_prompt_data.get("more", false)):
			hud.more_pressed.emit()
		else:
			hud.answer_pressed.emit("\u001b")
		await _sleep(0.25)

	# ---- direction prompts: the pad's centre button is Here [.], which sends "."
	# (your own square) - Kick always asks "In what direction?"
	await _st_clear_more()
	var moves_dpad0 := nh_state.moves
	nh_send("\u0004")
	var dpad_prompt: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)) and str(_prompt_data.get("title", "")) == "In what direction?", 4000)
	var dpad_here: Button = null
	for ch in hud.prompt_dirs.get_children():
		var kb2 := ch as Button
		if kb2 != null and kb2.text.find("Here") >= 0:
			dpad_here = kb2
	_st_check(fails, dpad_prompt and dpad_here != null and hud.prompt_dirs.visible and not hud.keyboard_open, "direction prompts show the direction pad with a Here [.] button (Kick: '%s')" % str(_prompt_data.get("title", "")))
	if dpad_here != null:
		dpad_here.pressed.emit()
	var dpad_done: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)) and _cursor_mode == "", 3000)
	await _sleep(0.3)
	_st_check(fails, dpad_done and nh_state.moves == moves_dpad0 and not hud.keyboard_open, "Here [.] sends '.' to NetHack for a direction prompt (Kick on your own square: no keyboard, prompt closes, no turn)")

	# ---- #loot: a direction prompt gets the same pad (it only asks when a creature
	# is beside you; otherwise NetHack says there is nothing here to loot)
	await _st_clear_more()
	_ext_cmd_typed = ""
	var hero_loot0 := nh_state.hero
	nh_keys("#loot\r")
	var loot_react: bool = await _wait_until(func(): return _ext_cmd_typed == "loot" and (bool(_prompt_data.get("visible", false)) or session.term.row_text(0).find("to loot") >= 0 or session.term.has_text("Unknown")), 5000)
	var loot_prompt: bool = loot_react and bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)) and str(_prompt_data.get("title", "")).find("Loot in what direction?") >= 0
	if loot_prompt:
		var loot_here: Button = null
		for ch in hud.prompt_dirs.get_children():
			var lb := ch as Button
			if lb != null and lb.text.find("Here") >= 0:
				loot_here = lb
		_st_check(fails, loot_here != null and hud.prompt_dirs.visible and not hud.keyboard_open, "#loot asks for a direction with the pad on the screen (%s), no keyboard needed" % str(_prompt_data.get("title", "")))
		if loot_here != null:
			loot_here.pressed.emit()
		var loot_done: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)) and nh_state.hero == hero_loot0 and not session.term.has_text("Unknown command") and not session.term.has_text("unknown extended"), 3000)
		_st_check(fails, loot_done and _cursor_mode == "", "#loot + Here [.] on your own square is accepted by NetHack (prompt closes, no unknown command)")
	elif bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).find("here, loot it?") >= 0:
		# a container is under the hero (random level layout): NetHack asks
		# whether to loot it; answer q (the default) and check the prompt closes
		var loot_box_title := str(_prompt_data.get("title", ""))
		hud.answer_pressed.emit("q")
		var loot_q_ok: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)) and not session.term.has_text("Unknown command") and not session.term.has_text("unknown extended"), 3000)
		_st_check(fails, loot_q_ok, "#loot with a container under the hero asks '%s'; answering q closes the prompt (no unknown command)" % loot_box_title.substr(0, 60))
	else:
		await _sleep(0.3)
		var loot_msg := session.term.row_text(0).strip_edges()
		_st_check(fails, loot_react and loot_msg.find("to loot") >= 0 and not session.term.has_text("Unknown"), "#loot is typed on NetHack's command line: with no creature beside the hero NetHack answers '%s'" % loot_msg.substr(0, 60))

	# ---- pull-up map: draws the real level, stays open while playing, interactive
	hud.map_button.pressed.emit()
	await _frames(3)
	_st_check(fails, map_open and hud.map_overlay.visible and hud.big_map.nh_main == self, "Map button opens the pull-up map of the real level")
	var want_w: float = 79.0 * DungeonMapView.BIG_CELL_PX + DungeonMapView.BIG_PAD * 2.0
	var want_h: float = 21.0 * DungeonMapView.BIG_CELL_PX + DungeonMapView.BIG_PAD * 2.0
	_st_check(fails, absf(hud.big_map.map_size.x - want_w) < 0.5 and absf(hud.big_map.map_size.y - want_h) < 0.5 and hud.big_map._cols == 79 and hud.big_map._rows == 21, "big map shows the whole 79x21 level grid, including unexplored squares (%dx%d, %.1f px/cell)" % [int(hud.big_map.map_size.x), int(hud.big_map.map_size.y), hud.big_map.cell_px])
	# ASCII mode: toggles tiles <-> NetHack ASCII symbols (button, legend and map view)
	hud.map_action.emit("toggle_ascii")
	await _frames(2)
	var ascii_on: bool = hud.big_map.ascii and hud.map_ascii_button.text == "Tiles" and hud.map_legend.text.find("ASCII") >= 0
	hud.map_action.emit("toggle_ascii")
	await _frames(2)
	_st_check(fails, ascii_on and not hud.big_map.ascii and hud.map_ascii_button.text == "ASCII", "pull-up map has an ASCII mode toggle (button, legend and map view switch)")
	# ASCII mode draws NetHack's exact tty screen: the probe writes every cell from
	# mapglyph(glyph_at(x, y)) with its NetHack colour (the call tty_print_glyph makes)
	var tty_ok: bool = nh_state.tty_rows.size() == NHState.MAP_H and nh_state.tty_cols.size() == NHState.MAP_H and nh_state.tty_at(nh_state.hero) == "@"
	for r in nh_state.tty_rows:
		if (r as String).length() != NHState.MAP_W:
			tty_ok = false
	for r in nh_state.tty_cols:
		if (r as String).length() != NHState.MAP_W:
			tty_ok = false
	var tty_hero_col := nh_state.tty_color_at(nh_state.hero)
	var tty_bad_col: bool = tty_hero_col.length() != 1 or "0123456789abcdefn".find(tty_hero_col) < 0
	var tty_mon_ok := true
	var tty_mon_n := 0
	for m in nh_state.seen_monsters():
		if str(m.letter) != "":
			tty_mon_n += 1
			if nh_state.tty_at(Vector2i(int(m.x), int(m.y))) != str(m.letter):
				tty_mon_ok = false
	var col_ok: bool = hud.big_map._nh_tty_color("b") != hud.big_map._nh_tty_color("1") and hud.big_map._nh_tty_color("b") != hud.big_map._nh_tty_color("a") \
			and hud.big_map._nh_tty_color("8") == Color(0.82, 0.82, 0.80) and hud.big_map._nh_tty_color("f") == Color(1.0, 1.0, 0.98)
	# NetHack's own "color" option is on (nh_session BASE_OPTIONS), so mapglyph()
	# returns real CLR_* colours instead of NO_COLOR for everything
	var coloured_cells := 0
	var col_kinds := {}
	for yy in mini(NHState.MAP_H, nh_state.tty_cols.size()):
		var crow: String = nh_state.tty_cols[yy]
		for xx in mini(NHState.MAP_W, crow.length()):
			var cd := crow[xx]
			if nh_state.tty_at(Vector2i(xx, yy)) != " " and cd != "8" and cd != "n":
				coloured_cells += 1
				col_kinds[cd] = true
	_st_check(fails, tty_ok and not tty_bad_col and tty_mon_ok and col_ok and coloured_cells >= 10 and col_kinds.size() >= 2, "ASCII map is NetHack's exact tty screen: probe tty rows from mapglyph(), hero '@', monsters their letters, real NetHack colours (%d tty rows, %d monsters, hero colour %s, %d coloured cells in %d colours)" % [nh_state.tty_rows.size(), tty_mon_n, tty_hero_col, coloured_cells, col_kinds.size()])
	# the minimap has the same ASCII switch: the minimap ASCII button toggles both
	var mini_ascii_btn: Button = hud.minimap_ascii_button
	var mini_btn_ok: bool = mini_ascii_btn != null and mini_ascii_btn.text == "ASCII" and not hud.minimap.ascii and hud.minimap_zoom_box.get_global_rect().has_point(mini_ascii_btn.get_global_rect().get_center())
	if mini_ascii_btn != null:
		mini_ascii_btn.pressed.emit()
		await _frames(2)
	var mini_ascii_on: bool = hud.minimap.ascii and hud.big_map.ascii and mini_ascii_btn.text == "Tiles" and hud.map_ascii_button.text == "Tiles"
	mini_ascii_btn.pressed.emit()
	await _frames(2)
	_st_check(fails, mini_btn_ok and mini_ascii_on and not hud.minimap.ascii and not hud.big_map.ascii and mini_ascii_btn.text == "ASCII", "the corner minimap has its own ASCII / Tiles switch that switches both maps to NetHack ASCII symbols and colours")
	var trap_look_ok := true
	var trap_n := 0
	for yy in NHState.MAP_H:
		for xx in NHState.MAP_W:
			var tc2 := Vector2i(xx, yy)
			if nh_state.terrain_at(tc2) == "^" and nh_state.look_text(tc2) != "":
				trap_n += 1
				if nh_state.look_text(tc2).find("trap") < 0:
					trap_look_ok = false
	if trap_n > 0:
		_st_check(fails, trap_look_ok, "seen traps carry NetHack's source description 'a trap (<type>)' (%d traps)" % trap_n)
	else:
		print("SELFTEST note: no seen trap on this level; trap text comes from NetHack's lookat() in the probe")
	var look_all_ok := true
	var look_cells := 0
	for yy in NHState.MAP_H:
		for xx in NHState.MAP_W:
			var tc3 := Vector2i(xx, yy)
			if nh_state.tty_at(tc3) != " ":
				look_cells += 1
				if nh_state.look_text(tc3) == "":
					# NetHack gives no text for a monster seen in the dark (infravision)
					# on a square that was never seen: the frontend names it instead
					if nh_state.seen_monster_at(tc3) != null:
						var dc := _describe_cell(tc3)
						if dc == "" or dc == "unexplored" or dc == "terrain":
							look_all_ok = false
					elif nh_state.terrain_at(tc3) != " ":
						look_all_ok = false
	_st_check(fails, look_cells > 0 and look_all_ok and nh_state.look_text(nh_state.hero).find("(") >= 0, "every shown cell has NetHack's farlook description from the probe (do_screen_description), e.g. hero: '%s'; a monster seen in the dark is named from the probe (%d cells)" % [nh_state.look_text(nh_state.hero), look_cells])
	# pull-up map zoom: − / + (wheel, pinch) zoom in around the hero on a fixed footprint
	var big_size0: Vector2 = hud.big_map.map_size
	hud.zoom_map(1)
	await _frames(3)
	_st_check(fails, absf(hud.big_map.zoom - 1.5) < 0.01 and absf(hud.big_map.cell_px - DungeonMapView.BIG_CELL_PX * 1.5) < 0.05 and absf(hud.big_map.map_size.x - big_size0.x) < 0.5 and absf(hud.big_map.map_size.y - big_size0.y) < 0.5 and hud.big_map._cols < 79 and hud.big_map._rows < 21 and hud.map_zoom_label.text == "x1.5", "pull-up map zoom: + zooms in around the hero (%s, cell %.1f -> %.1f px, view %dx%d cells) and keeps its footprint" % [hud.map_zoom_label.text, DungeonMapView.BIG_CELL_PX, hud.big_map.cell_px, hud.big_map._cols, hud.big_map._rows])
	var zoom_hit: Vector2i = hud.big_map.cell_at(hud.big_map._nh_cell_rect(nh_state.hero).get_center())
	var zoom_hero_in_view: bool = zoom_hit == nh_state.hero
	hud.zoom_map(1)
	hud.zoom_map(1)
	await _frames(3)
	_st_check(fails, zoom_hero_in_view and absf(hud.big_map.zoom - 2.5) < 0.01, "pull-up map zoom stops at x2.5 and cell taps map to the right cell while zoomed (%s)" % str(zoom_hit))
	var pan_from: Vector2 = hud.big_map.big_center
	var hero_px: Vector2 = hud.big_map._nh_cell_rect(nh_state.hero).get_center()
	hud.big_map._press_start = hero_px
	hud.big_map._drag_last = hero_px
	hud.big_map._drag_moved = false
	hud.big_map._drag_pan(hero_px + Vector2(120.0, 0.0))     # 1st move > 12 px: drag mode, view moves left
	var pan_left: Vector2 = hud.big_map.big_center
	hud.big_map._drag_pan(hero_px - Vector2(120.0, 0.0))     # drag the other way: view moves right
	await _frames(2)
	var panned: bool = not hud.big_map.big_follow and (absf(pan_left.x - pan_from.x) > 0.1 or absf(hud.big_map.big_center.x - pan_from.x) > 0.1)
	hud.set_map_zoom(1.0)
	await _frames(3)
	_st_check(fails, panned and absf(hud.big_map.zoom - 1.0) < 0.01 and hud.big_map._cols == 79 and hud.big_map._rows == 21 and hud.map_zoom_label.text == "x1", "pull-up map: dragging pans the zoomed map, and zooming out returns to the whole 79x21 level")
	# tap a known floor cell: it becomes selected and offers Look here / Travel here
	var target_cell := _selftest_travel_target(nh_state.hero, 1, 14)
	if target_cell.x < 0:
		for y in 21:
			for x in 79:
				if nh_state.terrain_at(Vector2i(x, y)) == "." and Vector2i(x, y) != nh_state.hero:
					target_cell = Vector2i(x, y)
					break
			if target_cell.x >= 0:
				break
	if target_cell.x >= 0:
		hud.map_cell_tapped.emit(target_cell)
		await _frames(2)
	var target_look: String = nh_state.look_text(target_cell) if target_cell.x >= 0 else ""
	_st_check(fails, target_cell.x >= 0 and _map_sel == target_cell and target_look != "" and hud.map_info.text == target_look and hud.map_actions.get_child_count() >= 2, "tapping a map cell selects it and shows NetHack's own farlook text for that cell (%s)" % hud.map_info.text)

	# farlook from the map: cursor mode starts on the tapped cell, taps move it
	var look_ok := false
	var look_moved := false
	var look_done := false
	if target_cell.x >= 0 and _map_sel == target_cell:
		hud.map_action.emit("look_cell")
		await _sleep(0.45)
		look_ok = _cursor_mode == "look" and map_open and cursor_cell() == target_cell and not bool(_prompt_data.get("visible", true)) and hud.map_info.text == _describe_cell(target_cell) and hud.map_info.text != ""
		var other := target_cell + Vector2i(-1, 0)
		if nh_state.terrain_at(other) == " ":
			other = target_cell + Vector2i(1, 0)
		if nh_state.terrain_at(other) != " ":
			hud.map_cell_tapped.emit(other)
			await _sleep(0.35)
			look_moved = _cursor_mode == "look" and cursor_cell() == other and hud.map_info.text != ""
		hud.map_action.emit("cursor_select")
		await _sleep(0.45)
		# farlook prints the full description of the cell; dismiss its --More-- page(s)
		for i in 4:
			if not bool(_prompt_data.get("more", false)):
				break
			hud.more_pressed.emit()
			await _sleep(0.3)
		look_done = _cursor_mode == "" and map_open and not bool(_prompt_data.get("visible", false))
	_st_check(fails, look_ok, "farlook from the map: cursor mode starts on the tapped cell, prompt panel stays out of the way")
	_st_check(fails, look_moved and look_done, "farlook cursor follows map taps and 'Select here' ends it (NetHack getpos)")

	# the map stays open while you walk: hold-to-walk with the map up
	var run2 := Vector2i.ZERO
	for k in 8:
		var dk2 := Vector2i(roundi(-sin(float(k) * SECTOR)), roundi(-cos(float(k) * SECTOR)))
		if dk2 != Vector2i.ZERO and _st_walk_run_ok(dk2):
			run2 = dk2
			break
	_set_move_mode(false)
	await _frames(2)
	if run2 != Vector2i.ZERO:
		await _sleep(0.3)
		player.yaw = _dir_to_yaw(run2)
		await _frames(2)
		var hb := nh_state.hero
		test_walk_input = Vector2i(0, 1)
		var moved_map: bool = await _st_wait_until_clear(func(): return nh_state.hero != hb, 4000)
		test_walk_input = Vector2i.ZERO
		await _sleep(0.3)
		_st_check(fails, moved_map and map_open and hud.map_overlay.visible, "the map stays open while you walk: holding forward moves the hero %s -> %s" % [str(hb), str(nh_state.hero)])
		if not moved_map:
			print("SELFTEST debug walk-on-map: prompt=", _prompt_data, " cursor=", _cursor_mode, " run2=", run2, " yaw=", player.yaw, " hero=", nh_state.hero, " moves=", nh_state.moves, " test=", test_walk_input)
			print(session.term.screen_text())
	else:
		print("SELFTEST note: no free 2-cell run for the walk-with-map-open check; skipped")
	_set_move_mode(true)
	await _frames(2)

	# travel from the map: cursor on the target, confirm, the hero walks there.
	# A hostile monster next to the hero can make NetHack stop travel before the
	# first step (nothing happens, no message), so that case is skipped.
	await _st_clear_more()
	var hostile_near := false
	for hm in nh_state.seen_monsters():
		if not bool(hm.tame) and absi(int(hm.x) - nh_state.hero.x) <= 1 and absi(int(hm.y) - nh_state.hero.y) <= 1:
			hostile_near = true
	var tgt := _selftest_travel_target(nh_state.hero, 2, 8)
	if hostile_near and tgt.x >= 0:
		print("SELFTEST note: a hostile monster stands next to the hero; travel check skipped")
		tgt = Vector2i(-999, -999)
	if tgt.x >= 0 and _cursor_mode == "":
		var hb2 := nh_state.hero
		hud.map_cell_tapped.emit(tgt)
		await _frames(2)
		var travel_ok := false
		var travel_moved := false
		if _map_sel == tgt:
			hud.map_action.emit("travel_cell")
			await _sleep(0.4)
			travel_ok = _cursor_mode == "travel" and map_open and cursor_cell() == tgt
			var mv_travel0 := nh_state.moves
			hud.map_action.emit("cursor_select")
			await _sleep(0.4)
			travel_ok = travel_ok and _cursor_mode == "" and map_open
			if travel_ok:
				var tt0 := Time.get_ticks_msec()
				while Time.get_ticks_msec() - tt0 < 6000:
					await get_tree().process_frame
					if nh_state.hero != hb2 or nh_state.moves != mv_travel0:
						break
					if bool(_prompt_data.get("visible", false)):
						if bool(_prompt_data.get("more", false)):
							hud.more_pressed.emit()
							await _sleep(0.15)
							continue
						break
					var mrow := session.term.row_text(0)
					if mrow.find("stop") >= 0 or mrow.find("in the way") >= 0 or mrow.find("cannot") >= 0 or mrow.find("can't") >= 0:
						break
				var mrow2 := session.term.row_text(0)
				travel_moved = nh_state.hero != hb2
				# NetHack may stop travel for a monster in the way, a refusal or an
				# attack: that still counts as travel running with the map open
				if not travel_moved and (nh_state.moves != mv_travel0 or bool(_prompt_data.get("visible", false)) or mrow2.find("stop") >= 0 or mrow2.find("in the way") >= 0 or mrow2.find("cannot") >= 0 or mrow2.find("can't") >= 0):
					travel_moved = true
		_st_check(fails, travel_ok, "travel from the map: cursor mode starts on the chosen cell, 'Travel here' confirms (NetHack travel)")
		_st_check(fails, travel_moved and map_open, "travel runs with the map open: hero %s -> %s (map still open)" % [str(hb2), str(nh_state.hero)])
		# NetHack keeps its last travel destination cached (iflags.travelcc) when a
		# travel was interrupted; the next travel must still start its cursor on
		# the hero and describe the newly picked cell (our '@' reset), not the old
		# destination or an 'unexplored' cell somewhere else
		for i in 6:
			if not bool(_prompt_data.get("visible", false)):
				break
			if bool(_prompt_data.get("more", false)):
				hud.more_pressed.emit()
			else:
				hud.answer_pressed.emit("\u001b")
			await _sleep(0.3)
		if _cursor_mode == "" and not dead:
			var tgt_a := _selftest_travel_target(nh_state.hero, 4, 12)
			if tgt_a.x >= 0:
				hud.map_cell_tapped.emit(tgt_a)
				await _frames(2)
				hud.map_action.emit("travel_cell")
				await _sleep(0.35)
				var a_started: bool = _cursor_mode == "travel" and cursor_cell() == tgt_a
				hud.map_action.emit("cursor_select")
				await _sleep(0.12)
				# steer by hand right away: stops the travel and leaves travelcc set
				nh_send("h" if _st_walk_run_ok(Vector2i(-1, 0)) == false else "l")
				await _sleep(0.5)
				for i in 4:
					if not bool(_prompt_data.get("visible", false)):
						break
					if bool(_prompt_data.get("more", false)):
						hud.more_pressed.emit()
					else:
						hud.answer_pressed.emit("\u001b")
					await _sleep(0.3)
				var tgt_b := _selftest_travel_target(nh_state.hero, 2, 7)
				if a_started and tgt_b.x >= 0 and tgt_b != tgt_a and _cursor_mode == "":
					hud.map_cell_tapped.emit(tgt_b)
					await _frames(2)
					hud.map_action.emit("travel_cell")
					await _sleep(0.55)
					var row0_b := session.term.row_text(0).replace("(For instructions type a '?')", "").strip_edges()
					# probe look text lists the possible terrain matches and ends with
					# NetHack's chosen description in parentheses, e.g. "a doorway or
					# the floor of a room or ... (floor of a room)"; NetHack's own
					# autodescribe line (row 0) shows that chosen description
					var desc_b := nh_state.look_text(tgt_b)
					var prim := desc_b
					var lb := desc_b.find("(")
					if lb >= 0 and desc_b.ends_with(")"):
						prim = desc_b.substr(lb + 1, desc_b.length() - lb - 2)
					var stale_ok: bool = _cursor_mode == "travel" and cursor_cell() == tgt_b and prim != "" and row0_b.find(prim) >= 0 and row0_b.find("unexplored") < 0
					if not stale_ok:
						print("SELFTEST debug travel after interrupt: tgt_b=", tgt_b, " cursor=", cursor_cell(), " mode=", _cursor_mode, " prim='", prim, "' row0='", row0_b, "'")
					_st_check(fails, stale_ok, "travel after an interrupted travel: NetHack's cursor starts on the hero and describes the newly picked cell '%s' (not the cached old destination / 'unexplored')" % prim.substr(0, 40))
					if _cursor_mode != "":
						hud.map_action.emit("cursor_cancel")
						await _sleep(0.35)
				else:
					print("SELFTEST note: could not interrupt a travel / no second travel target; stale-destination travel check skipped")
					if _cursor_mode != "":
						hud.map_action.emit("cursor_cancel")
						await _sleep(0.3)
			else:
				print("SELFTEST note: no far travel target for the interrupted-travel check; skipped")
		# dismiss any --More-- page that combat during travel may have opened
		for i in 6:
			if not bool(_prompt_data.get("visible", false)):
				break
			if bool(_prompt_data.get("more", false)):
				hud.more_pressed.emit()
			else:
				hud.answer_pressed.emit("\u001b")
			await _sleep(0.35)
	else:
		print("SELFTEST note: no travel target 2..8 steps away on known floor; travel check skipped")
		if _cursor_mode != "":
			hud.map_action.emit("cursor_cancel")
			await _sleep(0.3)
	hud.map_button.pressed.emit()
	await _frames(3)
	_st_check(fails, not map_open and not hud.map_overlay.visible, "Map button closes the map")

	# ---- farlook ; without the map: look bar, Ahead, tap on the 3D view, Open map
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open and _cursor_mode == "" and not _walk_inflight, 2500)
	nh_keys(";")
	var look_started: bool = await _wait_until(func(): return _cursor_mode == "look" and hud.look_panel.visible, 2000)
	await _sleep(0.35)
	var look_nomap: bool = look_started and not map_open and not hud.map_overlay.visible and not bool(_prompt_data.get("visible", true)) and hud.look_info.text != "" and hud.look_actions.get_child_count() >= 4 and hud.look_info.text == _describe_cell(nh_state.hero)
	_st_check(fails, look_nomap, "farlook (;) starts without opening the map: the look bar shows NetHack's description (%s)" % hud.look_info.text.substr(0, 60))
	var aim_c: Vector2i = nh_state.hero + player.aim_dir()
	hud.map_action.emit("look_ahead")
	await _sleep(0.45)
	var ahead_ok: bool = _cursor_mode == "look" and cursor_cell() == aim_c and hud.look_info.text == _describe_cell(aim_c) and not map_open and hud.look_panel.visible
	_st_check(fails, ahead_ok, "Ahead moves the farlook cursor to the square in front of the hero (%s: %s)" % [str(aim_c), hud.look_info.text.substr(0, 50)])
	# face an open direction: a wall right in front of the hero can make every
	# tap ray land on the same wall square, so turn to a free neighbour first
	var open_dir: Vector2i = _free_dir_from_hero()
	if open_dir != Vector2i.ZERO:
		player.yaw = _dir_to_yaw(open_dir)
		await _frames(3)
		aim_c = nh_state.hero + player.aim_dir()
	# tap / click on the 3D view: try a few points off the centre until the cell under the ray differs from the aimed square
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var tapped_c: Vector2i = cursor_cell()
	var tap_ok := false
	# a wall right in front of the hero makes every centre ray hit the aimed square:
	# try points further out as well until a click lands on another square
	for fp in [Vector2(0.35, 0.62), Vector2(0.65, 0.62), Vector2(0.5, 0.78), Vector2(0.28, 0.45),
			Vector2(0.15, 0.35), Vector2(0.85, 0.35), Vector2(0.2, 0.55), Vector2(0.8, 0.55),
			Vector2(0.1, 0.25), Vector2(0.9, 0.25), Vector2(0.4, 0.2), Vector2(0.6, 0.2)]:
		player_click(Vector2(vp.x * float(fp.x), vp.y * float(fp.y)))
		await _sleep(0.4)
		tapped_c = cursor_cell()
		if _cursor_mode == "look" and _valid_map_cell(tapped_c) and tapped_c != aim_c and hud.look_info.text == _describe_cell(tapped_c):
			tap_ok = true
			break
	_st_check(fails, tap_ok, "a tap / click on the 3D view moves the farlook cursor to that square (%s: %s)" % [str(tapped_c), hud.look_info.text.substr(0, 50)])
	var sel_desc: String = _describe_cell(tapped_c)
	hud.map_action.emit("look_map")
	await _frames(3)
	_st_check(fails, map_open and hud.map_overlay.visible and _cursor_mode == "look" and not hud.look_panel.visible and hud.map_info.text == sel_desc and hud.map_actions.get_child_count() >= 2, "farlook 'Open map' opens the big map with the same cursor and description")
	hud.map_action.emit("cursor_select")
	await _sleep(0.5)
	for i in 6:
		if not bool(_prompt_data.get("visible", false)):
			break
		if bool(_prompt_data.get("more", false)):
			hud.more_pressed.emit()
		else:
			hud.answer_pressed.emit("\u001b")
		await _sleep(0.3)
	var key_part: String = sel_desc
	var pi: int = key_part.rfind("(")
	var pj: int = key_part.rfind(")")
	if pi >= 0 and pj > pi:
		key_part = key_part.substr(pi + 1, pj - pi - 1)
	var all_msgs: String = ("\n".join(PackedStringArray(hud.history)) + "\n" + session.term.row_text(0)).replace("\n", " ").replace("  ", " ")
	var hist_has: bool = key_part != "" and all_msgs.find(key_part) >= 0
	_st_check(fails, _cursor_mode == "" and map_open and not bool(_prompt_data.get("visible", false)) and hist_has, "Select here lets NetHack print its farlook description ('%s'); the cursor mode ends and the map stays open" % key_part.substr(0, 50))
	hud.map_button.pressed.emit()
	await _frames(3)

	# ---- minimap click / tap opens the big map (touch and mouse, real input path)
	await _st_clear_more()
	var mm_center: Vector2 = hud.minimap.get_global_rect().get_center()
	var mm_on: bool = hud.minimap.visible and hud.minimap.get_global_rect().size.x > 20.0 and not map_open
	var mt := InputEventScreenTouch.new()
	mt.index = 0
	mt.pressed = true
	mt.position = mm_center
	get_viewport().push_input(mt, true)
	await _frames(3)
	var mm_touch_open: bool = map_open and hud.map_overlay.visible
	var mt2 := InputEventScreenTouch.new()
	mt2.index = 0
	mt2.pressed = false
	mt2.position = mm_center
	get_viewport().push_input(mt2, true)
	await _frames(3)
	mm_touch_open = mm_touch_open and map_open
	hud.map_button.pressed.emit()
	await _frames(3)
	var mclick := InputEventMouseButton.new()
	mclick.button_index = MOUSE_BUTTON_LEFT
	mclick.pressed = true
	mclick.position = mm_center
	mclick.global_position = mm_center
	get_viewport().push_input(mclick, true)
	await _frames(3)
	var mm_click_open: bool = map_open and hud.map_overlay.visible
	var mup := InputEventMouseButton.new()
	mup.button_index = MOUSE_BUTTON_LEFT
	mup.pressed = false
	mup.position = mm_center
	mup.global_position = mm_center
	get_viewport().push_input(mup, true)
	await _frames(3)
	mm_click_open = mm_click_open and map_open
	hud.map_button.pressed.emit()
	await _frames(3)
	_st_check(fails, mm_on and mm_touch_open and mm_click_open and not map_open, "tapping / clicking the minimap opens the big map (touch and mouse)")
	# Android sends a touch AND an emulated mouse click (emulate_mouse_from_touch)
	# at the same point: the map opened by the touch must stay open, also when
	# the tap is away from the centre of the minimap
	var mm_corner_hit := 0
	var mm_corner_n := 0
	for off in [Vector2(0.24, 0.26), Vector2(0.78, 0.3), Vector2(0.3, 0.76), Vector2(0.74, 0.72)]:
		if map_open:
			hud.map_button.pressed.emit()
			await _frames(2)
		var mr: Rect2 = hud.minimap.get_global_rect()
		var tp: Vector2 = mr.position + mr.size * (off as Vector2)
		mm_corner_n += 1
		var mtouch := InputEventScreenTouch.new()
		mtouch.index = 0
		mtouch.pressed = true
		mtouch.position = tp
		get_viewport().push_input(mtouch, true)
		var emu := InputEventMouseButton.new()
		emu.device = InputEvent.DEVICE_ID_EMULATION
		emu.button_index = MOUSE_BUTTON_LEFT
		emu.pressed = true
		emu.position = tp
		emu.global_position = tp
		get_viewport().push_input(emu, true)
		var emu_up := InputEventMouseButton.new()
		emu_up.device = InputEvent.DEVICE_ID_EMULATION
		emu_up.button_index = MOUSE_BUTTON_LEFT
		emu_up.pressed = false
		emu_up.position = tp
		emu_up.global_position = tp
		get_viewport().push_input(emu_up, true)
		var tup := InputEventScreenTouch.new()
		tup.index = 0
		tup.pressed = false
		tup.position = tp
		get_viewport().push_input(tup, true)
		await _frames(3)
		if map_open and hud.map_overlay.visible:
			mm_corner_hit += 1
		else:
			print("SELFTEST debug minimap emulated tap at ", tp, " closed the map again")
		if map_open:
			hud.map_button.pressed.emit()
			await _frames(2)
	_st_check(fails, mm_corner_hit == mm_corner_n, "a touch on the minimap followed by Godot's emulated mouse click keeps the big map open, at any point of the minimap (%d/%d)" % [mm_corner_hit, mm_corner_n])

	# ---- popup command keyboard (gurr-style layout: abc / sym / meta / ctrl)
	var layouts_ok := true
	for lname in ["abc", "sym", "meta", "ctrl"]:
		if not NHKeyboard.LAYOUTS.has(lname) or (NHKeyboard.LAYOUTS[lname] as Array).size() != 4:
			layouts_ok = false
	_st_check(fails, layouts_ok, "popup keyboard has the 4 gurr layers (abc, ?123, Meta, Ctrl) with 4 rows each")
	# every key on the Meta / Ctrl layers sends its bytes (the layer entries carry
	# their data directly: {"ctrl": 4}, {"meta": "a"})
	# every row of every layer fits the keyboard width (10 units max), and the
	# letter page (?123 is the second layer) has a wide Space bar: typed answers
	# such as wishes and names take a space without switching layers
	var rows_fit := true
	for ln in NHKeyboard.LAYOUTS.keys():
		for row in NHKeyboard.LAYOUTS[ln]:
			var row_units := 0.0
			for e in row:
				row_units += float(e[1])
			if row_units > 10.001:
				rows_fit = false
				print("SELFTEST debug keyboard row: ", ln, " units=", row_units)
	var abc_space_units := 0.0
	var abc_space_act = null
	for e in NHKeyboard.LAYOUTS["abc"][3]:
		if typeof(e[2]) == TYPE_DICTIONARY and str((e[2] as Dictionary).get("a", "")) == "SPACE":
			abc_space_units = float(e[1])
			abc_space_act = e[2]
	var kb_test := NHKeyboard.new()
	add_child(kb_test)
	var kb_sent: Array = []
	kb_test.key_pressed.connect(func(t: String): kb_sent.append(t))
	var space_ok := false
	if abc_space_act != null:
		kb_test.layer = "abc"
		kb_test._build_layer()
		kb_test._on_key("Space", abc_space_act)
		space_ok = abc_space_units >= 2.5 and abc_space_units <= 4.0 and kb_sent.size() == 1 and str(kb_sent[0]) == " "
	kb_sent.clear()
	var ctrl_d_act = null
	var meta_c_act = null
	for row in NHKeyboard.LAYOUTS["ctrl"]:
		for e in row:
			if str(e[0]) == "^D":
				ctrl_d_act = e[2]
	for row in NHKeyboard.LAYOUTS["meta"]:
		for e in row:
			if str(e[0]) == "M-c":
				meta_c_act = e[2]
	var ctrl_d_ok := false
	if ctrl_d_act != null:
		kb_test.layer = "ctrl"
		kb_test._build_layer()
		kb_test._on_key("^D", ctrl_d_act)
		ctrl_d_ok = kb_sent.size() == 1 and str(kb_sent[0]) == "\u0004"
	var meta_ok := false
	if meta_c_act != null:
		kb_test.layer = "meta"
		kb_test._build_layer()
		kb_test._on_key("M-c", meta_c_act)
		meta_ok = kb_sent.size() == 2 and str(kb_sent[1]) == "\u001bc"
	# Shift: the letter key caps show capitals while Shift is on, the next letter
	# is sent uppercase, and Shift clears itself after that letter or any other key
	kb_test.layer = "abc"
	kb_test._build_layer()
	kb_test.shift = false
	kb_test._refresh_shift()
	var z_key = null
	for kz in kb_test._keys:
		var zb = kz.btn
		if zb != null and str(zb.cap) == "z":
			z_key = zb
	kb_test._on_key("Shift", NHKeyboard.SHIFT)
	var cap_on: bool = kb_test.shift and z_key != null and bool(z_key.active)
	kb_sent.clear()
	kb_test._on_key("z", "z")
	var cap_sent: bool = kb_sent.size() == 1 and str(kb_sent[0]) == "Z" and not kb_test.shift and z_key != null and not bool(z_key.active)
	kb_sent.clear()
	kb_test._on_key("Shift", NHKeyboard.SHIFT)
	kb_test._on_key("DEL", NHKeyboard.DEL)
	var shift_del_ok: bool = kb_sent.size() == 1 and str(kb_sent[0]) == "\u007f" and not kb_test.shift
	# safe-area insets (phone notch / rounded corners) move the outermost keys in:
	# the 10-unit bottom row starts at MARGIN + safe_left and ends at
	# width - MARGIN - safe_right, never under a rounded corner.
	kb_test.size = Vector2(1280.0, NHKeyboard.KB_H)
	kb_test.safe_left = 30.0
	kb_test.safe_right = 12.0
	kb_test.layer = "abc"
	kb_test._build_layer()
	kb_test._layout()
	var kb_edge_ok := true
	var kb_bottom_keys := 0
	for kk in kb_test._keys:
		var kb_b: Button = kk.btn
		if int(kk.row) == 3:
			kb_bottom_keys += 1
			if kb_b.position.x < 35.5 or kb_b.position.x + kb_b.size.x > 1280.0 - 17.5:
				kb_edge_ok = false
		if kb_b.position.x < 35.5 or kb_b.position.x + kb_b.size.x > 1280.0 - 17.5:
			kb_edge_ok = false
	kb_test.queue_free()
	_st_check(fails, cap_on and cap_sent and shift_del_ok, "popup keyboard Shift shows capitals on the letter key caps, sends the capital (z -> Z), clears after the letter, and does not stay on after DEL")
	_st_check(fails, kb_edge_ok and kb_bottom_keys == 7, "popup keyboard keeps its rows inside the display safe area: the bottom row (%d keys) aligns to the 6 px margin plus the left/right safe-area insets" % kb_bottom_keys)
	await _frames(1)
	_st_check(fails, ctrl_d_ok, "popup keyboard Ctrl layer sends the control byte: ^D -> NetHack ^D (kick)")
	_st_check(fails, meta_ok, "popup keyboard Meta layer sends ESC + key: M-c -> NetHack M-c (chat)")
	_st_check(fails, rows_fit, "every row of the 4 popup keyboard layers fits the 10-unit keyboard width (abc, ?123, Meta, Ctrl)")
	_st_check(fails, space_ok, "popup keyboard letter page has a wide Space bar (%.2f units) that sends \" \" to NetHack: typed answers such as wishes take spaces" % abc_space_units)
	var kick_cmd := false
	var cmd_keys := {}
	for c in NHud.COMMANDS:
		cmd_keys[str(c.keys)] = str(c.label)
		if str(c.label) == "Kick" and str(c.keys) == "\u0004" and str(c.keys) != "":
			kick_cmd = true
	var want_keys: Array = [",", "\u0004", "i", "I", "e", "q", "r", "w", "x", "X", "Q", "f", "t", "W", "T", "A",
		"P", "R", "z", "Z", "a", "d", "D", "o", "c", "\u001bf", "\u001bl", "s", ";", ":", "_", ".", ">", "<", "p", "E",
		"\u001bs", "\u001bR", "\u001bj", "\u001bp", "\u001bo", "\u001bt", "\u001bd", "\u001br", "\u001bi", "\u001bT", "\u001bm",
		"\u001bc", "\u001bu", "\u001bw", "\u001ba", "\u001be", "N", "C", "\u001bA", "\u001bC", "\u0018", "\u000f", "\u0014",
		"\u0012", "\u0010", "V", "v", "\u001bv", "?", "\u001b?", "#", "#herecmdmenu\r", "#therecmdmenu\r", "#terrain\r",
		"@", "/", "&", "\\", "`", "*", "\"", "[", "$", "=", "+", "(", ")", "^", "O", "S", "\u001bq"]
	var missing_cmds: Array = []
	for wk in want_keys:
		if not cmd_keys.has(wk):
			missing_cmds.append(wk)
	var meta_shown_ok: bool = hud._keys_shown("\u0004") == "^D" and hud._keys_shown("#loot\r") == "#loot Enter" \
		and hud._keys_shown("\u001bq") == "M-q" and hud._keys_shown("\u001b?") == "M-?" and hud._keys_shown("\u001b") == "Esc"
	_st_check(fails, kick_cmd and missing_cmds.is_empty() and NHud.COMMANDS.size() >= 87 and meta_shown_ok, "Commands menu lists all %d normal NetHack commands (quit without saving M-q, extended list M-?, engrave E, inventory by type I, history V, look at spot :, autopickup @, whatis /, whatdoes &, equipment/spell/tool/worn lists, ^X attributes, ^P prevmsg, ^R redraw, ^T teleport, Save, ...)%s; Meta keys show as M-x" % [NHud.COMMANDS.size(), "" if missing_cmds.is_empty() else " - missing: " + str(missing_cmds)])
	await _st_clear_more()
	hud.keys_button.pressed.emit()
	await _frames(3)
	_st_check(fails, hud.keyboard_open and hud.keyboard.visible, "Keys button opens the popup command keyboard")
	hud.keyboard_key.emit("i")
	var kb_inv: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and not (_prompt_data.get("entries", []) as Array).is_empty(), 3000)
	_st_check(fails, kb_inv, "popup keyboard sends keys to NetHack ('i' lists the inventory window)")
	if not kb_inv:
		print("SELFTEST debug kb-i: prompt=", _prompt_data, " cursor=", _cursor_mode, " dead=", dead, " running=", session.running)
		print(session.term.screen_text())
	hud.keyboard_key.emit("\u001b")
	var kb_closed: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 3000)
	if not kb_closed:
		nh_send("\u001b")
		await _sleep(0.3)
	_st_check(fails, kb_closed, "Esc from the keyboard closes the inventory window")
	hud.set_keyboard_open(false)
	await _frames(2)
	# ---- desktop keyboard: modifier keys become NetHack keys, frontend and walk
	# (arrow) keys stay with the player; W A S D are plain NetHack command keys
	var ek_d := InputEventKey.new()
	ek_d.keycode = KEY_D
	ek_d.ctrl_pressed = true
	ek_d.pressed = true
	var ek_esc := InputEventKey.new()
	ek_esc.keycode = KEY_ESCAPE
	ek_esc.pressed = true
	var ek_shift_w := InputEventKey.new()
	ek_shift_w.keycode = KEY_W
	ek_shift_w.shift_pressed = true
	ek_shift_w.unicode = 87
	ek_shift_w.pressed = true
	var ek_w := InputEventKey.new()
	ek_w.keycode = KEY_W
	ek_w.unicode = 119
	ek_w.pressed = true
	var ek_alt_a := InputEventKey.new()
	ek_alt_a.keycode = KEY_A
	ek_alt_a.alt_pressed = true
	ek_alt_a.pressed = true
	var ek_a := InputEventKey.new()
	ek_a.keycode = KEY_A
	ek_a.unicode = 97
	ek_a.pressed = true
	var ek_s := InputEventKey.new()
	ek_s.keycode = KEY_S
	ek_s.unicode = 115
	ek_s.pressed = true
	var ek_plain_d := InputEventKey.new()
	ek_plain_d.keycode = KEY_D
	ek_plain_d.unicode = 100
	ek_plain_d.pressed = true
	var ek_shift_x := InputEventKey.new()
	ek_shift_x.keycode = KEY_X
	ek_shift_x.shift_pressed = true
	ek_shift_x.unicode = 88
	ek_shift_x.pressed = true
	_st_check(fails, _key_to_nh(ek_d) == "\u0004" and _key_to_nh(ek_alt_a) == "\u001ba" and _key_to_nh(ek_esc) == "\u001b", "desktop keyboard: Ctrl+D becomes ^D (kick), Alt+A becomes M-a, and Esc reaches NetHack when no panel is open")
	_st_check(fails, _key_to_nh(ek_w) == "w" and _key_to_nh(ek_a) == "a" and _key_to_nh(ek_s) == "s" and _key_to_nh(ek_d) == "\u0004" and _key_to_nh(ek_plain_d) == "d" and _key_to_nh(ek_shift_w) == "W" and _key_to_nh(ek_shift_x) == "X", "desktop keyboard: W A S D go to NetHack as typed (w wield, a apply, s search, d drop); Shift gives the uppercase commands (W wear, X two-weapon)")
	# plain W reaches NetHack: it opens the wield prompt
	await _st_clear_more()
	_unhandled_input(ek_w)
	var wield_prompt: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).to_lower().find("wield") >= 0, 3000)
	_st_check(fails, wield_prompt, "desktop keyboard: plain W runs NetHack's wield command (prompt '%s')" % str(_prompt_data.get("title", "")).substr(0, 40))
	if wield_prompt:
		hud.answer_pressed.emit("\u001b")
		var wield_closed: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 3000)
		if not wield_closed:
			nh_send("\u001b")
			await _sleep(0.3)
	else:
		nh_send("\u001b")
		await _sleep(0.3)
	await _st_clear_more()
	# ---- Android Back with a NetHack prompt open cancels the prompt (Esc)
	# instead of saving and leaving the game
	hud.keyboard_key.emit("w")
	var back_prompt: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).to_lower().find("wield") >= 0, 3000)
	# first Back only hides the keyboard the prompt opened; the prompt stays
	var back_kb_hid := false
	if back_prompt and hud.keyboard_open:
		_on_back_pressed()
		await _frames(2)
		back_kb_hid = not hud.keyboard_open and bool(_prompt_data.get("visible", false))
	var back_cancelled := false
	if back_prompt:
		# second Back cancels NetHack's prompt with Esc (no save / exit)
		_on_back_pressed()
		back_cancelled = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)) and not hud.prompt_panel.visible and _typing_prefix == "" and session.running and not _saving, 3000)
		if not back_cancelled:
			nh_send("\u001b")
			await _sleep(0.3)
	else:
		nh_send("\u001b")
		await _sleep(0.3)
	var esc_pair_ok: bool = _altmeta_keys("\u001b", false) == "\u001b\u001b" and _altmeta_keys("\u001b", true) == "\u001b" and _altmeta_keys("\u001bc") == "\u001bc" and _altmeta_keys("a\u001b") == "a\u001b\u001b"
	await _st_clear_more()
	_st_check(fails, esc_pair_ok, "Esc reaches NetHack correctly with altmeta: twice in the top-level command loop (no eaten next command), once while a prompt/menu is open, while ESC+key stays a Meta key (M-c)")
	_st_check(fails, back_prompt and (not hud.keyboard_open or back_kb_hid) and back_cancelled, "Back with an open NetHack prompt: first hides the keyboard, then cancels the prompt with Esc and closes the panel; the game keeps running and does not save/exit")
	await _st_clear_more()
	# ---- Ctrl+D (kick) from the popup keyboard: NetHack asks "In what
	# direction?" and the HUD offers the 3x3 direction pad (keyboard stays up)
	await _st_clear_more()
	hud.set_keyboard_open(true)
	await _frames(2)
	if ctrl_d_act != null:
		hud.keyboard.layer = "ctrl"
		hud.keyboard._build_layer()
		await _frames(1)
		hud.keyboard._on_key("^D", ctrl_d_act)
	else:
		hud.keyboard_key.emit("\u0004")
	var kick_prompt: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("directions", false)) and str(_prompt_data.get("title", "")).to_lower().find("direction") >= 0, 2500)
	await _frames(2)
	_st_check(fails, kick_prompt and hud.prompt_dirs.visible and hud.prompt_panel.visible, "Ctrl+D (kick) from the popup keyboard asks for a direction; the HUD shows the 3x3 direction pad (%s)" % str(_prompt_data.get("title", "")))
	if kick_prompt:
		hud.answer_pressed.emit("\u001b")
		var kick_closed: bool = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 2500)
		if not kick_closed:
			nh_send("\u001b")
			kick_closed = await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 1500)
		_st_check(fails, kick_closed, "Esc cancels the kick direction prompt and the panel closes")
	else:
		hud.keyboard_key.emit("\u001b")
		await _sleep(0.3)
	hud.set_keyboard_open(false)
	hud.keyboard.reset_layer()
	await _frames(2)

	# ---- view toggle still works
	player.toggle_view()
	await _sleep(0.2)
	_st_check(fails, player.third_person and player.avatar.visible and camera.position.distance_to(player.position) > 1.5, "third-person view shows the knight avatar")
	player.toggle_view()
	await _sleep(0.2)
	_st_check(fails, not player.third_person and not player.avatar.visible, "first-person view hides the avatar")

	# ---- Menu button: saves the running game (NetHack's own save command
	# S -> Really save? -> y), stores the save file in the character's slot
	# (user://saves/<id>) and opens the main menu
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not _walk_inflight and not player.nh_busy() and dungeon.cell_of(player.position) == nh_state.hero and not bool(_prompt_data.get("visible", true)), 3000)
	var slot1 := NHSaves.id_for(name1)
	var slot2 := NHSaves.id_for(name2)
	var s_hero := nh_state.hero
	var s_moves := nh_state.moves
	var s_depth := nh_state.depth
	var s_hp := nh_state.hp
	hud.menu_pressed.emit()
	var saving_now: bool = _saving
	var in_menu: bool = await _wait_until(func(): return not _saving and not _restoring and hud.main_menu_open and not session.running and not NHSaves.find(slot1).is_empty(), 15000)
	var m1 := NHSaves.find(slot1)
	var blob1: PackedByteArray = NHSaves.read_blob(slot1)
	_st_check(fails, saving_now and in_menu, "Menu button runs NetHack's save command and opens the main menu (slot user://saves/%s)" % slot1)
	_st_check(fails, not m1.is_empty() and blob1.size() > 1000 and str(m1.get("name", "")) == name1 and int(m1.get("moves", -1)) == s_moves and int(m1.get("depth", -1)) == s_depth and int(m1.get("hp", -1)) == s_hp, "the slot holds the real NetHack save file (%d bytes) with the character name, level, turns and HP" % blob1.size())
	await _frames(3)
	var alive_after := 0
	for m in monsters:
		if is_instance_valid(m):
			alive_after += 1
	_st_check(fails, hud.main_menu_open and hud.menu_overlay.visible and not nh_started and not session.running and alive_after == 0 and dungeon.cells.is_empty(), "in the main menu the old game is stopped: level cleared, no NetHack process, menu overlay visible")
	_st_check(fails, not hud.info_panel.visible and not hud.button_bar.visible and not hud.quick_bar.visible and not hud.minimap.visible, "the main menu hides the in-game controls")
	_st_check(fails, str(hud.menu_status.text).find("Saved " + name1) >= 0, "the main menu says which character was saved ('%s')" % str(hud.menu_status.text))
	_st_check(fails, hud.menu_continue_b.visible and hud.menu_continue_b.text.find(name1) >= 0 and hud.menu_continue_b.text.find("Dlvl %d" % s_depth) >= 0, "Continue shows the latest save ('%s')" % hud.menu_continue_b.text.replace("\n", " / "))
	var row_ok := false
	for ch in hud.menu_saves_list.get_children():
		for sub in ch.get_children():
			var lb := sub as Button
			if lb != null and lb.text.find(name1) >= 0 and lb.text.find("Dlvl %d" % s_depth) >= 0:
				row_ok = true
	_st_check(fails, row_ok and hud.menu_saves_list.get_child_count() == NHSaves.list().size(), "the main menu lists the saved character with a Load row (%d rows)" % hud.menu_saves_list.get_child_count())

	# ---- Continue (main menu): loads the latest save; NetHack restores the
	# level, stats, inventory and turn counter itself
	hud.main_menu_continue.emit()
	var loaded1: bool = await _wait_until(func(): return not _restoring and nh_started and nh_state.valid and not hud.main_menu_open, 15000)
	await _st_clear_more()
	await _frames(2)
	_st_check(fails, loaded1 and _save_name == name1 and nh_state.moves == s_moves and nh_state.depth == s_depth and nh_state.hp == s_hp and dungeon.cells.size() >= 4, "Continue loads the save of '%s': same turn %d, Dlvl %d, HP %d, level built" % [name1, nh_state.moves, nh_state.depth, nh_state.hp])
	var load_note := false
	for hline in hud.history:
		if str(hline).find("Loaded " + name1) >= 0:
			load_note = true
	_st_check(fails, load_note and hud.playing and hud.button_bar.visible and hud.info_panel.visible and not hud.menu_overlay.visible, "after loading, the game controls are back and the HUD log names the loaded save ('%s')" % str(hud.messages[hud.messages.size() - 1] if not hud.messages.is_empty() else ""))

	# ---- Menu again, then New character: a name that already has a save is
	# refused on the name entry page; a free name goes straight to NetHack's
	# character question (no "Who are you?")
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not _walk_inflight and not player.nh_busy() and dungeon.cell_of(player.position) == nh_state.hero and not bool(_prompt_data.get("visible", true)), 3000)
	hud.menu_pressed.emit()
	var back_in_menu: bool = await _wait_until(func(): return not _saving and not _restoring and hud.main_menu_open and not session.running, 15000)
	_st_check(fails, back_in_menu, "Menu button saves again and returns to the main menu")
	hud.main_menu_new.emit()
	await _frames(2)
	hud.keyboard_key.emit(name1)
	await _frames(2)
	hud.name_start.emit()
	await _frames(3)
	var dup_msg := str(hud.name_msg_label.text)
	_st_check(fails, _menu_name_active and dup_msg.find("already exists") >= 0 and not session.running and not nh_started, "a name that already has a save is refused on the name entry page ('%s')" % dup_msg.substr(0, 56))
	hud.keyboard_key.emit("b")
	await _frames(2)
	_st_check(fails, _menu_name == name2, "typing after the message continues the name ('%s')" % _menu_name)
	hud.name_start.emit()
	var second_started: bool = await _wait_until(func(): return session.running and not hud.main_menu_open and bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).find("pick character") >= 0, 15000)
	_st_check(fails, second_started and _save_name == name2 and not hud.keyboard_open and not session.term.has_text("Who are you?"), "New character with a free name '%s' starts NetHack at the character question (NetHack's own 'Who are you?' prompt is skipped)" % name2)
	var restarted: bool = await _auto_start_game(15000)
	await _st_clear_more()
	await _wait_until(func(): return dungeon.cells.size() >= 4 and nh_started, 4000)
	await _frames(3)
	_st_check(fails, restarted and nh_started and nh_state.valid and _save_name == name2 and dungeon.cells.size() >= 4, "second game: the character picker starts the game and the level is built again (%d cells)" % dungeon.cells.size())

	# ---- no saving while you play: NetHack's save command is save-and-exit
	# ("Be seeing you..."), so an autosave would stop and rebuild the game in
	# the middle of a walk. The game saves only when you leave it: Menu button,
	# app to the background, window close.
	_st_check(fails, not hud.main_menu_open and not hud.menu_overlay.visible, "in-game there is no saves list and no New game button: saves are reachable on the main menu only")
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 2500)
	var idle_from: int = nh_state.moves
	var idle_stalls := 0
	var save_started := false
	var saw_bye := false
	# extra iterations: a monster turn can open a --More-- page that eats a
	# search key (any key dismisses the page), so some presses do not count
	for i in 20 + 30:
		if _saving or _restoring or not nh_started:
			save_started = true
			break
		if bool(_prompt_data.get("visible", false)):
			# a page or a prompt from a monster turn in the way: clear it
			if bool(_prompt_data.get("more", false)):
				hud.more_pressed.emit()
			elif not bool(_prompt_data.get("need_input", false)):
				hud.answer_pressed.emit("\u001b")
			await _sleep(0.25)
			continue
		var m_before: int = nh_state.moves
		nh_send("s")          # search: a safe turn-passing command
		var adv: bool = await _wait_until(func(): return nh_state.moves > m_before or _saving or _restoring or not nh_started, 2500)
		if not adv and not _saving and not _restoring:
			idle_stalls += 1
			print("SELFTEST debug idle turns stall: i=", i, " moves=", nh_state.moves, " prompt=", _prompt_data, " kb=", hud.keyboard_open, " row0=", session.term.row_text(0).strip_edges())
		if session.term.has_text("Be seeing you") or session.term.has_text("Saving..."):
			saw_bye = true
		await _sleep(0.05)
		await _st_clear_more()
		if nh_state.moves >= idle_from + 20:
			break
	var idle_turns: int = nh_state.moves - idle_from
	var log_bye := false
	var log_auto := false
	for hline in hud.history:
		var hs := str(hline)
		if hs.find("Be seeing you") >= 0 or hs.find("Saving...") >= 0:
			log_bye = true
		if hs.find("Autosaved") >= 0 or hs.find("Game saved") >= 0:
			log_auto = true
	_st_check(fails, idle_turns >= 20 and not save_started and not _saving and not _restoring and nh_started and session.running and NHSaves.find(slot2).is_empty() and not saw_bye and not log_bye and not log_auto, "playing %d turns saves nothing and never interrupts the game (no 'Be seeing you...', no save started, no slot written)" % idle_turns)
	if idle_stalls > 0:
		print("SELFTEST note: ", idle_stalls, " search turns were eaten by monster --More-- pages")

	# ---- Menu button while a NetHack prompt is open: the pending save closes
	# the prompt (Esc), runs NetHack's save command quietly and opens the menu
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 2500)
	nh_send("i")
	var inv_open: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and not hud.main_menu_open, 3000)
	var s_moves2 := nh_state.moves
	var s_depth2 := nh_state.depth
	var s_hp2 := nh_state.hp
	hud.menu_pressed.emit()
	var menu_while_prompt: bool = await _wait_until(func(): return not _saving and not _restoring and hud.main_menu_open and not session.running and not NHSaves.find(slot2).is_empty(), 15000)
	var m2 := NHSaves.find(slot2)
	var blob2: PackedByteArray = NHSaves.read_blob(slot2)
	var alive_after2 := 0
	for m in monsters:
		if is_instance_valid(m):
			alive_after2 += 1
	_st_check(fails, inv_open and menu_while_prompt and alive_after2 == 0 and not nh_started, "Menu button with the inventory prompt open closes the prompt, saves and opens the main menu")
	_st_check(fails, not m2.is_empty() and blob2.size() > 1000 and str(m2.get("name", "")) == name2 and int(m2.get("moves", -1)) == s_moves2 and int(m2.get("depth", -1)) == s_depth2 and int(m2.get("hp", -1)) == s_hp2, "the slot holds the real NetHack save file (%d bytes) with the character name, level, turns and HP" % blob2.size())
	_st_check(fails, str(hud.menu_status.text).find("Saved " + name2) >= 0 and hud.menu_continue_b.visible, "the main menu says which character was saved ('%s')" % str(hud.menu_status.text))
	# ---- two saves on the main menu: both rows listed, Delete removes one,
	# Load restores the other; nothing can be deleted inside a running game
	hud.menu_pressed.emit()
	var two_in_menu: bool = await _wait_until(func(): return not _saving and not _restoring and hud.main_menu_open and not session.running, 15000)
	await _frames(3)
	var list2: Array = NHSaves.list()
	var rows2: int = hud.menu_saves_list.get_child_count()
	var cont_text := hud.menu_continue_b.text
	var rows_have_both := false
	for ch in hud.menu_saves_list.get_children():
		for sub in ch.get_children():
			var lb2 := sub as Button
			if lb2 != null and (lb2.text.find(name1) >= 0 or lb2.text.find(name2) >= 0):
				rows_have_both = true
	_st_check(fails, two_in_menu and list2.size() == 2 and rows2 == 2 and rows_have_both, "main menu lists both saved characters: '%s' and '%s' (%d rows)" % [name1, name2, rows2])
	_st_check(fails, cont_text.find("Continue") >= 0 and (cont_text.find(name1) >= 0 or cont_text.find(name2) >= 0), "Continue shows the latest save ('%s')" % cont_text.replace("\n", " / "))
	# Delete the second character's save from the list
	hud.main_menu_delete.emit(slot2)
	await _frames(3)
	_st_check(fails, NHSaves.find(slot2).is_empty() and not NHSaves.find(slot1).is_empty() and hud.main_menu_open and hud.menu_saves_list.get_child_count() == 1 and str(hud.menu_status.text).find("Deleted") >= 0, "Delete on the main menu removes only that save; the other save stays ('%s')" % str(hud.menu_status.text))
	# Load the first character's save from the main menu list
	var s1_moves := int(NHSaves.find(slot1).get("moves", 0))
	var s1_depth := int(NHSaves.find(slot1).get("depth", 0))
	hud.main_menu_load.emit(slot1)
	var loaded1b: bool = await _wait_until(func(): return not _restoring and nh_started and nh_state.valid and _save_name == name1 and not hud.main_menu_open, 15000)
	await _st_clear_more()
	await _frames(2)
	_st_check(fails, loaded1b and nh_state.moves == s1_moves and nh_state.depth == s1_depth and dungeon.cells.size() >= 4 and hud.playing and hud.info_panel.visible, "Load in the main menu list restores the save of '%s' (turn %d, Dlvl %d) and the game controls are back" % [name1, nh_state.moves, nh_state.depth])
	var load_note2 := false
	for hline in hud.history:
		if str(hline).find("Loaded " + name1) >= 0:
			load_note2 = true
	_st_check(fails, load_note2, "the HUD log says which save was loaded")
	# ---- app to the background (Android home / app switch): the game saves
	# quietly; coming back reloads that save at the same turn and cell
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not _walk_inflight and not player.nh_busy() and dungeon.cell_of(player.position) == nh_state.hero and not bool(_prompt_data.get("visible", true)), 3000)
	var bg_moves: int = nh_state.moves
	var bg_hero := nh_state.hero
	_notification(NOTIFICATION_APPLICATION_PAUSED)
	var bg_slot := NHSaves.find(slot1)
	var bg_saved: bool = not _saving and not _restoring and not session.running and _resume_slot == slot1 and int(bg_slot.get("moves", -1)) == bg_moves and not hud.main_menu_open
	_notification(NOTIFICATION_APPLICATION_RESUMED)
	var bg_loaded: bool = await _wait_until(func(): return not _restoring and nh_started and nh_state.valid and not hud.main_menu_open, 15000)
	await _st_clear_more()
	await _frames(2)
	var bg_log_loaded := false
	for hline in hud.history:
		if str(hline).find("Loaded ") >= 0:
			bg_log_loaded = true
	_st_check(fails, bg_saved and bg_loaded and nh_state.moves == bg_moves and nh_state.hero == bg_hero and hud.playing and hud.info_panel.visible, "app in the background: the game saves quietly (turn %d); coming back reloads the save at the same turn and cell (%s)" % [bg_moves, str(bg_hero)])
	_st_check(fails, not bg_log_loaded, "the reload after the background stores no 'Loaded ...' note into the HUD log")

	# ---- NetHack's own save command (Shift+S, then y) typed by the player:
	# NetHack exits with its save file; the frontend stores it in the slot and
	# opens the main menu, so the progress is not lost
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not _walk_inflight and not player.nh_busy() and dungeon.cell_of(player.position) == nh_state.hero and not bool(_prompt_data.get("visible", true)), 3000)
	var own_moves: int = nh_state.moves
	nh_send("S")
	var really: bool = await _wait_until(func(): return session.term.has_text("Really save?"), 3000)
	if really:
		hud.answer_pressed.emit("y")
	var own_done: bool = await _wait_until(func(): return not _saving and not _restoring and hud.main_menu_open and not session.running, 15000)
	var own_slot := NHSaves.find(slot1)
	await _frames(2)
	var own_ok: bool = really and own_done and not own_slot.is_empty() and int(own_slot.get("moves", -1)) == own_moves and str(hud.menu_status.text).find("Saved " + name1) >= 0
	if not own_ok:
		var pso: Array = []
		OS.execute("ps", ["-o", "pid,stat,wchan:24,comm", "--ppid", str(OS.get_process_id())], pso)
		print("SELFTEST debug own save: really=", really, " own_done=", own_done, " own_moves=", own_moves, " slot=", own_slot, " status='", hud.menu_status.text, "' prompt=", _prompt_data, " running=", session.running, " ended=", _ended, " saving=", _saving, " menu=", hud.main_menu_open, " files=", session.save_files(), " ps=", pso)
		print(session.term.screen_text())
	_st_check(fails, own_ok, "NetHack's own save command (Shift+S, then y) stores the save in the slot and opens the main menu (turn %d)" % int(own_slot.get("moves", -1)))
	# cleanup: delete the last test slot from the menu
	hud.main_menu_delete.emit(slot1)
	await _frames(3)
	_st_check(fails, NHSaves.find(slot1).is_empty() and NHSaves.find(slot2).is_empty() and hud.main_menu_open and hud.menu_saves_list.get_child_count() == 1 and not hud.menu_continue_b.visible, "test save slots are removed again: the empty main menu shows no Continue button and lists no saves")
	_saves = NHSaves.list()

	# ---- status effects in the real game (wizard / debug mode, selftest only:
	# a temporary sysconf allows it, restored on the next normal start)
	await _st_status_effects(fails)

	if fails.is_empty():
		print("SELFTEST OK")
		get_tree().quit(0)
	else:
		print("SELFTEST FAILED (%d): %s" % [fails.size(), str(fails)])
		get_tree().quit(1)


## Selftest (wizard mode only): wish for `item` with Ctrl+W and return the
## inventory letter of the new item ("" when the wish failed).
func _st_wish_item(item: String) -> String:
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 2500)
	var before := {}
	for it in nh_state.inventory:
		before[str(it.letter)] = true
	nh_send("\u0017")             # Ctrl+W: wizard mode "wish for something"
	var asked: bool = await _wait_until(func(): return session.term.has_text("For what do you wish"), 3000)
	if not asked:
		print("SELFTEST debug wish: no wish prompt for '", item, "'; row0=", session.term.row_text(0).strip_edges(), " row23=", session.term.row_text(23).strip_edges(), " prompt=", _prompt_data)
		return ""
	nh_send(item + "\r")
	var t0 := Time.get_ticks_msec()
	var letter := ""
	while Time.get_ticks_msec() - t0 < 3000:
		await get_tree().process_frame
		if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			hud.more_pressed.emit()
		for it in nh_state.inventory:
			if not before.has(str(it.letter)):
				letter = str(it.letter)
				break
		if letter != "":
			break
		await _sleep(0.03)
	await _st_clear_more()
	await _frames(2)
	return letter


## Selftest: quaff the inventory item `letter` with NetHack's q command and
## wait for the turn (pages are dismissed meanwhile).
func _st_quaff(letter: String) -> bool:
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 2500)
	var m0: int = nh_state.moves
	nh_send("q")
	var t_q := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_q < 2500:
		await get_tree().process_frame
		if bool(_prompt_data.get("visible", false)) or session.term.has_text("quaff"):
			break
		await _sleep(0.03)
	await _sleep(0.15)
	nh_send(letter)
	var t0 := Time.get_ticks_msec()
	var free_t0 := -1
	var drank := false
	while Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
		if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			hud.more_pressed.emit()
		# Potion appearances are shuffled: a potion that looks "smoky" can hold a
		# djinni and open a wish prompt ("You may wish for an object."). Decline
		# the wish so the test still sees the potion's own effect.
		if bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")) == "For what do you wish?":
			nh_send("nothing\r")
			await _sleep(0.3)
			continue
		if nh_state.moves > m0 and not bool(_prompt_data.get("visible", true)) and not _walk_inflight:
			drank = true
			break
		# A "Fast" hero (some roles are quick from level 1) gets a free action
		# now and then: NetHack uses the potion and applies the effect but takes
		# no turn. Then the potion is gone from the pack and the game is back at
		# the command prompt, quiet. Count that as a finished quaff too.
		var used_up := true
		for it in nh_state.inventory:
			if str(it.letter) == letter:
				used_up = false
				break
		if used_up and not bool(_prompt_data.get("visible", true)) and not _walk_inflight and not session.term.has_text("--More--"):
			if free_t0 < 0:
				free_t0 = Time.get_ticks_msec()
			elif Time.get_ticks_msec() - free_t0 >= 800:
				drank = true
				break
		else:
			free_t0 = -1
		await _sleep(0.04)
	await _st_clear_more()
	await _frames(2)
	return drank


## Selftest: take one turn with NetHack's s (search) command and wait for the
## turn counter. A pending --More-- page or prompt is cleared first; if the key
## was eaten by a page that appeared at the same moment, it is sent again.
func _st_take_turn(timeout_ms := 2500) -> bool:
	for attempt in 4:
		# A wizard-mode "Die? [yn]" (a monster saved by "No" can attack again,
		# a multi-attack monster can kill several times in one turn): answer No
		# and keep trying; the hero must get control again.
		var gt := str(_prompt_data.get("title", ""))
		if bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false)) \
				and gt.begins_with("Die?") and ("n" in _prompt_data.get("answers", [])):
			hud.answer_pressed.emit("n")
			await _sleep(0.3)
			continue
		await _st_clear_more()
		await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open and not _walk_inflight, 2500)
		if bool(_prompt_data.get("visible", false)):
			continue
		var m0: int = nh_state.moves
		nh_send("s")
		var done := false
		var tw := Time.get_ticks_msec()
		var last_more := 0
		while Time.get_ticks_msec() - tw < timeout_ms:
			if nh_state.moves > m0 and not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open and not _walk_inflight:
				done = true
				break
			if bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false)) \
					and str(_prompt_data.get("title", "")).begins_with("Die?") \
					and ("n" in _prompt_data.get("answers", [])):
				hud.answer_pressed.emit("n")
				last_more = 0
				await _sleep(0.3)
				continue
			if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
				var noww := Time.get_ticks_msec()
				if noww - last_more > 140:
					last_more = noww
					hud.more_pressed.emit()
			await get_tree().process_frame
		if done:
			await _st_clear_more()
			await _frames(2)
			return true
	await _st_clear_more()
	return false


## Selftest (wizard mode): run EVERY command of the Commands menu through the
## real UI path (command button -> nh_keys -> NetHack). NetHack must never
## answer "unknown command": every command has to reach NetHack (new probe,
## prompt, menu, text page, cursor mode or map), and every prompt must close
## again with Esc / its default answer so nothing stays stuck.
func _st_all_commands(fails: Array, cmds: Array = []) -> void:
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open and _cursor_mode == "" and not _walk_inflight, 2500)
	await _sleep(0.15)
	var cmd_list: Array = cmds if not cmds.is_empty() else NHud.COMMANDS
	var list_name: String = "command list" if cmds.is_empty() else "wizard-mode command list"
	var bad: Array = []
	var silent: Array = []
	var n_cmd := 0
	for c in cmd_list:
		var keys := str(c.keys)
		var label := str(c.label)
		n_cmd += 1
		await _st_clear_more()
		# A prompt that arrives just after the previous command looked quiet (for
		# example a throne wish after #sit) is answered/cancelled here instead of
		# blocking every following command in the sweep.
		var clear_t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - clear_t0 < 5000:
			await _st_clear_more()
			var clearing := false
			if _cursor_mode != "":
				_cursor_cancel()
				clearing = true
			elif bool(_prompt_data.get("visible", false)):
				var clear_lbls: Dictionary = _prompt_data.get("labels", {})
				if clear_lbls.has("y") and clear_lbls.has("n"):
					hud.answer_pressed.emit("n")
				elif str(_prompt_data.get("title", "")).find("What command") >= 0:
					# NetHack's "&" single-key prompt: type an ordinary command key
					# ("s" = search): NetHack describes it and leaves the prompt in
					# one key. Esc is avoided here because NetHack's Alt/Meta mode
					# reads Esc + the next key as one Meta key ("M-\\").
					nh_send("s")
					await _sleep(0.3)
				else:
					hud.answer_pressed.emit("\u001b")
				clearing = true
			elif session.term.has_text("--More--"):
				nh_send(" ")
				clearing = true
			if not clearing and not hud.keyboard_open and not _walk_inflight and not bool(_prompt_data.get("visible", false)) and _cursor_mode == "":
				break
			await _sleep(0.18)
		if bool(_prompt_data.get("visible", false)) or _cursor_mode != "":
			print("SELFTEST debug sweep previous: before '", label, "' prompt=", _prompt_data, " cursor='", _cursor_mode, "' kb=", hud.keyboard_open, " screen:\n", session.term.screen_text())
			bad.append(label + " (could not clear the previous prompt)")
			continue
		var seq0: int = _probe_seq
		var moves0: int = nh_state.moves
		var hist0: int = hud.history.size()
		_ext_cmd_typed = ""
		_on_command_chosen(keys)
		# drive NetHack until it is quiet again (ready for the next command)
		var t0 := Time.get_ticks_msec()
		var quiet := 0
		var reacted := false
		var closed_ok := false
		while Time.get_ticks_msec() - t0 < 9000:
			await get_tree().process_frame
			if _probe_seq != seq0 or nh_state.moves != moves0 or hud.history.size() != hist0:
				reacted = true
			if _ext_cmd_active:
				quiet = 0
				continue
			if keys.begins_with("#") and _ext_cmd_typed != "":
				reacted = true
			if _cursor_mode != "":
				reacted = true
				_cursor_cancel()
				await _sleep(0.28)
				quiet = 0
				continue
			if bool(_prompt_data.get("visible", false)):
				reacted = true
				if bool(_prompt_data.get("more", false)):
					hud.more_pressed.emit()
				else:
					var lbls: Dictionary = _prompt_data.get("labels", {})
					# yes/no questions: answer "n" (never pray / climb / attack in the sweep),
					# every other prompt (direction, item, text, menu): Esc cancels it
					if lbls.has("y") and lbls.has("n"):
						hud.answer_pressed.emit("n")
					elif str(_prompt_data.get("title", "")).find("What command") >= 0:
						# "&" asks "What command?": one ordinary command key ("s") gets
						# its description and closes the prompt without Esc/Meta mode.
						nh_send("s")
						await _sleep(0.35)
					else:
						hud.answer_pressed.emit("\u001b")
				await _sleep(0.22)
				quiet = 0
				continue
			if map_open:
				reacted = true
				quiet = 0
				toggle_map()
				await _frames(2)
				continue
			if session.term.has_text("--More--"):
				reacted = true
				quiet = 0
				nh_send(" ")
				await _sleep(0.2)
				continue
			if hud.keyboard_open:
				hud.set_keyboard_open(false)
			if reacted and _probe_seq != seq0 and not _walk_inflight and not _ext_cmd_active and not bool(_prompt_data.get("visible", false)) and _cursor_mode == "" and not map_open:
				quiet += 1
				if quiet >= 3:
					closed_ok = true
					break
			else:
				quiet = 0
			await _sleep(0.04)
		if reacted == false:
			silent.append(label + " [" + keys.c_escape() + "]")
		var scr := session.term.screen_text()
		if scr.find("Unknown command") >= 0 or scr.find("unknown extended") >= 0:
			print("SELFTEST debug sweep unknown: ", label, " keys=", keys.c_escape(), " row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data, " hist=", hud.history.slice(maxi(0, hud.history.size() - 6)))
			bad.append(label + " (unknown command)")
		elif not closed_ok:
			print("SELFTEST debug sweep: ", label, " reacted=", reacted, " dseq=", _probe_seq - seq0, " dhist=", hud.history.size() - hist0, " r0='", session.term.row_text(0).strip_edges().substr(0, 40), "' typed='", _ext_cmd_typed, "' tries=", _ext_cmd_tries, " tail=", hud.history.slice(maxi(0, hud.history.size() - 3)))
			bad.append(label + " (no clean end: prompt=%s cursor=%s map=%s ext=%s)" % [str(_prompt_data.get("title", "")), _cursor_mode, str(map_open), str(_ext_cmd_active)])
			# emergency clean-up so the next command can run
			if _cursor_mode != "":
				_cursor_cancel()
			if bool(_prompt_data.get("visible", false)):
				hud.answer_pressed.emit("\u001b")
			if _ext_cmd_active:
				nh_send("\u001b")
				_ext_cmd_active = false
			if map_open:
				toggle_map()
			await _sleep(0.3)
			await _st_clear_more()
	_st_check(fails, bad.is_empty(), "all %d commands of the %s work through the real UI path (no unknown command, no stuck prompt)%s" % [n_cmd, list_name, "" if bad.is_empty() else ": " + ", ".join(PackedStringArray(bad))])
	_st_check(fails, silent.is_empty(), "every command gives a reaction from NetHack%s" % ("" if silent.is_empty() else ": no reaction: " + ", ".join(PackedStringArray(silent))))


## Selftest: status effects, inventory window, death screen and save removal in
## a real game. The game is started through new_game() with wizard_mode on, the
## same switch the main menu button sets (NetHack option playmode:debug with
## the shipped WIZARDS=* sysconf). Potions are wished with Ctrl+W, quaffed with
## q, and every effect is checked on NetHack's own status row, in the HUD status
## panel and in the game flow (turns still pass, nothing gets stuck).
func _st_status_effects(fails: Array) -> void:
	if hud.main_menu_open:
		_show_main_menu()
	await _frames(2)
	_reset_for_start()
	hud.set_main_menu(false)
	hud.set_playing(true)
	# the Wizard mode switch (here: the same flag the main menu button sets)
	# makes new_game start NetHack with playmode:debug; NetHack names the hero
	# 'wizard' itself in this mode
	wizard_mode = true
	hud.set_wizard_commands(true)
	new_game("WizardTest")
	var ok_start: bool = await _auto_start_game(15000)
	await _st_clear_more()
	await _wait_until(func(): return dungeon.cells.size() >= 4 and nh_started and not bool(_prompt_data.get("visible", true)), 5000)
	await _frames(3)
	if not (ok_start and nh_started and nh_state.valid):
		_st_check(fails, false, "status effects: a test game in NetHack's wizard mode starts")
		print("SELFTEST debug wizard start: running=", session.running, " started=", nh_started, " row0=", session.term.row_text(0), " prompt=", _prompt_data)
		print(session.term.screen_text())
		session.stop()
		_show_main_menu()
		return
	_st_check(fails, true, "status effects: a test game in NetHack's wizard mode starts (turn %d)" % nh_state.moves)

	# --- every command of the Commands menu reaches NetHack (wizard game, fresh state)
	await _st_all_commands(fails)

	# --- confusion: NetHack applies it, the HUD shows it, turns still pass
	# (blessed potions: a cursed potion of levitation drunk on the up stairs
	# makes NetHack ask "Beware, there will be no return!  Still climb?")
	var pot_c: String = await _st_wish_item("blessed potion of confusion")
	var drank_c: bool = pot_c != "" and await _st_quaff(pot_c)
	var conf_seen: bool = await _wait_until(func(): return "Confused" in hud.conditions and status_conditions(session.term.row_text(23)).has("Conf"), 3000)
	var conf_turn: bool = await _st_take_turn()
	if not conf_turn:
		print("SELFTEST debug confusion turn: row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data, " moves=", nh_state.moves, " history=", hud.history.slice(maxi(0, hud.history.size() - 4)))
	_st_check(fails, pot_c != "" and drank_c and conf_seen and hud.cond_label.visible and str(hud.cond_label.text).find("Confused") >= 0 and conf_turn, "confusion (potion of confusion): NetHack sets 'Conf', the HUD shows 'Status: Confused', turns still pass (%s)" % str(hud.conditions))

	# --- blindness
	var pot_b: String = await _st_wish_item("blessed potion of blindness")
	var drank_b: bool = pot_b != "" and await _st_quaff(pot_b)
	var blind_seen: bool = await _wait_until(func(): return "Blinded" in hud.conditions and status_conditions(session.term.row_text(23)).has("Blind"), 3000)
	var blind_turn: bool = await _st_take_turn()
	if not (pot_b != "" and drank_b and blind_seen and blind_turn and str(hud.cond_label.text).find("Blinded") >= 0):
		print("SELFTEST debug blindness: pot='", pot_b, "' drank=", drank_b, " seen=", blind_seen, " turn=", blind_turn, " label='", hud.cond_label.text, "' row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data, " moves=", nh_state.moves, " inv=", nh_state.inventory.size(), " history=", hud.history.slice(maxi(0, hud.history.size() - 6)))
	_st_check(fails, pot_b != "" and drank_b and blind_seen and blind_turn and str(hud.cond_label.text).find("Blinded") >= 0, "blindness (potion of blindness): NetHack sets 'Blind', the HUD shows 'Blinded', turns still pass (%s)" % str(hud.conditions))

	# --- hallucination
	var pot_h: String = await _st_wish_item("blessed potion of hallucination")
	var drank_h: bool = pot_h != "" and await _st_quaff(pot_h)
	var hallu_seen: bool = await _wait_until(func(): return "Hallucinating" in hud.conditions and status_conditions(session.term.row_text(23)).has("Hallu"), 3000)
	await _st_clear_more()
	if not (pot_h != "" and drank_h and hallu_seen and str(hud.cond_label.text).find("Hallucinating") >= 0):
		print("SELFTEST debug hallucination: pot='", pot_h, "' drank=", drank_h, " seen=", hallu_seen, " label='", hud.cond_label.text, "' row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data, " moves=", nh_state.moves, " history=", hud.history.slice(maxi(0, hud.history.size() - 6)))
	_st_check(fails, pot_h != "" and drank_h and hallu_seen and str(hud.cond_label.text).find("Hallucinating") >= 0, "hallucination (potion of hallucination): NetHack sets 'Hallu', the HUD shows 'Hallucinating' (%s)" % str(hud.conditions))

	# --- levitation
	var pot_l: String = await _st_wish_item("blessed potion of levitation")
	var drank_l: bool = pot_l != "" and await _st_quaff(pot_l)
	var lev_seen: bool = await _wait_until(func(): return "Levitating" in hud.conditions and status_conditions(session.term.row_text(23)).has("Lev"), 3000)
	await _st_clear_more()
	_st_check(fails, pot_l != "" and drank_l and lev_seen and str(hud.cond_label.text).find("Levitating") >= 0, "levitation (potion of levitation): NetHack sets 'Lev', the HUD shows 'Levitating' (%s)" % str(hud.conditions))

	# --- sleeping: the hero falls asleep and NetHack passes the turns by
	# itself; afterwards the game takes turns again
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 2500)
	var pot_s: String = await _st_wish_item("blessed potion of sleeping")
	var sleep_m0: int = nh_state.moves
	var drank_s: bool = pot_s != "" and await _st_quaff(pot_s)
	var sleep_m1: int = nh_state.moves
	var sleep_turn: bool = await _st_take_turn(4000)
	if not (pot_s != "" and drank_s and sleep_m1 > sleep_m0 and sleep_turn and not _saving and session.running):
		print("SELFTEST debug sleeping: pot='", pot_s, "' drank=", drank_s, " m0=", sleep_m0, " m1=", sleep_m1, " turn=", sleep_turn, " row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data, " status='", session.term.row_text(23).strip_edges(), "' hist=", hud.history.slice(maxi(0, hud.history.size() - 8)))
	_st_check(fails, pot_s != "" and drank_s and sleep_m1 > sleep_m0 and sleep_turn and not _saving and session.running, "sleeping (potion of sleeping): NetHack falls asleep and passes %d turns by itself, then takes turns again" % (sleep_m1 - sleep_m0))

	# --- every wizard-mode command of the Commands menu reaches NetHack too
	# (^W wish, ^G create a monster, ^I identify, ^E detect, ^F map, ^V level
	# teleport, #wiz... extended commands; the sweep answers prompts with n / Esc)
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open and _cursor_mode == "" and not _walk_inflight, 3000)
	var wiz_texts: Array = []
	for ch in hud.commands_grid.get_children():
		if ch is Button:
			wiz_texts.append((ch as Button).text)
	_st_check(fails, hud.wizard_commands_shown and hud.commands_wizard_label.visible and wiz_texts.size() == NHud.COMMANDS.size() + NHud.WIZARD_COMMANDS.size() \
			and ("Wish for something   [^W]" in wiz_texts) and ("Create a monster   [^G]" in wiz_texts), \
			"in the wizard-mode game the Commands menu shows NetHack's %d wizard commands below the %d normal commands (Wish for something [^W], Create a monster [^G], ...)" % [NHud.WIZARD_COMMANDS.size(), NHud.COMMANDS.size()])
	await _st_all_commands(fails, NHud.WIZARD_COMMANDS)
	# real inventory window, then save / Continue / death: the last part of the
	# wizard game (it ends with the character dead on the main menu)
	await _st_wizard_death_check(fails)
	wizard_mode = false
	hud.set_wizard_commands(false)
	_show_main_menu()
	await _frames(3)
	_st_check(fails, hud.conditions.is_empty() and not hud.cond_label.visible, "after leaving the game the status effect line is cleared (%s)" % str(hud.conditions))
	# the unpacked sysconf matches the shipped one: WIZARDS=* is part of the
	# shipped configuration and wizard mode is enabled only by playmode:debug
	var prepared: bool = session.prepare_dir()
	var shipped_sysconf: String = FileAccess.get_file_as_string("res://nethack/data/sysconf.txt")
	var sysconf_same: bool = FileAccess.get_file_as_string(session.hackdir + "/sysconf") == shipped_sysconf and shipped_sysconf.contains("WIZARDS=*")
	_st_check(fails, prepared and sysconf_same, "prepare_dir copies the shipped sysconf (with WIZARDS=*): wizard mode is enabled only through the debug-mode option of the Wizard mode switch")


## Selftest (wizard mode): create one monster with NetHack's Ctrl+G command
## ("Create a monster") through the real input path. `monster` may start with
## "tame ". Waits until the probe lists the new monster.
func _st_create_monster(monster: String) -> bool:
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 2500)
	var want_name := monster.replace("tame ", "").strip_edges().to_lower()
	var want_tame := monster.begins_with("tame ")
	nh_send("\u0007")
	var asked: bool = await _wait_until(func(): return session.term.has_text("Create what kind of monster"), 3000)
	if not asked:
		print("SELFTEST debug create monster: no prompt for '", monster, "'; row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data)
		return false
	nh_send(monster + "\r")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3500:
		await get_tree().process_frame
		if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			hud.more_pressed.emit()
		for mon in nh_state.monsters:
			var mn := str(mon.get("name", "")).replace("_", " ").to_lower()
			if mn == want_name and (not want_tame or bool(mon.get("tame", false))):
				await _st_clear_more()
				if hud.keyboard_open:
					hud.set_keyboard_open(false)
				await _frames(2)
				return true
		await _sleep(0.03)
	print("SELFTEST debug create monster: '", monster, "' not in probe; row0='", session.term.row_text(0).strip_edges(), "' monsters=", nh_state.monsters)
	return false


## Selftest (inside the wizard game): the real inventory window, then save the
## game, load it again with Continue, die to a cockatrice corpse and check the
## death banner, the end prompt and that the dead hero's save is gone.
func _st_wizard_death_check(fails: Array) -> void:
	# --- the inventory window of the real game: title 'Inventory', category
	# headings as labels between the item buttons, status box untouched
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 3000)
	await _frames(2)
	var st_real_before: Array = hud.nh_status_lines.duplicate()
	nh_send("i")
	var inv_open: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")) == "Inventory", 4000)
	await _frames(3)
	var inv_e: Array = _prompt_data.get("entries", [])
	var inv_heads: Array = []
	var inv_items: Array = []
	var inv_order_ok := true
	for i in inv_e.size():
		var is_h: bool = bool(inv_e[i].get("heading", false))
		if is_h:
			inv_heads.append(str(inv_e[i].get("label", "")))
			# a heading always has at least one item right below it
			if i + 1 >= inv_e.size() or bool(inv_e[i + 1].get("heading", false)):
				inv_order_ok = false
		else:
			inv_items.append(str(inv_e[i].get("key", "")))
	var inv_widgets_ok: bool = hud.prompt_list.get_child_count() == inv_e.size() and inv_e.size() >= 3 \
		and hud.prompt_list.get_child(0) is Label and (hud.prompt_list.get_child(0) as Label).text == str(inv_heads[0]) \
		and hud.prompt_list.get_child(1) is Button
	var inv_ok: bool = inv_open and inv_e.size() >= 3 and inv_heads.size() >= 1 and inv_items.size() >= 2 and inv_order_ok \
			and (INV_HEADINGS as Array).has(str(inv_heads[0])) and str(_prompt_data.get("info_lines", [])).find(str(inv_heads[0])) < 0 \
			and inv_widgets_ok and hud.nh_status_lines == st_real_before and str(hud.nh_status_lines).find("Dlvl:") >= 0
	_st_check(fails, inv_ok, \
			"the real inventory window is titled 'Inventory': headings are small labels (%s) between the item buttons (%d items), in screen order, and the status box keeps 'Dlvl:' (%s)" % [str(inv_heads), inv_items.size(), str(hud.nh_status_lines).substr(0, 60)])
	if not inv_ok:
		print("SELFTEST debug inventory parts: open=", inv_open, " e=", inv_e.size(), " order=", inv_order_ok, " info_lines=", str(_prompt_data.get("info_lines", [])).substr(0, 120), " widgets=", inv_widgets_ok, " children=", hud.prompt_list.get_child_count(), " status_same=", hud.nh_status_lines == st_real_before, " before=", str(st_real_before).substr(0, 90), " now=", str(hud.nh_status_lines).substr(0, 90))
	if not inv_open:
		print("SELFTEST debug inventory: prompt=", _prompt_data, " row0='", session.term.row_text(0).strip_edges(), "'")
		return
	hud.answer_pressed.emit("\u001b")
	await _wait_until(func(): return not bool(_prompt_data.get("visible", true)), 2500)
	await _frames(2)
	# --- wizard-mode regression: create a tame Archon and a red dragon with
	# NetHack's own Ctrl+G, let the red dragon kill the hero on the monsters'
	# turn, answer "Die? [yn]" with No, and check the frontend revives cleanly
	# and still takes input and turns (no lock after a monster-turn death).
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open and not _walk_inflight, 2500)
	var archon_made: bool = await _st_create_monster("tame archon")
	var dragon_made: bool = await _st_create_monster("red dragon")
	var archon_probe := false
	var dragon_probe := false
	for mon2 in nh_state.monsters:
		var mn2 := str(mon2.get("name", "")).replace("_", " ").to_lower()
		if mn2 == "archon" and bool(mon2.get("tame", false)):
			archon_probe = true
		if mn2 == "red dragon":
			dragon_probe = true
	_st_check(fails, archon_made and dragon_made and archon_probe and dragon_probe,
		"wizard mode: Ctrl+G creates a tame Archon and a red dragon in the room (probe: tame Archon %s, red dragon %s, %d monsters)" % [str(archon_probe), str(dragon_probe), nh_state.monsters.size()])
	var mon_die_seen := false
	var mon_die_state_ok := true
	var mon_survived_msg := false
	var mon_note := ""
	var mon_attempts := 0
	var mon_last_turn := 0
	var mon_last_more := 0
	var mon_quiet_from := 0
	var mon_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - mon_t0 < 18000:
		await get_tree().process_frame
		if dead or _ended or not session.running:
			mon_die_state_ok = false
			mon_note += "dead/ended "
			break
		if hud.keyboard_open:
			hud.set_keyboard_open(false)
		var mt := str(_prompt_data.get("title", ""))
		if bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false)) and mt.begins_with("Die?"):
			mon_die_seen = true
			var ma: Array = _prompt_data.get("answers", [])
			if not ("y" in ma and "n" in ma) or dead or str(hud.death_label.text) != "" or hud.death_rect.color.a > 0.01 or hud.death_label.modulate.a > 0.01:
				mon_die_state_ok = false
				mon_note += "bad die prompt answers=%s banner='%s' tint=%.2f " % [str(ma), str(hud.death_label.text), hud.death_rect.color.a]
			hud.answer_pressed.emit("n")
			await _sleep(0.25)
			continue
		if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			var nowm := Time.get_ticks_msec()
			if nowm - mon_last_more > 140:
				mon_last_more = nowm
				hud.more_pressed.emit()
			continue
		if session.term.has_text("OK, so you don't die") or session.term.has_text("You survived that attempt on your life"):
			mon_survived_msg = true
		var quiet: bool = not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open and not session.term.has_text("--More--") and mt == ""
		if mon_survived_msg and quiet and not dead:
			var nowq := Time.get_ticks_msec()
			if mon_quiet_from == 0:
				mon_quiet_from = nowq
			elif nowq - mon_quiet_from >= 350:
				break
			continue
		mon_quiet_from = 0
		if not mon_survived_msg and quiet and mon_attempts < 10:
			var nowt := Time.get_ticks_msec()
			if nowt - mon_last_turn >= 650:
				mon_last_turn = nowt
				mon_attempts += 1
				nh_send("s")        # search: a turn passes, the monsters act
	await _st_clear_more()
	await _frames(2)
	var mon_revived_ok: bool = mon_die_seen and mon_die_state_ok and mon_survived_msg and not dead and not _ended and session.running \
		and str(hud.death_label.text) == "" and hud.death_rect.color.a <= 0.01 and hud.death_label.modulate.a <= 0.01 \
		and not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open
	if not mon_revived_ok:
		print("SELFTEST debug monster death: die_seen=", mon_die_seen, " state_ok=", mon_die_state_ok, " msg=", mon_survived_msg, " dead=", dead, " ended=", _ended, " running=", session.running, " banner='", hud.death_label.text, "' rect=%.2f" % hud.death_rect.color.a, " prompt=", _prompt_data, " row0='", session.term.row_text(0).strip_edges(), "' attempts=", mon_attempts, " note=", mon_note)
	_st_check(fails, mon_revived_ok, "monster-turn death next to a red dragon with a tame Archon: 'Die? [yn]' waits for the answer, 'No' revives the hero (no death banner, no red tint) and the frontend is ready for input again (attempts %d)" % mon_attempts)
	# leave the red dragon with the wizard level teleport (Ctrl+V, level 2): this
	# takes no turn, so an adjacent red dragon cannot kill the hero again before
	# the real turn check below.
	var lvl_escape_ok := false
	if mon_revived_ok:
		var esc_last_more := 0
		var esc_t0 := Time.get_ticks_msec()
		for esc_try in 3:
			if Time.get_ticks_msec() - esc_t0 > 14000:
				break
			nh_send("\u0016")
			var lvl_asked: bool = await _wait_until(func(): return session.term.has_text("To what level do you want to teleport"), 3000)
			await _sleep(0.2)
			if not lvl_asked:
				await _st_clear_more()
				continue
			nh_send("2\r")
			var lvl_t0 := Time.get_ticks_msec()
			while Time.get_ticks_msec() - lvl_t0 < 5000:
				await get_tree().process_frame
				var ep := str(_prompt_data.get("title", ""))
				if bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false)) \
						and ep.begins_with("Die?") and ("n" in _prompt_data.get("answers", [])):
					hud.answer_pressed.emit("n")
					await _sleep(0.25)
					continue
				if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
					var nowe := Time.get_ticks_msec()
					if nowe - esc_last_more > 140:
						esc_last_more = nowe
						hud.more_pressed.emit()
				if hud.keyboard_open:
					hud.set_keyboard_open(false)
				if nh_state.depth != 1 and not bool(_prompt_data.get("visible", true)) and not session.term.has_text("--More--"):
					lvl_escape_ok = true
					break
				await _sleep(0.04)
			if lvl_escape_ok:
				break
			# Confusion can turn the level teleport into "Oops..." (a random
			# level or no move): clear the page and try again.
			await _st_clear_more()
			await _sleep(0.2)
	await _st_clear_more()
	await _frames(2)
	var mon_turn_ok: bool = lvl_escape_ok and await _st_take_turn(5000)
	_st_check(fails, lvl_escape_ok and mon_turn_ok, "after the monster-turn revival the hero leaves with the wizard level teleport (Dlvl %d) and takes a normal turn again (turn %d, HP %d(%d))" % [nh_state.depth, nh_state.moves, nh_state.hp, nh_state.max_hp])
	if not (lvl_escape_ok and mon_turn_ok):
		print("SELFTEST debug monster turn: escape=", lvl_escape_ok, " turn=", mon_turn_ok, " depth=", nh_state.depth, " moves=", nh_state.moves, " row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data)
	# --- wish a cockatrice corpse (proves Ctrl+W works with no extra setup),
	# save the game with the Menu button, load it again with Continue
	var corpse: String = await _st_wish_item("cockatrice corpse")
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 3000)
	var dead_nm: String = _save_name
	var dead_id: String = NHSaves.id_for(dead_nm)
	return_to_menu()
	var saved_menu: bool = await _wait_until(func(): return not _saving and not _restoring and hud.main_menu_open and not session.running, 12000)
	var slot_saved: bool = saved_menu and not NHSaves.find(dead_id).is_empty() and hud.menu_continue_b.visible
	_st_check(fails, corpse != "" and slot_saved, "wizard game: Ctrl+W wishes a cockatrice corpse and the Menu button saves the game (slot '%s', Continue offered)" % dead_id)
	if not slot_saved:
		print("SELFTEST debug wizard save: corpse='", corpse, "' saved_menu=", saved_menu, " status='", hud.menu_status.text, "' saves=", _saves.size(), " dead_id='", dead_id, "'")
		return
	hud.main_menu_continue.emit()
	var loaded_d := false
	var keep_auto_done := false
	var t_dl := Time.get_ticks_msec()
	var loaded_turn := -1
	while Time.get_ticks_msec() - t_dl < 15000:
		await get_tree().process_frame
		if not _restoring and nh_started and nh_state.valid and not hud.main_menu_open:
			loaded_d = true
			loaded_turn = nh_state.moves
			break
	# wizard mode asks "Do you want to keep the save file? [yn]": the frontend
	# answers No itself (the slot already holds the save), so no prompt waits
	# and HACKDIR/save is empty again
	await _sleep(0.6)
	keep_auto_done = not bool(_auto_keep_save) and not bool(_prompt_data.get("visible", false)) and session.save_files().is_empty()
	await _st_clear_more()
	await _frames(2)
	var keep_turn_still: bool = loaded_d and nh_state.moves == loaded_turn and session.running and not dead
	_st_check(fails, loaded_d and keep_auto_done and keep_turn_still, "Continue loads the saved wizard game again: the frontend answers NetHack's 'keep the save file?' prompt with No itself (turn stays %d, save folder empty) and the game is ready for input" % loaded_turn)
	if not (loaded_d and keep_auto_done and keep_turn_still):
		print("SELFTEST debug wizard reload auto-keep: loaded=", loaded_d, " auto_done=", keep_auto_done, " keep_turn_still=", keep_turn_still, " turn=", nh_state.moves, " loaded_turn=", loaded_turn, " prompt=", _prompt_data, " files=", session.save_files())
	# saving again after a reload must work too: no stale save in HACKDIR/save
	var reloaded_moves: int = nh_state.moves
	return_to_menu()
	var saved_again: bool = await _wait_until(func(): return not _saving and not _restoring and hud.main_menu_open and not session.running and int(NHSaves.find(dead_id).get("moves", -1)) == reloaded_moves, 12000)
	_st_check(fails, saved_again, "a wizard game saved again after a reload stores the new save (turn %d)" % reloaded_moves)
	if not saved_again:
		print("SELFTEST debug wizard second save: moves=", reloaded_moves, " status='", hud.menu_status.text, "' slot=", NHSaves.find(dead_id), " menu=", hud.main_menu_open, " saving=", _saving)
		return
	hud.main_menu_continue.emit()
	var reloaded2 := false
	var t_d2 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_d2 < 15000:
		await get_tree().process_frame
		if not _restoring and nh_started and nh_state.valid and not hud.main_menu_open:
			reloaded2 = true
			break
	await _sleep(0.5)
	await _st_clear_more()
	await _frames(2)
	var reloaded2_ok: bool = reloaded2 and nh_state.moves == reloaded_moves and session.running and not dead and not bool(_prompt_data.get("visible", false))
	_st_check(fails, reloaded2_ok, "the wizard save stored after the reload loads again at turn %d" % reloaded_moves)
	if not reloaded2_ok:
		print("SELFTEST debug wizard second reload: reloaded=", reloaded2, " moves=", nh_state.moves, " want=", reloaded_moves, " running=", session.running, " dead=", dead, " prompt=", _prompt_data)
		return
	if not loaded_d:
		print("SELFTEST debug wizard reload: prompt=", _prompt_data, " row0='", session.term.row_text(0).strip_edges(), "'")
		return
	# --- eat the cockatrice corpse: NetHack's own death. In wizard mode NetHack
	# first shows "You die...--More--" and then asks "Die? [yn]" (default No):
	# "No" revives the hero ("OK, so you don't die."), so the frontend must not
	# enter the death state before that answer. First decline the question and
	# check that the hero lives on (no death banner, no red tint, turns pass),
	# then eat a second corpse and accept the question: the real death with the
	# banner, the end prompts and the save slot removed.
	nh_send("e")
	var eat_open: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).find("What do you want to eat") >= 0, 4000)
	var eat_key := ""
	var t_ek := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_ek < 1500 and eat_key == "":
		for e in _prompt_data.get("entries", []):
			if not bool(e.get("heading", false)) and str(e.get("label", "")).find("cockatrice") >= 0:
				eat_key = str(e.get("key", ""))
		if eat_key == "":
			await _frames(1)
	_st_check(fails, eat_open and eat_key != "", "the eat prompt lists the cockatrice corpse from the probe inventory (key '%s')" % eat_key)
	# --- first death: NetHack asks "Die? [yn]"; answer No and come back to life
	var die_q_ok := false
	var die_page_alive := true
	var die_q_note := ""
	var t_q := Time.get_ticks_msec()
	var last_more_q := 0
	var eat_sent := false
	while Time.get_ticks_msec() - t_q < 12000 and eat_key != "":
		await get_tree().process_frame
		if dead or _ended:
			die_page_alive = false
		var t_qs := str(_prompt_data.get("title", ""))
		if not eat_sent and bool(_prompt_data.get("visible", false)) and t_qs.find("What do you want to eat") >= 0:
			eat_sent = true
			hud.answer_pressed.emit(eat_key)     # eat the cockatrice corpse
			continue
		if bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false)) and t_qs.find("Die?") >= 0:
			var q_ans: Array = _prompt_data.get("answers", [])
			die_q_ok = die_page_alive and not dead and not _ended and session.running and ("y" in q_ans) and ("n" in q_ans) \
				and str(hud.death_label.text) == "" and hud.death_rect.color.a <= 0.01 and hud.death_label.modulate.a <= 0.01
			die_q_note = "dead=%s running=%s ended=%s answers=%s title='%s' banner='%s' rect_a=%.2f label_a=%.2f" % [str(dead), str(session.running), str(_ended), str(q_ans), t_qs, str(hud.death_label.text), hud.death_rect.color.a, hud.death_label.modulate.a]
			break
		if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			var nowq := Time.get_ticks_msec()
			if nowq - last_more_q > 140:
				last_more_q = nowq
				hud.more_pressed.emit()
	_st_check(fails, die_q_ok, "wizard-mode death asks 'Die? [yn]' with Yes / No buttons and the frontend waits for the answer: the 'You die...--More--' page keeps the More button, and while the question is open there is no death banner, no red tint and the game is not dead (%s)" % die_q_note)
	if not die_q_ok:
		print("SELFTEST debug die question: ", die_q_note, " prompt=", _prompt_data, " row0='", session.term.row_text(0).strip_edges(), "'")
	# answer No: NetHack revives the hero; the game must go on with no death state
	var moves_before_revive: int = nh_state.moves
	if die_q_ok:
		hud.answer_pressed.emit("n")
	var revived_msg := false
	var revived_t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - revived_t0 < 6000:
		await get_tree().process_frame
		# The messages can be on the current screen or already scrolled into
		# the HUD message log (a --More-- page or later lines came after them).
		var rtail := "\n".join(PackedStringArray(hud.history.slice(maxi(0, hud.history.size() - 30))))
		if session.term.has_text("OK, so you don't die") or session.term.has_text("You survived that attempt on your life") \
				or rtail.find("OK, so you don't die") >= 0 or rtail.find("You survived that attempt on your life") >= 0:
			revived_msg = true
		if bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false)) \
				and str(_prompt_data.get("title", "")).begins_with("Die?") \
				and ("n" in _prompt_data.get("answers", [])):
			# Another attack killed the hero again while recovering from the
			# first life-save: answer No again, the game must stay playable.
			hud.answer_pressed.emit("n")
			await _sleep(0.25)
			continue
		if revived_msg and not dead and not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open \
				and hud.death_rect.color.a <= 0.01 and hud.death_label.modulate.a <= 0.01 and not session.term.has_text("--More--"):
			break
		if bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			var nowr := Time.get_ticks_msec()
			if nowr - last_more_q > 140:
				last_more_q = nowr
				hud.more_pressed.emit()
	await _frames(3)
	var revived_ok: bool = die_q_ok and revived_msg and not dead and not _ended and session.running \
		and str(hud.death_label.text) == "" and hud.death_rect.color.a <= 0.01 and hud.death_label.modulate.a <= 0.01
	var revive_turn: bool = revived_ok and await _st_take_turn(4000)
	var revive_hp: bool = revived_ok and nh_state.hp > 0 and nh_state.max_hp > 0 and str(hud.nh_status_lines).find("HP:0") < 0
	_st_check(fails, revived_ok and revive_turn and revive_hp, "answering 'No' to 'Die? [yn]' revives the hero: NetHack says 'OK, so you don't die.' / 'You survived that attempt on your life.', the death banner and the red tint are gone (banner '%s', tint %.2f), the hero is not dead and takes a turn again (turn %d -> %d, HP %d(%d))" % [str(hud.death_label.text), hud.death_rect.color.a, moves_before_revive, nh_state.moves, nh_state.hp, nh_state.max_hp])
	if not (revived_ok and revive_turn and revive_hp):
		print("SELFTEST debug revive: ok=", revived_ok, " msg=", revived_msg, " turn=", revive_turn, " dead=", dead, " ended=", _ended, " running=", session.running, " banner='", hud.death_label.text, "' rect_a=", hud.death_rect.color.a, " label_a=", hud.death_label.modulate.a, " row0='", session.term.row_text(0).strip_edges(), "' prompt=", _prompt_data, " hp=", nh_state.hp, " moves=", nh_state.moves, " hist=", hud.history.slice(maxi(0, hud.history.size() - 8)), " term='", session.term.screen_text().substr(0, 200).replace("\n", "|"), "'")
		return
	# --- second death: wish another cockatrice corpse, eat it and answer the
	# death question with Yes: NetHack's real death (tombstone, end prompts).
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 3000)
	var corpse2: String = await _st_wish_item("cockatrice corpse")
	await _st_clear_more()
	await _st_wait_until_clear(func(): return not bool(_prompt_data.get("visible", true)) and not hud.keyboard_open, 3000)
	var eat_key2 := ""
	if corpse2 != "":
		nh_send("e")
		var eat_open2: bool = await _wait_until(func(): return bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")).find("What do you want to eat") >= 0, 4000)
		var t_ek2 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t_ek2 < 1500 and eat_key2 == "":
			for e2 in _prompt_data.get("entries", []):
				if not bool(e2.get("heading", false)) and str(e2.get("label", "")).find("cockatrice") >= 0:
					eat_key2 = str(e2.get("key", ""))
			if eat_key2 == "":
				await _frames(1)
		_st_check(fails, eat_open2 and eat_key2 != "", "after the revival a second cockatrice corpse is wished (Ctrl+W) and listed by the eat prompt (key '%s')" % eat_key2)
	# answer the end-of-game questions with n. One key per screen change so no
	# stray key lands in the next question.
	var dead_snap_ok := false
	var dead_snap_note := ""
	var act_sig := ""
	var last_act := 0
	var t_dd := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_dd < 25000:
		await get_tree().process_frame
		if not dead_snap_ok and dead and str(hud.death_label.text).find("You die") >= 0 and hud.death_rect.color.a > 0.05 and hud.prompt_panel.visible:
			var dtext := str(hud.death_label.text)
			var sep: bool = not hud.death_label.get_global_rect().intersects(hud.prompt_panel.get_global_rect())
			dead_snap_ok = dtext.find("You die") >= 0 and dtext.find("Open the main menu") < 0 and dtext.find("main menu") < 0 and sep \
				and bool(_prompt_data.get("visible", false)) and not bool(_prompt_data.get("more", false))
			dead_snap_note = "banner='%s' prompt='%s' separate=%s" % [dtext, str(_prompt_data.get("title", "")), str(sep)]
		if not session.running:
			break
		var now := Time.get_ticks_msec()
		if now - last_act < 160:
			await _sleep(0.02)
			continue
		var scr_now: String = session.term.screen_text()
		if scr_now == act_sig and now - last_act < 900:
			continue
		act_sig = scr_now
		last_act = now
		var t_now := str(_prompt_data.get("title", ""))
		if t_now.find("What do you want to eat") >= 0 and eat_key2 != "":
			hud.answer_pressed.emit(eat_key2)
		elif t_now.find("Die?") >= 0:
			hud.answer_pressed.emit("y")
		elif bool(_prompt_data.get("visible", false)) and bool(_prompt_data.get("more", false)):
			hud.more_pressed.emit()
		elif t_now.find("possessions identified") >= 0 or t_now.find("your attributes") >= 0 or t_now.find("your conduct") >= 0 or t_now.find("Save bones") >= 0 or t_now.find("what you had when you died") >= 0 or t_now.find("see the dungeon") >= 0 or t_now.find("vanquished") >= 0 or t_now.find("species") >= 0:
			hud.answer_pressed.emit("n")       # wizard mode also asks for vanquished / genocided lists
		elif t_now == "" and (session.term.has_text("--More--") or session.term.has_text("(end)")):
			nh_send(" ")
	# the end prompt arrives with the session exit (process poll + HUD update)
	await _wait_until(func(): return not session.running and dead and _ended and bool(_prompt_data.get("visible", false)) and str(_prompt_data.get("title", "")) == "NetHack has ended.", 6000)
	await _frames(3)
	var end_lines: Array = _prompt_data.get("info_lines", [])
	var main_btn: Button = null
	for ch in hud.prompt_flow.get_children():
		var b := ch as Button
		if b != null and b.text == "Main menu":
			main_btn = b
	var end_ok: bool = dead and _ended and not session.running and str(_prompt_data.get("title", "")) == "NetHack has ended." \
		and str(end_lines).find("start a new character") >= 0 and str(end_lines).find("load") < 0 and main_btn != null
	_st_check(fails, end_ok, "after the death prompts NetHack ends: the panel says the game is over, offers a Main menu button and does not tell the player to load anything (%s)" % str(end_lines))
	if not end_ok:
		print("SELFTEST debug death end: dead=", dead, " ended=", _ended, " running=", session.running, " prompt=", _prompt_data, " screen=", session.term.screen_text().substr(0, 300))
	if not dead_snap_ok:
		print("SELFTEST debug death banner: dead=", dead, " ended=", _ended, " running=", session.running, " note=", dead_snap_note, " prompt=", _prompt_data)
	_st_check(fails, dead_snap_ok, "answering 'Yes' to 'Die? [yn]' is the real death: the death banner is one compact line with no 'open the main menu' text and covers nothing, it sits above NetHack's death prompt (%s)" % dead_snap_note)
	_st_check(fails, NHSaves.find(dead_id).is_empty() and NHSaves.list().is_empty(), "a dead character's save is deleted: no save slot is left to load the dead hero again")
	if main_btn != null:
		main_btn.pressed.emit()
	else:
		hud.menu_pressed.emit()
	var back_menu: bool = await _wait_until(func(): return hud.main_menu_open and not session.running, 4000)
	await _frames(3)
	_st_check(fails, back_menu and not hud.menu_continue_b.visible and _saves.is_empty() and NHSaves.list().is_empty(), "the main menu after death has no Continue button and lists no saves")


# ------------------------------------------------------------------ screenshot tour

func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)
		print("SHOT saved: ", path, " ", img.get_width(), "x", img.get_height())
	else:
		print("SHOT failed: ", path)


func _start_shot_tour(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	print("SHOT render method: ", RenderingServer.get_current_rendering_method(), " driver: ", RenderingServer.get_current_rendering_driver_name())
	# 0. the main menu (launch screen): Continue, New character, saved
	# characters with Load / Delete, Sound, Quit
	_show_main_menu()
	await _frames(8)
	await _sleep(0.4)
	await _save_shot(out_dir + "/00_main_menu.png")
	_menu_new_character()
	await _frames(4)
	hud.keyboard_key.emit("ShotHero")
	await _sleep(0.4)
	await _save_shot(out_dir + "/01_name_entry.png")
	hud.keyboard_key.emit("\r")
	# 1. NetHack's character picker in our prompt panel (the name came from the menu)
	await _wait_until(func(): return hud.prompt_panel.visible and session.term.has_text("pick character"), 8000)
	await _sleep(0.4)
	await _save_shot(out_dir + "/02_character_picker.png")
	# get into the game
	await _auto_start_game(15000)
	await _frames(45)
	# face the most open direction and look slightly down
	var best_k := 0
	var best_s := -1
	if nh_state.valid:
		for k in 8:
			var dir := Vector2i(roundi(-sin(float(k) * SECTOR)), roundi(-cos(float(k) * SECTOR)))
			var sc := 0
			for step in range(1, 5):
				var ch := nh_state.terrain_at(nh_state.hero + dir * step)
				if ".#<>".find(ch) >= 0:
					sc += 5 - step
			if sc > best_s:
				best_s = sc
				best_k = k
		player.yaw = float(best_k) * SECTOR
		var od := Vector2i(roundi(-sin(float(best_k) * SECTOR)), roundi(-cos(float(best_k) * SECTOR)))
		player.pitch = -0.2
		# look a step around so the little dog and other pets in view show up
		for k2 in 8:
			var d2 := Vector2i(roundi(-sin(float(k2) * SECTOR)), roundi(-cos(float(k2) * SECTOR)))
			for pm in nh_state.seen_monsters():
				if bool(pm.tame) and (Vector2i(int(pm.x), int(pm.y)) - nh_state.hero).abs() == Vector2i(1, 1):
					pass
	await _frames(25)
	await _save_shot(out_dir + "/02_voxhack_first_person.png")
	player.toggle_view()
	# aim the camera at the pet if one is close, so the little dog model is in the shot
	if nh_state.valid:
		for pm in nh_state.seen_monsters():
			if bool(pm.tame):
				var mc := Vector2i(int(pm.x), int(pm.y))
				var off: Vector2i = mc - nh_state.hero
				if absi(off.x) + absi(off.y) <= 4:
					player.yaw = _dir_to_yaw(Vector2i(signi(off.x), signi(off.y)))
					break
	await _frames(25)
	await _save_shot(out_dir + "/03_voxhack_third_person.png")
	# turn-based: centre dots + highlight on the aimed square (third person)
	_set_move_mode(true)
	if nh_state.valid:
		player.yaw = float(best_k) * SECTOR
	player.pitch = -0.28
	await _frames(15)
	await _save_shot(out_dir + "/04_turn_based_third_person.png")
	player.toggle_view()
	# 2. pull-up map: whole 79x21 level, select a cell, ASCII mode, travel cursor
	toggle_map()
	await _frames(25)
	await _save_shot(out_dir + "/05_map_full_tiles.png")
	var target := _selftest_travel_target(nh_state.hero, 2, 8)
	if target.x < 0:
		target = _selftest_travel_target(nh_state.hero, 1, 14)
	if target.x < 0:
		# fallback for a small room: any known free floor cell away from the hero
		var best_d := 0
		for yy in nh_state.rows.size():
			var row_s: String = nh_state.rows[yy]
			for xx in row_s.length():
				var cc := Vector2i(xx, yy)
				if nh_state.terrain_at(cc) == "." and cc != nh_state.hero and nh_state.seen_monster_at(cc) == null:
					var dd: int = absi(cc.x - nh_state.hero.x) + absi(cc.y - nh_state.hero.y)
					if dd > best_d:
						best_d = dd
						target = cc
	if target.x >= 0:
		hud.map_cell_tapped.emit(target)
		await _frames(10)
		await _save_shot(out_dir + "/06_map_selected.png")
		hud.set_map_ascii(true)
		await _frames(10)
		await _save_shot(out_dir + "/07_map_ascii.png")
		hud.set_map_ascii(false)
		await _frames(6)
		hud.map_action.emit("travel_cell")
		await _sleep(0.5)
		await _frames(10)
		await _save_shot(out_dir + "/08_map_travel_cursor.png")
		hud.map_action.emit("cursor_cancel")
		await _sleep(0.3)
	toggle_map()
	await _frames(6)
	# 3. popup keyboard (gurr-style) over the 3D view
	hud.set_keyboard_open(true)
	await _frames(12)
	await _save_shot(out_dir + "/09_keyboard_abc.png")
	hud.keyboard.layer = "sym"
	hud.keyboard._build_layer()
	await _frames(6)
	await _save_shot(out_dir + "/10_keyboard_symbols.png")
	hud.keyboard.layer = "meta"
	hud.keyboard._build_layer()
	await _frames(6)
	await _save_shot(out_dir + "/11_keyboard_meta.png")
	hud.keyboard.layer = "ctrl"
	hud.keyboard._build_layer()
	await _frames(6)
	await _save_shot(out_dir + "/12_keyboard_ctrl.png")
	hud.set_keyboard_open(false)
	await _frames(6)
	# 4. command menu
	toggle_commands(true)
	await _frames(20)
	await _save_shot(out_dir + "/13_commands_menu.png")
	toggle_commands(false)
	await _frames(6)
	# 5. a real NetHack prompt: inventory window
	nh_send("i")
	await _wait_until(func(): return hud.prompt_panel.visible, 3000)
	await _frames(20)
	await _save_shot(out_dir + "/14_inventory_window.png")
	nh_send("\u001b")
	await _sleep(0.4)
	await _frames(6)
	# 6. third person after a step
	if player.third_person == false:
		player.toggle_view()
	player.pitch = -0.3
	if nh_state.valid:
		var od2 := Vector2i(roundi(-sin(float(best_k) * SECTOR)), roundi(-cos(float(best_k) * SECTOR)))
		player.yaw = float(best_k) * SECTOR
		nh_step_dir(od2)
		nh_send(".")
	await _sleep(0.8)
	await _frames(25)
	await _save_shot(out_dir + "/15_third_person_in_dungeon.png")
	player.toggle_view()
	await _frames(20)
	await _save_shot(out_dir + "/16_first_person_after_step.png")
	# 7. full message history (start story + all messages) and minimap zoom
	hud.open_history()
	await _frames(12)
	await _save_shot(out_dir + "/17_message_history.png")
	hud.close_history()
	await _frames(6)
	hud.set_minimap_zoom(float(NHud.MINIMAP_ZOOMS[NHud.MINIMAP_ZOOMS.size() - 1]))
	await _frames(10)
	await _save_shot(out_dir + "/18_minimap_zoomed.png")
	hud.set_minimap_zoom(1.0)
	await _frames(4)
	# 8. pull-up map zoomed in (x2 around the hero, with the − / + zoom buttons)
	toggle_map()
	await _frames(10)
	hud.set_map_zoom(2.0)
	await _frames(15)
	await _save_shot(out_dir + "/19_map_zoomed.png")
	hud.set_map_zoom(1.0)
	await _frames(4)
	toggle_map()
	await _frames(6)
	print("SHOT tour done")
	get_tree().quit(0)
