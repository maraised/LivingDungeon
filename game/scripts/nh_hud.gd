class_name NHud
extends CanvasLayer
## HUD of the real NetHack frontend.
##  - status panel (top left), message log (top centre; tap it for the full
##    scrollable message history, so nothing NetHack says is lost)
##  - 8-way step pad (bottom left, turn-based mode only; VoxHack uses the drag
##    joystick drawn by HudOverlay), quick command chips (2 x 8, bottom right),
##    button bar (View, Map, Mode, Attack, Keys, More, Menu, Commands)
##  - main menu overlay (launch screen): Continue, New character with its own
##    "Who are you?" name entry page, the saved characters (Load / Delete),
##    Sound, Quit. Saves are loaded and deleted here only, never inside a
##    running game. The in-game Menu button saves quietly and comes back here.
##  - popup command keyboard (NHKeyboard, gurr-style) above the bottom bar
##  - NetHack prompt / menu panel (answers, inventory pick-lists, --More--,
##    text prompts typed with the keyboard); plain message pages never pop up
##  - pull-up map with "Look here" / "Travel here" actions, usable while walking,
##    and a corner minimap with zoom buttons (- / +, mouse wheel, pinch).
## controls_root sits ABOVE the map overlay, so pad, chips, keys and prompts
## stay usable while the map is open.

signal view_pressed
signal map_pressed
signal mode_pressed                   # switch turn-based <-> VoxHack
signal attack_pressed
signal pad_pressed(dir: Vector2i)       # press: one step now (hold: keeps walking)
signal pad_released(dir: Vector2i)
signal commands_pressed
signal commands_closed
signal more_pressed
signal menu_pressed                      # in-game Menu button: save quietly, then main menu
signal main_menu_continue                # main menu: continue the latest save
signal main_menu_new                     # main menu: New character (name entry)
signal main_menu_load(slot_id: String)   # main menu: load a save
signal main_menu_delete(slot_id: String) # main menu: delete a save
signal main_menu_quit                    # main menu: Quit
signal main_menu_sound                   # main menu: Sound on / off
signal main_menu_wizard                  # main menu: Wizard (debug) mode on / off
signal main_menu_touch                   # main menu: on-screen touch controls on / off
signal prompt_dir_pressed(pad: Vector2i) # direction pad of a prompt: 8-way, screen-relative (0,0 = Here)
signal name_start                        # name entry: Start game with the typed name
signal name_cancel                       # name entry: Back to the main menu
signal name_field_pressed                # tap on the name field: show the keys again
signal keys_pressed                     # toggle the popup keyboard
signal keyboard_key(text: String)       # a key from the popup keyboard
signal keyboard_hidden
signal answer_pressed(text: String)     # a NetHack key / answer, e.g. "y", "\r", "\u001b"
signal command_chosen(keys: String)     # commands overlay entry: NetHack keys to send
signal quick_pressed(keys: String)      # quick chip: NetHack keys to send
signal map_action(action: String)       # map footer button (look_cell, travel_cell, ...)
signal map_cell_tapped(cell: Vector2i)  # tap on a cell of the pull-up map

const PAD_CELL := 78.0
const PAD_SEP := 4.0
const QUICK_COLS := 8
const QUICK_H := 36.0
const QUICK_GAP := 4.0
const BAR_H := 58.0
const BAR_MARGIN := 16.0

## NetHack 3.6.7 commands (number_pad:0) for the Commands overlay and keyboard.
## keys are the exact keys sent to NetHack; "\r" finishes extended (#) commands,
## control codes are NetHack's Ctrl commands (^D kick, ^O overview ...).
const COMMANDS: Array = [
	{"label": "Pick up", "keys": ","},
	{"label": "Kick", "keys": "\u0004"},
	{"label": "Inventory", "keys": "i"},
	{"label": "Inventory by type", "keys": "I"},
	{"label": "Eat", "keys": "e"},
	{"label": "Quaff potion", "keys": "q"},
	{"label": "Read scroll", "keys": "r"},
	{"label": "Wield weapon", "keys": "w"},
	{"label": "Swap weapon", "keys": "x"},
	{"label": "Two-weapon combat", "keys": "X"},
	{"label": "Quiver ammunition", "keys": "Q"},
	{"label": "Fire ammunition", "keys": "f"},
	{"label": "Throw", "keys": "t"},
	{"label": "Wear armor", "keys": "W"},
	{"label": "Take off armor", "keys": "T"},
	{"label": "Take off all armor", "keys": "A"},
	{"label": "Put on ring / amulet", "keys": "P"},
	{"label": "Remove ring / amulet", "keys": "R"},
	{"label": "Zap wand", "keys": "z"},
	{"label": "Cast spell", "keys": "Z"},
	{"label": "Apply (use tool)", "keys": "a"},
	{"label": "Drop", "keys": "d"},
	{"label": "Drop item type", "keys": "D"},
	{"label": "Open door", "keys": "o"},
	{"label": "Close door", "keys": "c"},
	{"label": "Force a lock", "keys": "\u001bf"},
	{"label": "Loot / open container", "keys": "\u001bl"},
	{"label": "Search", "keys": "s"},
	{"label": "Look around (farlook)", "keys": ";"},
	{"label": "Look at current spot", "keys": ":"},
	{"label": "Travel to (map cursor)", "keys": "_"},
	{"label": "Rest one turn", "keys": "."},
	{"label": "Go down stairs", "keys": ">"},
	{"label": "Go up stairs", "keys": "<"},
	{"label": "Pay in shop", "keys": "p"},
	{"label": "Engrave writing", "keys": "E"},
	{"label": "Sit", "keys": "\u001bs"},
	{"label": "Ride steed", "keys": "\u001bR"},
	{"label": "Jump", "keys": "\u001bj"},
	{"label": "Pray", "keys": "\u001bp"},
	{"label": "Offer sacrifice", "keys": "\u001bo"},
	{"label": "Turn undead", "keys": "\u001bt"},
	{"label": "Dip item", "keys": "\u001bd"},
	{"label": "Rub lamp / stone", "keys": "\u001br"},
	{"label": "Invoke item power", "keys": "\u001bi"},
	{"label": "Tip container", "keys": "\u001bT"},
	{"label": "Use monster ability", "keys": "\u001bm"},
	{"label": "Talk / chat", "keys": "\u001bc"},
	{"label": "Untrap", "keys": "\u001bu"},
	{"label": "Wipe face", "keys": "\u001bw"},
	{"label": "Adjust inventory letters", "keys": "\u001ba"},
	{"label": "Enhance skill", "keys": "\u001be"},
	{"label": "Name item / creature", "keys": "N"},
	{"label": "Call something", "keys": "C"},
	{"label": "Annotate level", "keys": "\u001bA"},
	{"label": "Show conduct", "keys": "\u001bC"},
	{"label": "Show attributes", "keys": "\u0018"},
	{"label": "Dungeon overview", "keys": "\u000f"},
	{"label": "Teleport around level", "keys": "\u0014"},
	{"label": "Redraw screen", "keys": "\u0012"},
	{"label": "Previous messages", "keys": "\u0010"},
	{"label": "Game history", "keys": "V"},
	{"label": "Show version", "keys": "v"},
	{"label": "Compile options (version)", "keys": "\u001bv"},
	{"label": "Help", "keys": "?"},
	{"label": "List extended commands", "keys": "\u001b?"},
	{"label": "Extended command...", "keys": "#"},
	{"label": "Commands here", "keys": "#herecmdmenu\r"},
	{"label": "Commands to adjacent square", "keys": "#therecmdmenu\r"},
	{"label": "Map without obstructions", "keys": "#terrain\r"},
	{"label": "Toggle autopickup", "keys": "@"},
	{"label": "What is a map symbol", "keys": "/"},
	{"label": "What does a command do", "keys": "&"},
	{"label": "Discovered item types", "keys": "\\"},
	{"label": "Discovered types by class", "keys": "`"},
	{"label": "All equipment in use", "keys": "*"},
	{"label": "Worn amulet", "keys": "\""},
	{"label": "Worn armor", "keys": "["},
	{"label": "Count gold", "keys": "$"},
	{"label": "Worn rings", "keys": "="},
	{"label": "Known spells", "keys": "+"},
	{"label": "Tools in use", "keys": "("},
	{"label": "Wielded weapon", "keys": ")"},
	{"label": "Adjacent trap type", "keys": "^"},
	{"label": "Options", "keys": "O"},
	{"label": "Save game", "keys": "S"},
	{"label": "Quit without saving", "keys": "\u001bq"},
]

## Wizard (debug) mode commands of NetHack 3.6.7: the extcmdlist[] entries with
## the WIZMODECMD flag (src/cmd.c) and the keys commands_init() binds to them
## (^W wizwish, ^G wizgenesis, ^I wizidentify, ^E wizdetect, ^F wizmap,
## ^V wizlevelport ...). Shown in the Commands menu only while the Wizard mode
## switch is on. NetHack's own wizard list also has "panic" (a fatal crash
## test); it is left out so no tap can end the game by accident.
const WIZARD_COMMANDS: Array = [
	{"label": "Wish for something", "keys": "\u0017"},
	{"label": "Create a monster", "keys": "\u0007"},
	{"label": "Identify all items", "keys": "\u0009"},
	{"label": "Reveal hidden things (detect)", "keys": "\u0005"},
	{"label": "Map the level", "keys": "\u0006"},
	{"label": "Teleport to another level", "keys": "\u0016"},
	{"label": "Set an intrinsic", "keys": "#wizintrinsic\r"},
	{"label": "Polymorph self", "keys": "#polyself\r"},
	{"label": "Change experience level", "keys": "#levelchange\r"},
	{"label": "Show locations of special levels", "keys": "#wizwhere\r"},
	{"label": "Smell monster", "keys": "#wizsmell\r"},
	{"label": "Show mobile light sources", "keys": "#lightsources\r"},
	{"label": "Show wall modes", "keys": "#wmode\r"},
	{"label": "Show timeout queue", "keys": "#timeout\r"},
	{"label": "List vanquished monsters", "keys": "#vanquished\r"},
	{"label": "Show seen vectors", "keys": "#seenv\r"},
	{"label": "Show vision array", "keys": "#vision\r"},
	{"label": "Recreate the current level", "keys": "#wizmakemap\r"},
	{"label": "Show memory statistics", "keys": "#stats\r"},
	{"label": "Verify rumor boundaries", "keys": "#wizrumorcheck\r"},
]


## Keys as shown on a command button: " Enter" for "\r", ^D for control keys.
func _keys_shown(keys: String) -> String:
	var out := ""
	var i := 0
	while i < keys.length():
		var code := keys.unicode_at(i)
		if code == 13:
			out += " Enter"
			i += 1
		elif code == 27:
			# ESC + key is a Meta key (M-a, M-q, M-?); a lone ESC is Esc
			if i + 1 < keys.length() and keys.unicode_at(i + 1) != 27:
				out += " M-" + keys[i + 1]
				i += 2
			else:
				out += " Esc"
				i += 1
		elif code > 0 and code < 27:
			out += " ^" + String.chr(64 + code)
			i += 1
		else:
			out += keys[i]
			i += 1
	return out.strip_edges()

## Quick command chips: the commands used most, one tap away (2 rows of 8).
const QUICK: Array = [
	{"label": "Pick up", "keys": ","},
	{"label": "Inv", "keys": "i"},
	{"label": "Eat", "keys": "e"},
	{"label": "Quaff", "keys": "q"},
	{"label": "Read", "keys": "r"},
	{"label": "Wield", "keys": "w"},
	{"label": "Drop", "keys": "d"},
	{"label": "Wear", "keys": "W"},
	{"label": "Open", "keys": "o"},
	{"label": "Search", "keys": "s"},
	{"label": "Look", "keys": ";"},
	{"label": "Rest", "keys": "."},
	{"label": "Down >", "keys": ">"},
	{"label": "Up <", "keys": "<"},
	{"label": "Travel", "keys": "_"},
	{"label": "Zap", "keys": "z"},
]


## A button of the prompt direction pad: draws its own arrow (no font glyphs
## needed, any screen), pointing where the button leads on the screen.
class PromptDirButton extends Button:
	var dir := Vector2i.ZERO

	func _draw() -> void:
		if dir == Vector2i.ZERO:
			return
		var c := size * 0.5
		var s: float = minf(size.x, size.y)
		var d := Vector2(float(dir.x), -float(dir.y)).normalized()
		var n := Vector2(-d.y, d.x)
		var tip := c + d * s * 0.34
		var b1 := c + d * s * 0.08 + n * s * 0.22
		var b2 := c + d * s * 0.08 - n * s * 0.22
		var col := Color(1.0, 0.94, 0.82, 0.96)
		if button_pressed:
			col = Color(1.0, 0.8, 0.4, 1.0)
		draw_colored_polygon(PackedVector2Array([tip, b1, b2]), col)


