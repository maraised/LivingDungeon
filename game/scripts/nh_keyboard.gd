class_name NHKeyboard
extends Control
## Popup command keyboard for the NetHack frontend, built after gurr's
## NetHack-Android keyboard (ForkFront-Android, Apache-2.0 layouts):
##   ABC    q w e r t y u i o p / a s d f g h j k l / Shift z x c v b n m DEL /
##          ?123  Ctrl  [  Space  ]  <  >  ,  Enter
##   ?123   digits, @ # $ ^ & ( ) = _ : / Shift + - \ " [ / ; DEL /
##          ABC  Meta  Space  .  *  ?  Ctrl  ESC
##   Meta   M-q ... M-p (ESC + key), M-a ... M-l, M-A M-C M-c M-v M-n M-m, M-?
##   Ctrl   ^W ^E ^R ^T ^I ^O ^P / ^A ^D ^F ^G / ^X ^V / ! % ' ` ABC ESC
## Every key sends the same bytes a terminal would send to NetHack.
## A tap on "Hide keys" (or a swipe down) closes it.

signal key_pressed(text: String)
signal hide_requested

const KB_H := 272.0
const TOP_BAR := 24.0
const KEY_H := 56.0
const GAP := 5.0
const MARGIN := 6.0

const SHIFT := {"a": "SHIFT"}
const DEL := {"a": "DEL"}
const ENTER := {"a": "ENTER"}
const SPACE := {"a": "SPACE"}
const ESC := {"a": "ESC"}
const HIDE := {"a": "HIDE"}
const LAY_TO_ABC := {"a": "LAYER", "to": "abc"}
const LAY_TO_SYM := {"a": "LAYER", "to": "sym"}
const LAY_TO_META := {"a": "LAYER", "to": "meta"}
const LAY_TO_CTRL := {"a": "LAYER", "to": "ctrl"}

