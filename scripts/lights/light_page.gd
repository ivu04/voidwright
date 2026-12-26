class_name LightPage
extends ArmPages.Page
## The settings of a light on the arm screen: on or off, its colour, how bright it is, and
## whether it blinks.

var _preview: Preview
var _on: Button
var _off: Button
var _bright: ArmPages.Bar
var _modes := {}
var _colors: Array[Button] = []
var _name: Label
var _note: Label


func _init(of: Part, on: Ship, live: bool) -> void:
	super(of, on, live)
	head(Parts.DEFS[part.type].name)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", UiLook.box(ArmPages.SLOT, UiLook.LINE))
	put(frame, 10, 90, 270, 326)
	_preview = Preview.new(part)
	put(_preview, 10, 90, 270, 220)
	_on = choice("On", 26, 356, 114, 44, _switch.bind(true))
	_off = choice("Off", 150, 356, 114, 44, _switch.bind(false))
	for b: Button in [_on, _off]:
		b.toggle_mode = true
	text("Colour", 304, 88, 19, UiLook.TEXT, true)
	_name = text("", 384, 90, 17, UiLook.DIM)
	for k in ShipLight.COLORS.size():
		var c := choice("", 304 + k * 84, 118, 76, 48, func() -> void:
			part.setup.color = k
			edited())
		c.toggle_mode = true
		for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
			var chosen := state.contains("pressed")
			c.add_theme_stylebox_override(state, UiLook.box(ShipLight.COLORS[k], Color.WHITE if chosen or state == "hover" else ArmPages.DARK, 4 if chosen else 2))
		_colors.append(c)
	_bright = put(ArmPages.Bar.new("Brightness", ShipLight.FAINTEST), 304, 184, 586, 78)
	_bright.moved.connect(func(to: float) -> void:
		part.setup.bright = to
		edited())
	text("How it shines", 304, 270, 19, UiLook.TEXT, true)
	var i := 0
	for mode: String in ShipLight.MODES:
		var b := choice("", 304 + i * 198, 300, 190, 70, func() -> void:
			part.setup.mode = mode
			edited())
		b.toggle_mode = true
		var name := UiLook.label(ShipLight.MODES[mode][0], 19, UiLook.TEXT, true)
		name.position = Vector2(12, 8)
		var about := UiLook.label(ShipLight.MODES[mode][1], 13, UiLook.DIM)
		about.position = Vector2(12, 38)
		b.add_child(name)
		b.add_child(about)
		_modes[mode] = b
		i += 1
	choice("Set all lights of this kind like this one", 304, 382, 388, 34, _set_all)
	_note = text("", 14, 430, 16, UiLook.DIM)
	show_values()


func _switch(on: bool) -> void:
	if ship.lights.wanted(part) != on:
		ship.lights.toggle(part)
	edited()


## Colour, brightness and blinking of this light for all others of its kind.
func _set_all() -> void:
	for other in ship.lights.all:
		if other != part and other.type == part.type:
			for key: String in ["color", "bright", "mode"]:
				other.setup[key] = part.setup[key]
	edited()


func show_values() -> void:
	var s := part.setup
	for mode: String in _modes:
		_modes[mode].set_pressed_no_signal(s.mode == mode)
		_modes[mode].get_child(0).add_theme_color_override("font_color", ArmPages.YELLOW if s.mode == mode else UiLook.TEXT)
	for k in _colors.size():
		_colors[k].set_pressed_no_signal(s.color == k)
	_name.text = ShipLight.COLOR_NAMES[s.color]
	_bright.show_value(s.bright, "%d%%" % roundi(s.bright * 100.0), "")
	_preview.queue_redraw()


func _process(_delta: float) -> void:
	var on := ship.lights.wanted(part)
	_on.set_pressed_no_signal(on)
	_off.set_pressed_no_signal(not on)
	var by := ship.lights.buttons_of(part)
	var names := by.map(func(b: Part) -> String: return b.setup.text if b.setup.text else "without a name")
	_about.text = "Switched here or with F. Lay a cable from its hard point to a button to switch it there" if by.is_empty() else ("Switched by button " if by.size() == 1 else "Switched by buttons ") + ", ".join(names)
	var trouble := "" if ship.hinges.source else "No power: the ship has no core and no reactor"
	_note.text = trouble if trouble else "It gets its power through the hard point and needs no cable"
	_note.add_theme_color_override("font_color", UiLook.WARN if trouble else UiLook.DIM)
	var level := ShipLight.beat(part.setup.mode, Time.get_ticks_msec() / 1000.0) if on and ship.hinges.source else 0.0
	if _preview.level != level:
		_preview.level = level
		_preview.queue_redraw()


## The light from the front.
class Preview extends Control:
	var level := 0.0
	var _part: Part

	func _init(part: Part) -> void:
		_part = part
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var middle := size / 2.0 + Vector2(0, 6)
		var c: Color = ShipLight.COLORS[_part.setup.color]
		var bright: float = _part.setup.bright * level
		var half := Vector2(110, 15) if _part.type == "light_bar" else Vector2(48, 48)
		var round_one: bool = _part.type in ["light_round", "beacon"]
		for i in 10 if bright > 0.0 else 0: # its glow
			var glow := Color(c, 0.055 * (0.35 + bright))
			var by := 6.0 + i * 6.0
			if round_one:
				draw_circle(middle, half.x + by, glow, true, -1.0, true)
			else:
				draw_style_box(_plate(glow, int(by + 6.0)), Rect2(middle - half, half * 2.0).grow(by))
		var lens := c.darkened(0.55).lerp(c.lerp(Color.WHITE, 0.45 * bright), 1.0 if bright > 0.0 else 0.0)
		if round_one:
			draw_circle(middle, half.x + 14.0, Color("dfe3e2"), true, -1.0, true)
			draw_circle(middle, half.x + 5.0, Color("14181d"), true, -1.0, true)
			draw_circle(middle, half.x, lens, true, -1.0, true)
		else:
			var case := Rect2(middle - half, half * 2.0)
			draw_style_box(_plate(Color("dfe3e2"), 10), case.grow(12))
			draw_style_box(_plate(Color("14181d"), 7), case.grow(5))
			draw_style_box(_plate(lens, 5), case)

	static func _plate(color: Color, corner: int) -> StyleBoxFlat:
		var b := StyleBoxFlat.new()
		b.bg_color = color
		b.set_corner_radius_all(corner)
		return b