## A round button that draws its own arrow (no font glyphs needed).
class PadButton extends Button:
	var dir := Vector2i.ZERO

	func _draw() -> void:
		var c := size * 0.5
		if dir == Vector2i.ZERO:
			draw_circle(c, 8.0, Color(0.62, 0.5, 0.32, 0.5))
			return
		var d := Vector2(float(dir.x), -float(dir.y)).normalized()
		var n := Vector2(-d.y, d.x)
		var tip := c + d * 18.0
		var b1 := c + d * 4.0 + n * 11.0
		var b2 := c + d * 4.0 - n * 11.0
		var col := Color(1.0, 0.94, 0.82, 0.95)
		if button_pressed:
			col = Color(1.0, 0.8, 0.4, 1.0)
		draw_colored_polygon(PackedVector2Array([tip, b1, b2]), col)


var nh_main: Node
var player: Player
var dungeon: Dungeon
var ui_root: Control
var controls: Control           # everything that stays usable above the map
var overlay: HudOverlay
var status_label: Label
var nh_status_lines: Array = []   # NetHack's own status rows (rows 22, 23), verbatim
var flash_rect: ColorRect
var death_rect: ColorRect
var death_label: Label
var info_panel: PanelContainer
var cond_label: Label             # status effects of the hero (Hungry, Confused, ...)
var conditions: Array = []        # readable status effect names from NetHack's status line
var button_bar: HBoxContainer
var map_button: Button
var mode_button: Button
var keys_button: Button
var more_button: Button
var commands_button: Button
var quick_bar: GridContainer
var quick_buttons: Array[Button] = []
var minimap: DungeonMapView
var map_overlay: Control
var big_map: DungeonMapView
var map_title: Label
var map_ascii_button: Button
var minimap_ascii_button: Button
var map_legend: Label
var map_info: Label
var map_actions: HBoxContainer
var map_panel: PanelContainer
var pad: Control
var pad_buttons: Dictionary = {}

# message log (last 3 messages) + full history overlay
var msg_panel: PanelContainer
var msg_box: VBoxContainer
var msg_labels: Array[Label] = []
var messages: Array[String] = []
var history: Array[String] = []
var history_open := false
var history_overlay: Control
var history_scroll: ScrollContainer
var history_list: VBoxContainer
# main menu (launch screen): the only place where saves are loaded / deleted
var main_menu_open := false
var name_entry_open := false
var playing := true                 # false while the main menu shows: game chrome hidden
var menu_overlay: Control
var menu_slot: CenterContainer
var menu_panel: PanelContainer
var menu_home: VBoxContainer
var menu_continue_b: Button
var menu_new_b: Button
var menu_quit_b: Button
var menu_sound_b: Button
var menu_status: Label
var menu_saves_heading: Label
var menu_wizard_b: Button
var menu_touch_b: Button
var touch_controls := true          # on-screen touch UI allowed (off by default on a desktop)
var menu_saves_list: VBoxContainer
var menu_scroll: ScrollContainer
var name_box: VBoxContainer
var name_title: Label
var name_typed_label: Label
var name_msg_label: Label
var name_start_b: Button
var name_cancel_b: Button
var _event_log: Array[String] = []
const HISTORY_MAX := 600

# minimap zoom
var minimap_zoom := 1.0
var minimap_zoom_box: HBoxContainer
var minimap_zoom_label: Label
var minimap_zoom_out: Button
var minimap_zoom_in: Button
const MINIMAP_ZOOMS: Array = [1.0, 1.5, 2.0, 2.5]

# pull-up map zoom
var map_zoom := 1.0
var map_zoom_box: HBoxContainer
var map_zoom_label: Label
var map_zoom_out: Button
var map_zoom_in: Button
const MAP_ZOOMS: Array = [1.0, 1.5, 2.0, 2.5]

# popup keyboard
var keyboard: NHKeyboard
var keyboard_open := false

# NetHack prompt / menu panel
var prompt_dim: ColorRect
var prompt_slot: VBoxContainer
var prompt_panel: PanelContainer
var prompt_title: Label
var prompt_entry: PanelContainer
var prompt_entry_label: Label
var prompt_body: VBoxContainer
var prompt_info: Label
var prompt_scroll: ScrollContainer
var prompt_list: VBoxContainer
var prompt_dirs: GridContainer
var prompt_flow: HFlowContainer
var _prompt_sig := ""
var _prompt_kb := false

# command menu overlay
var commands_overlay: Control
var commands_grid: GridContainer
var commands_scroll: ScrollContainer
var commands_wizard_label: Label
var wizard_commands_shown := false

var _flash_tween: Tween
var _death_tween: Tween
var _cached_status := ""
var _view_text := "First person"
# tutorial overlay (all controls and rules in one scrollable page)
var tutorial_overlay: Control
var tutorial_open := false
var menu_tutorial_b: Button
var tutorial_scroll: ScrollContainer
# farlook / getpos bar shown while the big map is closed (title + description + buttons)
var look_slot: VBoxContainer
var look_panel: PanelContainer
var look_title: Label
var look_info: Label
var look_actions: HBoxContainer
var _look_bar_sig := ""

const TUTORIAL_TEXT := """LIVING DUNGEON  ·  NetHack 3.6.7

GOAL
You play the real NetHack 3.6.7 in 3D. The dungeon, monsters, items and rules are the original game. The panel in the top-left corner shows NetHack's own status lines: name and attributes, Dlvl (depth), $ (gold), HP, Pw (power), AC, Xp (experience) and T (turns). Status effects (Hungry, Confused, ...) show below them.

MOVEMENT
VoxHack [F2] switches the mode: hold the arrow keys to walk and strafe; on a touch screen drag the joystick in the lower-left corner (tilt = speed). Left click / tap a square in the 3D view: walk there. The mouse turns the view. Time stands still while you stand still.
Turn-based [F2]: tap the 8-way pad or the arrow keys for one step. Dots and a gold highlight show the aimed square. Tab changes the view.
W A S D are NetHack commands, not movement: w wield, a apply, s search, d drop. Shift+W wear, Shift+A take off all armor.

BUTTONS
Quick bar: Pick up, Inv, Eat, Quaff, Read, Wield, Drop, Wear, Open, Search, Look, Rest, Down, Up, Travel, Zap.
Bottom bar: View [Tab], Map [M], VoxHack [F2], Attack (aimed square), Keys (full keyboard: letters, Space bar, symbols, ?123 page with digits, Ctrl, Meta), More, Menu, Commands [F1].
Wizard mode: turning on the "Wizard mode" switch in the main menu starts new characters in NetHack's debug mode; the Commands menu then adds NetHack's wizard commands (Wish for something, Create a monster, Map the level, ...) below the normal list.

MAP AND LOOK
Minimap (top-right): click or tap it to open the full map. The − / + buttons or the mouse wheel zoom it.
Full map: shows the whole level. Tap a cell, then Look here or Travel here. ASCII switches to NetHack's exact terminal symbols. The map stays open while you walk; drag to pan.
Look [;]: shows what a square is, with NetHack's own farlook description (for example "a trap (arrow trap)"). Tap a square in the 3D view, use the stick or the arrows, or tap Ahead for the square in front of you. Then tap Look here. Open map shows the full map with the cursor.
Travel [_]: opens the map; pick a cell, then Travel here. The hero travels there; walk or tap to stop.

COMMANDS AND PROMPTS
Commands [F1] lists every NetHack command (#chat, #name, #loot, #pray, ...); with Wizard mode on it also lists NetHack's wizard-mode commands. NetHack's prompts and menus are tappable: yes/no buttons, the direction pad (arrows point where they lead on your screen: up = ahead, Here [.] = your own square), item lists and menus. Tap the message log for the full history of this game.
The game saves itself when you leave (Menu, app pause, close). It never saves while you play.

ON A COMPUTER (Windows, Linux, macOS)
The on-screen touch controls (quick bar, bottom button bar, joystick, turn pad) and the popup keyboard start hidden. The keyboard does everything: F1 Commands, F2 mode, M map, Tab view, Esc back, mouse to look, arrow keys walk in VoxHack, letters and symbols go to NetHack. The main menu switch "On-screen controls: on / off" turns the touch controls on when you want them."""
var _move_turn := false
var _minimap_rect_sig := ""
var _map_bar_sig := ""
var _bottom_off := 175.0
# display safe-area insets in viewport coordinates (notch, camera cutout,
# rounded corners and gesture bar on phones); 0 on desktop and headless
var _safe_l := 0.0
var _safe_t := 0.0
var _safe_r := 0.0
var _safe_b := 0.0