## Each row: Array of entries [label, units, action]. A leading {"gap": units}
## entry adds empty space (for blank cells of the meta / ctrl layers).
const LAYOUTS := {
	"abc": [
		[["q", 1, "q"], ["w", 1, "w"], ["e", 1, "e"], ["r", 1, "r"], ["t", 1, "t"],
			["y", 1, "y"], ["u", 1, "u"], ["i", 1, "i"], ["o", 1, "o"], ["p", 1, "p"]],
		[["a", 1, "a"], ["s", 1, "s"], ["d", 1, "d"], ["f", 1, "f"], ["g", 1, "g"],
			["h", 1, "h"], ["j", 1, "j"], ["k", 1, "k"], ["l", 1, "l"]],
		[["Shift", 1.5, SHIFT], ["z", 1, "z"], ["x", 1, "x"], ["c", 1, "c"], ["v", 1, "v"],
			["b", 1, "b"], ["n", 1, "n"], ["m", 1, "m"], ["DEL", 1.5, DEL]],
		# Space bar on the letter page too, so names and wishes take a space
		# without switching to ?123 (NetHack reads " " in getlin answers).
		[["?123", 1.25, LAY_TO_SYM], ["Ctrl", 1.25, LAY_TO_CTRL], ["Space", 3, SPACE], ["<", 1, "<"],
			[">", 1, ">"], [",", 1, ","], ["Enter", 1.5, ENTER]],
	],
	"sym": [
		[["1", 1, "1"], ["2", 1, "2"], ["3", 1, "3"], ["4", 1, "4"], ["5", 1, "5"],
			["6", 1, "6"], ["7", 1, "7"], ["8", 1, "8"], ["9", 1, "9"], ["0", 1, "0"]],
		[["@", 1, "@"], ["#", 1, "#"], ["$", 1, "$"], ["^", 1, "^"], ["&", 1, "&"],
			["(", 1, "("], [")", 1, ")"], ["=", 1, "="], ["_", 1, "_"], [":", 1, ":"]],
		[["Shift", 1.5, SHIFT], ["+", 1, "+"], ["-", 1, "-"], ["\\", 1, "\\"], ["\"", 1, "\""],
			["[", 1, "["], ["/", 1, "/"], [";", 1, ";"], ["DEL", 1.5, DEL]],
		[["ABC", 1.5, LAY_TO_ABC], ["Meta", 1.5, LAY_TO_META], ["Space", 1, SPACE], [".", 1, "."],
			["*", 1, "*"], ["?", 1, "?"], ["Ctrl", 1.5, LAY_TO_CTRL], ["ESC", 1.5, ESC]],
	],
	"meta": [
		[["M-q", 1, {"meta": "q"}], ["M-w", 1, {"meta": "w"}], ["M-e", 1, {"meta": "e"}],
			["M-r", 1, {"meta": "r"}], ["M-t", 1, {"meta": "t"}], ["M-2", 1, {"meta": "2"}],
			["M-u", 1, {"meta": "u"}], ["M-i", 1, {"meta": "i"}], ["M-o", 1, {"meta": "o"}],
			["M-p", 1, {"meta": "p"}]],
		[["M-a", 1, {"meta": "a"}], ["M-s", 1, {"meta": "s"}], ["M-d", 1, {"meta": "d"}],
			["M-f", 1, {"meta": "f"}], ["M-R", 1, {"meta": "R"}], ["M-T", 1, {"meta": "T"}],
			["M-j", 1, {"meta": "j"}], ["", 1, null], ["M-l", 1, {"meta": "l"}]],
		[["Shift", 1.5, SHIFT], ["M-A", 1, {"meta": "A"}], ["M-C", 1, {"meta": "C"}],
			["M-c", 1, {"meta": "c"}], ["M-v", 1, {"meta": "v"}], ["", 1, null],
			["M-n", 1, {"meta": "n"}], ["M-m", 1, {"meta": "m"}], ["DEL", 1.5, DEL]],
		[["?123", 1.5, LAY_TO_SYM], ["ABC", 1.5, LAY_TO_ABC], ["", 1, null], ["", 1, null],
			["", 1, null], ["M-?", 1, {"meta": "?"}], ["Ctrl", 1.5, LAY_TO_CTRL], ["ESC", 1.5, ESC]],
	],
	"ctrl": [
		[["", 1, null], ["^W", 1, {"ctrl": 23}], ["^E", 1, {"ctrl": 5}], ["^R", 1, {"ctrl": 18}],
			["^T", 1, {"ctrl": 20}], ["", 1, null], ["", 1, null], ["^I", 1, {"ctrl": 9}],
			["^O", 1, {"ctrl": 15}], ["^P", 1, {"ctrl": 16}]],
		[["^A", 1, {"ctrl": 1}], ["", 1, null], ["^D", 1, {"ctrl": 4}], ["^F", 1, {"ctrl": 6}],
			["^G", 1, {"ctrl": 7}], ["", 1, null], ["", 1, null], ["", 1, null], ["", 1, null]],
		[["Shift", 1.5, SHIFT], ["", 1, null], ["^X", 1, {"ctrl": 24}], ["", 1, null],
			["^V", 1, {"ctrl": 22}], ["", 1, null], ["", 1, null], ["", 1, null], ["DEL", 1.5, DEL]],
		[["?123", 1.5, LAY_TO_SYM], ["Meta", 1.5, LAY_TO_META], ["!", 1, "!"], ["%", 1, "%"],
			["'", 1, "'"], ["`", 1, "`"], ["ABC", 1.5, LAY_TO_ABC], ["ESC", 1.5, ESC]],
	],
}

var layer := "abc"
var shift := false
var safe_left := 0.0       # display safe-area insets (notch / rounded corners)
var safe_right := 0.0
var _keys: Array = []      # [{btn, x_units, w_units}]
var _hide_btn: Button
var _drag_id := -1
var _drag_y := 0.0
var _drag_start_x := 0.0


