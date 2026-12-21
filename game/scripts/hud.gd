class_name Hud
extends CanvasLayer
## On-screen info, toast messages, touch buttons, damage flash, death overlay.

signal view_pressed
signal mode_pressed
signal attack_pressed
signal use_pressed
signal reset_pressed
signal map_pressed
signal pad_pressed(dir: Vector2i)

## 8-way step pad for turn-based mode on touch screens (NetHack keypad style).
## x = right, y = up on screen; up means "where the camera points".
const PAD_DIRS := [
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
]
const PAD_CELL := 78.0
const PAD_SEP := 4.0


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


var ui_root: Control
var dungeon: Dungeon             # set by main before add_child
var player: Player
var main: Node
var overlay: HudOverlay
var pad: Control
var pad_buttons: Dictionary = {}   # Vector2i -> PadButton
var status_label: Label
var msg_label: Label
var flash_rect: ColorRect
var death_rect: ColorRect
var death_label: Label
var info_panel: PanelContainer
var button_bar: HBoxContainer
var map_button: Button
var minimap: DungeonMapView
var map_overlay: Control
var big_map: DungeonMapView
var _msg_tween: Tween
var _flash_tween: Tween
var _death_tween: Tween
var _cached_status := ""
var _map_close_ms := -1000


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	ui_root = root
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# red hurt flash
	flash_rect = ColorRect.new()
	flash_rect.color = Color(0.7, 0.03, 0.0, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash_rect)
	flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# dark red death wash
	death_rect = ColorRect.new()
	death_rect.color = Color(0.03, 0.0, 0.0, 0.0)
	death_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(death_rect)
	death_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	overlay = HudOverlay.new()
	overlay.name = "Overlay"
	root.add_child(overlay)

	death_label = Label.new()
	death_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var dls := LabelSettings.new()
	dls.font_size = 40
	dls.font_color = Color(1.0, 0.82, 0.78)
	dls.outline_size = 12
	dls.outline_color = Color(0.12, 0.0, 0.0)
	death_label.label_settings = dls
	death_label.modulate.a = 0.0
	root.add_child(death_label)
	death_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# ---- top-left info panel
	info_panel = PanelContainer.new()
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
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

	var title := Label.new()
	title.text = "LIVING DUNGEON  ·  look test"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.52))
	vb.add_child(title)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 15)
	status_label.add_theme_color_override("font_color", Color(0.93, 0.92, 0.86))
	vb.add_child(status_label)

	var hint := Label.new()
	hint.text = "Arrows: move   Mouse: look   Click: attack\nTurn-based: Left/Right turn the aim, Up steps into the lit square\nTurn-based touch: tap the 8-way pad to step (fast taps queue up)\nTab: 1st / 3rd person   G: smooth / turn-based   M: map\nE: use door   R: reset   Esc: free mouse"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.72, 0.72, 0.68))
	vb.add_child(hint)

	# ---- toast message, top centre
	msg_label = Label.new()
	msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var mls := LabelSettings.new()
	mls.font_size = 23
	mls.font_color = Color(1.0, 0.94, 0.82)
	mls.outline_size = 8
	mls.outline_color = Color(0, 0, 0, 0.85)
	msg_label.label_settings = mls
	msg_label.modulate.a = 0.0
	root.add_child(msg_label)
	msg_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	msg_label.offset_top = 20
	msg_label.offset_bottom = 58
	msg_label.offset_left = 0
	msg_label.offset_right = 0

	# ---- bottom-right button row (the touch controls)
	button_bar = HBoxContainer.new()
	button_bar.add_theme_constant_override("separation", 10)
	button_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(button_bar)
	_add_button("View  [Tab]", false, func(): view_pressed.emit())
	_add_button("Mode  [G]", false, func(): mode_pressed.emit())
	map_button = _add_button("Map  [M]", false, func(): map_pressed.emit())
	_add_button("Attack", true, func(): attack_pressed.emit())
	_add_button("Use  [E]", false, func(): use_pressed.emit())
	_add_button("Reset", false, func(): reset_pressed.emit())

	_build_pad()
	_build_maps()
	_layout.call_deferred()


## 8-way step pad, shown only in turn-based mode. One tap = one step.
func _build_pad() -> void:
	pad = Control.new()
	pad.name = "TurnPad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.anchor_left = 0.0
	pad.anchor_top = 1.0
	pad.anchor_right = 0.0
	pad.anchor_bottom = 1.0
	var side: float = PAD_CELL * 3.0 + PAD_SEP * 2.0
	pad.offset_left = 24.0
	pad.offset_top = -22.0 - side
	pad.offset_right = 24.0 + side
	pad.offset_bottom = -22.0
	pad.visible = false
	ui_root.add_child(pad)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", int(PAD_SEP))
	grid.add_theme_constant_override("v_separation", int(PAD_SEP))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(grid)
	var base_col := Color(0.055, 0.06, 0.08, 0.66)
	var border_col := Color(0.62, 0.5, 0.32, 0.55)
	for row in range(3):
		for col in range(3):
			var dir := Vector2i(col - 1, 1 - row)   # top row = up (+y), left col = -x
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
				b.add_theme_stylebox_override("normal", _pad_style(base_col, border_col))
				b.add_theme_stylebox_override("hover", _pad_style(base_col.lightened(0.1), border_col.lightened(0.15)))
				b.add_theme_stylebox_override("pressed", _pad_style(Color(0.42, 0.17, 0.07, 0.9), Color(0.95, 0.78, 0.45, 0.9)))
				b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
				var d: Vector2i = dir
				b.button_down.connect(func(): pad_pressed.emit(d))
				pad_buttons[dir] = b
			grid.add_child(b)


