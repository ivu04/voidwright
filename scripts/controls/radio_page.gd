class_name RadioPage
extends SuitPages.WidePage
## The radio on the arm screen: who is in contact, what was said, and a field to write in.
## All it shows is in Radio.

const ROW := 46.0

var chosen := {} # one of Radio.contacts

var _radio: Radio
var _state: Label
var _range: Label
var _list := VBoxContainer.new()
var _nobody: Label
var _log := RichTextLabel.new()
var _field := LineEdit.new()
var _send: Button
var _presets: Array[Button] = []
var _shown := -1 # Radio.count when the log was written
var _rows := [] # [contact, Button]


func _init(of: Flight) -> void:
	super(of)
	_radio = of.radio
	panel(12, 12, 340, 557)
	text("In contact", 30, 20, 24, UiLook.TEXT, true)
	_list.add_theme_constant_override("separation", 4)
	put(_list, 24, 62, 316, 400)
	_nobody = text("", 30, 66, 17, UiLook.DIM)
	_nobody.size = Vector2(304, 120)
	_nobody.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_state = text("", 30, 474, 19, UiLook.TEXT, true)
	_range = text("", 30, 502, 16, UiLook.DIM)
	_range.size = Vector2(304, 60)
	_range.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel(364, 12, 824, 557)
	_log.bbcode_enabled = true
	_log.scroll_following = true
	_log.add_theme_font_override("normal_font", UiLook.FONT)
	_log.add_theme_font_override("bold_font", UiLook.BOLD)
	for size: String in ["normal_font_size", "bold_font_size"]:
		_log.add_theme_font_size_override(size, 20)
	_log.add_theme_constant_override("line_separation", 3)
	put(_log, 382, 24, 790, 432)
	for i in Radio.PRESETS.size():
		var say: String = Radio.PRESETS[i]
		_presets.append(choice(say, 376 + i * 161, 468, 156, 40, _say.bind(say)))
	_field.placeholder_text = "Write a message"
	_field.max_length = Radio.LONGEST
	_field.caret_blink = true
	_field.context_menu_enabled = false
	_field.keep_editing_on_text_submit = true
	_field.text_submitted.connect(func(_to: String) -> void: _say_field())
	put(_field, 376, 517, 639, 42)
	_send = choice("Send  Enter", 1020, 517, 156, 42, _say_field)
	UiLook.make_main(_send)


func _ready() -> void:
	super()
	if not chosen.is_empty():
		_field.grab_focus.call_deferred()


func _say_field() -> void:
	if _say(_field.text):
		_field.text = ""
	_field.grab_focus()


func _say(what: String) -> bool:
	var sent := _radio.send(chosen, what)
	show_values()
	return sent


func show_values() -> void:
	_choose()
	var same := _rows.size() == _radio.contacts.size()
	for i in _rows.size():
		same = same and is_same(_rows[i][0], _radio.contacts[i])
	if not same:
		_fill()
	for row: Array in _rows:
		row[1].set_pressed_no_signal(is_same(row[0], chosen))
	var none := chosen.is_empty()
	_nobody.visible = none
	_nobody.text = "Nobody within reach." if _radio.on_air else "Nobody can hear you."
	_state.text = "Antenna on" if _radio.on_air else "No antenna"
	_state.add_theme_color_override("font_color", ShipPages.GOOD if _radio.on_air else UiLook.WARN)
	_range.text = "Reaches 2 km. It tells you who is there, not where." if _radio.on_air else "You only hear ships that see you. Put a long antenna on your ship to reach 2 km."
	_send.disabled = none
	for b in _presets:
		b.disabled = none
	_field.editable = not none
	if _shown != _radio.count:
		_shown = _radio.count
		_write()


## Stays with the same ship as long as it is there. After that, whoever spoke last.
func _choose() -> void:
	if _radio.contacts.any(func(c: Dictionary) -> bool: return is_same(c, chosen)):
		return
	chosen = _radio.contacts[-1] if _radio.contacts else {}
	for i in range(_radio.log.size() - 1, -1, -1):
		for c in _radio.contacts:
			if c.name == _radio.log[i].from:
				chosen = c
				return


func _fill() -> void:
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	_rows.clear()
	for c in _radio.contacts:
		var b := UiLook.button(c.name, func() -> void:
			clicked.emit()
			chosen = c
			show_values()
			_field.grab_focus())
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = ROW
		b.add_theme_font_size_override("font_size", 20)
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, c.color)
		_list.add_child(b)
		_rows.append([c, b])


func _write() -> void:
	_log.clear()
	if _radio.log.is_empty():
		_log.append_text("[color=#%s]Nothing said yet.[/color]" % UiLook.DIM.to_html(false))
	for e in _radio.log:
		_log.append_text(Radio.styled(e) + "\n")