class NhKey extends Button:
	var icon_kind := ""       # "", "shift", "del", "enter", "space"
	var cap := ""
	var font_size := 30
	var active := false
	var small := false

	func _draw() -> void:
		var col := Color(0.97, 0.97, 0.97, 0.96)
		var c := size * 0.5
		if icon_kind == "":
			var f := ThemeDB.fallback_font
			var fs := font_size
			if small:
				fs = font_size
			# Shift changes the key cap itself, so the player sees that the
			# next letter will be a capital letter.
			var txt := cap
			if active and cap.length() == 1 and cap >= "a" and cap <= "z":
				txt = cap.to_upper()
			var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
			var asc := f.get_ascent(fs)
			var desc := f.get_descent(fs)
			var base := Vector2(c.x - ts.x * 0.5, c.y + (asc - desc) * 0.5)
			draw_string(f, base, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			return
		match icon_kind:
			"shift":
				var cc := Color(0.96, 0.96, 0.96, 0.96) if not active else Color(1.0, 0.86, 0.5, 1.0)
				var pts := PackedVector2Array([
					Vector2(c.x, c.y - 17.0), Vector2(c.x + 16.0, c.y - 1.0), Vector2(c.x + 7.0, c.y - 1.0),
					Vector2(c.x + 7.0, c.y + 13.0), Vector2(c.x - 7.0, c.y + 13.0), Vector2(c.x - 7.0, c.y - 1.0),
					Vector2(c.x - 16.0, c.y - 1.0)])
				if active:
					draw_colored_polygon(pts, cc)
				else:
					var outline := pts.duplicate()
					outline.append(pts[0])
					draw_polyline(outline, cc, 3.0, true)
				# small lock dot at the left, like gurr's shift key
				draw_circle(Vector2(16.0, 15.0), 4.2, cc if active else Color(0.75, 0.75, 0.75, 0.8))
			"del":
				var f2 := ThemeDB.fallback_font
				draw_string(f2, Vector2(c.x - 18.0, c.y - 4.0), "DEL", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, col)
				# backspace arrow shape with an x inside
				var pts2 := PackedVector2Array([
					Vector2(c.x - 20.0, c.y + 15.0), Vector2(c.x - 9.0, c.y + 4.0), Vector2(c.x + 20.0, c.y + 4.0),
					Vector2(c.x + 20.0, c.y + 26.0), Vector2(c.x - 9.0, c.y + 26.0)])
				draw_polyline(pts2 + PackedVector2Array([pts2[0]]), col, 2.6, true)
				var p0 := Vector2(c.x - 1.0, c.y + 10.0)
				var p1 := Vector2(c.x + 12.0, c.y + 20.0)
				var p2 := Vector2(c.x + 12.0, c.y + 10.0)
				var p3 := Vector2(c.x - 1.0, c.y + 20.0)
				draw_line(p0, p1, col, 2.6, true)
				draw_line(p2, p3, col, 2.6, true)
			"enter":
				draw_polyline(PackedVector2Array([
					Vector2(c.x + 18.0, c.y - 13.0), Vector2(c.x + 18.0, c.y + 8.0), Vector2(c.x - 14.0, c.y + 8.0)]),
					col, 4.0, true)
				draw_colored_polygon(PackedVector2Array([
					Vector2(c.x - 18.0, c.y + 8.0), Vector2(c.x - 5.0, c.y - 2.0), Vector2(c.x - 5.0, c.y + 18.0)]), col)
			"space":
				# the space-bar bracket follows the key width (3 units on the
				# letter page, 1 unit on the ?123 page)
				var hw: float = clampf(size.x * 0.30, 20.0, 64.0)
				draw_polyline(PackedVector2Array([
					Vector2(c.x - hw, c.y + 5.0), Vector2(c.x - hw, c.y + 12.0), Vector2(c.x + hw, c.y + 12.0),
					Vector2(c.x + hw, c.y + 5.0)]), col, 3.0, true)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	anchor_left = 0.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_right = 0.0
	offset_top = -KB_H
	offset_bottom = 0.0
	_hide_btn = Button.new()
	_hide_btn.text = ""
	_hide_btn.focus_mode = Control.FOCUS_NONE
	_hide_btn.flat = true
	_hide_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus"]:
		_hide_btn.add_theme_stylebox_override(st, empty)
	_hide_btn.pressed.connect(func(): hide_requested.emit())
	add_child(_hide_btn)
	_hide_btn.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_hide_btn.offset_bottom = TOP_BAR + 4.0
	_build_layer()
	resized.connect(_layout)


func _draw() -> void:
	# dark slab behind all keys + the little "hide" tab on top
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.055, 0.056, 0.062, 0.988))
	draw_line(Vector2(0, 1), Vector2(size.x, 1), Color(0.36, 0.36, 0.38, 0.9), 1.0)
	var f := ThemeDB.fallback_font
	var txt := "Hide keys"
	var ts := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 15)
	var tx := size.x * 0.5 - ts.x * 0.5
	draw_string(f, Vector2(tx, 17.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.82, 0.82, 0.84, 0.92))
	# small down chevron next to the text
	var cx := tx + ts.x + 10.0
	draw_polyline(PackedVector2Array([Vector2(cx, 8.0), Vector2(cx + 5.0, 13.0), Vector2(cx + 10.0, 8.0)]),
		Color(0.82, 0.82, 0.84, 0.92), 2.0, true)


