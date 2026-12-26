class_name ShipMenu
extends CanvasLayer
## The hangar: saved ships with their pictures and names, to load, rename, replace or delete.

signal closed
signal clicked
signal message(text: String)

const COLUMNS := 3
const CARD := Vector2(272, 226)

var library: ShipLibrary
var _builder: Builder
var _chosen := ""
var _cards := {} # id -> Button
var _pictures := {} # id -> Texture2D
var _drawing := {} # id -> number of its latest picture, so an older one that is late is dropped
var _grid := GridContainer.new()
var _empty := UiLook.label("No saved ships yet.\nPress \"Save as new ship\" to keep the one in the shipyard.", 18, UiLook.DIM)
var _count := UiLook.label("", 16, UiLook.DIM)
var _detail := VBoxContainer.new()
var _picture := TextureRect.new()
var _name := LineEdit.new()
var _facts := GridContainer.new()
var _replace: Button
var _armed: Button # pressed once, waiting for the second press


func _init(builder: Builder, saved := ShipLibrary.new()) -> void:
	_builder = builder
	library = saved
	layer = 9
	visible = false


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(0.01, 0.015, 0.025, 0.72)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var panel := PanelContainer.new()
	panel.theme = UiLook.theme()
	panel.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.96), UiLook.LINE, 1, 22.0))
	add_child(panel)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 16)
	panel.add_child(all)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	all.add_child(top)
	top.add_child(UiLook.label("Ships", 30, Color.WHITE, true))
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(_count)
	top.add_child(_button("Save as new ship", save_new))
	top.add_child(_button("Close  (F9)", close))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	all.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * (CARD.x + 12) + 12, 620)
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	list.add_child(_empty)
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	list.add_child(_grid)

	_detail.custom_minimum_size.x = 440
	_detail.add_theme_constant_override("separation", 12)
	body.add_child(_detail)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _backdrop())
	_show_in(_picture, Vector2(440, 275))
	frame.add_child(_picture)
	_detail.add_child(frame)
	_name.max_length = ShipLibrary.LONGEST_NAME
	_name.add_theme_font_size_override("font_size", 22)
	_name.select_all_on_focus = true
	_name.text_submitted.connect(func(_text: String) -> void: _name.release_focus())
	_name.focus_exited.connect(_keep_name)
	_detail.add_child(_name)
	_facts.columns = 2
	_facts.add_theme_constant_override("h_separation", 24)
	_detail.add_child(_facts)
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_detail.add_child(space)
	var load_it := _button("Load this ship", load_chosen)
	UiLook.make_main(load_it)
	_detail.add_child(load_it)
	_replace = _twice("Replace with the ship in the shipyard", "Press again to replace it", func() -> void: save_over(_chosen))
	_detail.add_child(_replace)
	_detail.add_child(_twice("Delete", "Press again to delete it", _delete_chosen))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH


func _button(text: String, action: Callable) -> Button:
	var b := UiLook.button(text, clicked.emit)
	b.pressed.connect(action)
	return b


## A button that only acts on the second press.
func _twice(text: String, ask: String, action: Callable) -> Button:
	var b := UiLook.button(text, clicked.emit)
	b.set_meta("text", text)
	b.pressed.connect(func() -> void:
		var sure := _armed == b
		_calm()
		if sure:
			action.call()
		else:
			_armed = b
			b.text = ask
			b.add_theme_color_override("font_color", UiLook.WARN)
			b.add_theme_color_override("font_hover_color", UiLook.WARN))
	return b


func _calm() -> void:
	if _armed:
		_armed.text = _armed.get_meta("text")
		_armed.remove_theme_color_override("font_color")
		_armed.remove_theme_color_override("font_hover_color")
	_armed = null


static func _backdrop() -> StyleBoxFlat:
	return UiLook.box(Color(0.10, 0.135, 0.18), Color.TRANSPARENT, 0)


static func _show_in(picture: TextureRect, size: Vector2) -> void:
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.custom_minimum_size = size


func open() -> void:
	visible = true
	_builder.pause(true)
	_chosen = _builder.saved_as if not library.find(_builder.saved_as).is_empty() else (library.ships[0].id if not library.ships.is_empty() else "")
	_refresh()


func close() -> void:
	if not visible:
		return
	_name.release_focus() # keeps a name that is still being typed
	_calm()
	visible = false
	_builder.pause(false)
	closed.emit()


func choose(id: String) -> void:
	_name.release_focus()
	_calm()
	_chosen = id
	_show_chosen()


## F5: saves over the ship it was loaded from, or as a new one, which then asks for a name.
func quick_save() -> void:
	if library.find(_builder.saved_as).is_empty():
		save_new()
	else:
		save_over(_builder.saved_as)


func save_new() -> void:
	var id := _save("")
	if id.is_empty():
		return
	if not visible:
		open()
	choose(id)
	_name.grab_focus()


func save_over(id: String) -> void:
	if not _save(id).is_empty():
		message.emit("Saved %s" % library.find(id).name)


