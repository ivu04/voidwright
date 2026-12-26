class_name ArmPages
extends RefCounted
## What is on the arm screen: a page for hinges and one for buttons. Pages are laid out
## on ArmScreen.PAGE and write straight into the settings of the part.

const BLUE := Color("5bb8ff") # closed
const YELLOW := UiLook.ACCENT # open
const GLASS := Color("0b1118")
const SLOT := Color("212b37")
const DARK := Color("0c1116")


## Has the ways to put things on a page.
class Page extends Control:
	signal changed # a setting
	signal clicked

	var ship: Ship
	var part: Part
	var trying := true # there is a ship that can move, not just a plan
	var _title: Label
	var _about: Label

	func _init(of: Part, on: Ship, live: bool) -> void:
		part = of
		ship = on
		trying = live
		theme = UiLook.theme()
		size = ArmScreen.PAGE
		mouse_filter = Control.MOUSE_FILTER_PASS

	func head(title: String) -> void:
		var back := ColorRect.new()
		back.color = GLASS
		back.size = size
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(back)
		_title = text(title, 14, 8, 27, UiLook.TEXT, true)
		_about = text("", 14, 44, 16, UiLook.DIM)
		var line := ColorRect.new()
		line.color = UiLook.LINE
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		put(line, 10, 76, 880, 1.5)

	func text(what: String, x: float, y: float, font := 17, color := UiLook.TEXT, bold := false) -> Label:
		var l := UiLook.label(what, font, color, bold)
		l.position = Vector2(x, y)
		add_child(l)
		return l

	func put(node: Control, x: float, y: float, w: float, h: float) -> Control:
		add_child(node)
		node.position = Vector2(x, y)
		node.size = Vector2(w, h)
		return node

	func choice(what: String, x: float, y: float, w: float, h: float, action: Callable) -> Button:
		var b := UiLook.button(what, func() -> void:
			clicked.emit()
			action.call())
		put(b, x, y, w, h)
		return b

	func edited() -> void:
		changed.emit()
		show_values()

	func show_values() -> void:
		pass


## Angles, torque, speed.
class HingePage extends Page:
	var _dial: Dial
	var _torque: Bar
	var _speed: Bar
	var _hold: Button
	var _free: Button
	var _closed: Label
	var _open: Label
	var _note: Label

	func _init(of: Part, on: Ship, live: bool) -> void:
		super(of, on, live)
		head(Parts.DEFS[part.type].name)
		var frame := Panel.new()
		frame.add_theme_stylebox_override("panel", UiLook.box(SLOT, UiLook.LINE))
		put(frame, 10, 90, 440, 326)
		_dial = Dial.new(part)
		put(_dial, 10, 90, 440, 250)
		_dial.moved.connect(edited)
		for row: Array in [["Closed", 22, BLUE], ["Open", 236, YELLOW]]:
			var bar := ColorRect.new()
			bar.color = row[2]
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			put(bar, row[1], 356, 8, 48)
			text(row[0], row[1] + 18, 351, 16, UiLook.DIM)
		_closed = text("", 40, 372, 25, UiLook.TEXT, true)
		_open = text("", 254, 372, 25, UiLook.TEXT, true)
		_torque = put(Bar.new("Torque", 0.05), 474, 88, 416, 78)
		_speed = put(Bar.new("Speed", 0.05), 474, 178, 416, 78)
		_torque.moved.connect(func(to: float) -> void:
			part.setup.torque = to
			edited())
		_speed.moved.connect(func(to: float) -> void:
			part.setup.speed = to
			edited())
		text("When power is lost", 474, 274, 19, UiLook.TEXT, true)
		_hold = choice("Hold position", 474, 304, 202, 42, _set_hold.bind(true))
		_free = choice("Swing freely", 688, 304, 202, 42, _set_hold.bind(false))
		for b: Button in [_hold, _free]:
			b.toggle_mode = true
		choice("Test open", 474, 374, 202, 42, _try.bind("open"))
		choice("Test closed", 688, 374, 202, 42, _try.bind("closed"))
		_note = text("", 14, 430, 16, UiLook.DIM)
		show_values()

	func _set_hold(on: bool) -> void:
		part.setup.hold = on
		edited()

	func _try(which: String) -> void:
		var hinge := ship.hinges.of(part)
		if hinge:
			hinge.leader.test = part.setup[which]

	func show_values() -> void:
		var s := part.setup
		_closed.text = "%d°" % roundi(s.closed)
		_open.text = "%d°" % roundi(s.open)
		var newtons: float = s.torque * Parts.stat(part.type, "torque")
		_torque.show_value(s.torque, "%d%%" % roundi(s.torque * 100.0), "Pushes with up to %d Nm, then it stalls" % roundi(newtons))
		var pace := Hinge.pace(part)
		_speed.show_value(s.speed, "%d°/s" % roundi(pace), "Opens in %.1f s" % (absf(s.open - s.closed) / pace))
		_hold.set_pressed_no_signal(s.hold)
		_free.set_pressed_no_signal(not s.hold)
		_dial.queue_redraw()

	func _process(_delta: float) -> void:
		var hinge := ship.hinges.of(part)
		if hinge == null:
			return
		if absf(_dial.now - hinge.angle) > 0.01:
			_dial.now = hinge.angle
			_dial.queue_redraw()
		var names := hinge.buttons.map(func(b: Part) -> String: return b.setup.text if b.setup.text else "without a name")
		_about.text = "No cable to a button yet" if names.is_empty() else ("Wired to button " if names.size() == 1 else "Wired to buttons ") + ", ".join(names)
		if not hinge.leader.mates.is_empty():
			_about.text += ", turns together with %s" % ("the hinge in line with it" if hinge.leader.mates.size() == 1 else "%d hinges in line with it" % hinge.leader.mates.size())
		var trouble := ship.hinges.trouble(hinge)
		if trouble.is_empty() and trying and not ship.hinges.source:
			trouble = "No power: the ship has no core and no reactor"
		_note.text = trouble if trouble else "Drag the blue and yellow dots to set the angles"
		_note.add_theme_color_override("font_color", UiLook.WARN if trouble else UiLook.DIM)


