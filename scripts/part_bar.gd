class_name PartBar
extends VBoxContainer
## The shipyard's inventory: nine bars of ten slots, one of them on screen. Ctrl and a
## number switches bars, a number takes what is in that slot in hand. Slots are filled
## by dragging parts out of the PartsMenu.

signal chosen(id: String)
signal clicked
signal asked_menu
signal asked_tools(hand: bool) # in the field: the bar with tools, or the bare hand

const BARS := 9
const SLOTS := 10
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]
const TOOLS := {"welder": "Welder", "cable": "Cable", "pipe": "Pipe", "paint": "Paint gun", "select": "Select"}
const START := [
	["beam", "corner", "plate", "triangle", "armor", "glass", "welder", "grate", "paint", "select"],
	["core", "seat", "reactor", "thruster", "cold", "gyro", "tank", "hardpoint", "cable", "pipe"],
	["hardpoint", "drill", "cannon", "railgun", "laser", "crate", "access", "cable", "pipe", "heavy"],
	["barrel", "ram", "point", "button", "cable", "beam", "plate", "welder", "grinder"],
	["hardpoint", "nozzle_point", "cold", "pipe", "heavy", "huge", "dock", "tank", "cable"],
	["hardpoint", "pdc", "pdc_rail", "targeter", "cable", "reactor", "dock", "cannon_swivel", "railgun_swivel", "laser_swivel"],
	["point", "light_bar", "light_round", "light_square", "beacon", "antenna", "button", "cable", "beam"],
	["seat", "panel", "panel_bend", "screen", "button", "cable", "core"]]
const NOW := {"jet": "cold"} # what took the place of a part that is no longer in the list

var file := "user://bars.json"
var bars: Array[Array] = [] # of ids, "" where a slot is empty
var current := 0
var pictures := {} # id -> Texture2D
var pointed := "" # the part under the pointer in the menu: a number puts it in that slot
var field := false # outside the shipyard: bar 1 is the one with tools, and 0 is the hand
var menu_open := false # only looked at in the field
var keys_on := true # no other menu has the keyboard

var _bar := ItemBar.new()
var _tabs: Array[Button] = []
var _in_hand := ""
var _dragged := [] # [bar, slot] that a drag began at


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 4)
	var hint := UiLook.label("Ctrl +", 15, UiLook.TEXT)
	hint.add_theme_constant_override("outline_size", 5)
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	top.add_child(hint)
	for i in BARS:
		var tab := UiLook.button(str(i + 1), func() -> void:
			clicked.emit()
			show_bar(i))
		tab.toggle_mode = true
		tab.custom_minimum_size = Vector2(34, 28)
		if field and i == 0:
			tab.text = "Tools"
		_tabs.append(tab)
		top.add_child(tab)
	var all := UiLook.button("All parts" if field else "All parts  (I)", func() -> void:
		clicked.emit()
		asked_menu.emit())
	all.custom_minimum_size.y = 28
	top.add_child(all)
	add_child(top)
	var empty := []
	for i in SLOTS:
		empty.append(["", str((i + 1) % 10)])
	_bar.set_items(empty)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.chosen.connect(func(i: int) -> void:
		clicked.emit()
		take(i))
	for i in SLOTS:
		var slot := _bar.slot(i)
		slot.set_drag_forwarding(_drag_from.bind(i), func(_at: Vector2, data: Variant) -> bool: return _is_part(data), _drop_on.bind(i))
		slot.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
				put(current, i, "")
				slot.accept_event())
	add_child(_bar)
	load_bars()


static func title(id: String) -> String:
	return "" if id.is_empty() else TOOLS[id] if TOOLS.has(id) else Parts.DEFS[id].name


static func exists(id: Variant) -> bool:
	return id is String and (TOOLS.has(id) or id in Parts.PALETTE)


static func _is_part(data: Variant) -> bool:
	return data is Dictionary and exists(data.get("part"))