## True for a press on a button or panel (touch or real mouse). Godot also
## sends an emulated mouse click for every touch (emulate_mouse_from_touch is
## on): that second event must be ignored by handlers that also listen to
## touch, or a tap would open and close a panel at once (history, Commands,
## map, minimap) or click through behind a panel that just closed.
static func _press_event(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mb.device != InputEvent.DEVICE_ID_EMULATION
	return false


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	ui_root = root
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# ---- top-left info panel (under the map dim)
	info_panel = PanelContainer.new()
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.custom_minimum_size = Vector2(0, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.028, 0.032, 0.046, 0.74)
	sb.border_color = Color(0.58, 0.47, 0.3, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	info_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(info_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.add_child(vb)

	# Only what NetHack's own terminal shows: its two status rows (name and
	# attributes; Dlvl, gold, HP, Pw, AC, Xp, turns). All controls and rules
	# are in the tutorial overlay.
	status_label = Label.new()
	status_label.name = "NetHackStatus"
	status_label.add_theme_font_size_override("font_size", 15)
	status_label.add_theme_color_override("font_color", Color(0.93, 0.92, 0.86))
	vb.add_child(status_label)

	# NetHack's own status line conditions (Hungry, Confused, Blinded, ...): the
	# 3D view hides the tty screen, so the effects stay readable here
	cond_label = Label.new()
	cond_label.name = "Conditions"
	cond_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cond_label.add_theme_font_size_override("font_size", 16)
	cond_label.add_theme_color_override("font_color", Color(1.0, 0.62, 0.35))
	cond_label.visible = false
	vb.add_child(cond_label)

	# ---- message log: last 3 NetHack messages, newest at the bottom (bright).
	# Tap it to open the full scrollable history of this game (the start story
	# and every later message stay there, nothing gets cut off).
	msg_panel = PanelContainer.new()
	msg_panel.name = "MessagePanel"
	msg_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	msg_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	msg_panel.tooltip_text = "Tap to open all messages"
	var msb := StyleBoxFlat.new()
	msb.bg_color = Color(0.028, 0.032, 0.046, 0.6)
	msb.border_color = Color(0.58, 0.47, 0.3, 0.32)
	msb.set_border_width_all(1)
	msb.set_corner_radius_all(8)
	msb.content_margin_left = 14
	msb.content_margin_right = 14
	msb.content_margin_top = 5
	msb.content_margin_bottom = 6
	msg_panel.add_theme_stylebox_override("panel", msb)
	root.add_child(msg_panel)
	msg_panel.anchor_left = 0.46
	msg_panel.anchor_right = 1.0
	msg_panel.anchor_top = 0.0
	msg_panel.anchor_bottom = 0.0
	msg_panel.offset_left = 0
	msg_panel.offset_right = -120.0
	msg_panel.offset_top = 10
	msg_panel.offset_bottom = 112
	msg_panel.visible = false
	msg_panel.gui_input.connect(func(event: InputEvent):
		if _press_event(event):
			msg_panel.accept_event()
			open_history())
	msg_box = VBoxContainer.new()
	msg_box.name = "MessageLog"
	msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg_box.alignment = BoxContainer.ALIGNMENT_END
	msg_box.add_theme_constant_override("separation", 0)
	msg_panel.add_child(msg_box)
	for i in 3:
		var l := Label.new()
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var ls := LabelSettings.new()
		ls.outline_size = 7
		ls.outline_color = Color(0, 0, 0, 0.9)
		l.label_settings = ls
		l.visible = false
		msg_box.add_child(l)
		msg_labels.append(l)
	_style_msg_labels()

	# ---- pull-up map (under the controls layer)
	_build_maps()

	# ---- controls layer: above the map dim, always usable
	controls = Control.new()
	controls.name = "Controls"
	controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	overlay = HudOverlay.new()
	overlay.name = "Overlay"
	controls.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_build_pad()
	_build_quick_bar()
	_build_button_bar()
	_build_prompt_panel()
	_build_main_menu()          # below the popup keyboard (built next)
	_build_keyboard()
	_build_commands_panel()
	_build_history_panel()
	_build_look_bar()
	_build_tutorial_panel()

	# ---- overlays on top of everything
	flash_rect = ColorRect.new()
	flash_rect.color = Color(0.7, 0.03, 0.0, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash_rect)
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	death_rect = ColorRect.new()
	death_rect.color = Color(0.03, 0.0, 0.0, 0.0)
	death_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(death_rect)
	death_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# death banner: one compact line in the free band under the message log,
	# above the prompt dim and BELOW the prompt panel, so it never covers
	# NetHack's death prompts; the red tint (death_rect) stays over everything
	# as atmosphere
	death_label = Label.new()
	death_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var dls := LabelSettings.new()
	dls.font_size = 34
	dls.font_color = Color(1.0, 0.82, 0.78)
	dls.outline_size = 12
	dls.outline_color = Color(0.12, 0.0, 0.0)
	death_label.label_settings = dls
	death_label.modulate.a = 0.0
	controls.add_child(death_label)
	controls.move_child(death_label, prompt_dim.get_index() + 1)
	death_label.anchor_left = 0.0
	death_label.anchor_right = 1.0
	death_label.anchor_top = 0.0
	death_label.anchor_bottom = 0.0
	death_label.offset_left = 0.0
	death_label.offset_right = 0.0
	death_label.offset_top = 118.0
	death_label.offset_bottom = 176.0

	set_move_mode(false)
	_layout.call_deferred()


func _style_msg_labels() -> void:
	# index 0 = oldest (small, dim), index 2 = newest (big, bright)
	var sizes := [14, 17, 21]
	var alphas := [0.58, 0.8, 1.0]
	for i in 3:
		var ls: LabelSettings = msg_labels[i].label_settings
		ls.font_size = sizes[i]
		ls.font_color = Color(1.0, 0.94, 0.82, alphas[i])


# ------------------------------------------------------------------ pad

func _build_pad() -> void:
	pad = Control.new()
	pad.name = "TurnPad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(pad)
	var side: float = PAD_CELL * 3.0 + PAD_SEP * 2.0
	pad.anchor_left = 0.0
	pad.anchor_right = 0.0
	pad.anchor_top = 1.0
	pad.anchor_bottom = 1.0
	pad.offset_left = 24.0
	pad.offset_top = -175.0 - side
	pad.offset_right = 24.0 + side
	pad.offset_bottom = -175.0
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(PAD_SEP))
	grid.add_theme_constant_override("v_separation", int(PAD_SEP))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(grid)
	var base_col := Color(0.055, 0.06, 0.08, 0.72)
	var border_col := Color(0.62, 0.5, 0.32, 0.55)
	for r in range(3):
		for col in range(3):
			var dir := Vector2i(col - 1, 1 - r)   # top row = up (+y), left col = -x
			var b := PadButton.new()
			b.dir = dir
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(PAD_CELL, PAD_CELL)
			if dir == Vector2i.ZERO:
				b.disabled = true
				b.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
				b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
			else:
				b.add_theme_stylebox_override("normal", _style(base_col, border_col, 18))
				b.add_theme_stylebox_override("hover", _style(base_col.lightened(0.1), border_col.lightened(0.15), 18))
				b.add_theme_stylebox_override("pressed", _style(Color(0.42, 0.17, 0.07, 0.9), Color(0.95, 0.78, 0.45, 0.9), 18))
				b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
				var d: Vector2i = dir
				b.button_down.connect(func():
					pad_pressed.emit(d)
					b.queue_redraw())
				b.button_up.connect(func():
					pad_released.emit(d)
					b.queue_redraw())
				pad_buttons[dir] = b
			grid.add_child(b)


# ------------------------------------------------------------------ quick bar / buttons

func _build_quick_bar() -> void:
	quick_bar = GridContainer.new()
	quick_bar.name = "QuickBar"
	quick_bar.columns = QUICK_COLS
	quick_bar.add_theme_constant_override("h_separation", int(QUICK_GAP))
	quick_bar.add_theme_constant_override("v_separation", int(QUICK_GAP))
	quick_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(quick_bar)
	for c in QUICK:
		var keys := str(c.keys)
		var b := Button.new()
		b.text = str(c.label)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(92, QUICK_H)
		b.add_theme_font_size_override("font_size", 15)
		var bg := Color(0.07, 0.085, 0.11, 0.86)
		if keys == ";" or keys == "_":
			bg = Color(0.1, 0.16, 0.26, 0.9)
		_style_button(b, bg, 4.0)
		b.pressed.connect(func(): quick_pressed.emit(keys))
		quick_bar.add_child(b)
		quick_buttons.append(b)


func _build_button_bar() -> void:
	button_bar = HBoxContainer.new()
	button_bar.name = "ButtonBar"
	button_bar.add_theme_constant_override("separation", 8)
	button_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(button_bar)
	_add_button("View [Tab]", false, func(): view_pressed.emit())
	map_button = _add_button("Map [M]", false, func(): map_pressed.emit())
	mode_button = _add_button("VoxHack [F2]", false, func(): mode_pressed.emit())
	mode_button.add_theme_font_size_override("font_size", 14)
	_add_button("Attack", false, func(): attack_pressed.emit())
	keys_button = _add_button("Keys", true, func(): keys_pressed.emit())
	more_button = 	_add_button("More", false, func(): more_pressed.emit())
	# Menu saves the game quietly with NetHack's own save command and opens the
	# main menu (NetHack's save is save-and-exit; there is no in-place save)
	_add_button("Menu", false, func(): menu_pressed.emit())
	commands_button = _add_button("Commands", false, func(): commands_pressed.emit())


# ------------------------------------------------------------------ maps

func _build_maps() -> void:
	minimap = DungeonMapView.new()
	minimap.name = "MiniMap"
	minimap.setup_nh(nh_main, false, 7.0, 8.0)
	minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minimap.tooltip_text = "Open the map"
	ui_root.add_child(minimap)
	minimap.gui_input.connect(_minimap_input)

	# zoom buttons for the minimap (small screens): −  x1  +
	minimap_zoom_box = HBoxContainer.new()
	minimap_zoom_box.name = "MiniMapZoom"
	minimap_zoom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_zoom_box.add_theme_constant_override("separation", 4)
	ui_root.add_child(minimap_zoom_box)
	minimap_zoom_out = Button.new()
	minimap_zoom_out.text = "−"
	minimap_zoom_out.focus_mode = Control.FOCUS_NONE
	minimap_zoom_out.custom_minimum_size = Vector2(36, 30)
	minimap_zoom_out.add_theme_font_size_override("font_size", 19)
	minimap_zoom_out.tooltip_text = "Zoom the minimap out"
	_style_button(minimap_zoom_out, Color(0.055, 0.06, 0.08, 0.88), 2.0)
	minimap_zoom_out.pressed.connect(func(): zoom_minimap(-1))
	minimap_zoom_box.add_child(minimap_zoom_out)
	minimap_zoom_label = Label.new()
	minimap_zoom_label.text = "x1"
	minimap_zoom_label.custom_minimum_size = Vector2(38, 30)
	minimap_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	minimap_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	minimap_zoom_label.add_theme_font_size_override("font_size", 13)
	minimap_zoom_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	minimap_zoom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_zoom_box.add_child(minimap_zoom_label)
	minimap_zoom_in = Button.new()
	minimap_zoom_in.text = "+"
	minimap_zoom_in.focus_mode = Control.FOCUS_NONE
	minimap_zoom_in.custom_minimum_size = Vector2(36, 30)
	minimap_zoom_in.add_theme_font_size_override("font_size", 19)
	minimap_zoom_in.tooltip_text = "Zoom the minimap in"
	_style_button(minimap_zoom_in, Color(0.055, 0.06, 0.08, 0.88), 2.0)
	minimap_zoom_in.pressed.connect(func(): zoom_minimap(1))
	minimap_zoom_box.add_child(minimap_zoom_in)
	# minimap ASCII switch: both maps show NetHack's terminal symbols and colours
	minimap_ascii_button = Button.new()
	minimap_ascii_button.text = "ASCII"
	minimap_ascii_button.focus_mode = Control.FOCUS_NONE
	minimap_ascii_button.custom_minimum_size = Vector2(54, 30)
	minimap_ascii_button.add_theme_font_size_override("font_size", 13)
	minimap_ascii_button.tooltip_text = "Switch both maps between tiles and NetHack ASCII symbols"
	minimap_ascii_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_button(minimap_ascii_button, Color(0.055, 0.06, 0.08, 0.88), 2.0)
	minimap_ascii_button.pressed.connect(func(): map_action.emit("toggle_ascii"))
	minimap_zoom_box.add_child(minimap_ascii_button)

	map_overlay = Control.new()
	map_overlay.name = "MapOverlay"
	map_overlay.visible = false
	map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_root.add_child(map_overlay)
	map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_overlay.gui_input.connect(_map_overlay_input)

	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.01, 0.018, 0.8)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.name = "MapSlot"
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 6
	center.offset_bottom = -176
	center.offset_left = 10
	center.offset_right = -10

	map_panel = PanelContainer.new()
	map_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	map_panel.custom_minimum_size = Vector2(420, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.062, 0.97)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(12)
	map_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(map_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_panel.add_child(vb)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)
	map_title = Label.new()
	map_title.text = "MAP  ·  tap a cell, then Look here or Travel here"
	map_title.add_theme_font_size_override("font_size", 17)
	map_title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.52))
	map_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(map_title)
	# pull-up map zoom (phone screens are small): −  x1  +
	map_zoom_box = HBoxContainer.new()
	map_zoom_box.name = "MapZoom"
	map_zoom_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_zoom_box.add_theme_constant_override("separation", 4)
	head.add_child(map_zoom_box)
	map_zoom_out = Button.new()
	map_zoom_out.text = "−"
	map_zoom_out.focus_mode = Control.FOCUS_NONE
	map_zoom_out.custom_minimum_size = Vector2(40, 34)
	map_zoom_out.add_theme_font_size_override("font_size", 20)
	map_zoom_out.tooltip_text = "Zoom the map out"
	_style_button(map_zoom_out, Color(0.09, 0.13, 0.2, 0.9), 3.0)
	map_zoom_out.pressed.connect(func(): zoom_map(-1))
	map_zoom_box.add_child(map_zoom_out)
	map_zoom_label = Label.new()
	map_zoom_label.text = "x1"
	map_zoom_label.custom_minimum_size = Vector2(42, 34)
	map_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	map_zoom_label.add_theme_font_size_override("font_size", 14)
	map_zoom_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	map_zoom_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_zoom_box.add_child(map_zoom_label)
	map_zoom_in = Button.new()
	map_zoom_in.text = "+"
	map_zoom_in.focus_mode = Control.FOCUS_NONE
	map_zoom_in.custom_minimum_size = Vector2(40, 34)
	map_zoom_in.add_theme_font_size_override("font_size", 20)
	map_zoom_in.tooltip_text = "Zoom the map in (see a small area with big cells)"
	_style_button(map_zoom_in, Color(0.09, 0.13, 0.2, 0.9), 3.0)
	map_zoom_in.pressed.connect(func(): zoom_map(1))
	map_zoom_box.add_child(map_zoom_in)
	map_ascii_button = Button.new()
	map_ascii_button.text = "ASCII"
	map_ascii_button.focus_mode = Control.FOCUS_NONE
	map_ascii_button.custom_minimum_size = Vector2(78, 34)
	map_ascii_button.add_theme_font_size_override("font_size", 14)
	map_ascii_button.tooltip_text = "Switch the map between tiles and NetHack ASCII symbols"
	_style_button(map_ascii_button, Color(0.09, 0.13, 0.2, 0.9), 3.0)
	map_ascii_button.pressed.connect(func(): map_action.emit("toggle_ascii"))
	head.add_child(map_ascii_button)
	var close_b := Button.new()
	close_b.text = "Close [M]"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(96, 34)
	close_b.add_theme_font_size_override("font_size", 14)
	_style_button(close_b, Color(0.055, 0.06, 0.08, 0.9), 3.0)
	close_b.pressed.connect(func(): map_pressed.emit())
	head.add_child(close_b)

	big_map = DungeonMapView.new()
	big_map.name = "BigMap"
	big_map.setup_nh(nh_main, true, 12.0, 10.0)
	big_map.cell_tapped.connect(func(cell: Vector2i): map_cell_tapped.emit(cell))
	big_map.zoom_step.connect(func(step: int): zoom_map(step))
	big_map.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vb.add_child(big_map)

	# footer bar: what is under the cursor / selection + action buttons
	var bar_panel := PanelContainer.new()
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.06, 0.066, 0.09, 0.92)
	bsb.border_color = Color(0.3, 0.28, 0.22, 0.7)
	bsb.set_border_width_all(1)
	bsb.set_corner_radius_all(8)
	bsb.set_content_margin_all(7)
	bar_panel.add_theme_stylebox_override("panel", bsb)
	bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bar_panel)
	var bar_vb := VBoxContainer.new()
	bar_vb.add_theme_constant_override("separation", 5)
	bar_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_panel.add_child(bar_vb)
	map_info = Label.new()
	map_info.text = "Tap any known cell on the map."
	map_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_info.add_theme_font_size_override("font_size", 16)
	map_info.add_theme_color_override("font_color", Color(0.96, 0.92, 0.8))
	map_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_info.custom_minimum_size = Vector2(0, 24)
	bar_vb.add_child(map_info)
	map_actions = HBoxContainer.new()
	map_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	map_actions.add_theme_constant_override("separation", 8)
	map_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_vb.add_child(map_actions)

	map_legend = Label.new()
	map_legend.text = LEGEND_TILES
	# fixed two-line height: an autowrap Label starts with height 0 before its
	# first layout, which would leave the legend outside the panel
	map_legend.custom_minimum_size = Vector2(0, 34)
	map_legend.add_theme_font_size_override("font_size", 12)
	map_legend.add_theme_color_override("font_color", Color(0.72, 0.72, 0.68))
	map_legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(map_legend)