## What a button does, says and looks like.
class ButtonPage extends Page:
	var _preview: Preview
	var _modes := {}
	var _text: LineEdit
	var _count: Label
	var _colors: Array[Button] = []
	var _note: Label
	var _swaps: Button
	var _does: Button
	var _list: Panel # all that it could do, while that is being chosen

	func _init(of: Part, on: Ship, live: bool) -> void:
		super(of, on, live)
		head("Button")
		var frame := Panel.new()
		frame.add_theme_stylebox_override("panel", UiLook.box(SLOT, UiLook.LINE))
		put(frame, 10, 90, 270, 326)
		_preview = Preview.new(part)
		put(_preview, 10, 90, 270, 326)
		_preview.pressed.connect(func(down: bool) -> void:
			if trying:
				if down:
					ship.hinges.press(part, true)
				else:
					ship.hinges.press(part, false)
			elif down:
				clicked.emit())
		text("How it works", 304, 88, 19, UiLook.TEXT, true)
		var i := 0
		for mode: String in PushButton.MODES:
			var b := choice("", 304 + (i % 2) * 297, 118 + (i >> 1) * 72, 289, 64, func() -> void:
				part.setup.mode = mode
				edited())
			b.toggle_mode = true
			var name := UiLook.label(PushButton.MODES[mode][0], 19, UiLook.TEXT, true)
			name.position = Vector2(14, 6)
			var about := UiLook.label(PushButton.MODES[mode][1], 15, UiLook.DIM)
			about.position = Vector2(14, 34)
			b.add_child(name)
			b.add_child(about)
			_modes[mode] = b
			i += 1
		text("Text", 304, 270, 19, UiLook.TEXT, true)
		_count = text("", 540, 274, 15, UiLook.DIM)
		_text = LineEdit.new()
		_text.max_length = PushButton.LONGEST
		_text.text = part.setup.text
		_text.add_theme_font_override("font", UiLook.BOLD)
		_text.add_theme_font_size_override("font_size", 21)
		_text.caret_blink = true
		_text.context_menu_enabled = false
		put(_text, 304, 300, 289, 44)
		_text.text_changed.connect(func(to: String) -> void:
			part.setup.text = to
			edited())
		text("Colour", 601, 270, 19, UiLook.TEXT, true)
		for k in PushButton.COLORS.size():
			var c := choice("", 601 + k * 42, 300, 37, 44, func() -> void:
				part.setup.color = k
				edited())
			c.toggle_mode = true
			for state: String in ["normal", "hover", "pressed", "hover_pressed"]: # a plain patch of its colour
				var chosen := state.contains("pressed")
				c.add_theme_stylebox_override(state, UiLook.box(PushButton.COLORS[k], Color.WHITE if chosen or state == "hover" else DARK, 4 if chosen else 2))
			_colors.append(c)
		_note = text("", 304, 352, 16, UiLook.DIM)
		_swaps = choice("Swap open and closed", 304, 382, 289, 34, _swap)
		_does = choice("", 601, 382, 289, 34, _choose)
		_does.clip_text = true
		text("Type on the keyboard to change the text", 14, 430, 16, UiLook.DIM)
		show_values()

	func _ready() -> void:
		_text.grab_focus()
		_text.caret_column = _text.text.length()

	## Lays the list of commands over the page.
	func _choose() -> void:
		_list = Panel.new()
		_list.add_theme_stylebox_override("panel", UiLook.box(GLASS, UiLook.LINE))
		put(_list, 4, 82, 892, 384)
		var title := UiLook.label("What this button does", 19, UiLook.TEXT, true)
		title.position = Vector2(14, 4)
		_list.add_child(title)
		var all := [["", "", "What is wired to it"]]
		for key: String in Commands.ALL:
			all.append([key, "", Commands.ALL[key][1]])
		_offer(all, 36.0, 5)
		var names := {}
		for other in ship.hinges.buttons:
			if other != part and other.setup.does == "" and other.setup.text:
				names[other.setup.text] = true
		var also := UiLook.label("Or press another button of the ship from here, by its name" if names else "Buttons with a name elsewhere on the ship, for doors and so on, are listed here", 16, UiLook.DIM)
		also.position = Vector2(14, 256)
		_list.add_child(also)
		_offer(names.keys().slice(0, 14).map(func(name: String) -> Array: return [Commands.OTHER, name, name]), 284.0, 7)

	func _offer(some: Array, y: float, across: int) -> void:
		var wide := 866.0 / across
		for i in some.size():
			var what: Array = some[i]
			var b := UiLook.button(what[2], func() -> void:
				clicked.emit()
				_set_does(what[0], what[1]))
			b.toggle_mode = true
			b.clip_text = true
			b.set_pressed_no_signal(part.setup.does == what[0] and (what[0] != Commands.OTHER or part.setup.to == what[1]))
			b.position = Vector2(13 + (i % across) * wide, y + (i / across) * 43.0)
			b.size = Vector2(wide - 6, 37)
			_list.add_child(b)

	## A button that says nothing of its own yet gets the name of the command.
	func _set_does(does: String, to: String) -> void:
		var s := part.setup
		var before: String = s.to if s.does == Commands.OTHER else Commands.ALL[s.does][0] if Commands.is_command(s.does) else PushButton.DEFAULTS.text
		var after: String = to if does == Commands.OTHER else Commands.ALL[does][0] if does else PushButton.DEFAULTS.text
		if s.text in [before, ""]:
			s.text = after
			_text.text = after
		if Commands.kind(does) == Commands.FLY and Commands.kind(s.does) != Commands.FLY:
			s.mode = "hold"
		s.does = does
		s.to = to
		s.on = false
		part.live.erase("lit")
		_list.queue_free()
		_list = null
		ship.refresh()
		edited()

	func _swap() -> void:
		for hinge in ship.hinges.worked_by(part):
			var s := hinge.a.setup
			var open: float = s.open
			s.open = s.closed
			s.closed = open
		edited()

	func show_values() -> void:
		var s := part.setup
		for mode: String in _modes:
			_modes[mode].set_pressed_no_signal(s.mode == mode)
			_modes[mode].get_child(0).add_theme_color_override("font_color", YELLOW if s.mode == mode else UiLook.TEXT)
		for k in _colors.size():
			_colors[k].set_pressed_no_signal(s.color == k)
		_count.text = "%d of %d" % [s.text.length(), PushButton.LONGEST]
		var once: bool = s.does != "" and Commands.kind(s.does) != Commands.FLY
		for mode: String in _modes: # an order that is given once has no on and off
			_modes[mode].disabled = once
			_modes[mode].modulate.a = 0.35 if once else 1.0
		_does.text = "Does: " + Commands.title(s)
		_swaps.visible = s.does == ""
		_note.text = "On: the hinge goes to its open angle.  Off: it closes." if s.does == "" else "It works like that button does." if s.does == Commands.OTHER \
			else "It happens each time you press it." if once else "It goes on for as long as the button is on."
		PushButton.dress(part)
		_preview.queue_redraw()

	func _process(_delta: float) -> void:
		var count := ship.hinges.worked_by(part).size()
		if part.setup.does:
			_about.text = ("Works from here" if not ship.hinges.named(part).is_empty() else "There is no button with that name") if part.setup.does == Commands.OTHER \
				else "Connected to the flight computer" if ship.has_type("core") and ship.linked(part) else "No way to a flight computer: put its panel on the seat, or lay a cable"
		else:
			var lights := ship.lights.worked_by(part).size()
			var to: PackedStringArray = []
			if count > 0:
				to.append("a hinge" if count == 1 else "%d hinges" % count)
			if lights > 0:
				to.append("a light" if lights == 1 else "%d lights" % lights)
			_about.text = "No cable to a hinge or a light yet" if to.is_empty() else "Wired to " + " and ".join(to)
		if _preview.on != PushButton.is_on(part):
			_preview.on = PushButton.is_on(part)
			_preview.queue_redraw()


