class_name ShipPages
extends RefCounted
## The arm screen for a whole ship: how the ship is doing at the top, a list of its components
## down the side, and the page of the one that is chosen. For the ship as a whole, see
## GeneralPage; the list then counts what there is of each kind. Hinges and buttons have pages of their own in ArmPages;
## everything else gets an InfoPage.

const ORDER := ["seat", "core", "reactor", "gyro", "tank", "crate", "chest", "access", "dock", "thruster", "heavy", "huge", "cold", "jet", "cannon", "railgun", "laser", "cannon_swivel", "railgun_swivel", "laser_swivel", "drill", "grinder", "pdc", "pdc_rail", "targeter", "antenna", "barrel", "ram", "button", "screen", "light_bar", "light_round", "light_square", "beacon"]
const SIDE := 292.0 # width of the column with the tabs
const OPENS := ["access", "seat", "chest", "crate"] # components one gets to the storage from
const EVERY := 0.25 # seconds between looks at the ship
const HURT := 0.5 # a component in a worse condition than this stands out in the list
const GOOD := Color(0.47, 0.90, 0.60)


## The components of a ship as [part, name], in the order of the tabs.
static func components(ship: Ship) -> Array:
	var out := []
	for type: String in ORDER:
		var some := ship.parts.filter(func(p: Part) -> bool: return p.type == type)
		for i in some.size():
			var name: String = Parts.DEFS[type].name
			if type in PushButton.TYPES and some[i].setup.text:
				name += " " + some[i].setup.text
			elif some.size() > 1:
				name += " %d" % (i + 1)
			out.append([some[i], name])
	return out


## Every part that cables and pipes lead to from this one, by whatever way: {part: true}.
static func connected(ship: Ship, from: Part) -> Dictionary:
	var out := {from: true}
	if not ship.wired:
		for part in ship.parts:
			out[part] = true
		return out
	var known := {} # nets
	var more := true
	while more:
		more = false
		for part in ship.parts:
			var nets := ship._nets.values().map(func(net: Dictionary) -> int: return net.get(part, 0))
			if not out.has(part) and not nets.any(func(n: int) -> bool: return known.has(n)):
				continue
			out[part] = true
			for i in nets.size():
				if not known.has(nets[i]):
					known[nets[i]] = true
					more = true
	if ship.linked(from): # lights and antennas need no cable
		for part in ship.parts:
			if part.type == "antenna" or ShipLight.is_light(part.type):
				out[part] = true
	return out


static func page_for(part: Part, ship: Ship, live: bool) -> ArmPages.Page:
	if part == null:
		return GeneralPage.new(null, ship, live)
	if Hinge.is_half(part.type):
		return ArmPages.HingePage.new(part, ship, live)
	if part.type in PushButton.TYPES:
		return ArmPages.ButtonPage.new(part, ship, live)
	if ShipLight.is_light(part.type):
		return LightPage.new(part, ship, live)
	if part.type == "screen":
		return ArmPages.ScreenPage.new(part, ship, live)
	if part.type in Pdc.TYPES or part.type == "targeter":
		return TargetPage.new(part, ship, live)
	return InfoPage.new(part, ship, live)