func _map_overlay_input(event: InputEvent) -> void:
	if not _press_event(event):
		return
	map_overlay.accept_event()
	map_pressed.emit()


func set_map_open(on: bool) -> void:
	if map_overlay != null:
		map_overlay.visible = on
	if on and big_map != null:
		big_map.reset_view()


## Minimap input: mouse wheel zooms, a click / tap opens the big map.
func _minimap_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			minimap.accept_event()
			zoom_minimap(1)
			return
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			minimap.accept_event()
			zoom_minimap(-1)
			return
	if _press_event(event):
		minimap.accept_event()
		map_pressed.emit()


## Zoom the corner minimap in (step > 0) or out (step < 0).
func zoom_minimap(step: int) -> void:
	var idx := 0
	for i in MINIMAP_ZOOMS.size():
		if absf(float(MINIMAP_ZOOMS[i]) - minimap_zoom) < absf(float(MINIMAP_ZOOMS[idx]) - minimap_zoom):
			idx = i
	idx = clampi(idx + step, 0, MINIMAP_ZOOMS.size() - 1)
	set_minimap_zoom(float(MINIMAP_ZOOMS[idx]))


func set_minimap_zoom(z: float) -> void:
	minimap_zoom = clampf(z, float(MINIMAP_ZOOMS[0]), float(MINIMAP_ZOOMS[MINIMAP_ZOOMS.size() - 1]))
	if minimap != null:
		minimap.set_zoom(minimap_zoom)
	if minimap_zoom_label != null:
		var zr := roundf(minimap_zoom)
		minimap_zoom_label.text = ("x%d" % int(zr)) if absf(minimap_zoom - zr) < 0.01 else ("x%.1f" % minimap_zoom)
	if minimap_zoom_out != null:
		minimap_zoom_out.modulate = Color(1, 1, 1, 0.4) if minimap_zoom <= float(MINIMAP_ZOOMS[0]) + 0.01 else Color(1, 1, 1, 1)
	if minimap_zoom_in != null:
		minimap_zoom_in.modulate = Color(1, 1, 1, 0.4) if minimap_zoom >= float(MINIMAP_ZOOMS[MINIMAP_ZOOMS.size() - 1]) - 0.01 else Color(1, 1, 1, 1)
	_minimap_rect_sig = ""


const LEGEND_TILES := "Full level map (79x21): dark squares are unexplored. Gold arrow: you · Red: monster · Gold dot: pet · Orange: closed door · Blue: stairs. Zoom with − / + (mouse wheel, pinch), drag to pan. The map stays open while you walk; ASCII shows NetHack symbols."
const LEGEND_ASCII := "ASCII view (both maps): the exact characters and colours of NetHack's terminal map (you are the @, monsters their letters, items and dungeon features the NetHack symbols). Tiles switches back. Zoom with − / +, drag to pan. Dark squares are unexplored."


## Zoom the pull-up map in (step > 0) or out (step < 0).
func zoom_map(step: int) -> void:
	var idx := 0
	for i in MAP_ZOOMS.size():
		if absf(float(MAP_ZOOMS[i]) - map_zoom) < absf(float(MAP_ZOOMS[idx]) - map_zoom):
			idx = i
	idx = clampi(idx + step, 0, MAP_ZOOMS.size() - 1)
	set_map_zoom(float(MAP_ZOOMS[idx]))


## Set the pull-up map zoom (1.0 = whole level, 2.5 = closest). The map keeps
## its footprint, shows a crop around the hero / cursor and can be dragged.
func set_map_zoom(z: float) -> void:
	map_zoom = clampf(z, float(MAP_ZOOMS[0]), float(MAP_ZOOMS[MAP_ZOOMS.size() - 1]))
	if big_map != null:
		big_map.set_zoom(map_zoom)
	if map_zoom_label != null:
		var zr := roundf(map_zoom)
		map_zoom_label.text = ("x%d" % int(zr)) if absf(map_zoom - zr) < 0.01 else ("x%.1f" % map_zoom)
	if map_zoom_out != null:
		map_zoom_out.modulate = Color(1, 1, 1, 0.4) if map_zoom <= float(MAP_ZOOMS[0]) + 0.01 else Color(1, 1, 1, 1)
	if map_zoom_in != null:
		map_zoom_in.modulate = Color(1, 1, 1, 0.4) if map_zoom >= float(MAP_ZOOMS[MAP_ZOOMS.size() - 1]) - 0.01 else Color(1, 1, 1, 1)


## Maps: switch between tiles and NetHack ASCII symbols (pull-up map and the
## corner minimap use the same mode so both always match).
func set_map_ascii(on: bool) -> void:
	if big_map != null:
		big_map.set_ascii(on)
	if minimap != null:
		minimap.set_ascii(on)
	if map_ascii_button != null:
		map_ascii_button.text = "Tiles" if on else "ASCII"
	if minimap_ascii_button != null:
		minimap_ascii_button.text = "Tiles" if on else "ASCII"
	if map_legend != null:
		map_legend.text = LEGEND_ASCII if on else LEGEND_TILES


## Footer of the pull-up map: info line + action buttons [{"id", "label", "accent"}].
func set_map_bar(info: String, actions: Array) -> void:
	if map_info == null:
		return
	var sig := info + "|" + str(actions)
	if sig == _map_bar_sig:
		return
	_map_bar_sig = sig
	map_info.text = info
	for ch in map_actions.get_children():
		ch.queue_free()
	for a in actions:
		var b := Button.new()
		b.text = str(a.label)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 40)
		b.add_theme_font_size_override("font_size", 16)
		var accent: bool = bool(a.get("accent", false))
		_style_button(b, Color(0.42, 0.17, 0.07, 0.95) if accent else Color(0.09, 0.11, 0.15, 0.95), 6.0)
		var id := str(a.id)
		b.pressed.connect(func(): map_action.emit(id))
		map_actions.add_child(b)
	map_actions.visible = not actions.is_empty()


# ------------------------------------------------------------------ keyboard

func _build_keyboard() -> void:
	keyboard = NHKeyboard.new()
	keyboard.name = "Keyboard"
	keyboard.visible = false
	controls.add_child(keyboard)
	keyboard.key_pressed.connect(func(text: String): keyboard_key.emit(text))
	keyboard.hide_requested.connect(func():
		set_keyboard_open(false)
		keyboard_hidden.emit())


func set_keyboard_open(on: bool) -> void:
	if on and not touch_controls:
		return                      # a computer has a real keyboard
	if keyboard == null or keyboard_open == on:
		return
	keyboard_open = on
	keyboard.visible = on
	if on:
		keyboard.reset_layer()
	_update_prompt_offset()
	_prompt_sig = ""
	var sb: StyleBoxFlat = keys_button.get_theme_stylebox("normal")
	if sb != null:
		sb.bg_color = Color(0.16, 0.34, 0.52, 0.95) if on else Color(0.12, 0.28, 0.42, 0.9)


func _update_prompt_offset() -> void:
	if prompt_slot == null:
		return
	var kb_h: float = NHKeyboard.KB_H + _safe_b
	prompt_slot.offset_bottom = -(kb_h + 6.0) if keyboard_open else -_bottom_off
	if menu_slot != null:
		# the name entry page sits above the popup keyboard while it is open
		menu_slot.offset_bottom = -(kb_h - 8.0) if keyboard_open and name_entry_open else -(16.0 + _safe_b)
	if look_slot != null:
		look_slot.offset_bottom = -(kb_h + 6.0) if keyboard_open else -_bottom_off


# ------------------------------------------------------------------ prompt / menu panel

