class_name NHTerm
extends RefCounted
## Tiny terminal emulator for NetHack's 80x24 tty screen.
##
## NetHack runs in a pseudo terminal. Its tty window port uses a handful of
## escape sequences (see nethack/overlay/win/tty/nh_termcap.c):
##   ESC [ row ; col H   move cursor (1-based)
##   ESC [ H             home
##   ESC [ K             erase to end of line
##   ESC [ J             erase to end of screen
##   ESC [ 2 J           erase whole screen
##   ESC [ C / ESC [ A / ESC [ D / ESC [ B   cursor right / up / left / down
##   CR, LF, BS, BEL and printable ASCII
## This class keeps the 24x80 character grid up to date from the raw bytes
## polled from NHHost.

const ROWS := 24
const COLS := 80
const ESC := 27

var rows: PackedStringArray = PackedStringArray()
var row := 0
var col := 0
var _pending := ""


func _init() -> void:
	clear()


func clear() -> void:
	rows.resize(ROWS)
	for y in ROWS:
		rows[y] = " ".repeat(COLS)
	row = 0
	col = 0
	_pending = ""


func _put(ch: String) -> void:
	if col >= COLS:
		# Terminal auto-wrap: the character after column 79 continues at
		# column 0 of the next row (NetHack's tty code expects the terminal
		# to wrap long lines).
		col = 0
		row += 1
	if row < 0 or row >= ROWS or col < 0:
		return
	var line: String = rows[row]
	rows[row] = line.substr(0, col) + ch + line.substr(col + 1)
	col += 1


func _erase_line(from_col: int) -> void:
	if row < 0 or row >= ROWS:
		return
	var line: String = rows[row]
	var a: int = clampi(from_col, 0, COLS)
	rows[row] = line.substr(0, a) + " ".repeat(COLS - a)


func _erase_screen(from_row: int) -> void:
	for y in range(clampi(from_row, 0, ROWS), ROWS):
		rows[y] = " ".repeat(COLS)


func _csi(params: String, final_ch: String) -> void:
	var nums: Array[int] = []
	var cur := ""
	for i in params.length():
		var p := params.unicode_at(i)
		if p >= 48 and p <= 57:
			cur += params[i]
		elif p == 59:   # ';'
			nums.append(int(cur) if cur != "" else 0)
			cur = ""
	if cur != "":
		nums.append(int(cur))
	var n0: int = nums[0] if nums.size() > 0 else 0
	var n1: int = nums[1] if nums.size() > 1 else 0
	match final_ch:
		"H", "f":
			row = clampi((n0 if n0 > 0 else 1) - 1, 0, ROWS - 1)
			col = clampi((n1 if n1 > 0 else 1) - 1, 0, COLS - 1)
		"J":
			if n0 == 2 or n0 == 3:
				_erase_screen(0)
			elif n0 == 0:
				_erase_line(col)
				_erase_screen(row + 1)
		"K":
			if n0 == 0:
				_erase_line(col)
			elif n0 == 2:
				_erase_line(0)
		"A":
			row = clampi(row - (n0 if n0 > 0 else 1), 0, ROWS - 1)
		"B":
			row = clampi(row + (n0 if n0 > 0 else 1), 0, ROWS - 1)
		"C":
			col = clampi(col + (n0 if n0 > 0 else 1), 0, COLS - 1)
		"D":
			col = clampi(col - (n0 if n0 > 0 else 1), 0, COLS - 1)
		_:
			pass   # "m" (attributes) and anything else: no effect on the text grid


## Feed raw terminal output. Returns true when the screen was touched.
func feed(text: String) -> bool:
	var data := _pending + text
	_pending = ""
	var changed := false
	var i := 0
	var n := data.length()
	while i < n:
		var ch := data.unicode_at(i)
		if ch == ESC:
			if i + 1 >= n:
				_pending = data.substr(i)
				break
			if data.unicode_at(i + 1) != 91:   # not '[': skip ESC and the next char
				i += 2
				continue
			var j := i + 2
			while j < n:
				var p := data.unicode_at(j)
				if p >= 0x20 and p <= 0x3f:
					j += 1
				else:
					break
			if j >= n:
				_pending = data.substr(i)
				break
			var params := data.substr(i + 2, j - i - 2)
			_csi(params, data[j])
			i = j + 1
			changed = true
			continue
		i += 1
		if ch == 13:        # CR
			col = 0
		elif ch == 10:      # LF
			if row >= ROWS - 1:
				for y in range(0, ROWS - 1):
					rows[y] = rows[y + 1]
				rows[ROWS - 1] = " ".repeat(COLS)
			else:
				row += 1
			changed = true
		elif ch == 8:       # BS
			col = maxi(0, col - 1)
		elif ch == 7:       # BEL
			pass
		elif ch >= 32 and ch < 127:
			_put(String.chr(ch))
			changed = true
	return changed


## One screen row without trailing spaces.
func row_text(y: int) -> String:
	if y < 0 or y >= ROWS:
		return ""
	return (rows[y] as String).strip_edges(false, true)


func screen_text() -> String:
	var out := ""
	for y in ROWS:
		var t := row_text(y)
		if t != "":
			out += t + "\n"
	return out


func has_text(needle: String) -> bool:
	for y in ROWS:
		if (rows[y] as String).find(needle) >= 0:
			return true
	return false
