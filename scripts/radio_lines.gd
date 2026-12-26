class_name RadioLines
extends VBoxContainer
## What comes in over the radio, for a few seconds at the edge of the screen.

const WIDE := 380.0
const MOST := 4 # at once
const STAY := 9.0 # seconds
const STAY_NOTE := 4.0 # for "Radio contact" and the like

var _left := {} # line -> seconds


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)
	custom_minimum_size.x = WIDE


func show_entry(entry: Dictionary) -> void:
	var words := RichTextLabel.new()
	words.bbcode_enabled = true
	words.fit_content = true
	words.scroll_active = false
	words.custom_minimum_size.x = WIDE - 24.0
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.add_theme_font_override("normal_font", UiLook.FONT)
	words.add_theme_font_override("bold_font", UiLook.BOLD)
	for size: String in ["normal_font_size", "bold_font_size"]:
		words.add_theme_font_size_override(size, 17 if entry.note else 19)
	words.append_text(Radio.styled(entry) + ("" if entry.note or entry.notice else "   [color=#%s]J  answer[/color]" % UiLook.DIM.to_html(false)))
	var box := UiLook.panel(words)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_left[box] = STAY_NOTE if entry.note else STAY
	if _left.size() > MOST:
		_drop(_left.keys()[0])


func _drop(box: Control) -> void:
	_left.erase(box)
	remove_child(box)
	box.queue_free()


func _process(delta: float) -> void:
	for box: Control in _left.keys():
		_left[box] -= delta
		box.modulate.a = clampf(_left[box], 0.0, 1.0)
		if _left[box] <= 0.0:
			_drop(box)


func clear() -> void:
	for box: Control in _left.keys():
		_drop(box)