func _build_prompt_panel() -> void:
	# dark dim behind an open prompt / menu: nothing of the 3D view or the
	# lower controls shows through the panel any more
	prompt_dim = ColorRect.new()
	prompt_dim.name = "PromptDim"
	prompt_dim.color = Color(0.008, 0.01, 0.018, 0.78)
	prompt_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	prompt_dim.visible = false
	controls.add_child(prompt_dim)
	prompt_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	prompt_slot = VBoxContainer.new()
	prompt_slot.name = "PromptSlot"
	prompt_slot.alignment = BoxContainer.ALIGNMENT_END
	prompt_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(prompt_slot)
	prompt_slot.anchor_left = 0.0
	prompt_slot.anchor_right = 1.0
	prompt_slot.anchor_top = 0.0
	prompt_slot.anchor_bottom = 1.0
	prompt_slot.offset_left = 0
	prompt_slot.offset_right = 0
	prompt_slot.offset_top = 0
	prompt_slot.offset_bottom = -_bottom_off

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_slot.add_child(center)

	prompt_panel = PanelContainer.new()
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	prompt_panel.custom_minimum_size = Vector2(700, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.06, 0.085, 1.0)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(14)
	prompt_panel.add_theme_stylebox_override("panel", sb)
	prompt_panel.visible = false
	center.add_child(prompt_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.add_child(vb)

	prompt_title = Label.new()
	prompt_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_title.add_theme_font_size_override("font_size", 18)
	prompt_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.58))
	prompt_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(prompt_title)

	# Live text answer field: a real field inside the popup for getlin prompts
	# (wish, genocide, name, note ...). The typed text shows here, not only in
	# the message row. Tapping the field brings the popup keyboard back.
	prompt_entry = PanelContainer.new()
	prompt_entry.name = "PromptEntry"
	prompt_entry.mouse_filter = Control.MOUSE_FILTER_STOP
	prompt_entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	prompt_entry.tooltip_text = "Tap to open the keys"
	prompt_entry.custom_minimum_size = Vector2(0, 52)
	var pesb := StyleBoxFlat.new()
	pesb.bg_color = Color(0.02, 0.024, 0.036, 1.0)
	pesb.border_color = Color(0.62, 0.5, 0.32, 0.85)
	pesb.set_border_width_all(2)
	pesb.set_corner_radius_all(9)
	pesb.set_content_margin_all(10)
	prompt_entry.add_theme_stylebox_override("panel", pesb)
	prompt_entry.visible = false
	prompt_entry.gui_input.connect(func(event: InputEvent):
		if _press_event(event):
			prompt_entry.accept_event()
			if not keyboard_open:
				set_keyboard_open(true))
	vb.add_child(prompt_entry)
	prompt_entry_label = Label.new()
	prompt_entry_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_entry_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_entry_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_entry_label.add_theme_font_size_override("font_size", 24)
	prompt_entry_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_entry.add_child(prompt_entry_label)

	# Scrollable body: long text pages (the start story, farlook descriptions)
	# and long menus scroll inside the panel instead of being cut off or
	# growing past the screen edge.
	# Touch screens: ScrollContainer drag-scrolls from the emulated mouse events
	# (pointing/emulate_mouse_from_touch is on in project.godot). A touch drag
	# must pass through the rows (mouse_filter PASS) up to this scroll container,
	# and scroll_deadzone keeps a tap a tap.
	prompt_scroll = ScrollContainer.new()
	prompt_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	prompt_scroll.scroll_deadzone = 10
	prompt_scroll.visible = false
	prompt_scroll.custom_minimum_size = Vector2(0, 40)
	vb.add_child(prompt_scroll)
	prompt_body = VBoxContainer.new()
	prompt_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_body.add_theme_constant_override("separation", 6)
	prompt_scroll.add_child(prompt_body)

	prompt_info = Label.new()
	prompt_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_info.add_theme_font_size_override("font_size", 15)
	prompt_info.add_theme_color_override("font_color", Color(0.9, 0.9, 0.84))
	prompt_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_info.visible = false
	prompt_body.add_child(prompt_info)

	prompt_list = VBoxContainer.new()
	prompt_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_list.add_theme_constant_override("separation", 4)
	prompt_body.add_child(prompt_list)

	# direction buttons for NetHack's "In what direction?" prompts (3x3 pad).
	# The pad is relative to the view, like the walk controls: the top button is
	# the direction ahead on screen. nh_main turns a button into NetHack's map
	# direction with the camera angle (a compass pad sent the wrong direction
	# whenever the view was turned, e.g. #chat beside a creature next to you).
	# The eight directions are drawn arrows (no font glyphs; an arrow always
	# shows where it leads on the screen); the centre is Here [.] for the
	# hero's own square.
	prompt_dirs = GridContainer.new()
	prompt_dirs.columns = 3
	prompt_dirs.add_theme_constant_override("h_separation", 6)
	prompt_dirs.add_theme_constant_override("v_separation", 6)
	prompt_dirs.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prompt_dirs.visible = false
	vb.add_child(prompt_dirs)
	# centre = the hero's own square: NetHack's getdir() takes '.' for "here"
	# (#loot, #chat, #force, #untrap ... work on your own square)
	# [pad vector (x = right, y = up/ahead on screen), map key or "", tooltip]
	var dir_defs: Array = [[Vector2i(-1, 1), "", "Ahead-left on your screen"], [Vector2i(0, 1), "", "Ahead on your screen"],
		[Vector2i(1, 1), "", "Ahead-right on your screen"],
		[Vector2i(-1, 0), "", "Left on your screen"], [Vector2i.ZERO, ".", "Here: your own square  [.]"],
		[Vector2i(1, 0), "", "Right on your screen"],
		[Vector2i(-1, -1), "", "Behind-left on your screen"], [Vector2i(0, -1), "", "Behind on your screen"],
		[Vector2i(1, -1), "", "Behind-right on your screen"]]
	for dd in dir_defs:
		var dpad: Vector2i = dd[0]
		var dkey := str(dd[1])
		var here: bool = dkey == "."
		if here:
			var db := _small_button("Here  [.]", Color(0.2, 0.12, 0.05, 0.95), func(): answer_pressed.emit("."))
			db.custom_minimum_size = Vector2(104, 44)
			db.add_theme_font_size_override("font_size", 16)
			db.tooltip_text = str(dd[2])
			prompt_dirs.add_child(db)
		else:
			var ab := PromptDirButton.new()
			ab.dir = dpad
			ab.focus_mode = Control.FOCUS_NONE
			ab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var sb_arrow := StyleBoxFlat.new()
			sb_arrow.bg_color = Color(0.09, 0.13, 0.2, 0.95)
			sb_arrow.border_color = Color(0.38, 0.46, 0.56, 0.6)
			sb_arrow.set_border_width_all(1)
			sb_arrow.set_corner_radius_all(8)
			ab.add_theme_stylebox_override("normal", sb_arrow)
			var sb_arrow_hi := sb_arrow.duplicate() as StyleBoxFlat
			sb_arrow_hi.bg_color = Color(0.16, 0.24, 0.36, 0.98)
			sb_arrow_hi.border_color = Color(0.95, 0.8, 0.5, 0.9)
			ab.add_theme_stylebox_override("hover", sb_arrow_hi)
			ab.add_theme_stylebox_override("pressed", sb_arrow_hi)
			ab.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			ab.custom_minimum_size = Vector2(92, 44)
			ab.tooltip_text = str(dd[2])
			ab.pressed.connect(func(): prompt_dir_pressed.emit(dpad))
			prompt_dirs.add_child(ab)

	prompt_flow = HFlowContainer.new()
	prompt_flow.add_theme_constant_override("h_separation", 6)
	prompt_flow.add_theme_constant_override("v_separation", 6)
	prompt_flow.alignment = FlowContainer.ALIGNMENT_CENTER
	vb.add_child(prompt_flow)


## Update the NetHack prompt / menu panel. `data` keys:
##   visible, title, info_lines (Array[String]), entries (Array[{key,label,selected}]),
##   multi (multi-select list: tap entries to toggle, Enter confirms),
##   answers (Array[String]), labels ({key: text}), default (highlighted key),
##   directions (3x3 direction pad), need_input, item_prompt, more, new_game, start
func set_prompt(data: Dictionary) -> void:
	var sig := str(data) + ("|kb" if keyboard_open else "")
	if sig == _prompt_sig:
		return
	_prompt_sig = sig
	var visible_flag: bool = bool(data.get("visible", false))
	prompt_panel.visible = visible_flag
	prompt_dim.visible = visible_flag
	if not visible_flag:
		return
	prompt_title.text = str(data.get("title", ""))
	var entry_on: bool = bool(data.get("need_input", false)) and not bool(data.get("more", false))
	prompt_entry.visible = entry_on
	if entry_on:
		var typed: String = str(data.get("typed", ""))
		if typed != "":
			prompt_entry_label.text = typed + "_"
			prompt_entry_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.82))
		else:
			prompt_entry_label.text = "Type here ..."
			prompt_entry_label.add_theme_color_override("font_color", Color(0.55, 0.55, 0.5))
	var info_lines: Array = data.get("info_lines", [])
	prompt_info.text = "\n".join(PackedStringArray(info_lines))
	prompt_info.visible = not info_lines.is_empty()

	for ch in prompt_list.get_children():
		ch.queue_free()
	for ch in prompt_flow.get_children():
		ch.queue_free()

	var entries: Array = data.get("entries", [])
	var multi: bool = bool(data.get("multi", false))
	var need_input: bool = bool(data.get("need_input", false))
	var more_flag: bool = bool(data.get("more", false))
	var item_prompt: bool = bool(data.get("item_prompt", false))
	var start_flag: bool = bool(data.get("start", false))
	var unselected_keys := ""
	var heading_n := 0
	for e in entries:
		if bool(e.get("heading", false)):
			# category heading of a grouped window (the inventory): a small
			# plain label between the item rows, not a button
			heading_n += 1
			var hl := Label.new()
			hl.text = str(e.get("label", ""))
			hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hl.custom_minimum_size = Vector2(0, 26)
			hl.add_theme_font_size_override("font_size", 14)
			hl.add_theme_color_override("font_color", Color(0.86, 0.72, 0.46))
			prompt_list.add_child(hl)
			continue
		var selected := bool(e.get("selected", false))
		var b := Button.new()
		if multi:
			b.text = "%s   %s   [%s]" % ["[x]" if selected else "[  ]", str(e.label), str(e.key)]
			_style_button(b, Color(0.13, 0.26, 0.14, 0.95) if selected else Color(0.07, 0.075, 0.1, 0.92), 6.0)
			if selected:
				var sbx := _style(Color(0.13, 0.26, 0.14, 0.95), Color(0.85, 0.7, 0.42, 0.8), 9)
				sbx.set_content_margin_all(8.0)
				b.add_theme_stylebox_override("normal", sbx)
				b.add_theme_color_override("font_color", Color(1.0, 0.93, 0.7))
			else:
				unselected_keys += str(e.key)
		else:
			b.text = "  %s   [%s]" % [str(e.label), str(e.key)]
			_style_button(b, Color(0.07, 0.075, 0.1, 0.92), 6.0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS   # let a finger drag scroll the list
		b.custom_minimum_size = Vector2(0, 40 if multi else 38)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		var k := str(e.key)
		b.pressed.connect(func(): answer_pressed.emit(k))
		prompt_list.add_child(b)

	var info_count: int = info_lines.size()
	# info lines wrap at about 70 characters in the 700 px panel
	var info_h := 0.0
	for ln in info_lines:
		info_h += 25.0 * float(maxi(1, int(ceil(float(str(ln).length()) / 66.0))))
	var content_h := info_h + float(entries.size() - heading_n) * 46.0 + float(heading_n) * 30.0 + 6.0
	if entries.is_empty() and info_count == 0:
		prompt_scroll.visible = false
	else:
		prompt_scroll.visible = true
		var max_h: float = 150.0 if keyboard_open else (330.0 if start_flag else 268.0)
		prompt_scroll.custom_minimum_size = Vector2(0, clampf(content_h, 34.0, max_h))
		prompt_scroll.scroll_vertical = 0

	if bool(data.get("main_menu", false)):
		prompt_flow.add_child(_small_button("Main menu", Color(0.42, 0.17, 0.07, 0.95), func():
			menu_pressed.emit()))
	if more_flag:
		prompt_flow.add_child(_small_button("More  [Space]", Color(0.42, 0.17, 0.07, 0.95), func():
			more_pressed.emit()))
	var answers_arr: Array = data.get("answers", [])
	var labels: Dictionary = data.get("labels", {})
	var default_ans := str(data.get("default", ""))
	for a in answers_arr:
		var ch := str(a)
		var lab := str(labels.get(ch, ch.to_upper()))
		var ans_bg := Color(0.1, 0.17, 0.11, 0.95)
		if ch == default_ans:
			ans_bg = Color(0.42, 0.25, 0.07, 0.95)     # NetHack's default answer
		var ab := _small_button(lab, ans_bg, func(): answer_pressed.emit(ch))
		ab.custom_minimum_size = Vector2(maxf(64.0, 30.0 + float(lab.length()) * 11.0), 42)
		prompt_flow.add_child(ab)
	if item_prompt:
		prompt_flow.add_child(_small_button("Choose from list [*]", Color(0.09, 0.13, 0.2, 0.95), func():
			answer_pressed.emit("*")))
	var directions: bool = bool(data.get("directions", false))
	prompt_dirs.visible = directions
	if multi:
		if not entries.is_empty() and unselected_keys != "":
			var keys_all := unselected_keys
			prompt_flow.add_child(_small_button("Select all", Color(0.09, 0.13, 0.2, 0.95), func():
				answer_pressed.emit(keys_all)))
		prompt_flow.add_child(_small_button("Take all selected  [Enter]", Color(0.42, 0.17, 0.07, 0.95), func():
			answer_pressed.emit("\r")))
		prompt_flow.add_child(_small_button("Esc", Color(0.07, 0.075, 0.1, 0.92), func():
			answer_pressed.emit("\u001b")))
	else:
		# One-tap lists (inventory, inline item prompts, menus) need no Enter.
		# Typed answers keep Enter; yes/no prompts with a No answer need no Esc;
		# a plain --More-- page only needs its More button (or Space).
		if need_input:
			prompt_flow.add_child(_small_button("Enter", Color(0.07, 0.075, 0.1, 0.92), func():
				answer_pressed.emit("\r")))
		# A bare single-key prompt (NetHack's "&" asks "What command?") offers Esc
		# so touch players can cancel it too; NetHack asks for Esc twice there.
		var plain_key_prompt: bool = not more_flag and entries.is_empty() and answers_arr.is_empty() \
			and not item_prompt and not directions and not bool(data.get("main_menu", false)) \
			and not bool(data.get("start", false)) and str(data.get("title", "")) != ""
		var show_esc: bool = directions or item_prompt or not entries.is_empty() or need_input \
			or plain_key_prompt or (not answers_arr.is_empty() and not labels.has("n"))
		if show_esc and (not more_flag or not entries.is_empty()):
			prompt_flow.add_child(_small_button("Esc", Color(0.07, 0.075, 0.1, 0.92), func():
				answer_pressed.emit("\u001b")))
	prompt_flow.visible = prompt_flow.get_child_count() > 0


func _small_button(text: String, bg: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(56, 42)
	b.add_theme_font_size_override("font_size", 17)
	_style_button(b, bg)
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ command menu

func _build_commands_panel() -> void:
	commands_overlay = Control.new()
	commands_overlay.name = "CommandsOverlay"
	commands_overlay.visible = false
	commands_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	controls.add_child(commands_overlay)
	commands_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	commands_overlay.gui_input.connect(func(event: InputEvent):
		if _press_event(event):
			commands_overlay.accept_event()
			commands_closed.emit())

	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.01, 0.018, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	commands_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	commands_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -160

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.062, 0.98)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := Label.new()
	title.text = "NETHACK COMMANDS  ·  tap one, then answer the prompt  ·  Keys opens a full keyboard"
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.52))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var tut_b := Button.new()
	tut_b.text = "Tutorial"
	tut_b.focus_mode = Control.FOCUS_NONE
	tut_b.custom_minimum_size = Vector2(110, 40)
	tut_b.add_theme_font_size_override("font_size", 15)
	_style_button(tut_b, Color(0.09, 0.13, 0.2, 0.93))
	tut_b.pressed.connect(open_tutorial)
	head.add_child(tut_b)
	var close_b := Button.new()
	close_b.text = "Close  [F1]"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(110, 40)
	close_b.add_theme_font_size_override("font_size", 15)
	_style_button(close_b, Color(0.055, 0.06, 0.08, 0.9))
	close_b.pressed.connect(func(): commands_closed.emit())
	head.add_child(close_b)

	commands_scroll = ScrollContainer.new()
	commands_scroll.scroll_deadzone = 10
	commands_scroll.custom_minimum_size = Vector2(880, 400)
	commands_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(commands_scroll)
	var cmd_box := VBoxContainer.new()
	cmd_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_box.add_theme_constant_override("separation", 8)
	commands_scroll.add_child(cmd_box)
	commands_wizard_label = Label.new()
	commands_wizard_label.text = "WIZARD MODE COMMANDS  ·  NetHack debug mode (the main menu switch \"Wizard mode\" is on)"
	commands_wizard_label.add_theme_font_size_override("font_size", 15)
	commands_wizard_label.add_theme_color_override("font_color", Color(0.86, 0.66, 0.98))
	commands_wizard_label.visible = false
	cmd_box.add_child(commands_wizard_label)
	commands_grid = GridContainer.new()
	commands_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	commands_grid.columns = 3
	commands_grid.add_theme_constant_override("h_separation", 8)
	commands_grid.add_theme_constant_override("v_separation", 8)
	commands_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_box.add_child(commands_grid)
	_fill_commands_grid()


