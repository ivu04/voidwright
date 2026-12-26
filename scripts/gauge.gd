class_name Gauge
extends Control
## A name, an amount and a bar that shows how full something is, for the propellant and the
## cargo of a ship.

const HIGH := 9.0 # of the bar

var _name: Label
var _amount := UiLook.label("", 16)
var _color: Color
var _full := 0.0
var _warn := false


func _init(title: String, color: Color) -> void:
	_color = color
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(250, 36)
	_name = UiLook.label(title, 16, UiLook.DIM)
	add_child(_name)
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_amount.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(_amount)


## `full` is 0..1.
func show_value(full: float, amount: String, warn := false) -> void:
	if amount != _amount.text:
		_amount.text = amount
	if is_equal_approx(full, _full) and warn == _warn:
		return
	_full = clampf(full, 0.0, 1.0)
	_warn = warn
	_amount.add_theme_color_override("font_color", UiLook.WARN if warn else UiLook.TEXT)
	queue_redraw()


func _draw() -> void:
	var bar := Rect2(0, size.y - HIGH - 1.0, size.x, HIGH)
	draw_rect(bar, UiLook.SLOT)
	if _full > 0.0:
		draw_rect(Rect2(bar.position, Vector2(maxf(bar.size.x * _full, 2.0), HIGH)), UiLook.WARN if _warn else _color)
	draw_rect(bar, UiLook.LINE, false, 1.0)