## What the page of a component is laid in.
class Frame extends Control:
	signal chose(part: Part) # or null for the whole ship

	var _ship: Ship
	var _origin: Part
	var _live: bool
	var _game: Survival
	var _shown: Part
	var _tabs := {} # part -> Button
	var _search := LineEdit.new()
	var _names := []
	var _list := VBoxContainer.new()
	var _scroll := ScrollContainer.new()
	var _facts := {} # name -> [value, bar]
	var _wait := 0.0

	func _init(ship: Ship, origin: Part, live: bool, game: Survival) -> void:
		_ship = ship
		_origin = origin
		_live = live
		_game = game
		theme = UiLook.theme()
		size = ArmScreen.SIZE - Vector2(0, ArmScreen.TOP)
		mouse_filter = Control.MOUSE_FILTER_PASS
		var back := ColorRect.new()
		back.color = ArmPages.GLASS
		back.size = size
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(back)
		var name := UiLook.label(ship.get_meta("name", "Ship"), 27, Color.WHITE, true)
		name.position = Vector2(16, 14)
		name.size.x = SIDE - 20.0
		name.clip_text = true
		add_child(name)
		var under := UiLook.label("", 16, UiLook.DIM)
		under.position = Vector2(16, 52)
		add_child(under)
		_facts["Components"] = [under, null]
		var x := SIDE + 22.0
		for fact: String in ["Power", "Fuel", "Storage", "Station"] if live and game and game.running else ["Power", "Fuel", "Storage"]:
			var title := UiLook.label(fact, 16, UiLook.DIM)
			title.position = Vector2(x, 18)
			add_child(title)
			var value := UiLook.label("", 20, UiLook.TEXT, true)
			value.position = Vector2(x, 38)
			add_child(value)
			var bar: ColorRect = null
			if fact != "Station":
				for color: Color in [Color("2c3846"), UiLook.ACCENT]:
					bar = ColorRect.new()
					bar.color = color
					bar.position = Vector2(x, 74)
					bar.size = Vector2(190, 6)
					add_child(bar)
			_facts[fact] = [value, bar]
			x += 218.0
		for rule: Rect2 in [Rect2(0, 100, size.x, 1.5), Rect2(SIDE + 4.0, 100, 1.5, size.y)]:
			var line := ColorRect.new()
			line.color = UiLook.LINE
			line.position = rule.position
			line.size = rule.size
			add_child(line)
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_search.placeholder_text = "Search"
		_search.context_menu_enabled = false
		_search.caret_blink = true
		_search.position = Vector2(8, 108)
		_search.size = Vector2(SIDE - 12.0, 36)
		_search.text_changed.connect(func(_to: String) -> void: _look(true))
		_search.text_submitted.connect(func(_to: String) -> void: _search.release_focus())
		add_child(_search)
		_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_list.add_theme_constant_override("separation", 3)
		_scroll.add_child(_list)
		add_child(_scroll)
		_place_list()
		_look()

	func _place_list() -> void:
		_search.visible = _shown != null
		var top := 152.0 if _shown else 110.0
		_scroll.position = Vector2(8, top)
		_scroll.size = Vector2(SIDE - 10.0, size.y - top - 10.0)

	## Marks the tab whose page is open. Without a part it is the page of the whole ship.
	func show_part(part: Part) -> void:
		var other := (part == null) != (_shown == null)
		_shown = part
		if other:
			_place_list()
			_look(true)
		for p: Part in _tabs:
			_tabs[p].set_pressed_no_signal(p == part)
		if _tabs.has(part):
			_scroll.ensure_control_visible.call_deferred(_tabs[part])

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait <= 0.0 and is_instance_valid(_ship) and _ship.parts.has(_origin):
			_wait = EVERY
			_look()

	func _look(again := false) -> void:
		var all := ShipPages.components(_ship)
		var within := ShipPages.connected(_ship, _origin)
		var here := all.filter(func(c: Array) -> bool: return within.has(c[0]))
		var away := all.filter(func(c: Array) -> bool: return not within.has(c[0]))
		if again or [here, away] != _names:
			_names = [here, away]
			_fill(here, away)
		for p: Part in _tabs:
			_tabs[p].add_theme_color_override("font_color", UiLook.WARN if p.hp < HURT * Parts.stat(p.type, "hp") else UiLook.TEXT)
		_facts.Components[0].text = "%d components" % here.size()
		_put("Power", "%d%%" % roundi(_ship.power_ratio * 100.0), _ship.power_ratio)
		_put("Fuel", "not needed" if _ship.fuel_left() < 0.0 else "%d%%" % ceili(_ship.fuel_left() * 100.0), maxf(_ship.fuel_left(), 0.0))
		var room := ShipPages.slots(_ship.parts.filter(func(p: Part) -> bool: return p.store != null))
		_put("Storage", "%d of %d slots" % room if room[1] > 0 else "none", float(room[0]) / maxi(room[1], 1))
		if _facts.has("Station"):
			_put("Station", "on the tether" if _game.tethered() == _ship else "not connected")

	func _put(fact: String, text: String, part := 0.0) -> void:
		_facts[fact][0].text = text
		if _facts[fact][1]:
			_facts[fact][1].size.x = 190.0 * clampf(part, 0.0, 1.0)
			_facts[fact][1].color = UiLook.WARN if part < 0.1 and fact != "Storage" else UiLook.ACCENT

	func _fill(here: Array, away: Array) -> void:
		for old in _list.get_children():
			_list.remove_child(old)
			old.queue_free()
		_tabs.clear()
		if _shown == null:
			_count(here, away)
			return
		var wanted := _search.text.strip_edges()
		if wanted:
			var fits := func(c: Array) -> bool: return c[1].containsn(wanted)
			here = here.filter(fits)
			away = away.filter(fits)
		for c: Array in here:
			_add(c, true)
		if not away.is_empty():
			_list.add_child(UiLook.label("Not connected", 15, UiLook.WARN))
			for c: Array in away:
				_add(c, not _live) # a plan can be set up before it is wired
		if here.is_empty() and away.is_empty():
			_list.add_child(UiLook.label("Nothing by that name", 16, UiLook.DIM))
		show_part(_shown)

	## How many there are of each kind. A click goes to the first one.
	func _count(here: Array, away: Array) -> void:
		for type: String in ORDER:
			var some := (here + away).filter(func(c: Array) -> bool: return c[0].type == type)
			if not some.is_empty():
				var tab := _tab("%s  x%d" % [Parts.DEFS[type].name, some.size()], some[0][0])
				tab.disabled = _live and not here.has(some[0])

	func _add(c: Array, usable: bool) -> void:
		var tab := _tab(c[1], c[0])
		tab.disabled = not usable
		_tabs[c[0]] = tab

	func _tab(title: String, part: Part) -> Button:
		var tab := Button.new()
		tab.text = title
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.clip_text = true
		tab.custom_minimum_size.y = 36
		tab.icon = Items.pictures.get("part_" + part.type)
		tab.expand_icon = true
		tab.add_theme_constant_override("icon_max_width", 26)
		tab.add_theme_font_size_override("font_size", 17)
		tab.pressed.connect(func() -> void:
			tab.set_pressed_no_signal(_shown != null)
			_search.release_focus()
			if part != _shown:
				chose.emit(part))
		_list.add_child(tab)
		return tab


