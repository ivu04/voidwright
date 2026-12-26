class_name InventoryScreen
extends CanvasLayer
## The suit's slots, and beside them the slots of a storage part when one is open.
## Click a stack to take it in hand and click again to lay it down, or drag it.

signal closed
signal asked_parts # its other tab
signal clicked
signal thrown(stack: Dictionary) # let go of outside the panels

const SLOT := Vector2(92, 84)
const COLUMNS := 6

var bag: Inventory
var chest: Part # the open storage part or access port, or null
var stores: Array[Inventory] = [] # what it shows, as one

var _hand := {} # the stack on the pointer
var _from := [] # [inventory, slot] it was taken from
var _ghost := TextureRect.new()
var _ghost_count := UiLook.label("", 15, Color.WHITE, true)
var _root := Control.new()
var _tabs: Control
var _chest_side: Control
var _grids := {} # Inventory -> slots shown
var _chest_grid := GridContainer.new()
var _ship_title: Label
var _ship_room := UiLook.label("", 15, UiLook.DIM)
var _scroll := ScrollContainer.new()
var _store_all: Button
var _store_ore: Button
var _take_ore: Button
var _take_all: Button
var _hint := UiLook.label("", 15, UiLook.DIM)


func _init(suit: Inventory) -> void:
	bag = suit
	layer = 8
	visible = false


func _ready() -> void:
	_root.theme = UiLook.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.gui_input.connect(_outside)
	add_child(_root)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(row)

	var suit := VBoxContainer.new()
	suit.add_theme_constant_override("separation", 8)
	_tabs = UiLook.tabs(["Inventory", "Build parts"], 0, func(_i: int) -> void:
		clicked.emit()
		asked_parts.emit())
	_tabs.add_child(UiLook.button("Close  (I)", close))
	suit.add_child(_tabs)
	var pack := _grid(COLUMNS)
	var quick := _grid(4)
	suit.add_child(pack)
	suit.add_child(UiLook.label("On the number keys", 15, UiLook.DIM))
	suit.add_child(quick)
	suit.add_child(_hint)
	_hint.text = "Drag anything across, or Shift + click it      Right click takes half"
	var shown := []
	for i in bag.slots.size():
		shown.append(_slot(quick if i < Inventory.QUICK else pack, i, bag))
	_grids[bag] = shown
	bag.changed.connect(_refresh)
	row.add_child(_panel(suit))

	var other := VBoxContainer.new()
	other.add_theme_constant_override("separation", 8)
	_ship_title = UiLook.label("Ship", 22, Color.WHITE, true)
	other.add_child(_ship_title)
	_chest_grid.columns = COLUMNS
	for gap: String in ["h_separation", "v_separation"]:
		_chest_grid.add_theme_constant_override(gap, 5)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_child(_chest_grid)
	other.add_child(_scroll)
	other.add_child(_ship_room)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 5)
	_store_all = _mover("Store everything", func(s: Inventory) -> void: send_all(bag, s))
	UiLook.make_main(_store_all)
	_store_ore = _mover("Store ore", func(s: Inventory) -> void: send_ore(bag, s))
	_take_ore = _mover("Take ore", func(s: Inventory) -> void: send_ore(s, bag))
	_take_all = _mover("Take everything", func(s: Inventory) -> void: send_all(s, bag))
	for b: Button in [_store_all, _store_ore, _take_ore, _take_all]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(b)
	other.add_child(buttons)
	_chest_side = _panel(other)
	row.add_child(_chest_side)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BOTH

	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ghost.size = Vector2(80, 50)
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.add_child(_ghost_count)
	_ghost_count.position = Vector2(48, 32)
	_root.add_child(_ghost)


static func _panel(content: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.96), UiLook.LINE, 1, 16.0))
	p.add_child(content)
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return p


static func _grid(columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 5)
	g.add_theme_constant_override("v_separation", 5)
	return g


## A button that does this with every storage that is open.
func _mover(text: String, move: Callable) -> Button:
	return UiLook.button(text, func() -> void:
		clicked.emit()
		for s in stores:
			move.call(s))


## One slot, as [button, picture, amount, name].
func _slot(grid: GridContainer, index: int, where: Inventory) -> Array:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = SLOT if grid.columns == COLUMNS else Vector2((SLOT.x * COLUMNS + 10.0) / 4.0, SLOT.y)
	b.gui_input.connect(func(event: InputEvent) -> void: _on_slot(event, where, index))
	grid.add_child(b)
	var wide := b.custom_minimum_size.x
	var picture := TextureRect.new()
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2(6, 10)
	picture.size = Vector2(wide - 12, 48)
	b.add_child(picture)
	if where == bag and index < Inventory.QUICK:
		var key := UiLook.label(str(index + 1), 14, UiLook.DIM, true)
		key.position = Vector2(7, 2)
		b.add_child(key)
	var amount := UiLook.label("", 14, Color.WHITE, true)
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.position = Vector2(0, 2)
	amount.size = Vector2(wide - 7, 18)
	b.add_child(amount)
	var title := UiLook.label("", 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 60)
	title.size = Vector2(wide, 20)
	b.add_child(title)
	return [b, picture, amount, title]