## What a screen of a control panel shows.
class ScreenPage extends Page:
	var _shows := {}

	func _init(of: Part, on: Ship, live: bool) -> void:
		super(of, on, live)
		head("Screen")
		text("What it shows", 14, 92, 19, UiLook.TEXT, true)
		var y := 124.0
		for show: String in PanelScreen.SHOWS:
			var b := choice("", 14, y, 560, 70, func() -> void:
				part.setup.show = show
				PanelScreen.dress(part, ship)
				edited())
			b.toggle_mode = true
			var name := UiLook.label(PanelScreen.SHOWS[show][0], 21, UiLook.TEXT, true)
			name.position = Vector2(16, 7)
			var about := UiLook.label(PanelScreen.SHOWS[show][1], 16, UiLook.DIM)
			about.position = Vector2(16, 38)
			b.add_child(name)
			b.add_child(about)
			_shows[show] = b
			y += 80.0
		show_values()

	func show_values() -> void:
		for show: String in _shows:
			_shows[show].set_pressed_no_signal(part.setup.show == show)

	func _process(_delta: float) -> void:
		_about.text = "Connected to the flight computer" if ship.has_type("core") and ship.linked(part) else "No way to a flight computer: put its panel on the seat, or lay a cable"


## A name, a value and a bar to drag.
class Bar extends Control:
	signal moved(to: float)

	var value := 0.0
	var _least: float
	var _held := false
	var _value: Label
	var _note: Label

	func _init(name: String, least: float) -> void:
		_least = least
		var l := UiLook.label(name, 19, UiLook.TEXT, true)
		add_child(l)
		_value = UiLook.label("", 21, YELLOW, true)
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_value.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		add_child(_value)
		_note = UiLook.label("", 15, UiLook.DIM)
		_note.position.y = 54
		add_child(_note)

	func show_value(to: float, shown: String, note: String) -> void:
		value = to
		_value.text = shown
		_note.text = note
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_held = event.pressed
		if _held and event is InputEventMouse:
			moved.emit(clampf(snappedf(event.position.x / size.x, 0.05), _least, 1.0))

	func _draw() -> void:
		draw_rect(Rect2(0, 37, size.x, 6), Color("2c3846"))
		draw_rect(Rect2(0, 37, size.x * value, 6), YELLOW)
		draw_rect(Rect2(size.x * value - 7, 29, 14, 22), Color("f3f6f9"))