func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(0, 2)
	sb.set_content_margin_all(0)
	return sb


func _make_key(label: String, action, units: float) -> Button:
	var b := NhKey.new()
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal := _style(Color(0.245, 0.247, 0.257), Color(0.43, 0.43, 0.45))
	var hover := _style(Color(0.30, 0.30, 0.315), Color(0.56, 0.56, 0.58))
	var pressed := _style(Color(0.42, 0.42, 0.44), Color(0.95, 0.8, 0.5))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	match label:
		"Shift":
			b.icon_kind = "shift"
		"DEL":
			b.icon_kind = "del"
		"Enter":
			b.icon_kind = "enter"
		"Space":
			b.icon_kind = "space"
		_:
			b.cap = label
			if label.begins_with("M-"):
				b.font_size = 21
			elif label.length() >= 3:
				b.font_size = 22
			else:
				b.font_size = 30
	b.disabled = action == null
	if action == null:
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_theme_stylebox_override("disabled", StyleBoxEmpty.new())
	b.pressed.connect(func(): _on_key(label, action))
	return b


func _build_layer() -> void:
	for k in _keys:
		(k.btn as Node).queue_free()
	_keys.clear()
	var rows: Array = LAYOUTS[layer]
	for r in rows.size():
		var x_units := 0.0
		for entry in rows[r]:
			var label: String = str(entry[0])
			var units: float = float(entry[1])
			var action = entry[2]
			if str(action) == "SHIFT" or (action is Dictionary and str(action.get("a", "")) == "SHIFT"):
				pass
			var is_shift: bool = typeof(action) == TYPE_DICTIONARY and str(action.get("a", "")) == "SHIFT"
			if label == "" and action == null:
				x_units += units
				continue
			var btn := _make_key(label, action, units)
			var nk := btn as NhKey
			if is_shift or (nk.cap.length() == 1 and nk.cap >= "a" and nk.cap <= "z"):
				nk.active = shift
			add_child(btn)
			_keys.append({"btn": btn, "row": r, "x": x_units, "w": units})
			x_units += units
	_layout()