## Fill the Commands grid: NetHack's normal commands and, while the Wizard mode
## switch is on, the wizard-mode (debug) commands below them.
func _fill_commands_grid() -> void:
	if commands_grid == null:
		return
	for ch in commands_grid.get_children():
		commands_grid.remove_child(ch)
		ch.queue_free()
	if commands_wizard_label != null:
		commands_wizard_label.visible = wizard_commands_shown
	var shown: Array = COMMANDS.duplicate()
	if wizard_commands_shown:
		shown.append_array(WIZARD_COMMANDS)
	for c in shown:
		var b := Button.new()
		var keys := str(c.keys)
		var is_wiz: bool = shown.find(c) >= COMMANDS.size()
		b.text = "%s   [%s]" % [str(c.label), _keys_shown(keys)]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS   # let a finger drag scroll the list
		b.custom_minimum_size = Vector2(280, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 16)
		_style_button(b, Color(0.19, 0.12, 0.26, 0.95) if is_wiz else Color(0.07, 0.075, 0.1, 0.92), 8.0)
		b.pressed.connect(func(): command_chosen.emit(keys))
		commands_grid.add_child(b)


## Show or hide NetHack's wizard-mode commands in the Commands menu (the main
## menu's Wizard mode switch calls this with the same value as the game's
## wizard_mode flag, so a wizard-mode game has them on every device).
func set_wizard_commands(on: bool) -> void:
	wizard_commands_shown = on
	if commands_grid == null:
		return
	if commands_grid.get_child_count() == COMMANDS.size() + (WIZARD_COMMANDS.size() if on else 0):
		if commands_wizard_label != null:
			commands_wizard_label.visible = on
		return
	_fill_commands_grid()


func set_commands_open(on: bool) -> void:
	if commands_overlay != null:
		commands_overlay.visible = on


# ------------------------------------------------------------------ message history

## Full message history of the game: every NetHack message and every --More--
## text page (start story, welcome, look descriptions) is kept here, so a
## message that scrolled off the 3-line ticker can still be read.
func _build_history_panel() -> void:
	history_overlay = Control.new()
	history_overlay.name = "HistoryOverlay"
	history_overlay.visible = false
	history_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	controls.add_child(history_overlay)
	history_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	history_overlay.gui_input.connect(func(event: InputEvent):
		if _press_event(event):
			history_overlay.accept_event()
			close_history())

	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.01, 0.018, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	history_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	history_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 28
	center.offset_bottom = -28
	center.offset_left = 40
	center.offset_right = -40

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(840, 0)
	panel.gui_input.connect(func(_event: InputEvent): panel.accept_event())
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.062, 0.98)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := Label.new()
	title.text = "MESSAGES  ·  full log of this game"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.52))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_b := Button.new()
	close_b.text = "Close  [Esc]"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(120, 40)
	close_b.add_theme_font_size_override("font_size", 15)
	_style_button(close_b, Color(0.42, 0.17, 0.07, 0.95))
	close_b.pressed.connect(close_history)
	head.add_child(close_b)

	history_scroll = ScrollContainer.new()
	history_scroll.scroll_deadzone = 10
	history_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	history_scroll.custom_minimum_size = Vector2(0, 430)
	history_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(history_scroll)
	history_list = VBoxContainer.new()
	history_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	history_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	history_list.add_theme_constant_override("separation", 3)
	history_scroll.add_child(history_list)


func open_history() -> void:
	if history_overlay == null:
		return
	history_open = true
	for ch in history_list.get_children():
		ch.queue_free()
	if history.is_empty():
		var e := Label.new()
		e.text = "(no messages yet)"
		e.add_theme_font_size_override("font_size", 16)
		e.add_theme_color_override("font_color", Color(0.75, 0.75, 0.7))
		history_list.add_child(e)
	else:
		var n := history.size()
		for i in n:
			var l := Label.new()
			l.text = history[i]
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var newest: bool = i == n - 1
			l.add_theme_font_size_override("font_size", 18 if newest else 15)
			l.add_theme_color_override("font_color", Color(1.0, 0.94, 0.82) if newest else Color(0.85, 0.85, 0.8))
			history_list.add_child(l)
	history_overlay.visible = true
	history_overlay.move_to_front()
	_scroll_history_bottom.call_deferred()


func _scroll_history_bottom() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if history_scroll != null:
		history_scroll.scroll_vertical = int(history_scroll.get_v_scroll_bar().max_value)


func close_history() -> void:
	if history_overlay != null:
		history_overlay.visible = false
	history_open = false


# ------------------------------------------------------------------ tutorial

## Scrollable tutorial page: every control, gesture and rule in one place.
## Opened from the main menu and from the top of the Commands menu.
func _build_tutorial_panel() -> void:
	tutorial_overlay = Control.new()
	tutorial_overlay.name = "TutorialOverlay"
	tutorial_overlay.visible = false
	tutorial_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	controls.add_child(tutorial_overlay)
	tutorial_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.008, 0.01, 0.018, 0.86)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 24
	center.offset_bottom = -24
	center.offset_left = 40
	center.offset_right = -40

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(860, 0)
	panel.gui_input.connect(func(_event: InputEvent): panel.accept_event())
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.062, 0.98)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var title := Label.new()
	title.text = "TUTORIAL  ·  how to play"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.52))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close_b := Button.new()
	close_b.text = "Close  [Esc]"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(120, 40)
	close_b.add_theme_font_size_override("font_size", 15)
	_style_button(close_b, Color(0.42, 0.17, 0.07, 0.95))
	close_b.pressed.connect(close_tutorial)
	head.add_child(close_b)

	tutorial_scroll = ScrollContainer.new()
	tutorial_scroll.scroll_deadzone = 10
	tutorial_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tutorial_scroll.custom_minimum_size = Vector2(0, 470)
	tutorial_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(tutorial_scroll)
	var body := Label.new()
	body.name = "TutorialText"
	body.text = TUTORIAL_TEXT
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_font_size_override("font_size", 16)
	body.add_theme_color_override("font_color", Color(0.9, 0.9, 0.85))
	var ls := LabelSettings.new()
	ls.line_spacing = 4.0
	body.label_settings = ls
	tutorial_scroll.add_child(body)


func open_tutorial() -> void:
	if tutorial_overlay == null:
		return
	tutorial_open = true
	tutorial_overlay.visible = true
	tutorial_overlay.move_to_front()
	if tutorial_scroll != null:
		tutorial_scroll.scroll_vertical = 0


func close_tutorial() -> void:
	if tutorial_overlay != null:
		tutorial_overlay.visible = false
	tutorial_open = false


# ------------------------------------------------------------------ look bar (farlook without the map)

## Compact bar above the quick chips: title, NetHack's description of the
## cursor square and the cursor buttons. Shown while a farlook / getpos cursor
## is active and the big map is closed.
func _build_look_bar() -> void:
	look_slot = VBoxContainer.new()
	look_slot.name = "LookSlot"
	look_slot.alignment = BoxContainer.ALIGNMENT_END
	look_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(look_slot)
	look_slot.anchor_left = 0.0
	look_slot.anchor_right = 1.0
	look_slot.anchor_top = 0.0
	look_slot.anchor_bottom = 1.0
	look_slot.offset_left = 0
	look_slot.offset_right = 0
	look_slot.offset_top = 0
	look_slot.offset_bottom = -_bottom_off

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	look_slot.add_child(center)

	look_panel = PanelContainer.new()
	look_panel.name = "LookPanel"
	look_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	look_panel.custom_minimum_size = Vector2(720, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.062, 0.94)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(12)
	look_panel.add_theme_stylebox_override("panel", sb)
	look_panel.visible = false
	center.add_child(look_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	look_panel.add_child(vb)
	look_title = Label.new()
	look_title.add_theme_font_size_override("font_size", 16)
	look_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.58))
	look_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(look_title)
	look_info = Label.new()
	look_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look_info.add_theme_font_size_override("font_size", 19)
	look_info.add_theme_color_override("font_color", Color(0.95, 0.94, 0.88))
	look_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(look_info)
	look_actions = HBoxContainer.new()
	look_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	look_actions.add_theme_constant_override("separation", 8)
	vb.add_child(look_actions)


## Show or hide the farlook bar. `actions` is [{id, label, accent}] and is
## sent back through the map_action signal (same ids as the map footer).
func set_look_bar(on: bool, title: String = "", info: String = "", actions: Array = []) -> void:
	if look_panel == null:
		return
	var sig := ("1|" if on else "0|") + title + "|" + info + "|" + str(actions)
	if sig == _look_bar_sig:
		return
	_look_bar_sig = sig
	look_panel.visible = on
	if not on:
		return
	look_title.text = title
	look_info.text = info
	for ch in look_actions.get_children():
		ch.queue_free()
	for a in actions:
		var b := Button.new()
		b.text = str(a.label)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 16)
		var accent: bool = bool(a.get("accent", false))
		_style_button(b, Color(0.42, 0.17, 0.07, 0.95) if accent else Color(0.09, 0.11, 0.15, 0.95), 6.0)
		var id := str(a.id)
		b.pressed.connect(func(): map_action.emit(id))
		look_actions.add_child(b)


# ------------------------------------------------------------------ main menu