## The hinge from the side, with a dot to drag for each of its two angles.
class Dial extends Control:
	signal moved

	const PIVOT := Vector2(220, 200)
	const R := 118.0

	var now := 0.0
	var _part: Part
	var _held := ""

	func _init(part: Part) -> void:
		_part = part

	func _spot(degrees: float, r := R) -> Vector2:
		return PIVOT + Vector2(cos(deg_to_rad(degrees)), -sin(deg_to_rad(degrees))) * r

	func _gui_input(event: InputEvent) -> void:
		if not event is InputEventMouse:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_held = ""
			if event.pressed:
				var gap := {}
				for key: String in ["closed", "open"]:
					gap[key] = event.position.distance_to(_spot(_part.setup[key]))
				_held = "closed" if gap.closed < gap.open else "open"
				if gap[_held] > 60.0:
					_held = ""
		if _held:
			var way: Vector2 = event.position - PIVOT
			var angle := rad_to_deg(atan2(-way.y, way.x))
			if angle < -90.0:
				angle += 360.0
			_part.setup[_held] = clampf(snappedf(angle, 5.0), 0.0, Parts.stat(_part.type, "most"))
			moved.emit()

	func _draw() -> void:
		var most := Parts.stat(_part.type, "most")
		draw_arc(PIVOT, R, -deg_to_rad(most), 0.0, 48, Color("33414f"), 2.0, true)
		for k in int(most / 45.0) + 1:
			draw_line(_spot(k * 45.0), _spot(k * 45.0, R + 10.0), Color("5a6b7c"), 2.0, true)
			var word := "%d°" % (k * 45)
			var wide := UiLook.FONT.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			draw_string(UiLook.FONT, _spot(k * 45.0, R + 28.0) + Vector2(-wide / 2.0, 5), word, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UiLook.DIM)
		var s := _part.setup
		draw_arc(PIVOT, R, -deg_to_rad(maxf(s.open, s.closed)), -deg_to_rad(minf(s.open, s.closed)), 48, YELLOW, 5.0, true)
		_leaf(PI, Color("7e8b97"))
		_leaf(-deg_to_rad(s.closed), Color(BLUE, 0.35))
		_leaf(-deg_to_rad(s.open), Color(YELLOW, 0.35))
		_leaf(-deg_to_rad(now), Color("dfe5ea"))
		draw_set_transform(Vector2.ZERO)
		draw_circle(PIVOT, 17.0, Color("2a323b"), true, -1.0, true)
		draw_circle(PIVOT, 7.0, Color("ff8a3c"), true, -1.0, true)
		for dot: Array in [["closed", BLUE], ["open", YELLOW]]:
			draw_circle(_spot(s[dot[0]]), 12.5, DARK, true, -1.0, true)
			draw_circle(_spot(s[dot[0]]), 9.5, dot[1], true, -1.0, true)

	func _leaf(angle: float, color: Color) -> void:
		draw_set_transform(PIVOT, angle)
		draw_rect(Rect2(14, -12, 96, 24), color)
		draw_rect(Rect2(14, -12, 96, 24), DARK, false, 2.0)