func _layout() -> void:
	var w := size.x
	var left: float = MARGIN + safe_left
	var right: float = MARGIN + safe_right
	var usable: float = maxf(1.0, w - left - right - GAP * 9.0)
	var unit: float = usable / 10.0
	for k in _keys:
		var b: Button = k.btn
		var r: int = int(k.row)
		var rows: Array = LAYOUTS[layer]
		# Total grid width of this row. Rows with 9 units sit centered with a
		# half-unit inset; rows with 10 units align with the side margins.
		var tot := 0.0
		for e in rows[r]:
			tot += float(e[1])
		var row_w: float = tot * unit + (tot - 1.0) * GAP
		var x0: float = left + (w - left - right - row_w) * 0.5
		var kw: float = float(k.w) * unit + (float(k.w) - 1.0) * GAP
		var x: float = x0 + float(k.x) * (unit + GAP)
		var y: float = TOP_BAR + 4.0 + float(r) * (KEY_H + GAP)
		b.position = Vector2(x, y)
		b.size = Vector2(kw, KEY_H)


func _on_key(label: String, action) -> void:
	if action == null:
		return
	if typeof(action) == TYPE_STRING:
		var s: String = action
		if s.length() == 1 and ((s >= "a" and s <= "z") or (s >= "A" and s <= "Z")):
			if shift:
				s = s.to_upper()
				shift = false
			else:
				s = s.to_lower()
			_refresh_shift()
		elif shift:
			# Shift is one-shot for every other key too (digits, symbols,
			# DEL, Enter, Esc ...): it must not stay active for the next key.
			shift = false
			_refresh_shift()
		key_pressed.emit(s)
		return
	var d: Dictionary = action
	var kind := str(d.get("a", ""))
	if kind == "":
		# Meta and Ctrl keys carry their data directly: {"meta": "a"}, {"ctrl": 4}
		if d.has("ctrl"):
			kind = "ctrl"
		elif d.has("meta"):
			kind = "meta"
		elif d.has("to"):
			kind = "LAYER"
	match kind:
		"SHIFT":
			shift = not shift
			_refresh_shift()
		"DEL":
			shift = false
			_refresh_shift()
			key_pressed.emit("\u007f")
		"ENTER":
			shift = false
			_refresh_shift()
			key_pressed.emit("\r")
		"SPACE":
			shift = false
			_refresh_shift()
			key_pressed.emit(" ")
		"ESC":
			shift = false
			_refresh_shift()
			key_pressed.emit("\u001b")
		"HIDE":
			hide_requested.emit()
		"LAYER":
			layer = str(d.get("to", "abc"))
			shift = false
			_build_layer()
		"meta":
			var ch := str(d.get("meta", ""))
			if shift and ch.length() == 1 and ch >= "a" and ch <= "z":
				ch = ch.to_upper()
			if shift:
				shift = false
				_refresh_shift()
			key_pressed.emit("\u001b" + ch)
		"ctrl":
			shift = false
			_refresh_shift()
			key_pressed.emit(String.chr(int(d.get("ctrl", 0))))
		_:
			pass


func _refresh_shift() -> void:
	for k in _keys:
		var b := k.btn as NhKey
		if b.icon_kind == "shift":
			b.active = shift
			b.queue_redraw()
		elif b.cap.length() == 1 and b.cap >= "a" and b.cap <= "z":
			b.active = shift
			b.queue_redraw()


## Called by the HUD when the keyboard is shown (reset to the letter page).
func reset_layer() -> void:
	layer = "abc"
	shift = false
	_build_layer()


# Swipe down on the keyboard closes it (like gurr's port).
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_drag_id = t.index
			_drag_y = t.position.y
		elif t.index == _drag_id:
			if t.position.y - _drag_y > 28.0:
				hide_requested.emit()
			_drag_id = -1
		accept_event()
	elif event is InputEventScreenDrag:
		var dr := event as InputEventScreenDrag
		if dr.index == _drag_id and dr.position.y - _drag_y > 34.0:
			_drag_id = -1
			hide_requested.emit()
		accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag_id = 0
				_drag_y = mb.position.y
			else:
				if _drag_id == 0 and mb.position.y - _drag_y > 28.0:
					hide_requested.emit()
				_drag_id = -1
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag_id == 0 and mm.button_mask & MOUSE_BUTTON_MASK_LEFT != 0 and mm.position.y - _drag_y > 34.0:
			_drag_id = -1
			hide_requested.emit()