func show_bar(index: int) -> void:
	if field and index == 0:
		if not menu_open:
			asked_tools.emit(false)
		return
	current = clampi(index, 0, BARS - 1)
	refresh()
	_save()


## Takes what is in a slot of the bar on screen in hand.
func take(index: int) -> void:
	if field and index == SLOTS - 1:
		if not menu_open:
			asked_tools.emit(true)
		return
	if bars[current][index]:
		chosen.emit(bars[current][index])
	_mark()


func put(bar: int, index: int, id: String) -> void:
	if field and index == SLOTS - 1:
		return
	bars[bar][index] = id
	refresh()
	_save()


## Marks what is in hand, wherever it lies in this bar.
func hold(id: String) -> void:
	if id != _in_hand:
		_in_hand = id
		_mark()


func _mark() -> void:
	_bar.select(-2) # so that it draws anew: a click may have changed the look of a slot
	_bar.select(bars[current].find(_in_hand) if _in_hand else -1)


func refresh() -> void:
	for i in SLOTS:
		var id: String = bars[current][i]
		_bar.set_item(i, title(id), pictures.get(id))
	if field:
		_bar.set_item(SLOTS - 1, "Hand", pictures.get("hand"))
	for i in BARS:
		_tabs[i].set_pressed_no_signal(i == current)
	_mark()


## A picture that follows the pointer during a drag.
func ghost(id: String) -> Control:
	var holder := Control.new()
	var picture := TextureRect.new()
	picture.texture = pictures.get(id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size = ItemBar.PICTURE * 1.15
	picture.position = -picture.size / 2.0
	holder.add_child(picture)
	return holder


func _drag_from(_at: Vector2, index: int) -> Variant:
	var id: String = bars[current][index]
	if id.is_empty():
		return null
	_dragged = [current, index]
	_bar.slot(index).set_drag_preview(ghost(id))
	return {"part": id, "from": _dragged}


## What was in the slot goes to where the new one came from.
func _drop_on(_at: Vector2, data: Variant, index: int) -> void:
	var before: String = bars[current][index]
	if data.has("from"):
		bars[data.from[0]][data.from[1]] = before
	put(current, index, data.part)
	clicked.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and not _dragged.is_empty():
		# Let go of away from the bar, a part leaves it.
		if not get_viewport().gui_is_drag_successful() and not get_global_rect().has_point(get_global_mouse_position()):
			put(_dragged[0], _dragged[1], "")
		_dragged = []


func _unhandled_key_input(event: InputEvent) -> void:
	if not keys_on or not is_visible_in_tree() or not event.pressed or event.is_echo():
		return
	var number := KEYS.find(event.physical_keycode)
	if field and number == 9 and not event.ctrl_pressed:
		if menu_open:
			return
		asked_tools.emit(true)
	elif event.physical_keycode == KEY_I and not field and not event.ctrl_pressed:
		asked_menu.emit()
	elif number >= 0 and event.ctrl_pressed:
		if number < BARS:
			show_bar(number)
	elif number >= 0 and pointed:
		put(current, number, pointed)
		clicked.emit()
	elif number >= 0:
		take(number)
	else:
		return
	get_viewport().set_input_as_handled()


func load_bars() -> void:
	bars.clear()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if FileAccess.file_exists(file) else null
	var from: Array = data.bars if data is Dictionary and data.get("bars") is Array else [[]] + START if field else START
	for b in BARS:
		var row := []
		for i in SLOTS:
			var id: Variant = from[b][i] if b < from.size() and from[b] is Array and i < from[b].size() else ""
			id = NOW.get(id, id)
			row.append(id if exists(id) else "")
		bars.append(row)
	current = clampi(int(data.current), 0, BARS - 1) if data is Dictionary and data.get("current") is float else 0
	if field:
		current = maxi(current, 1)
	refresh()


func _save() -> void:
	var out := FileAccess.open(file, FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify({"current": current, "bars": bars}))