## The button, to look at and to press.
class Preview extends Control:
	signal pressed(down: bool)

	var on := false
	var _part: Part
	var _down := false

	func _init(part: Part) -> void:
		_part = part

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_down = event.pressed
			pressed.emit(_down)
			queue_redraw()

	func _draw() -> void:
		var middle := Vector2(135, 126)
		var case := Rect2(middle - Vector2(88, 88), Vector2(176, 176))
		draw_style_box(_plate(Color("dfe3e2"), 14), case)
		draw_style_box(_plate(Color("14181d"), 8), case.grow(-14))
		var c: Color = PushButton.COLORS[_part.setup.color]
		var cap := case.grow(-24.0 if _down else -20.0)
		if on:
			draw_style_box(_plate(Color(c, 0.35), 12), cap.grow(5))
		draw_style_box(_plate(c if on else c.darkened(0.45), 9), cap)
		var word: String = _part.setup.text
		var font := 44
		var wide := UiLook.BOLD.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font).x
		if wide > cap.size.x - 18:
			font = int(font * (cap.size.x - 18) / wide)
			wide = UiLook.BOLD.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font).x
		draw_string(UiLook.BOLD, middle + Vector2(-wide / 2.0, font * 0.35), word, HORIZONTAL_ALIGNMENT_LEFT, -1, font, DARK)
		_line("on" if on else "off", 252, 17, UiLook.TEXT)
		_line("Live preview, click to try", 280, 15, UiLook.DIM)

	func _line(word: String, y: float, font: int, color: Color) -> void:
		draw_string(UiLook.FONT, Vector2(0, y), word, HORIZONTAL_ALIGNMENT_CENTER, size.x, font, color)

	static func _plate(color: Color, corner: int) -> StyleBoxFlat:
		var b := StyleBoxFlat.new()
		b.bg_color = color
		b.set_corner_radius_all(corner)
		return b
