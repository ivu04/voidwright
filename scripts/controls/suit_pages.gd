class_name SuitPages
extends RefCounted
## What the arm screen shows that has nothing to do with one ship: the row of tabs along its
## top, the page about the person in the suit, and the GPS page with the markers. The page of the
## radio is RadioPage.

const TABS := {"components": "Components", "ship": "Ship info", "player": "Player", "gps": "GPS", "radio": "Radio"}
const WIDE := ArmScreen.SIZE - Vector2(0, ArmScreen.TOP) # these pages have the whole width
const EVERY := 0.25 # seconds between looks at things


class TopBar extends Control:
	signal chose(tab: String)
	signal closing

	var tabs := {} # name -> Button

	func _init(usable: Array) -> void:
		theme = UiLook.theme()
		size = Vector2(ArmScreen.SIZE.x, ArmScreen.TOP)
		var back := ColorRect.new()
		back.color = ArmPages.GLASS
		back.size = size
		add_child(back)
		var x := 8.0
		for tab: String in TABS:
			var b := UiLook.button(TABS[tab], func() -> void: chose.emit(tab))
			b.toggle_mode = true
			b.disabled = not tab in usable
			b.position = Vector2(x, 6)
			b.size = Vector2(168, 38)
			b.add_theme_font_size_override("font_size", 19)
			add_child(b)
			tabs[tab] = b
			x += 174.0
		var close := UiLook.button("Close  Esc", func() -> void: closing.emit())
		close.position = Vector2(size.x - 124.0, 6)
		close.size = Vector2(116, 38)
		add_child(close)
		var line := ColorRect.new()
		line.color = UiLook.LINE
		line.position = Vector2(0, size.y - 1.5)
		line.size = Vector2(size.x, 1.5)
		add_child(line)

	func show_tab(tab: String) -> void:
		for name: String in tabs:
			tabs[name].set_pressed_no_signal(name == tab)


## A page as wide as the screen.
class WidePage extends ArmPages.Page:
	var flight: Flight
	var _wait := 0.0

	func _init(of: Flight) -> void:
		super(null, null, true)
		flight = of
		size = WIDE
		var back := ColorRect.new()
		back.color = ArmPages.GLASS
		put(back, 0, 0, size.x, size.y)

	func panel(x: float, y: float, w: float, h: float) -> void:
		var frame := Panel.new()
		frame.add_theme_stylebox_override("panel", UiLook.box(ArmPages.SLOT, UiLook.LINE))
		put(frame, x, y, w, h)

	func grid(x: float, y: float, w: float) -> GridContainer:
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 18)
		g.add_theme_constant_override("v_separation", 7)
		return put(g, x, y, w, 10)

	func _ready() -> void:
		show_values()

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait <= 0.0:
			_wait = EVERY
			show_values()