func _pad_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(18)
	return sb


func set_pad_mode(on: bool) -> void:
	if pad != null:
		pad.visible = on


## Corner minimap + pull-up map (prototypes drawn from the test map).
func _build_maps() -> void:
	minimap = DungeonMapView.new()
	minimap.name = "MiniMap"
	minimap.setup(dungeon, player, main, false, 8.0, 9.0)
	ui_root.add_child(minimap)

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
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE   # clicks reach the overlay and close it
	map_overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.045, 0.062, 0.97)
	sb.border_color = Color(0.62, 0.5, 0.32, 0.7)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vb)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(head)
	var title := Label.new()
	title.text = "MAP  ·  test dungeon (prototype)"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.95, 0.8, 0.52))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(title)
	var close_b := Button.new()
	close_b.text = "Close  [M]"
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.custom_minimum_size = Vector2(120, 44)
	close_b.add_theme_font_size_override("font_size", 16)
	var cb_base := Color(0.055, 0.06, 0.08, 0.9)
	close_b.add_theme_stylebox_override("normal", _btn_style(cb_base, Color(0.62, 0.5, 0.32, 0.55)))
	close_b.add_theme_stylebox_override("hover", _btn_style(cb_base.lightened(0.12), Color(0.85, 0.7, 0.42, 0.8)))
	close_b.add_theme_stylebox_override("pressed", _btn_style(cb_base.darkened(0.25), Color(0.95, 0.78, 0.45, 0.9)))
	close_b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	close_b.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
	close_b.pressed.connect(func(): map_pressed.emit())
	head.add_child(close_b)

	big_map = DungeonMapView.new()
	big_map.name = "BigMap"
	big_map.setup(dungeon, player, main, true, 28.0, 10.0)
	vb.add_child(big_map)

	var legend := Label.new()
	legend.text = "Gold arrow: you    Red dot: monster    Orange: closed door (dark gap: open)    Blue: stairs    Grey: pillar    Gold frame: aim\nFaint centre dots mark the walkable squares. Drawn from the test map, not from NetHack yet."
	legend.add_theme_font_size_override("font_size", 13)
	legend.add_theme_color_override("font_color", Color(0.72, 0.72, 0.68))
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(legend)


## Click / tap on the dimmed backdrop closes the pull-up map. A short guard
## stops the touch + emulated mouse pair from closing it twice.
func _map_overlay_input(event: InputEvent) -> void:
	var pressed := false
	if event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		pressed = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if not pressed:
		return
	var now := Time.get_ticks_msec()
	if now - _map_close_ms < 250:
		return
	_map_close_ms = now
	map_pressed.emit()


func set_map_open(on: bool) -> void:
	if map_overlay != null:
		map_overlay.visible = on


func _layout() -> void:
	await get_tree().process_frame
	info_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	button_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	# minimap: fixed size from the map, pinned to the top-right corner (16 px margin)
	var ms: Vector2 = minimap.map_size
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.anchor_top = 0.0
	minimap.anchor_bottom = 0.0
	minimap.offset_left = -16.0 - ms.x
	minimap.offset_right = -16.0
	minimap.offset_top = 16.0
	minimap.offset_bottom = 16.0 + ms.y


func _add_button(text: String, accent: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(118, 62)
	b.add_theme_font_size_override("font_size", 17)
	var base_col := Color(0.42, 0.17, 0.07, 0.9) if accent else Color(0.055, 0.06, 0.08, 0.85)
	b.add_theme_stylebox_override("normal", _btn_style(base_col, Color(0.62, 0.5, 0.32, 0.55)))
	b.add_theme_stylebox_override("hover", _btn_style(base_col.lightened(0.12), Color(0.85, 0.7, 0.42, 0.8)))
	b.add_theme_stylebox_override("pressed", _btn_style(base_col.darkened(0.25), Color(0.95, 0.78, 0.45, 0.9)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.92))
	b.add_theme_color_override("font_pressed_color", Color(1.0, 0.95, 0.82))
	b.pressed.connect(cb)
	button_bar.add_child(b)
	return b


func _btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(6)
	return sb


func set_status(view_text: String, mode_text: String, time_rate: float, turn_based: bool, hp: int, max_hp: int) -> void:
	var time_line := "Time: 100% (always runs)" if turn_based else "Time: %d%% (crawls when still)" % roundi(time_rate * 100.0)
	var text := "View: %s\nMovement: %s\n%s\nHP: %d / %d" % [view_text, mode_text, time_line, hp, max_hp]
	if text != _cached_status:
		_cached_status = text
		status_label.text = text


func show_message(text: String) -> void:
	msg_label.text = text
	msg_label.modulate.a = 1.0
	if _msg_tween:
		_msg_tween.kill()
	_msg_tween = create_tween()
	_msg_tween.tween_interval(2.6)
	_msg_tween.tween_property(msg_label, "modulate:a", 0.0, 0.55)


func set_joystick(active: bool, base: Vector2, pos: Vector2) -> void:
	overlay.set_joystick(active, base, pos)


func set_crosshair(v: bool) -> void:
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
		_death_tween.tween_property(death_rect, "color:a", 0.46, 0.5)
		_death_tween.tween_property(death_label, "modulate:a", 1.0, 0.6).set_delay(0.25)
	else:
		death_label.text = ""
		_death_tween = create_tween().set_parallel(true)
		_death_tween.tween_property(death_rect, "color:a", 0.0, 0.25)
		_death_tween.tween_property(death_label, "modulate:a", 0.0, 0.2)