## Main menu overlay: the launch screen and the only place where saves are
## loaded or deleted. Home page: Continue (latest save), New character, Sound,
## Quit and all saved characters (Load / Delete). Name entry page: the hero
## name, Start game and Back. The popup keyboard is built after this overlay,
## so it draws above the menu.
func _build_main_menu() -> void:
	menu_overlay = Control.new()
	menu_overlay.name = "MainMenu"
	menu_overlay.visible = false
	menu_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	controls.add_child(menu_overlay)
	menu_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.012, 0.015, 0.026, 0.96)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	menu_slot = CenterContainer.new()
	menu_slot.name = "MenuSlot"
	menu_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_overlay.add_child(menu_slot)
	menu_slot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu_slot.offset_left = 24
	menu_slot.offset_right = -24
	menu_slot.offset_top = 12
	menu_slot.offset_bottom = -16

	menu_panel = PanelContainer.new()
	menu_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	menu_panel.custom_minimum_size = Vector2(840, 0)
	menu_panel.gui_input.connect(func(_event: InputEvent): menu_panel.accept_event())
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.045, 0.05, 0.072, 1.0)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.75)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(20)
	menu_panel.add_theme_stylebox_override("panel", sb)
	menu_slot.add_child(menu_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 14)
	menu_panel.add_child(root_vb)

	# ---- home page
	menu_home = VBoxContainer.new()
	menu_home.add_theme_constant_override("separation", 11)
	root_vb.add_child(menu_home)

	var title := Label.new()
	title.text = "LIVING DUNGEON"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Color(0.96, 0.8, 0.5))
	menu_home.add_child(title)
	var sub := Label.new()
	sub.text = "NetHack 3.6.7  ·  the classic dungeon in 3D"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.72, 0.72, 0.66))
	menu_home.add_child(sub)

	menu_continue_b = _menu_button("Continue", Color(0.42, 0.17, 0.07, 0.97), 60.0, 19)
	menu_continue_b.pressed.connect(func(): main_menu_continue.emit())
	menu_home.add_child(menu_continue_b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	menu_home.add_child(row)
	menu_new_b = _menu_button("New character", Color(0.14, 0.3, 0.2, 0.97), 52.0, 19)
	menu_new_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_new_b.pressed.connect(func(): main_menu_new.emit())
	row.add_child(menu_new_b)
	menu_tutorial_b = _menu_button("Tutorial", Color(0.09, 0.13, 0.2, 0.94), 52.0, 16)
	menu_tutorial_b.custom_minimum_size = Vector2(130, 52)
	menu_tutorial_b.size_flags_horizontal = Control.SIZE_SHRINK_END
	menu_tutorial_b.pressed.connect(open_tutorial)
	row.add_child(menu_tutorial_b)
	menu_quit_b = _menu_button("Quit", Color(0.07, 0.075, 0.1, 0.94), 52.0, 16)
	menu_quit_b.custom_minimum_size = Vector2(110, 52)
	menu_quit_b.size_flags_horizontal = Control.SIZE_SHRINK_END
	menu_quit_b.pressed.connect(func(): main_menu_quit.emit())
	row.add_child(menu_quit_b)

	# settings row: sound effects and NetHack's debug ("wizard") mode
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	menu_home.add_child(row2)
	menu_sound_b = _menu_button("Sound: on", Color(0.07, 0.075, 0.1, 0.94), 46.0, 16)
	menu_sound_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_sound_b.pressed.connect(func(): main_menu_sound.emit())
	row2.add_child(menu_sound_b)
	menu_wizard_b = _menu_button("Wizard mode: off", Color(0.07, 0.075, 0.1, 0.94), 46.0, 16)
	menu_wizard_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_wizard_b.pressed.connect(func(): main_menu_wizard.emit())
	row2.add_child(menu_wizard_b)
	menu_touch_b = _menu_button("On-screen controls: on", Color(0.07, 0.075, 0.1, 0.94), 46.0, 15)
	menu_touch_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_touch_b.pressed.connect(func(): main_menu_touch.emit())
	row2.add_child(menu_touch_b)

	menu_saves_heading = Label.new()
	menu_saves_heading.text = "SAVED CHARACTERS"
	menu_saves_heading.add_theme_font_size_override("font_size", 14)
	menu_saves_heading.add_theme_color_override("font_color", Color(0.86, 0.72, 0.46))
	menu_home.add_child(menu_saves_heading)

	menu_scroll = ScrollContainer.new()
	menu_scroll.scroll_deadzone = 10
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_scroll.custom_minimum_size = Vector2(0, 184)
	menu_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu_home.add_child(menu_scroll)
	menu_saves_list = VBoxContainer.new()
	menu_saves_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_saves_list.add_theme_constant_override("separation", 6)
	menu_scroll.add_child(menu_saves_list)

	menu_status = Label.new()
	menu_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_status.custom_minimum_size = Vector2(0, 22)
	menu_status.add_theme_font_size_override("font_size", 15)
	menu_status.add_theme_color_override("font_color", Color(1.0, 0.86, 0.58))
	menu_home.add_child(menu_status)

	# ---- name entry page
	name_box = VBoxContainer.new()
	name_box.add_theme_constant_override("separation", 12)
	name_box.visible = false
	root_vb.add_child(name_box)

	# NetHack's own first question at the start of a game
	name_title = Label.new()
	name_title.text = "Who are you?"
	name_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_title.add_theme_font_size_override("font_size", 34)
	name_title.add_theme_color_override("font_color", Color(0.96, 0.8, 0.5))
	name_box.add_child(name_title)

	var field := PanelContainer.new()
	field.name = "NameField"
	field.mouse_filter = Control.MOUSE_FILTER_STOP
	field.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	field.tooltip_text = "Tap to open the keys"
	field.custom_minimum_size = Vector2(0, 64)
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0.02, 0.024, 0.036, 1.0)
	fsb.border_color = Color(0.62, 0.5, 0.32, 0.85)
	fsb.set_border_width_all(2)
	fsb.set_corner_radius_all(10)
	fsb.set_content_margin_all(10)
	field.add_theme_stylebox_override("panel", fsb)
	field.gui_input.connect(func(event: InputEvent):
		if _press_event(event):
			field.accept_event()
			name_field_pressed.emit())
	name_box.add_child(field)
	name_typed_label = Label.new()
	name_typed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_typed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_typed_label.add_theme_font_size_override("font_size", 30)
	name_typed_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(name_typed_label)

	name_msg_label = Label.new()
	name_msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_msg_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_msg_label.custom_minimum_size = Vector2(0, 24)
	name_msg_label.add_theme_font_size_override("font_size", 15)
	name_msg_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.5))
	name_box.add_child(name_msg_label)

	var nhint := Label.new()
	nhint.text = "Letters, digits and _ only, up to 16. Use the keys below or your keyboard; Enter starts the game."
	nhint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nhint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nhint.add_theme_font_size_override("font_size", 13)
	nhint.add_theme_color_override("font_color", Color(0.68, 0.68, 0.63))
	name_box.add_child(nhint)

	var nrow := HBoxContainer.new()
	nrow.alignment = BoxContainer.ALIGNMENT_CENTER
	nrow.add_theme_constant_override("separation", 12)
	name_box.add_child(nrow)
	name_start_b = _menu_button("Start game", Color(0.42, 0.17, 0.07, 0.97), 54.0, 19)
	name_start_b.custom_minimum_size = Vector2(240, 54)
	name_start_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	name_start_b.pressed.connect(func(): name_start.emit())
	nrow.add_child(name_start_b)
	name_cancel_b = _menu_button("Back", Color(0.07, 0.075, 0.1, 0.94), 54.0, 17)
	name_cancel_b.custom_minimum_size = Vector2(130, 54)
	name_cancel_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	name_cancel_b.pressed.connect(func(): name_cancel.emit())
	nrow.add_child(name_cancel_b)


func _menu_button(text: String, bg: Color, height: float, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, height)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", font_size)
	_style_button(b, bg, 8.0)
	return b


## Show or hide the main menu and fill its save list. `slots` is NHSaves.list()
## (newest first); `notice` is a status line (saved / deleted / error ...).
func set_main_menu(on: bool, slots: Array = [], notice: String = "") -> void:
	main_menu_open = on
	if menu_overlay == null:
		return
	menu_overlay.visible = on
	if not on:
		name_entry_open = false
		return
	name_entry_open = false
	menu_home.visible = true
	name_box.visible = false
	set_keyboard_open(false)
	menu_status.text = notice
	var latest: Dictionary = slots[0] if not slots.is_empty() else {}
	menu_continue_b.visible = not latest.is_empty()
	if not latest.is_empty():
		# two lines: "Continue  ·  <name and title>" and the rest of the summary
		var full := NHSaves.describe(latest)
		var cut := full.find("  ·  ")
		if cut > 0:
			menu_continue_b.text = "Continue  ·  " + full.substr(0, cut) + "\n" + full.substr(cut + 5)
		else:
			menu_continue_b.text = "Continue  ·  " + full
	menu_saves_heading.text = ("SAVED CHARACTERS  ·  tap Load or Delete" if not slots.is_empty() \
			else "SAVED CHARACTERS  ·  none yet")
	for ch in menu_saves_list.get_children():
		ch.queue_free()
	if slots.is_empty():
		var e := Label.new()
		e.text = "No saved characters yet. New character starts a new hero; the game saves itself while you play, and saves are loaded or deleted here."
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		e.add_theme_font_size_override("font_size", 15)
		e.add_theme_color_override("font_color", Color(0.76, 0.76, 0.7))
		menu_saves_list.add_child(e)
	for s in slots:
		var slot: Dictionary = s
		var id := str(slot.get("id", ""))
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var load_b := Button.new()
		load_b.text = "Load  ·  " + NHSaves.describe(slot)
		load_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		load_b.clip_text = true
		load_b.focus_mode = Control.FOCUS_NONE
		load_b.mouse_filter = Control.MOUSE_FILTER_PASS   # a finger drag scrolls the list
		load_b.custom_minimum_size = Vector2(0, 46)
		load_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		load_b.add_theme_font_size_override("font_size", 16)
		_style_button(load_b, Color(0.07, 0.075, 0.1, 0.92), 6.0)
		load_b.pressed.connect(func(): main_menu_load.emit(id))
		item.add_child(load_b)
		var del_b := Button.new()
		del_b.text = "Delete"
		del_b.focus_mode = Control.FOCUS_NONE
		del_b.custom_minimum_size = Vector2(96, 46)
		del_b.add_theme_font_size_override("font_size", 15)
		_style_button(del_b, Color(0.3, 0.08, 0.06, 0.92), 6.0)
		del_b.pressed.connect(func(): main_menu_delete.emit(id))
		item.add_child(del_b)
		menu_saves_list.add_child(item)
	menu_scroll.scroll_vertical = 0


## Open or close the name entry page of the main menu. `typed` and `msg`
## update the name field and the hint line. Opening shows the popup keyboard.
func set_name_entry(on: bool, typed := "", msg := "") -> void:
	if not main_menu_open:
		return
	if on != name_entry_open:
		name_entry_open = on
		menu_home.visible = not on
		name_box.visible = on
		if on:
			set_keyboard_open(true)
		else:
			set_keyboard_open(false)
	name_typed_label.text = typed + "_"
	name_typed_label.add_theme_color_override("font_color",
		Color(1.0, 0.95, 0.82) if typed != "" else Color(0.55, 0.55, 0.5))
	name_msg_label.text = msg


## Label of the main menu's Sound button.
func set_menu_sound(on: bool) -> void:
	if menu_sound_b != null:
		menu_sound_b.text = "Sound: on" if on else "Sound: off"


## Label of the main menu's Wizard mode button (NetHack's debug mode).
func set_menu_wizard(on: bool) -> void:
	if menu_wizard_b != null:
		menu_wizard_b.text = "Wizard mode: on" if on else "Wizard mode: off"
		_style_button(menu_wizard_b, Color(0.26, 0.15, 0.32, 0.95) if on else Color(0.07, 0.075, 0.1, 0.94), 6.0)
		menu_wizard_b.add_theme_color_override("font_color", Color(1.0, 0.86, 0.98) if on else Color(0.86, 0.86, 0.8))


## Label of the main menu's On-screen controls switch (the touch UI on a
## computer: off by default there, always on for touch devices).
func set_menu_touch(on: bool) -> void:
	if menu_touch_b != null:
		menu_touch_b.text = "On-screen controls: on" if on else "On-screen controls: off"
		_style_button(menu_touch_b, Color(0.12, 0.24, 0.3, 0.95) if on else Color(0.07, 0.075, 0.1, 0.94), 6.0)
		menu_touch_b.add_theme_color_override("font_color", Color(0.82, 0.95, 1.0) if on else Color(0.86, 0.86, 0.8))


## Show or hide the in-game chrome (status panel, message log, quick chips,
## button bar, joystick, turn pad, minimap). The main menu calls it with false.
func set_playing(on: bool) -> void:
	playing = on
	if info_panel != null:
		info_panel.visible = on
	_apply_controls_visibility()
	if not on:
		set_look_bar(false)
		close_tutorial()
	_refresh_messages()
	_update_minimap_rect(true)


## On-screen touch controls: quick chips, bottom button bar, joystick layer and
## the 8-way pad. They belong to touch screens; a computer keeps them hidden
## unless the main menu switch "On-screen controls" turns them on.
func _apply_controls_visibility() -> void:
	var show: bool = playing and touch_controls
	if quick_bar != null:
		quick_bar.visible = show
	if button_bar != null:
		button_bar.visible = show
	if overlay != null:
		overlay.visible = show
	if pad != null:
		pad.visible = show and _move_turn


