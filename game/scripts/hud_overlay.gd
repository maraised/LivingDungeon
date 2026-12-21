class_name HudOverlay
extends Control
## Full-screen transparent drawing layer: crosshair dot and virtual joystick.

var joy_active := false
var joy_base := Vector2.ZERO
var joy_pos := Vector2.ZERO
var crosshair := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_joystick(active: bool, base: Vector2, pos: Vector2) -> void:
	joy_active = active
	joy_base = base
	joy_pos = pos
	queue_redraw()


func set_crosshair(v: bool) -> void:
	if crosshair != v:
		crosshair = v
		queue_redraw()


func _draw() -> void:
	if crosshair:
		var c := size * 0.5
		draw_circle(c, 2.6, Color(1, 1, 1, 0.6))
		draw_arc(c, 8.0, 0.0, TAU, 24, Color(1, 1, 1, 0.22), 1.2, true)
	if joy_active:
		draw_circle(joy_base, 72.0, Color(1, 1, 1, 0.06))
		draw_arc(joy_base, 72.0, 0.0, TAU, 48, Color(1.0, 0.93, 0.8, 0.38), 2.5, true)
		draw_circle(joy_pos, 30.0, Color(1.0, 0.93, 0.8, 0.3))
		draw_arc(joy_pos, 30.0, 0.0, TAU, 32, Color(1.0, 0.93, 0.8, 0.72), 2.0, true)
