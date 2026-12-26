class_name PaintMenu
extends CanvasLayer
## The menu of the paint gun: colours, finishes, what plates are made of, and how much one shot paints.

signal closed
signal clicked

var _preview := MeshInstance3D.new()
var _view := SubViewport.new()
var _swatches: Array[Button] = []
var _finishes: Array[Button] = []
var _materials: Array[Button] = []
var _bare: Button
var _reach: Array[Button] = []
var _sliders: Array[HSlider] = []
var _name := UiLook.label("", 17, UiLook.DIM)
var _filling := false


func _init() -> void:
	layer = 9
	visible = false


func _ready() -> void:
	var root := Control.new()
	root.theme = UiLook.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			close())
	add_child(root)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.96), UiLook.LINE, 1, 18.0))
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 14)
	panel.add_child(all)
	var top := HBoxContainer.new()
	var heading := UiLook.label("Paint and materials", 22, Color.WHITE, true)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	top.add_child(UiLook.button("Done  (Esc)", close))
	all.add_child(top)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	all.add_child(columns)
	columns.add_child(_left())
	columns.add_child(_right())
	all.add_child(UiLook.label("Ctrl and click on a piece takes its colour or material into the gun", 15, UiLook.DIM))
	Hud._put(root, panel, Control.PRESET_CENTER)
	_refresh()


func _left() -> Control:
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", 8)
	out.add_child(UiLook.label("Colour", 16, UiLook.TEXT, true))
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for c: Color in Coat.COLORS:
		var b := UiLook.button("", _take.bind(c))
		b.custom_minimum_size = Vector2(52, 40)
		_swatches.append(b)
		grid.add_child(b)
	out.add_child(grid)
	for name: String in ["Hue", "Strength", "Brightness"]:
		var row := HBoxContainer.new()
		var title := UiLook.label(name, 16, UiLook.DIM)
		title.custom_minimum_size.x = 90
		row.add_child(title)
		var s := HSlider.new()
		s.max_value = 1.0
		s.step = 0.01
		s.focus_mode = Control.FOCUS_NONE
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(func(_v: float) -> void:
			if not _filling:
				Coat.bare = false
				Coat.material = -1
				Coat.color = Color.from_hsv(_sliders[0].value, _sliders[1].value, _sliders[2].value)
				_refresh(false))
		_sliders.append(s)
		row.add_child(s)
		out.add_child(row)
	_bare = UiLook.button("No paint, bare metal", func() -> void:
		Coat.bare = true
		Coat.material = -1
		clicked.emit()
		_refresh())
	_bare.toggle_mode = true
	out.add_child(_bare)
	out.add_child(UiLook.label("Plate material  (keeps the paint)", 16, UiLook.TEXT, true))
	var kinds := GridContainer.new()
	kinds.columns = 2
	kinds.add_theme_constant_override("h_separation", 6)
	kinds.add_theme_constant_override("v_separation", 6)
	for i in Coat.MATERIALS.size():
		var b := UiLook.button(Coat.MATERIALS[i], func() -> void:
			Coat.material = i
			clicked.emit()
			_refresh())
		b.toggle_mode = true
		b.custom_minimum_size.x = 168
		_materials.append(b)
		kinds.add_child(b)
	out.add_child(kinds)
	return out


func _right() -> Control:
	var out := VBoxContainer.new()
	out.add_theme_constant_override("separation", 8)
	var frame := SubViewportContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.size = Vector2i(380, 190)
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.transparent_bg = true
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	frame.add_child(_view)
	var part := Part.create("plate", Transform3D(), Vector3(3.0, 0.1, 1.5))
	_preview.mesh = part.mesh()
	_preview.set_instance_shader_parameter("part_size", part.size)
	_preview.rotation = Vector3(PI / 2.0, 0, 0)
	_view.add_child(_preview)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 0, 2.6)
	camera.fov = 36.0
	_view.add_child(camera)
	for l: Array in [[Vector3(-0.6, -0.5, 0), 1.6], [Vector3(0.3, 0.8, 0), 0.5]]:
		var light := DirectionalLight3D.new()
		light.rotation = l[0]
		light.light_energy = l[1]
		_view.add_child(light)
	out.add_child(frame)
	out.add_child(UiLook.label("Finish", 16, UiLook.TEXT, true))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for i in Coat.FINISHES.size():
		var b := UiLook.button(Coat.FINISHES[i], func() -> void:
			Coat.bare = false
			Coat.material = -1
			Coat.finish = i
			clicked.emit()
			_refresh())
		b.toggle_mode = true
		b.custom_minimum_size.x = 187
		_finishes.append(b)
		grid.add_child(b)
	out.add_child(grid)
	out.add_child(UiLook.label("One click changes", 16, UiLook.TEXT, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for whole: bool in [false, true]:
		var b := UiLook.button("The whole ship" if whole else "One piece", func() -> void:
			Coat.whole_ship = whole
			clicked.emit()
			_refresh())
		b.toggle_mode = true
		b.custom_minimum_size.x = 187
		_reach.append(b)
		row.add_child(b)
	out.add_child(row)
	return out


func _take(c: Color) -> void:
	Coat.bare = false
	Coat.material = -1
	Coat.color = c
	clicked.emit()
	_refresh()


func _refresh(sliders := true) -> void:
	var painting := Coat.material < 0
	Coat.show(_preview, [Coat.loaded(), Coat.loaded()] if painting else [], maxi(Coat.material, 0))
	for i in _swatches.size():
		var on: bool = painting and not Coat.bare and Coat.COLORS[i].is_equal_approx(Coat.color)
		for state: String in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(state, UiLook.box(Coat.COLORS[i], UiLook.ACCENT if on else Color(1, 1, 1, 0.6 if state == "hover" else 0.18), 3 if on else 1))
	for i in _finishes.size():
		_finishes[i].set_pressed_no_signal(painting and not Coat.bare and Coat.finish == i)
	for i in _materials.size():
		_materials[i].set_pressed_no_signal(Coat.material == i)
	_bare.set_pressed_no_signal(painting and Coat.bare)
	for i in 2:
		_reach[i].set_pressed_no_signal(Coat.whole_ship == (i == 1))
	if sliders:
		_filling = true
		_sliders[0].value = Coat.color.h
		_sliders[1].value = Coat.color.s
		_sliders[2].value = Coat.color.v
		_filling = false


func open() -> void:
	visible = true
	_refresh()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if visible:
		visible = false
		clicked.emit()
		closed.emit()