## Who is in the suit: where you are and how fast, your suit, your money, and what you carry.
class PlayerPage extends WidePage:
	const SLOT := 72.0
	const ACROSS := 8

	var _rows: GridContainer
	var _money: GridContainer
	var _modules := VBoxContainer.new()
	var _boots: Button
	var _dampers: Button
	var _jetpack: Button
	var _slots := [] # [picture, amount], one for each slot of the suit
	var _full: Label
	var _fitted: Variant = null

	func _init(of: Flight) -> void:
		super(of)
		panel(12, 12, 520, 557)
		text("You", 30, 20, 24, UiLook.TEXT, true)
		_rows = grid(30, 60, 484)
		_boots = choice("", 30, 210, 184, 40, func() -> void:
			flight.astronaut.boots = not flight.astronaut.boots
			show_values())
		_boots.toggle_mode = true
		_jetpack = choice("", 220, 210, 144, 40, func() -> void:
			flight.astronaut.jetpack = not flight.astronaut.jetpack
			show_values())
		_jetpack.toggle_mode = true
		_dampers = choice("", 370, 210, 144, 40, func() -> void:
			flight.astronaut.dampers = not flight.astronaut.dampers
			show_values())
		_dampers.toggle_mode = true
		text("Modules in the suit", 30, 276, 19, UiLook.TEXT, true)
		_modules.add_theme_constant_override("separation", 2)
		put(_modules, 30, 306, 484, 84)
		_money = grid(30, 412, 484)
		panel(544, 12, 644, 557)
		text("What you carry", 562, 20, 24, UiLook.TEXT, true)
		_full = text("", 562, 28, 17, UiLook.DIM)
		_full.size.x = 608
		_full.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		text("On the number keys", 562, 60, 16, UiLook.DIM)
		text("In the suit", 562, 186, 16, UiLook.DIM)
		for i in Inventory.SUIT:
			var row := (i - Inventory.QUICK) / ACROSS
			var y := 86.0 if i < Inventory.QUICK else 212.0 + row * (SLOT + 5.0)
			var x := 562.0 + (i % ACROSS) * (SLOT + 5.0)
			var frame := Panel.new()
			frame.add_theme_stylebox_override("panel", UiLook.box(UiLook.SLOT, UiLook.LINE))
			put(frame, x, y, SLOT, SLOT)
			var picture := TextureRect.new()
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			put(picture, x + 6, y + 6, SLOT - 12, SLOT - 12)
			var amount := text("", x, y + SLOT - 23, 15, UiLook.TEXT, true)
			amount.size.x = SLOT - 6
			amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_slots.append([picture, amount])
		text("I opens the suit, to move things around or drop them.", 562, 534, 16, UiLook.DIM)

	func show_values() -> void:
		var a := flight.astronaut
		var pull := a.weight.length()
		ShipPages.GeneralPage._show(_rows, [
			["Where", where()],
			["Speed", "%.1f m/s" % (a.velocity.length() if a.ship == null else a.relative_speed)],
			["Gravity", "%.2f m/s²" % pull if pull > 0.005 else "none"],
			["Suit jets", "%d%% of their usual strength" % roundi(a.boost * 100.0) if a.boost != 1.0 and a.jetpack else "ready" if a.jetpack else "off"]], 21)
		_boots.text = "Magnetic boots  %s" % ("on" if a.boots else "off")
		_boots.set_pressed_no_signal(a.boots)
		_jetpack.text = "Jetpack  %s" % ("on" if a.jetpack else "off")
		_jetpack.set_pressed_no_signal(a.jetpack)
		_dampers.text = "Dampers  %s" % ("on" if a.dampers else "off")
		_dampers.set_pressed_no_signal(a.dampers)
		var used := 0
		var ore := 0
		for i in _slots.size():
			var s: Dictionary = flight.bag.slots[i]
			_slots[i][0].texture = Items.pictures.get(s.get("id", ""))
			_slots[i][1].text = "" if s.is_empty() else Items.amount(s.id, s.count)
			if not s.is_empty():
				used += 1
				ore += s.count if Items.is_ore(s.id) else 0
		_full.text = "%d of %d slots%s" % [used, _slots.size(), ", %s kg of ore" % Market.number(ore) if ore else ""]
		var game := flight.survival
		var fitted := Items.DEFS.keys().filter(func(id: String) -> bool: return Items.DEFS[id].has("about") and flight.bag.count(id) > 0)
		if fitted != _fitted:
			_fitted = fitted
			for old in _modules.get_children():
				_modules.remove_child(old)
				old.queue_free()
			for id: String in fitted:
				var l := UiLook.label("%s: %s" % [Items.title(id), Items.DEFS[id].about], 16, ShipPages.GOOD)
				l.clip_text = true
				_modules.add_child(l)
			if fitted.is_empty():
				_modules.add_child(UiLook.label("None. They turn up in the storage rooms of other stations." if game else "None", 16, UiLook.DIM))
		if game == null:
			return
		var here := a.global_position
		var near: Station = game.stations().reduce(func(x: Station, y: Station) -> Station:
			return x if x.world_center().distance_squared_to(here) <= y.world_center().distance_squared_to(here) else y)
		ShipPages.GeneralPage._show(_money, [
			["Money", "No limit" if game.creative else Market.cash(game.money)],
			["Your ships", str(game.my_ships().size())],
			["Nearest station", "%s, %s" % [near.get_meta("name", "Home station"), Markers.distance(near.world_center().distance_to(here))]]], 21)

	func where() -> String:
		var a := flight.astronaut
		if a.seated():
			return "In the seat of %s" % _called(a.seat_ship)
		if a.grounded and is_instance_valid(a.ship):
			return "Standing on %s" % _called(a.ship)
		return "Floating"

	static func _called(s: Ship) -> String:
		if s is Station:
			return s.get_meta("name", "the home station")
		if s is BigRock:
			return "Ceres"
		return s.get_meta("name", "a ship" if s.has_type("core") or s.has_type("seat") else "a loose piece")