## Main menu switch "On-screen controls: on/off" (and the startup default).
func set_touch_controls(on: bool) -> void:
	touch_controls = on
	if not on and keyboard_open:
		set_keyboard_open(false)
	_apply_controls_visibility()
	if is_inside_tree():
		_layout.call_deferred()


# ------------------------------------------------------------------ layout / helpers

## Read the display safe area (notch, camera cutout, gesture bar) and turn
## the screen-pixel insets into viewport coordinates. On desktop and in the
## headless tests all insets stay 0.
func _update_safe_area() -> void:
	_safe_l = 0.0
	_safe_t = 0.0
	_safe_r = 0.0
	_safe_b = 0.0
	if not OS.has_feature("mobile") or DisplayServer.get_name() == "headless":
		return
	var ws := DisplayServer.window_get_size()
	var sa := DisplayServer.get_display_safe_area()
	if ws.x <= 0 or ws.y <= 0 or sa.size.x <= 0 or sa.size.y <= 0:
		return
	var vs := get_viewport().get_visible_rect().size
	var sx: float = vs.x / float(ws.x)
	var sy: float = vs.y / float(ws.y)
	_safe_l = clampf(float(sa.position.x) * sx, 0.0, vs.x * 0.25)
	_safe_t = clampf(float(sa.position.y) * sy, 0.0, vs.y * 0.25)
	_safe_r = clampf(float(ws.x - sa.end.x) * sx, 0.0, vs.x * 0.25)
	_safe_b = clampf(float(ws.y - sa.end.y) * sy, 0.0, vs.y * 0.25)


func _layout() -> void:
	await get_tree().process_frame
	_update_safe_area()
	info_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 14)
	info_panel.offset_left = 14.0 + _safe_l
	info_panel.offset_top = 14.0 + _safe_t
	button_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	button_bar.offset_right = -16.0 - _safe_r
	button_bar.offset_bottom = -16.0 - _safe_b
	var qs: Vector2 = quick_bar.get_combined_minimum_size() if touch_controls else Vector2.ZERO
	var q_bottom: float = (BAR_MARGIN + BAR_H + 8.0 + _safe_b) if touch_controls else (24.0 + _safe_b)
	quick_bar.anchor_left = 1.0
	quick_bar.anchor_right = 1.0
	quick_bar.anchor_top = 1.0
	quick_bar.anchor_bottom = 1.0
	quick_bar.offset_right = -BAR_MARGIN - _safe_r
	quick_bar.offset_left = -BAR_MARGIN - _safe_r - qs.x
	quick_bar.offset_bottom = -q_bottom
	quick_bar.offset_top = -q_bottom - qs.y
	_bottom_off = (q_bottom + qs.y + 8.0) if touch_controls else (24.0 + _safe_b)
	# pad sits to the left of the quick bar / button bar
	var side: float = PAD_CELL * 3.0 + PAD_SEP * 2.0
	pad.offset_bottom = -_bottom_off
	pad.offset_top = -_bottom_off - side
	if msg_panel != null:
		msg_panel.offset_top = 10.0 + _safe_t
	if keyboard != null:
		keyboard.offset_top = -NHKeyboard.KB_H - _safe_b
		keyboard.offset_bottom = -_safe_b
		keyboard.safe_left = _safe_l
		keyboard.safe_right = _safe_r
		keyboard._layout()
	_update_prompt_offset()
	_update_minimap_rect(true)


## Pin the minimap to the top-right corner; its size follows the known map area.
func _update_minimap_rect(force := false) -> void:
	if minimap == null:
		return
	var have_map: bool = playing and nh_main != null and nh_main.nh_state != null and nh_main.nh_state.valid
	minimap.visible = have_map
	if minimap_zoom_box != null:
		minimap_zoom_box.visible = have_map
	if not have_map:
		if msg_panel != null:
			msg_panel.anchor_right = 0.86
			msg_panel.offset_right = -_safe_r
		_minimap_rect_sig = ""
		return
	var ms: Vector2 = minimap.map_size
	if ms.x <= 1.0 or ms.y <= 1.0:
		ms = Vector2(80, 40)
	var sig := str(ms) + "|z" + str(minimap_zoom)
	if not force and sig == _minimap_rect_sig:
		return
	_minimap_rect_sig = sig
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.anchor_top = 0.0
	minimap.anchor_bottom = 0.0
	minimap.offset_left = -16.0 - _safe_r - ms.x
	minimap.offset_right = -16.0 - _safe_r
	minimap.offset_top = 16.0 + _safe_t
	minimap.offset_bottom = 16.0 + _safe_t + ms.y
	if msg_panel != null:
		# the message log ends left of the minimap, so wider maps never cover it
		msg_panel.anchor_left = 0.46
		msg_panel.anchor_right = 1.0
		msg_panel.offset_right = -(16.0 + ms.x + 12.0 + _safe_r)
	if minimap_zoom_box != null:
		minimap_zoom_box.anchor_left = 1.0
		minimap_zoom_box.anchor_right = 1.0
		minimap_zoom_box.anchor_top = 0.0
		minimap_zoom_box.anchor_bottom = 0.0
		minimap_zoom_box.offset_right = -16.0 - _safe_r
		minimap_zoom_box.offset_left = -16.0 - _safe_r - 174.0
		minimap_zoom_box.offset_top = 16.0 + _safe_t + ms.y + 4.0
		minimap_zoom_box.offset_bottom = 16.0 + _safe_t + ms.y + 4.0 + 30.0


func _style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	return sb


func _style_button(b: Button, bg: Color, pad := 6.0) -> void:
	var sb := _style(bg, Color(0.62, 0.5, 0.32, 0.55), 9)
	sb.set_content_margin_all(pad + 2.0)
	b.add_theme_stylebox_override("normal", sb)
	var sh := _style(bg.lightened(0.12), Color(0.85, 0.7, 0.42, 0.8), 9)
	sh.set_content_margin_all(pad + 2.0)
	b.add_theme_stylebox_override("hover", sh)
	var sp := _style(bg.darkened(0.25), Color(0.95, 0.78, 0.45, 0.9), 9)
	sp.set_content_margin_all(pad + 2.0)
	b.add_theme_stylebox_override("pressed", sp)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.95, 0.82))


func _add_button(text: String, accent: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(108, BAR_H)
	b.add_theme_font_size_override("font_size", 16)
	var base_col := Color(0.42, 0.17, 0.07, 0.92) if accent else Color(0.055, 0.06, 0.08, 0.86)
	if accent and text == "Keys":
		base_col = Color(0.12, 0.28, 0.42, 0.92)
	_style_button(b, base_col, 8.0)
	b.pressed.connect(cb)
	button_bar.add_child(b)
	return b


# ------------------------------------------------------------------ status / messages

## Called by Player every frame (same signature as Hud.set_status).
func set_status(view_text: String, _mode_text: String, _time_rate: float, _turn_based: bool, _hp: int, _max_hp: int) -> void:
	_view_text = view_text
	_refresh_status()


func refresh_from_state() -> void:
	_refresh_status()


## Status effects shown under the stats (readable names, e.g. "Confused").
## Called from _analyze_screen with the conditions of NetHack's status line.
func set_conditions(names: Array) -> void:
	if names == conditions:
		return
	conditions = names.duplicate()
	if cond_label != null:
		cond_label.text = "Status: " + " · ".join(PackedStringArray(conditions))
		cond_label.visible = not conditions.is_empty()
	_refresh_status()


## NetHack's own status rows (row 22: name / attributes; row 23: Dlvl, gold,
## HP, Pw, AC, Xp, T). Shown verbatim, like the terminal status lines.
func set_nh_status(r22: String, r23: String) -> void:
	var a := r22.strip_edges()
	var b := r23.strip_edges()
	var lines: Array = []
	if a != "" and a != b:
		lines.append(a)
	if b != "":
		lines.append(b)
	if lines == nh_status_lines:
		return
	nh_status_lines = lines
	_refresh_status()


func _refresh_status() -> void:
	var lines: Array[String] = []
	var st: NHState = null
	if nh_main != null and nh_main.get("nh_state") != null:
		st = nh_main.nh_state
	if not nh_status_lines.is_empty():
		for l in nh_status_lines:
			lines.append(str(l))
	elif st != null and st.valid:
		# before the first screen read: NetHack's status format from the probe
		lines.append("Dlvl:%d $:%d HP:%d(%d) Pw:%d(%d) AC:%d Xp:%d/%d T:%d" % [st.depth, st.gold, st.hp, st.max_hp, st.energy, st.max_energy, st.ac, st.xp, st.exp, st.moves])
	else:
		lines.append("NetHack 3.6.7 is starting ...")
	var text := "\n".join(PackedStringArray(lines))
	if text != _cached_status:
		_cached_status = text
		status_label.text = text


## Movement mode of the HUD: Mode button label, pad visibility, hint text and
## status line.
## turn_mode = true: turn-based (dots, highlight, 8-way pad, one step per tap).
## turn_mode = false: VoxHack (no dots, hold to walk, touch joystick, time
## stands still while the hero stands still).
func set_move_mode(turn_mode: bool) -> void:
	_move_turn = turn_mode
	if pad != null:
		# the 8-way pad belongs to turn-based mode; VoxHack on touch uses the
		# drag joystick (HudOverlay), like the look test did
		pad.visible = turn_mode and playing and touch_controls
	if mode_button != null:
		mode_button.text = "Turn-based [F2]" if turn_mode else "VoxHack [F2]"
	_refresh_status()


## Add a message to the on-screen log (last 3 are shown, newest bright at
## bottom) and to the full history behind it.
func push_message(text: String) -> void:
	text = text.strip_edges()
	if text == "":
		return
	if messages.size() > 0 and messages[messages.size() - 1] == text:
		return
	messages.append(text)
	if messages.size() > 30:
		messages.pop_front()
	add_history(text)
	_refresh_messages()


func add_history(text: String) -> void:
	text = text.strip_edges()
	if text == "":
		return
	if history.size() > 0 and history[history.size() - 1] == text:
		return
	history.append(text)
	if history.size() > HISTORY_MAX:
		history.pop_front()


func _refresh_messages() -> void:
	var n := messages.size()
	for i in 3:
		var idx := n - 3 + i
		if idx < 0:
			msg_labels[i].visible = false
		else:
			msg_labels[i].visible = true
			msg_labels[i].text = messages[idx]
	if msg_panel != null:
		msg_panel.visible = playing and n > 0


## NetHack's message line (top line of its screen).
func set_nh_message(text: String) -> void:
	push_message(text)


## Frontend note (view change, keyboard state...). Also goes into the log.
func show_message(text: String) -> void:
	push_message(text)


## Event log entries like "you picked up" (cleared on new game).
func add_event(text: String) -> void:
	_event_log.append(text)


func clear_messages() -> void:
	messages.clear()
	history.clear()
	_event_log.clear()
	close_history()
	_refresh_messages()


func set_more_hint(on: bool) -> void:
	if more_button != null:
		more_button.modulate = Color(1.0, 0.86, 0.55) if on else Color(1, 1, 1, 0.78)


func set_joystick(active: bool, base: Vector2, pos: Vector2) -> void:
	if overlay != null:
		overlay.set_joystick(active, base, pos)


func set_crosshair(v: bool) -> void:
	if overlay != null:
		overlay.set_crosshair(v)


func flash_damage() -> void:
	if _flash_tween:
		_flash_tween.kill()
	flash_rect.color = Color(0.7, 0.03, 0.0, 0.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(flash_rect, "color:a", 0.34, 0.06)
	_flash_tween.tween_property(flash_rect, "color:a", 0.0, 0.45)


func set_dead(is_dead: bool, text := "") -> void:
	if _death_tween:
		_death_tween.kill()
	if is_dead:
		death_label.text = text
		_death_tween = create_tween().set_parallel(true)
		_death_tween.tween_property(death_rect, "color:a", 0.42, 0.5)
		_death_tween.tween_property(death_label, "modulate:a", 1.0, 0.6).set_delay(0.25)
	else:
		death_label.text = ""
		_death_tween = create_tween().set_parallel(true)
		_death_tween.tween_property(death_rect, "color:a", 0.0, 0.25)
		_death_tween.tween_property(death_label, "modulate:a", 0.0, 0.2)


func _process(_delta: float) -> void:
	_update_minimap_rect()