## [slots used, slots] of some storage parts.
static func slots(some: Array) -> Array:
	var used := 0
	var all := 0
	for p: Part in some:
		all += p.store.slots.size()
		used += p.store.slots.filter(func(s: Dictionary) -> bool: return not s.is_empty()).size()
	return [used, all]


## The ship as a whole: its power on the left, everything else on the right.
class GeneralPage extends ArmPages.Page:
	const MOST_USERS := 5

	var _wait := 0.0
	var _numbers := GridContainer.new()
	var _users := GridContainer.new()
	var _table := GridContainer.new()
	var _most: ColorRect
	var _now: ColorRect
	var _note: Label
	var _plan: Label
	var _keep: Button
	var _sure := 0.0 # seconds left for the second press

	func _init(of: Part, on: Ship, live: bool) -> void:
		super(of, on, live)
		head("Ship info")
		for area: Rect2 in [Rect2(10, 90, 436, 326), Rect2(456, 90, 434, 326)]:
			var frame := Panel.new()
			frame.add_theme_stylebox_override("panel", UiLook.box(ArmPages.SLOT, UiLook.LINE))
			put(frame, area.position.x, area.position.y, area.size.x, area.size.y)
		text("Power", 26, 98, 19, UiLook.TEXT, true)
		var bars := []
		for color: Color in [Color("2c3846"), Color(UiLook.ACCENT, 0.35), UiLook.ACCENT]:
			var bar := ColorRect.new()
			bar.color = color
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bars.append(put(bar, 26, 128, 404, 9))
		_most = bars[1]
		_now = bars[2]
		put(_numbers, 26, 146, 404, 110)
		text("What uses it at most", 26, 262, 16, UiLook.DIM)
		put(_users, 26, 284, 404, 126)
		put(_table, 472, 100, 402, 306)
		_note = text("", 14, 443, 16, UiLook.WARN)
		_plan = text("", 14, 421, 17, UiLook.TEXT)
		_keep = choice("", 610, 422, 280, 38, _keep_as_it_is)
		for grid: GridContainer in [_numbers, _users, _table]:
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 18)
			grid.add_theme_constant_override("v_separation", 0 if grid == _users else 2 if grid == _numbers else 4)

	func _ready() -> void:
		show_values()

	func _process(delta: float) -> void:
		_wait -= delta
		_sure -= delta
		if _wait <= 0.0:
			_wait = EVERY
			show_values()

	## The ship's blueprint: what it lacks, and the way to make a changed ship the one to go by.
	func _show_plan() -> void:
		_plan.visible = trying and ship.plan != null
		_keep.visible = false
		if not _plan.visible:
			return
		var needs := ship.plan.needs(ship)
		var here := ship.plan.on(ship)
		_keep.visible = needs.any(func(n: Dictionary) -> bool: return n.has("slot") and not here.has(n.slot))
		_keep.text = "Sure? Press again" if _sure > 0.0 else "Keep the ship as it is now"
		_plan.text = "Blueprint: the ship is whole" if needs.is_empty() else "Blueprint: %d to repair, with the welder or in a hangar" % needs.size()

	func _keep_as_it_is() -> void:
		if _sure > 0.0:
			ship.plan = RepairPlan.of(ship)
			_sure = 0.0
		else:
			_sure = 4.0
		show_values()

	func show_values() -> void:
		if not is_instance_valid(ship) or ship.parts.is_empty():
			return
		_show_plan()
		var p := ship.power()
		var scale := maxf(maxf(p.made, p.most), 1.0)
		_most.size.x = 404.0 * p.most / scale
		_most.color = Color(UiLook.WARN if p.most > p.made else UiLook.ACCENT, 0.35)
		_now.size.x = 404.0 * p.now / scale
		var rows := [["Power made", _whole(p.made)], ["Maximum consumption", _whole(p.most)],
			["Left over at maximum" if p.made >= p.most else "Missing at maximum", _whole(absf(p.made - p.most))]]
		if trying:
			rows.push_front(["Consumption now", _whole(p.now)])
		_show(_numbers, rows, 18)
		var types: Array = p.users.keys()
		types.sort_custom(func(a: String, b: String) -> bool: return p.users[a][1] > p.users[b][1])
		rows = types.slice(0, MOST_USERS).map(func(t: String) -> Array:
			return ["%s  x%d" % [Parts.DEFS[t].name, p.users[t][0]], _whole(p.users[t][1])])
		_show(_users, rows if rows else [["Nothing", ""]], 17)
		_show(_table, _rows(), 18)
		var trouble: PackedStringArray = []
		if p.most > p.made:
			trouble.append("With everything running, the engines only get %d%% of their thrust" % int(ship.power_ratio * 100.0) if p.made > 0.0 else "Nothing gives power")
		var idle := ship.parts.filter(func(a: Part) -> bool: return Parts.stat(a.type, "power") > 0.0 and not ship.linked(a)).size()
		if idle > 0:
			trouble.append("%d source%s of power without a cable to a flight computer" % [idle, "" if idle == 1 else "s"])
		_note.text = ", ".join(trouble)

	func _rows() -> Array:
		var seats := ship.parts.filter(func(p: Part) -> bool: return p.type == "seat")
		var way: Basis = seats[0].xform.basis if seats else Basis()
		var speed_up := func(a: Vector3, b: Vector3) -> String:
			return "%.1f, %.1f m/s²" % [ship.thrust_along(way * a) / ship.mass, ship.thrust_along(way * b) / ship.mass]
		var machines := ship.parts.filter(func(p: Part) -> bool: return not Parts.is_structure(p.type) and Parts.stat(p.type, "hp") > 0.0)
		var health := 0.0
		for p: Part in machines:
			health += clampf(p.hp / Parts.stat(p.type, "hp"), 0.0, 1.0)
		var fuel := ship.propellant()
		var cargo := ship.cargo()
		var out := [
			["Mass", _whole(ship.mass)],
			["Parts, welds", "%d, %d m" % [ship.parts.size(), roundi(ship.weld_length())]],
			["Condition of components", "%d%%" % floori(100.0 * health / machines.size()) if machines else "none"],
			["Propellant", "not needed" if not ship.wired else "%s of %s L" % [_whole(fuel[0]), _whole(fuel[1])] if fuel[1] > 0.0 else "no tank"],
			["Full thrust ahead lasts", _burn_time(way * Vector3.FORWARD, fuel[0])],
			["Storage in use", "%d%% of %d slots" % [roundi(100.0 * cargo[0] / cargo[1]), cargo[1]] if cargo[1] > 0 else "no storage"],
			["Forward, braking", speed_up.call(Vector3.FORWARD, Vector3.BACK)],
			["Left, right", speed_up.call(Vector3.LEFT, Vector3.RIGHT)],
			["Up, down", speed_up.call(Vector3.UP, Vector3.DOWN)],
			["Pitch, yaw, roll", "%.1f, %.1f, %.1f rad/s²" % [ship.turn_along(way * Vector3.RIGHT), ship.turn_along(way * Vector3.UP), ship.turn_along(way * Vector3.BACK)]]]
		if trying:
			out.append(["Load on structure", "%d%%" % int(ship.stress * 100.0)])
		return out

	## How long the tanks last with every engine that pushes this way burning.
	func _burn_time(way: Vector3, litres: float) -> String:
		if not ship.wired:
			return "for ever"
		var burn := 0.0
		for i in ship._thrusters.size():
			if ship._pushes[i].dot(way) > 0.0:
				burn += Parts.stat(ship._thrusters[i].type, "burn")
		if burn <= 0.0:
			return "no thrust"
		var seconds := roundi(litres / burn)
		return "%d min %d s" % [seconds / 60, seconds % 60] if seconds >= 60 else "%d s" % seconds

	static func _whole(amount: float) -> String:
		return Market.number(roundi(amount))

	## Writes rows into a table, and makes new labels only when there are more or fewer.
	static func _show(grid: GridContainer, rows: Array, font: int) -> void:
		if grid.get_child_count() != rows.size() * 2:
			for old in grid.get_children():
				grid.remove_child(old)
				old.queue_free()
			for row: Array in rows:
				var name := UiLook.label("", font, UiLook.DIM)
				name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				grid.add_child(name)
				grid.add_child(UiLook.label("", font, UiLook.TEXT, true))
		for i in rows.size():
			grid.get_child(i * 2).text = rows[i][0]
			grid.get_child(i * 2 + 1).text = rows[i][1]


