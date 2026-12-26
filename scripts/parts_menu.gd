class_name PartsMenu
extends Control
## Every part and tool of the shipyard, by category. Click one to take it in hand, drag
## it into the bar below, or point at it and press the number of a slot.

signal chosen(id: String)
signal clicked
signal closed
signal asked_inventory # its other tab, outside the shipyard

const CATEGORIES := [
	["Structure", ["beam", "corner", "plate", "triangle", "armor", "glass", "grate"]],
	["Tools", ["select", "welder", "cable", "pipe", "paint"]],
	["Control and power", ["core", "seat", "reactor", "gyro"]],
	["Engines and fuel", ["cold", "thruster", "heavy", "huge", "tank"]],
	["Weapons and mining", ["cannon", "railgun", "laser", "cannon_swivel", "railgun_swivel", "laser_swivel", "drill", "grinder"]],
	["Point defence", ["pdc", "pdc_rail", "targeter"]],
	["Hard points and storage", ["hardpoint", "nozzle_point", "access", "crate", "dock"]],
	["Hinges and buttons", ["barrel", "ram", "point", "button"]],
	["Lights and antenna", ["light_bar", "light_round", "light_square", "beacon", "antenna"]],
	["Ship controls", ["panel", "panel_bend", "screen"]]]
const PER_ROW := 2 # categories side by side
const TILE := Vector2(108, 90)

var _bar: PartBar
var _pictures := {} # id -> TextureRect


func _init(bar: PartBar) -> void:
	_bar = bar
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	var top: Control
	if _bar.field:
		top = UiLook.tabs(["Inventory", "Build parts"], 1, func(_i: int) -> void:
			clicked.emit()
			asked_inventory.emit())
	else:
		top = HBoxContainer.new()
		var heading := UiLook.label("Parts", 22, Color.WHITE, true)
		heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(heading)
	top.add_child(UiLook.button("Close  (I)", func() -> void:
		clicked.emit()
		close()))
	column.add_child(top)
	var groups := CATEGORIES.duplicate()
	var rest := Parts.PALETTE.filter(func(id: String) -> bool:
		return not CATEGORIES.any(func(c: Array) -> bool: return id in c[1]))
	if not rest.is_empty():
		groups.append(["Other", rest])
	var row: HBoxContainer
	for i in groups.size():
		if i % PER_ROW == 0:
			row = HBoxContainer.new()
			row.add_theme_constant_override("separation", 26)
			column.add_child(row)
		row.add_child(_category(groups[i][0], groups[i][1]))
	column.add_child(UiLook.label("Click to use it      Drag it into the bar below, or point at it and press 1 to %d      Drag it out of the bar, or right click it there, to remove it" % (9 if _bar.field else 0), 15, UiLook.DIM))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.96), UiLook.LINE, 1, 16.0))
	panel.add_child(column)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_top -= 75 # clear of the bar
	panel.offset_bottom -= 75


func _category(text: String, ids: Array) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(UiLook.label(text, 16, UiLook.ACCENT, true))
	var tiles := HBoxContainer.new()
	tiles.add_theme_constant_override("separation", 5)
	for id: String in ids:
		if PartBar.exists(id) and not (_bar.field and id == "select"): # that is only for the shipyard
			tiles.add_child(_tile(id))
	box.add_child(tiles)
	return box


func _tile(id: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = TILE
	b.pressed.connect(func() -> void:
		clicked.emit()
		chosen.emit(id)
		close())
	b.mouse_entered.connect(func() -> void: _bar.pointed = id)
	b.mouse_exited.connect(func() -> void:
		if _bar.pointed == id:
			_bar.pointed = "")
	b.set_drag_forwarding(func(_at: Vector2) -> Variant:
		b.set_drag_preview(_bar.ghost(id))
		return {"part": id}, Callable(), Callable())
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(8, 7)
	picture.size = Vector2(TILE.x - 16, 56)
	b.add_child(picture)
	_pictures[id] = picture
	var title := UiLook.label(PartBar.title(id), 15 if PartBar.title(id).length() < 15 else 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 65)
	title.size = Vector2(TILE.x, 22)
	b.add_child(title)
	return b


func open() -> void:
	for id: String in _pictures:
		_pictures[id].texture = _bar.pictures.get(id)
	_bar.pointed = ""
	visible = true


func close() -> void:
	if visible:
		visible = false
		_bar.pointed = ""
		closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.pressed or event.is_echo():
		return
	if event.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