## Opens the suit, and beside it all the storage that a part gives onto, if there is one.
func open(part: Part = null, open_stores: Array[Inventory] = []) -> void:
	if visible:
		return
	chest = part
	_chest_side.visible = part != null
	stores = open_stores
	if part:
		const ROWS := 6 # more than that scrolls
		_ship_title.text = part.get_meta("title", "Storage") if part.type in ["chest", "crate"] else "Ship"
		var count := 0
		for s in stores:
			var shown := []
			for i in s.slots.size():
				shown.append(_slot(_chest_grid, i, s))
			count += shown.size()
			_grids[s] = shown
			s.changed.connect(_refresh)
		var rows := ceili(float(count) / COLUMNS)
		_scroll.custom_minimum_size = Vector2(SLOT.x * COLUMNS + 5.0 * (COLUMNS - 1) + (12.0 if rows > ROWS else 0.0), mini(rows, ROWS) * (SLOT.y + 5.0) - 5.0)
	_refresh()
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	if not visible:
		return
	_put_back()
	for s in stores:
		s.changed.disconnect(_refresh)
		_grids.erase(s)
	for b in _chest_grid.get_children():
		_chest_grid.remove_child(b)
		b.queue_free()
	stores = []
	chest = null
	visible = false
	closed.emit()


## The other tab is only for someone who is not in a seat.
func allow_parts(on: bool) -> void:
	_tabs.get_child(1).disabled = not on


## What is still in hand goes back where it came from, or anywhere there is room.
func _put_back() -> void:
	if _hand.is_empty():
		return
	var home: Inventory = _from[0]
	var stack := _hand
	_hand = {}
	if home.slots[_from[1]].is_empty() or home.slots[_from[1]].id == stack.id:
		stack = home.put(_from[1], stack)
	if not stack.is_empty():
		var left := home.add(stack.id, stack.count)
		if left > 0:
			thrown.emit({"id": stack.id, "count": left})


static func send_ore(from: Inventory, to: Inventory) -> void:
	for i in from.slots.size():
		if not from.slots[i].is_empty() and Items.is_ore(from.slots[i].id):
			from.send(i, to)


static func send_all(from: Inventory, to: Inventory) -> void:
	for i in from.slots.size():
		if not _stays(from, i):
			from.send(i, to)


## Whether "Store everything" leaves this with you: the tools on the number keys, and the cards
## and upgrades that only work while you carry them. By hand they can go anywhere.
static func _stays(where: Inventory, index: int) -> bool:
	if where.slots.size() != Inventory.SUIT or where.slots[index].is_empty():
		return false
	var id: String = where.slots[index].id
	return (index < Inventory.QUICK and Items.tool(id) != Tools.NONE) or id.begins_with("card_") or id.begins_with("mod_")


func _on_slot(event: InputEvent, where: Inventory, index: int) -> void:
	if not event is InputEventMouseButton:
		return
	if event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_press(where, index, event.shift_pressed, false)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_press(where, index, false, true)
	elif event.button_index == MOUSE_BUTTON_LEFT and not _hand.is_empty():
		# A drag ends over another slot, though the first one hears of it.
		var over := _under_pointer()
		if over.is_empty():
			if not _over_panel():
				_throw()
		elif over != _from:
			_lay(over[0], over[1])


func _press(where: Inventory, index: int, across: bool, half: bool) -> void:
	clicked.emit()
	if not _hand.is_empty():
		_lay(where, index)
	elif across:
		if where != bag:
			where.send(index, bag)
		else:
			for s in stores:
				where.send(index, s)
	elif not where.slots[index].is_empty():
		_from = [where, index]
		var stack: int = where.slots[index].count
		_hand = where.take(index, ceili(stack / 2.0) if half else stack)
	_refresh()


func _lay(where: Inventory, index: int) -> void:
	_hand = where.put(index, _hand)
	_from = [where, index]
	_refresh()


func _throw() -> void:
	var stack := _hand
	_hand = {}
	thrown.emit(stack)
	_refresh()


func _outside(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if _hand.is_empty():
			close()
		else:
			_throw()


## The slot under the pointer as [inventory, index], or an empty list.
func _under_pointer() -> Array:
	var at := _root.get_global_mouse_position()
	for where: Inventory in _grids:
		if where != bag and not _scroll.get_global_rect().has_point(at):
			continue # scrolled out of sight
		for i in _grids[where].size():
			if _grids[where][i][0].get_global_rect().has_point(at):
				return [where, i]
	return []


func _over_panel() -> bool:
	var at := _root.get_global_mouse_position()
	return _root.get_child(0).get_children().any(func(p: Control) -> bool: return p.visible and p.get_global_rect().has_point(at))


func _refresh() -> void:
	for where: Inventory in _grids:
		for i in where.slots.size():
			var s := where.slots[i]
			var shown: Array = _grids[where][i]
			var id: String = s.get("id", "")
			shown[1].texture = Items.pictures.get(id)
			shown[2].text = Items.amount(id, s.count) if id else ""
			shown[3].text = Items.title(id) if id else ""
	_ghost.visible = not _hand.is_empty()
	if _ghost.visible:
		_ghost.texture = Items.pictures.get(_hand.id)
		_ghost_count.text = Items.amount(_hand.id, _hand.count)
	if chest:
		_store_all.disabled = range(bag.slots.size()).all(func(i: int) -> bool: return bag.slots[i].is_empty() or _stays(bag, i))
		_store_ore.disabled = not _has_ore(bag)
		_take_ore.disabled = not stores.any(_has_ore)
		_take_all.disabled = stores.all(func(s: Inventory) -> bool: return s.empty())
		var used := 0
		var all := 0
		for s in stores:
			all += s.slots.size()
			used += s.slots.filter(func(slot: Dictionary) -> bool: return not slot.is_empty()).size()
		_ship_room.text = "%s      %d of %d slots used" % [chest.get_meta("title") if chest.has_meta("title") else "1 crate" if stores.size() == 1 else "%d crates share this space" % stores.size(), used, all]


static func _has_ore(where: Inventory) -> bool:
	return where.slots.any(func(s: Dictionary) -> bool: return not s.is_empty() and Items.is_ore(s.id))


func _process(_delta: float) -> void:
	if _ghost.visible:
		_ghost.position = _root.get_global_mouse_position() - _ghost.size / 2.0
