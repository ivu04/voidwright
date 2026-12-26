class_name ItemBar
extends PanelContainer
## The inventory at the bottom of the screen: a row of slots, each with a picture, a key and a name.

signal chosen(index: int)

const PICTURE := Vector2(88, 55)

var _slots: Array[Button] = []
var _pictures: Array[TextureRect] = []
var _names: Array[Label] = []
var _keys: Array[Label] = []
var _row := HBoxContainer.new()
var _current := -1


func _init() -> void:
	add_theme_stylebox_override("panel", UiLook.box(UiLook.PANEL, UiLook.LINE, 1, 7.0))
	_row.add_theme_constant_override("separation", 5)
	add_child(_row)


## `items` are [name, key] pairs.
func set_items(items: Array) -> void:
	for i in items.size():
		var slot := Button.new()
		slot.focus_mode = Control.FOCUS_NONE
		slot.toggle_mode = true
		slot.custom_minimum_size = Vector2(100, 88)
		slot.pressed.connect(func() -> void:
			_mark()
			chosen.emit(i))
		_row.add_child(slot)
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.position = Vector2(6, 9)
		picture.size = PICTURE
		slot.add_child(picture)
		var key := UiLook.label(items[i][1], 15, UiLook.DIM, true)
		key.position = Vector2(8, 3)
		slot.add_child(key)
		var title := UiLook.label(items[i][0], 15)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.position = Vector2(0, 63)
		title.size = Vector2(100, 22)
		slot.add_child(title)
		_slots.append(slot)
		_pictures.append(picture)
		_names.append(title)
		_keys.append(key)


func set_pictures(pictures: Array) -> void:
	for i in mini(pictures.size(), _pictures.size()):
		_pictures[i].texture = pictures[i]


func set_item_name(index: int, text: String) -> void:
	_names[index].text = text


## Shows something else in a slot, or nothing.
func set_item(index: int, title: String, picture: Texture2D) -> void:
	_names[index].text = title
	_pictures[index].texture = picture


func slot(index: int) -> Button:
	return _slots[index]


func show_slot(index: int, on: bool) -> void:
	_slots[index].visible = on


func select(index: int) -> void:
	if index != _current:
		_current = index
		_mark()


func _mark() -> void:
	for i in _slots.size():
		var on := i == _current
		_slots[i].set_pressed_no_signal(on)
		_names[i].add_theme_color_override("font_color", UiLook.ACCENT if on else UiLook.TEXT)
		_keys[i].add_theme_color_override("font_color", UiLook.ACCENT if on else UiLook.DIM)
		_pictures[i].modulate = Color.WHITE if on else Color(0.82, 0.84, 0.88)