## All markers in a list, and what can be changed about the chosen one beside it.
class GpsPage extends WidePage:
	var chosen: Variant = null # the name of a known place, or the entry of one of your own

	var _markers: Markers
	var _search := LineEdit.new()
	var _list := VBoxContainer.new()
	var _rows := [] # [key, Button, distance Label, switch Button]
	var _listed := []
	var _name := LineEdit.new()
	var _kind: Label
	var _far: Label
	var _at: Array[LineEdit] = []
	var _colors: Array[Button] = []
	var _shown: Button
	var _delete: Button
	var _note: Label

	func _init(of: Flight) -> void:
		super(of)
		_markers = of.markers
		panel(12, 12, 560, 557)
		_field(_search, 24, 24, 536, "Search")
		_search.text_changed.connect(func(_to: String) -> void: show_values())
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		put(scroll, 24, 72, 536, 436)
		_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_theme_constant_override("separation", 3)
		scroll.add_child(_list)
		var here := choice("New marker here", 24, 518, 264, 40, _new.bind(false))
		UiLook.make_main(here)
		choice("New marker 1 km ahead", 296, 518, 264, 40, _new.bind(true))
		panel(584, 12, 604, 557)
		text("Name", 604, 24, 16, UiLook.DIM)
		_field(_name, 604, 48, 564, "")
		_name.max_length = Markers.LONGEST
		_name.add_theme_font_size_override("font_size", 21)
		_name.text_changed.connect(func(to: String) -> void:
			if chosen is Dictionary and to.strip_edges():
				chosen.name = to.strip_edges()
				show_values())
		_kind = text("", 604, 100, 19, UiLook.TEXT, true)
		_far = text("", 604, 100, 19, UiLook.TEXT, true)
		_far.size.x = 564
		_far.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		text("Metres from the home station" if of.survival else "Metres from where the test started", 604, 144, 16, UiLook.DIM)
		for i in 3:
			text("XYZ"[i], 604 + i * 192, 176, 19, UiLook.DIM, true)
			var field := LineEdit.new()
			_field(field, 624 + i * 192, 168, 160, "")
			field.max_length = 9
			field.text_changed.connect(func(to: String) -> void:
				if chosen is Dictionary and to.is_valid_float() and is_finite(to.to_float()):
					chosen.at[i] = clampf(to.to_float(), -Markers.LIMIT, Markers.LIMIT)
					show_values())
			_at.append(field)
		text("Colour", 604, 230, 16, UiLook.DIM)
		for k in Markers.COLORS.size():
			var c := choice("", 604 + k * 62, 256, 54, 40, func() -> void:
				if chosen is Dictionary:
					chosen.color = Markers.COLORS[k]
				show_values())
			_colors.append(c)
		_shown = choice("", 604, 322, 276, 44, func() -> void: _switch(chosen))
		_shown.toggle_mode = true
		_delete = choice("Delete this marker", 892, 322, 276, 44, func() -> void:
			for i in _markers.own.size():
				if is_same(_markers.own[i], chosen):
					_markers.own.remove_at(i)
					break
			chosen = null
			show_values())
		_note = text("", 604, 388, 16, UiLook.DIM)
		_note.size = Vector2(564, 60)
		_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	func _field(field: LineEdit, x: float, y: float, w: float, hint: String) -> void:
		field.placeholder_text = hint
		field.caret_blink = true
		field.context_menu_enabled = false
		field.text_submitted.connect(func(_to: String) -> void: field.release_focus())
		put(field, x, y, w, 40)

	func _new(ahead: bool) -> void:
		var a := flight.astronaut
		var made: Variant = _markers.add(a.global_position - a.head_basis().z * (1000.0 if ahead else 0.0))
		if made == null:
			return
		chosen = made
		_search.text = ""
		show_values()
		_name.grab_focus()
		_name.select_all()

	static func _key(place: Dictionary) -> Variant:
		return place.mine if place.has("mine") else place.name

	static func _same(a: Variant, b: Variant) -> bool:
		return is_same(a, b) if a is Dictionary or b is Dictionary else a == b

	func _switch(key: Variant) -> void:
		for place in _markers.all():
			if _same(_key(place), key):
				_markers.show_place(place, not place.shown)
		show_values()

	func show_values() -> void:
		var places := _markers.all()
		if not places.any(func(p: Dictionary) -> bool: return _same(_key(p), chosen)):
			chosen = _key(places[0]) if places else null
		var wanted := _search.text.strip_edges()
		var found := places.filter(func(p: Dictionary) -> bool: return wanted.is_empty() or p.name.containsn(wanted))
		var same := found.size() == _listed.size()
		for i in found.size():
			same = same and _same(_listed[i], _key(found[i]))
		if not same:
			_fill(found)
		var here := flight.astronaut.global_position
		for i in found.size():
			var p: Dictionary = found[i]
			var row: Array = _rows[i]
			row[1].text = p.name
			row[1].set_pressed_no_signal(_same(_key(p), chosen))
			row[1].add_theme_color_override("icon_normal_color", p.color)
			for state: String in ["icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
				row[1].add_theme_color_override(state, p.color)
			row[1].modulate.a = 1.0 if p.shown else 0.55
			row[2].text = Markers.distance(here.distance_to(p.at))
			row[3].text = "Shown" if p.shown else "Hidden"
			row[3].set_pressed_no_signal(p.shown)
		for p in places:
			if _same(_key(p), chosen):
				_show_chosen(p, here)

	func _show_chosen(p: Dictionary, here: Vector3) -> void:
		var mine := p.has("mine")
		if not _name.has_focus():
			_name.text = p.name
		_kind.text = p.kind
		_far.text = "%s away" % Markers.distance(here.distance_to(p.at))
		var at: Vector3 = p.mine.at if mine else _markers.home().affine_inverse() * p.at
		for i in 3:
			if not _at[i].has_focus():
				_at[i].text = "%.0f" % at[i]
		for field: LineEdit in [_name] + _at:
			field.editable = mine
			field.focus_mode = Control.FOCUS_ALL if mine else Control.FOCUS_NONE
		for k in _colors.size():
			var color: Color = Markers.COLORS[k]
			var on := color.is_equal_approx(p.color)
			_colors[k].disabled = not mine
			for state: String in ["normal", "hover", "pressed", "disabled"]:
				_colors[k].add_theme_stylebox_override(state, UiLook.box(color if mine else Color(color, 0.25), Color.WHITE if on else UiLook.LINE, 3 if on else 1))
		_shown.text = "Shown on screen" if p.shown else "Not shown on screen"
		_shown.set_pressed_no_signal(p.shown)
		_delete.visible = mine
		_note.text = "Your own markers are saved with the game." if mine and flight.survival else "Your own markers last until you go back to the shipyard." if mine else "This place is always known. You can show or hide it."

	func _fill(found: Array) -> void:
		for old in _list.get_children():
			_list.remove_child(old)
			old.queue_free()
		_rows.clear()
		_listed = found.map(func(p: Dictionary) -> Variant: return _key(p))
		for key: Variant in _listed:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var name := UiLook.button("", func() -> void:
				clicked.emit()
				_let_go_of_text()
				chosen = key
				show_values())
			name.toggle_mode = true
			name.icon = _dot()
			name.alignment = HORIZONTAL_ALIGNMENT_LEFT
			name.clip_text = true
			name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name.custom_minimum_size.y = 40
			row.add_child(name)
			var far := UiLook.label("", 17, UiLook.TEXT, true)
			far.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			far.offset_right = -12
			far.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			far.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name.add_child(far)
			var eye := UiLook.button("", func() -> void:
				clicked.emit()
				_switch(key))
			eye.toggle_mode = true
			eye.custom_minimum_size.x = 84
			row.add_child(eye)
			_list.add_child(row)
			_rows.append([key, name, far, eye])

	func _let_go_of_text() -> void:
		for field: LineEdit in [_name] + _at:
			field.release_focus()

	static var _dots: ImageTexture

	## A small white diamond, tinted for each marker.
	static func _dot() -> Texture2D:
		if _dots == null:
			var image := Image.create_empty(18, 18, false, Image.FORMAT_RGBA8)
			for x in 18:
				for y in 18:
					var edge := absf(x - 8.5) + absf(y - 8.5)
					image.set_pixel(x, y, Color(1, 1, 1, clampf(8.5 - edge, 0.0, 1.0)))
			_dots = ImageTexture.create_from_image(image)
		return _dots
