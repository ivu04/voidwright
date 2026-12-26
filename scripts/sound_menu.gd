class_name SoundMenu
extends CanvasLayer
## A volume slider for every sound. Changes are heard at once and kept between games.

signal closed

const ROWS := [
	["Around you", [["ambience", "Space background"], ["cabin", "Ship hum"], ["jet", "Suit jets"], ["step", "Footsteps, soft bumps"]]],
	["Thrusters", [["engine_low", "Low thrust"], ["engine_mid", "Medium thrust"], ["engine_high", "Full thrust"], ["ignite", "Ignition"]]],
	["Weapons and tools", [["gun", "Ship guns"], ["railgun", "Railgun"], ["pistol", "Pistol"], ["laser", "Laser"], ["sizzle", "Laser burning metal"], ["weld", "Welder"], ["grind", "Grinder"], ["grind_idle", "Grinder running free"], ["hammer", "Pickaxe"], ["spray", "Paint gun"]]],
	["Damage", [["hit", "Metal hit"], ["rock", "Rock hit"], ["glass", "Glass breaking"], ["snap", "Joints snapping, crashes"], ["strain", "Beams near breaking"], ["creak", "Metal groaning"], ["blast", "Small explosion"], ["blast_big", "Reactor explosion"]]],
	["Radio", [["radio", "Messages"]]],
	["Station", [["servo", "Robot motors"], ["joint", "Robot joints"], ["arc", "Robots welding"], ["print", "Printing hum"], ["cool", "Metal cooling"], ["charge", "Hologram"], ["release", "Ship let go"], ["hose", "Fuel hose"], ["cash", "Buying and selling"]]],
	["Shipyard", [["place", "Place a part, sit down"], ["remove", "Remove a part, get up"], ["tick", "Buttons"]]],
]

var _sound: Sound
var _sliders := {} # name -> HSlider
var _values := {} # name -> Label


func _init(sound: Sound) -> void:
	_sound = sound
	layer = 10
	visible = false


func _ready() -> void:
	var away := Control.new() # a click beside the panel closes it
	away.set_anchors_preset(Control.PRESET_FULL_RECT)
	away.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	add_child(away)
	var panel := PanelContainer.new()
	panel.theme = UiLook.theme()
	panel.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.96), UiLook.LINE, 1, 18.0))
	add_child(panel)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 10)
	panel.add_child(all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	all.add_child(top)
	var title := Label.new()
	title.text = "Sound volumes"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	for b: Array in [["Copy values", _copy], ["Reset all", _reset], ["Close  (F1)", close]]:
		var button := _button(b[0])
		button.pressed.connect(b[1])
		top.add_child(button)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 36)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	columns.add_child(left)
	columns.add_child(right)
	_add_heading(left, "Overall")
	_add_row(left, "master", "All sounds", 1.0)
	_add_row(left, "outside", "Everything outside your ship", 2.0)
	for i in ROWS.size():
		var column := left if i < 3 else right
		_add_heading(column, ROWS[i][0])
		for row: Array in ROWS[i][1]:
			_add_row(column, row[0], row[1], 2.0)
	all.add_child(columns)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	refresh()


static func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE # keys belong to the game
	return b


static func _add_heading(column: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.55, 0.8, 1.0))
	column.add_child(label)


func _add_row(column: Control, sound: String, text: String, most: float) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 225
	row.add_child(label)
	var slider := HSlider.new()
	slider.max_value = most
	slider.step = 0.01
	slider.custom_minimum_size = Vector2(210, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.scrollable = false
	row.add_child(slider)
	var value := Label.new()
	value.custom_minimum_size.x = 52
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	var listen := _button("Play")
	listen.pressed.connect(_sound.preview.bind(sound))
	listen.modulate.a = 0.0 if sound in ["master", "outside"] else 1.0
	listen.disabled = sound in ["master", "outside"]
	row.add_child(listen)
	column.add_child(row)
	_sliders[sound] = slider
	_values[sound] = value
	slider.value_changed.connect(func(to: float) -> void:
		value.text = "%d%%" % roundi(to * 100.0)
		_sound.set_level(sound, to))
	slider.drag_ended.connect(func(_changed: bool) -> void:
		_sound.save_levels()
		_sound.preview(sound))


## Shows the levels as they are now.
func refresh() -> void:
	for sound: String in _sliders:
		_sliders[sound].set_value_no_signal(_sound.level(sound))
		_values[sound].text = "%d%%" % roundi(_sound.level(sound) * 100.0)


func open() -> void:
	refresh()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not visible:
		return
	visible = false
	_sound.save_levels()
	closed.emit()


func _reset() -> void:
	for sound: String in _sliders:
		_sound.set_level(sound, Sound.START.get(sound, 1.0))
	_sound.save_levels()
	refresh()


## Puts all values on the clipboard, to paste them somewhere.
func _copy() -> void:
	var lines := PackedStringArray()
	for sound: String in _sliders:
		lines.append("%s: %s" % [sound, _values[sound].text])
	DisplayServer.clipboard_set("\n".join(lines))