func _save(id: String) -> String:
	if _builder.ship.parts.is_empty():
		message.emit("Place a part first")
		return ""
	id = library.save(_builder.ship.to_blueprint(), id)
	if id.is_empty():
		message.emit("Could not save the ship")
		return ""
	_builder.saved_as = id
	_pictures.erase(id)
	_draw_ship(id)
	if visible:
		_refresh()
	return id


func load_chosen() -> void:
	var data := library.blueprint(_chosen)
	if data.is_empty():
		message.emit("This ship can't be read")
		return
	var id := _chosen
	close()
	_builder.replace_all(data, id)
	message.emit("Loaded %s.  Ctrl+Z brings back the ship you had" % library.find(id).name)


func _delete_chosen() -> void:
	var at := library.ships.find(library.find(_chosen))
	library.remove(_chosen)
	_pictures.erase(_chosen)
	_drawing.erase(_chosen)
	_chosen = library.ships[mini(at, library.ships.size() - 1)].id if not library.ships.is_empty() else ""
	_refresh()


func _keep_name() -> void:
	var ship := library.find(_chosen)
	if ship.is_empty() or _name.text.strip_edges() == ship.name:
		return
	if library.rename(_chosen, _name.text):
		_cards[_chosen].get_node("name").text = ship.name
	_name.text = ship.name


## Takes a new picture and keeps it beside the ship.
func _draw_ship(id: String) -> void:
	var turn: int = _drawing.get(id, 0) + 1
	_drawing[id] = turn
	var image: Image = await Pictures.ship(self, library.blueprint(id))
	if image == null or _drawing.get(id, 0) != turn or library.find(id).is_empty():
		return
	image.save_png(library.picture_path(id))
	image.generate_mipmaps()
	_pictures[id] = ImageTexture.create_from_image(image)
	if _cards.has(id):
		_cards[id].get_node("picture").texture = _pictures[id]
	if id == _chosen:
		_picture.texture = _pictures[id]


func _refresh() -> void:
	for card: Button in _cards.values():
		_grid.remove_child(card)
		card.queue_free()
	_cards.clear()
	for ship in library.ships:
		if not _pictures.has(ship.id):
			var kept := library.picture(ship.id)
			if kept:
				_pictures[ship.id] = kept
			elif not _drawing.has(ship.id):
				_draw_ship(ship.id)
		_cards[ship.id] = _card(ship)
		_grid.add_child(_cards[ship.id])
	var many := library.ships.size()
	_count.text = "" if many == 0 else "1 saved" if many == 1 else "%d saved" % many
	_empty.visible = many == 0
	_show_chosen()


func _card(ship: Dictionary) -> Button:
	var card := Button.new()
	card.toggle_mode = true
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = CARD
	card.pressed.connect(func() -> void:
		clicked.emit()
		choose(ship.id))
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
			choose(ship.id)
			load_chosen())
	var back := Panel.new()
	back.add_theme_stylebox_override("panel", _backdrop())
	back.position = Vector2(8, 8)
	back.size = Vector2(CARD.x - 16, 160)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(back)
	var picture := TextureRect.new()
	picture.name = "picture"
	_show_in(picture, Vector2.ZERO)
	picture.position = back.position
	picture.size = back.size
	picture.texture = _pictures.get(ship.id)
	card.add_child(picture)
	var title := UiLook.label(ship.name, 18, UiLook.TEXT, true)
	title.name = "name"
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.position = Vector2(12, 172)
	title.size = Vector2(CARD.x - 24, 24)
	card.add_child(title)
	var more := UiLook.label("%s   %d parts" % [_date(ship.saved), ship.parts], 15, UiLook.DIM)
	more.position = Vector2(12, 197)
	card.add_child(more)
	return card


func _show_chosen() -> void:
	for id: String in _cards:
		_cards[id].set_pressed_no_signal(id == _chosen)
	var ship := library.find(_chosen)
	# See-through and not hidden, so the panel keeps its size.
	_detail.modulate.a = 0.0 if ship.is_empty() else 1.0
	for node: Control in _detail.find_children("*", "Button", true, false):
		(node as Button).disabled = ship.is_empty()
	_name.editable = not ship.is_empty()
	for node in _facts.get_children():
		node.queue_free()
	if ship.is_empty():
		_name.text = ""
		return
	_picture.texture = _pictures.get(_chosen)
	_name.text = ship.name
	for row: Array in [["Saved", _date(ship.saved)], ["Parts", str(ship.parts)], ["Mass", "%.0f" % ship.mass], ["Welds", "%.0f m" % ship.welds]]:
		_facts.add_child(UiLook.label(row[0], 17, UiLook.DIM))
		_facts.add_child(UiLook.label(row[1], 17))
	_replace.disabled = _builder.ship.parts.is_empty()


static func _date(unix: int) -> String:
	const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var d := Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system().bias) * 60)
	return "%d %s %d, %02d:%02d" % [d.day, MONTHS[d.month - 1], d.year, d.hour, d.minute]
