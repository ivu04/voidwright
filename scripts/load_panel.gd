class_name LoadPanel
extends PanelContainer
## The box beside the ship during a structure test: what the colours mean, which test
## and which kind of force is shown, and the numbers of one beam.

signal clicked

const GRADES := ["25% margin or more", "Less than 25% margin", "Below the 1.5 safety factor"]

var _builder: Builder
var _mass := UiLook.label("", 15, UiLook.DIM)
var _legend := VBoxContainer.new()
var _counts: Array[Label] = []
var _scale := HBoxContainer.new()
var _scale_text := UiLook.label("", 15)
var _cases := {} # index -> Button
var _kinds := {} # index -> Button
var _others := UiLook.label("", 15)
var _title := UiLook.label("", 17, Color.WHITE, true)
var _facts: GridContainer
var _values: Array[Label] = []
var _shown := [] # what is on screen, so it is only written again when it changes


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 330
	column.add_theme_constant_override("separation", 6)
	add_child(column)
	column.add_child(UiLook.label("Structure test", 21, Color.WHITE, true))
	column.add_child(_mass)
	_legend.add_theme_constant_override("separation", 1)
	column.add_child(_legend)
	for i in GRADES.size():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.add_child(_swatch(LoadView.COLORS[i], Vector2(14, 14)))
		var text := UiLook.label(GRADES[i], 16)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_counts.append(UiLook.label("", 16))
		row.add_child(_counts[-1])
		_legend.add_child(row)
	_scale.add_theme_constant_override("separation", 0)
	for i in 11:
		_scale.add_child(_swatch(LoadView.scale_color(i / 10.0), Vector2(30, 14)))
	column.add_child(_scale)
	column.add_child(_scale_text)
	column.add_child(_others)

	column.add_child(_head("Colour beams by"))
	var kinds := _grid(3)
	column.add_child(kinds)
	for i in range(-1, Structure.FORCES.size()):
		_kinds[i] = _choice("Safety" if i < 0 else Structure.FORCES[i], func() -> void: _builder.view.kind = i)
		kinds.add_child(_kinds[i])
	column.add_child(_head("Test at 100%, full tanks and storage"))
	_cases[-1] = _choice("Worst of all tests", func() -> void: _builder.view.case = -1)
	column.add_child(_cases[-1])
	var cases := _grid(2)
	column.add_child(cases)
	var turns := LoadTest.TURNS.size()
	for i in LoadTest.THRUST.size() + turns * 2:
		var name: String = LoadTest.THRUST[i][0] if i < 6 else LoadTest.title(LoadTest.TURNS[(i - 6) % turns][0]) if i < 6 + turns else "Fwd + %s" % LoadTest.TURNS[(i - 6) % turns][0]
		_cases[i] = _choice(name, func() -> void: _builder.view.case = i)
		cases.add_child(_cases[i])
	var last := LoadTest.THRUST.size() + turns * 2
	_cases[last] = _choice("Every engine at once", func() -> void: _builder.view.case = last)
	column.add_child(_cases[last])

	column.add_child(_title)
	var rows := [["Load", ""], ["Margin of safety", ""], ["Worst in", ""]]
	for name: String in Structure.FORCES:
		rows.append([name, ""])
	_facts = UiLook.table(rows, 15, 18)
	for i in rows.size():
		_values.append(_facts.get_child(i * 2 + 1))
	column.add_child(_facts)


static func _swatch(color: Color, size: Vector2) -> ColorRect:
	var box := ColorRect.new()
	box.color = color
	box.custom_minimum_size = size
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


static func _head(text: String) -> Label:
	return UiLook.label(text, 15, UiLook.DIM)


static func _grid(columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 3)
	return g


func _choice(text: String, action: Callable) -> Button:
	var b := UiLook.button(text, func() -> void:
		clicked.emit()
		action.call()
		_builder.repaint())
	b.toggle_mode = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 15)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var look: StyleBoxFlat = UiLook.theme().get_stylebox(state, "Button").duplicate()
		look.content_margin_top = 2
		look.content_margin_bottom = 2
		look.content_margin_left = 6
		look.content_margin_right = 6
		b.add_theme_stylebox_override(state, look)
	return b


func update(b: Builder) -> void:
	_builder = b
	var test := b.result
	var part := b.inspected()
	var now := [test, part, b.view.case, b.view.kind]
	if now == _shown:
		return
	_shown = now
	var case := b.view.case
	var kind := b.view.kind
	_mass.text = "Mass %.0f loaded, %.0f empty" % [test.mass, b.ship.mass] if test else "Weld every part on first" if b.ship.groups().size() > 1 else "Testing"
	for i: int in _kinds:
		_kinds[i].set_pressed_no_signal(i == kind)
	for i: int in _cases:
		_cases[i].set_pressed_no_signal(i == case)
		if test and i >= 0:
			var level := test.case_grade(i)
			var tint: Color = UiLook.TEXT if level == LoadTest.GOOD else LoadView.COLORS[level].lightened(0.25)
			for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
				_cases[i].add_theme_color_override(state, tint)
	_legend.visible = kind < 0
	_scale.visible = kind >= 0
	_scale_text.visible = kind >= 0
	_others.visible = kind < 0
	if test:
		var n := test.count(case)
		for i in GRADES.size():
			_counts[i].text = "%d beam%s" % [n.beams[i], "" if n.beams[i] == 1 else "s"]
		_scale_text.text = "Dark is none, white is %.1f%% of what breaks a beam" % (b.view.most * 100.0)
		_others.text = "Welds (dots): %d yellow, %d red\nHull, see-through: %d yellow, %d red" % [n.welds[1], n.welds[2], n.hull[1], n.hull[2]]
	else:
		for l in _counts:
			l.text = ""
		_others.text = ""
		_scale_text.text = ""
	_facts.visible = test != null and part != null
	_title.visible = _facts.visible
	if _facts.visible:
		_show_beam(test, part, case, b.pointed != null)
	reset_size.call_deferred() # boxes grow by themselves, but do not shrink


func _show_beam(test: LoadTest, part: Part, case: int, pointed: bool) -> void:
	var i := test.parts.find(part)
	var worst := case if case >= 0 else test.part_case[i]
	var load: float = test.loads(case)[i]
	_title.text = ("This beam" if pointed else "Hardest working beam") + ", %.1f m" % maxf(part.size.y, part.size.z)
	_title.add_theme_color_override("font_color", LoadView.COLORS[LoadTest.grade(load)])
	_values[0].text = "%.1f%% of what breaks it" % (load * 100.0)
	_values[1].text = "over +999%" if LoadTest.margin(load) > 9.99 else "%+.0f%%" % (LoadTest.margin(load) * 100.0)
	_values[2].text = test.names[worst]
	for k in Structure.FORCES.size():
		_values[3 + k].text = "%.1f%%" % (test.cases[worst].part_split[i][k] * 100.0)