## A component that only tells how it is doing.
class InfoPage extends ArmPages.Page:
	signal asked_storage

	var origin: Part # where the person is; the storage opens from there
	var game: Survival
	var flight: Flight
	var _live: bool
	var _wait := 0.0
	var _dock := {} # what a connector is set to: its buttons
	var _table := GridContainer.new()
	var _goods := VBoxContainer.new()
	var _side: Label
	var _picture := TextureRect.new()
	var _open: Button
	var _fill: Button
	var _note: Label
	var _was: Variant = null

	func _init(of: Part, on: Ship, live: bool) -> void:
		super(of, on, live)
		_live = live
		head(Parts.DEFS[part.type].name)
		for area: Rect2 in [Rect2(10, 90, 436, 326), Rect2(456, 90, 434, 326)]:
			var frame := Panel.new()
			frame.add_theme_stylebox_override("panel", UiLook.box(ArmPages.SLOT, UiLook.LINE))
			put(frame, area.position.x, area.position.y, area.size.x, area.size.y)
		_table.columns = 2
		_table.add_theme_constant_override("h_separation", 18)
		_table.add_theme_constant_override("v_separation", 9)
		put(_table, 26, 104, 404, 300)
		_side = text("", 472, 98, 19, UiLook.TEXT, true)
		_goods.add_theme_constant_override("separation", 2)
		put(_goods, 472, 130, 402, 220)
		_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		put(_picture, 500, 110, 346, 230)
		_fill = choice("", 472, 366, 196, 40, func() -> void:
			game.refuel()
			show_values())
		_open = choice("Open the storage", 678, 366, 196, 40, func() -> void: asked_storage.emit())
		_note = text("", 14, 430, 17, UiLook.DIM)
		if part.type == "dock":
			for row: Array in [["ore", 26, 196], ["fuel", 234, 196]]:
				_dock[row[0]] = choice("", row[1], 366, row[2], 40, func() -> void:
					part.setup[row[0]] = not part.setup[row[0]]
					edited())
			_dock["drone"] = choice("", 472, 366, 196, 40, func() -> void:
				part.setup.drone = not part.setup.drone
				edited())
			_dock["hold"] = choice("", 575, 366, 196, 40, func() -> void:
				flight.docks.toggle(ship, part)
				show_values())

	func _ready() -> void:
		show_values()

	func _process(delta: float) -> void:
		_wait -= delta
		if _wait <= 0.0:
			_wait = EVERY
			show_values()

	func show_values() -> void:
		if not is_instance_valid(ship) or not ship.parts.has(part):
			return
		var crates := ship.storage_from(part)
		var stored := part.type in OPENS
		var rows := _rows(crates)
		var goods := {}
		if stored:
			for c in crates:
				for s in c.store.slots:
					if not s.is_empty():
						goods[s.id] = goods.get(s.id, 0) + s.count
		if _was != [rows, goods]:
			_was = [rows, goods]
			_write(rows, goods, stored, crates.is_empty())
		_open.visible = _live and stored and not crates.is_empty() and origin != null and origin.type in OPENS and not ship.storage_from(origin).is_empty()
		var want: Array = game.fuel_wanted() if game and game.running and _live and game.tethered() == ship and part.type in ["access", "tank", "seat"] else [0.0, 0]
		_fill.visible = want[1] > 0
		_fill.text = "Fill the tanks, %s" % Market.cash(want[1])
		if not _dock.is_empty():
			_dock.ore.text = "Pass on ore: " + ("yes" if part.setup.ore else "no")
			_dock.fuel.text = "Pass on fuel: " + ("yes" if part.setup.fuel else "no")
			_dock.drone.visible = not _live
			_dock.drone.text = "Comes with a drone: " + ("yes" if part.setup.drone else "no")
			_dock.hold.visible = _live and flight != null and (flight.docks.link_of(part) != null or flight.docks.nearest(ship, part).get("ready", false))
			if _dock.hold.visible:
				_dock.hold.text = "Disconnect" if flight.docks.link_of(part) else "Connect"
		var trouble := _trouble(crates)
		_note.text = trouble
		_note.add_theme_color_override("font_color", UiLook.WARN)

	func _write(rows: Array, goods: Dictionary, stored: bool, none: bool) -> void:
		for box: Node in [_table, _goods]:
			for old in box.get_children():
				box.remove_child(old)
				old.queue_free()
		for r: Array in rows:
			_table.add_child(UiLook.label(r[0], 19, UiLook.DIM))
			_table.add_child(UiLook.label(r[1], 19, UiLook.TEXT, true))
		_picture.visible = not stored
		_picture.texture = Items.pictures.get("part_" + part.type)
		_side.text = "" if not stored else "No storage connected" if none else "In the storage" if not goods.is_empty() else "The storage is empty"
		var ids := goods.keys()
		const MOST := 7
		for id: String in ids.slice(0, MOST):
			var row := HBoxContainer.new()
			var title := UiLook.label(Items.title(id), 18)
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(title)
			row.add_child(UiLook.label(Items.amount(id, goods[id]) if goods[id] > 1 or Items.is_ore(id) else "x1", 18, UiLook.TEXT, true))
			_goods.add_child(row)
		if ids.size() > MOST:
			_goods.add_child(UiLook.label("and %d more" % (ids.size() - MOST), 16, UiLook.DIM))

	func _rows(crates: Array[Part]) -> Array:
		var type := part.type
		var out := [["Condition", "%d%%" % ceili(100.0 * clampf(part.hp / Parts.stat(type, "hp"), 0.0, 1.0))]]
		if ship.wired and "cable" in Parts.TAKES.get(type, []) or (type in Parts.ENGINES and not type in Parts.PIPE_ONLY) or type in Parts.GUNS or type in Pdc.TYPES:
			out.append(["Flight computer", "connected" if ship.has_type("core") and ship.linked(part) else "not connected"])
		if Parts.stat(type, "power") > 0.0:
			out.append(["Gives power", "%d" % roundi(Parts.stat(type, "power"))])
			out.append(["The ship uses", "%d" % roundi(ship.parts.reduce(func(sum: float, p: Part) -> float: return sum + Parts.stat(p.type, "draw"), 0.0))])
		if Parts.stat(type, "draw") > 0.0:
			out.append(["Uses power", "%d" % roundi(Parts.stat(type, "draw"))])
		if Parts.stat(type, "gyro") > 0.0:
			out.append(["Turning force", "%d Nm" % roundi(Parts.stat(type, "gyro"))])
		var room := ShipPages.slots(crates)
		if type in Swivel.TYPES:
			out.append(["Follows the mouse", "up to %d° each way" % roundi(rad_to_deg(Swivel.MOST))])
		match type:
			"thruster", "heavy", "huge", "cold", "jet":
				out.append(["Full thrust", "%d N" % roundi(Parts.stat(type, "thrust"))])
				var i := ship._thrusters.find(part)
				out.append(["Firing at", "%d%%" % roundi(ship.throttles()[i] * 100.0) if i >= 0 else "0%"])
				if ship.wired:
					out.append(["Fuel for it", _litres(ship.tanks_for(part))])
			"antenna":
				out.append(["Reaches", "%d km" % roundi(Radio.RANGE / 1000.0)])
				out.append(["Radio", "on" if ship.has_type("core") else "off"])
				if _live and flight and flight.radio.station() == ship:
					out.append(["Ships in contact", str(flight.radio.contacts.size())])
			"tank":
				out.append(["Fuel", _litres([part])])
				out.append(["Engines on it", str(ship.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES and ship.tanks_for(p).has(part)).size())])
			"dock":
				var l := flight.docks.link_of(part) if _live and flight else null
				out.append(["Connected to", "nothing" if l == null else Docks.title(l.other(ship)) if l.locked else "drawing it in"])
				out.append(["Storage on its pipe", "%d crates" % crates.size() if crates.size() != 1 else "1 crate"])
				out.append(["Tanks on its pipe", _litres(ship.tanks_for(part)) if ship.wired else "not needed"])
				if l and l.locked:
					var gives := ship.mass < l.other(ship).mass
					out.append(["Ore", "goes to the other ship" if gives else "comes to this ship"])
					out.append(["Fuel", "comes to this ship" if gives else "goes to the other ship"])
			"crate", "chest", "access", "seat", "drill", "grinder":
				out.append(["Storage", "%d crates" % crates.size() if crates.size() != 1 else "1 crate"])
				if room[1] > 0:
					out.append(["Slots in use", "%d of %d" % room])
		if type in ["access", "seat"] and ship.wired:
			out.append(["Fuel in reach", _litres(ship.tanks_for(part))])
		if game and game.running and _live and Tether.fits(part):
			out.append(["Station tether", "plugged in" if game.tether.port == part else "not plugged in"])
		return out

	static func _litres(tanks: Array) -> String:
		return "%s of %s L" % [Market.number(roundi(Ship._fuel_in(tanks))), Market.number(roundi(tanks.size() * Parts.stat("tank", "fuel")))] if not tanks.is_empty() else "no tank connected"

	func _trouble(crates: Array[Part]) -> String:
		if part.type == "access" and crates.is_empty() and ship.has_type("crate"):
			return "Lay a pipe from storage to the hard point of this access port"
		if part.type == "antenna" and not ship.has_type("core"):
			return "It needs a flight computer on the ship"
		if part.type == "dock" and ship.wired and crates.is_empty() and ship.tanks_for(part).is_empty():
			return "To pass on ore or fuel, lay a pipe to the hard point under this connector"
		if part.type in Parts.ENGINES and ship.wired and ship.tanks_for(part).is_empty():
			return "It gets no fuel: there is no pipe from here to a tank"
		if part.type in Parts.ENGINES + Parts.GUNS + Pdc.TYPES and not ship.linked(part):
			return "It gets no orders: there is no cable from here to a flight computer"
		return ""
