class_name PauseMenu
extends CanvasLayer
## The Esc menu. The whole game stands still behind it, so it reads the keys itself.

signal clicked
signal resumed
signal left # back to the start screen
signal quit
signal toggled_keys

const WIDTH := 380.0

var buttons := {} # "resume", "options", "keys", "leave", "quit", "back", "sounds" -> Button
var mouse := HSlider.new()
var volume := HSlider.new()
var mouse_aim := CheckButton.new()
var grit := CheckButton.new()
var haze := CheckButton.new()
var full_screen := CheckButton.new()
var v_sync := CheckButton.new()

var _sound: Sound
var _sounds: SoundMenu
var _title := UiLook.label("", 34, Color.WHITE, true)
var _note := UiLook.label("", 17, UiLook.DIM)
var _main := VBoxContainer.new()
var _options := VBoxContainer.new()
var _panel := PanelContainer.new()
var _saved := false # leaving keeps the game
var _sure := "" # the button that was clicked once and asks again


func _init(sound: Sound, sounds: SoundMenu) -> void:
	_sound = sound
	_sounds = sounds
	layer = 9
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(0.01, 0.015, 0.025, 0.55)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_panel.theme = UiLook.theme()
	_panel.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.95), UiLook.LINE, 1, 26.0))
	add_child(_panel)
	var all := VBoxContainer.new()
	all.custom_minimum_size.x = WIDTH
	all.add_theme_constant_override("separation", 16)
	_panel.add_child(all)
	all.add_child(_title)
	for page: VBoxContainer in [_main, _options]:
		page.add_theme_constant_override("separation", 10)
		all.add_child(page)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size = Vector2(WIDTH, 46)
	all.add_child(_note)
	_add(_main, "resume", "Resume  (Esc)", close)
	UiLook.make_main(buttons.resume)
	_add(_main, "options", "Options", _show.bind(true))
	_add(_main, "keys", "", func() -> void:
		toggled_keys.emit()
		close())
	_add(_main, "leave", "", _ask.bind("leave", left))
	_add(_main, "quit", "", _ask.bind("quit", quit))
	_slider("Volume", volume, 0.0, 1.0, func(to: float) -> void: _sound.set_level("master", to))
	_slider("Mouse speed", mouse, Options.LEAST, Options.MOST, func(to: float) -> void: Options.mouse = to)
	_switch("Ship follows the mouse", mouse_aim, func(on: bool) -> void: Options.mouse_aim = on)
	_options.add_child(UiLook.label("Graphics", 17, UiLook.DIM))
	_switch("Full screen", full_screen, func(on: bool) -> void: Options.full_screen = on)
	_switch("V-Sync", v_sync, func(on: bool) -> void: Options.v_sync = on)
	_switch("Grit in the asteroid belt", grit, func(on: bool) -> void: Options.grit = on)
	_switch("Haze in the asteroid belt", haze, func(on: bool) -> void: Options.haze = on)
	_add(_options, "sounds", "All sound volumes  (F1)", _sounds.open)
	_add(_options, "back", "Back  (Esc)", _show.bind(false))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


func _add(page: Control, id: String, text: String, action: Callable) -> void:
	var b := UiLook.button(text, clicked.emit)
	b.pressed.connect(action)
	b.custom_minimum_size.y = 46
	b.add_theme_font_size_override("font_size", 20)
	page.add_child(b)
	buttons[id] = b


func _line(text: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 34
	var name := UiLook.label(text, 19)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name)
	control.focus_mode = Control.FOCUS_NONE
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)
	_options.add_child(row)
	return row


func _slider(text: String, slider: HSlider, least: float, most: float, set_to: Callable) -> void:
	slider.min_value = least
	slider.max_value = most
	slider.step = 0.05
	slider.custom_minimum_size = Vector2(170, 24)
	slider.scrollable = false
	var number := UiLook.label("", 19)
	number.custom_minimum_size.x = 62
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line(text, slider).add_child(number)
	slider.value_changed.connect(func(to: float) -> void:
		number.text = "%d%%" % roundi(to * 100.0)
		set_to.call(to))


func _switch(text: String, button: CheckButton, set_to: Callable) -> void:
	_line(text, button)
	button.toggled.connect(func(on: bool) -> void:
		clicked.emit()
		set_to.call(on)
		Options.show())


## `saved` if the game is kept when you leave, `keys_shown` if the table of keys is on screen.
func open(saved: bool, keys_shown: bool) -> void:
	_saved = saved
	buttons.keys.text = "Hide keys" if keys_shown else "Show keys"
	visible = true
	_show(false)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not visible:
		return
	_keep()
	visible = false
	get_tree().paused = false
	resumed.emit()


func _show(options: bool) -> void:
	_keep()
	_main.visible = not options
	_options.visible = options
	_title.text = "Options" if options else "Paused"
	_note.visible = not options
	_note.text = "Your game is saved when you leave." if _saved else "Creative is not saved: the ships here are gone when you leave. Designs you saved are kept."
	_note.add_theme_color_override("font_color", UiLook.DIM)
	_sure = ""
	buttons.leave.text = "Quit to main menu"
	buttons.quit.text = "Quit game"
	refresh()
	_panel.reset_size.call_deferred() # boxes grow by themselves, but do not shrink


## Shows the settings as they are now.
func refresh() -> void:
	for row: Array in [[volume, _sound.level("master")], [mouse, Options.mouse]]:
		row[0].set_value_no_signal(row[1])
		row[0].get_parent().get_child(2).text = "%d%%" % roundi(row[1] * 100.0)
	mouse_aim.set_pressed_no_signal(Options.mouse_aim)
	grit.set_pressed_no_signal(Options.grit)
	haze.set_pressed_no_signal(Options.haze)
	full_screen.set_pressed_no_signal(Options.full_screen)
	v_sync.set_pressed_no_signal(Options.v_sync)


func _keep() -> void:
	if _options.visible and visible:
		_sound.save_levels()
		Options.save()


## Leaves at once if the game is saved, otherwise after a second click.
func _ask(id: String, what: Signal) -> void:
	if not _saved and _sure != id:
		_show(false)
		_sure = id
		buttons[id].text = "Click again to leave"
		_note.add_theme_color_override("font_color", UiLook.WARN)
		return
	visible = false
	get_tree().paused = false
	what.emit()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo or not event.physical_keycode in [KEY_ESCAPE, KEY_F1]:
		return
	if _sounds.visible:
		_sounds.close()
	elif event.physical_keycode == KEY_F1:
		_sounds.open()
	elif _options.visible:
		_show(false)
	else:
		close()
