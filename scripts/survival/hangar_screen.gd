class_name HangarScreen
extends SurvivalScreen
## The desk in the hangar: pick a design, see what it takes, pay for it in one of three ways.

const WAYS := [
	["buy", "Buy", "Pay cash for everything."],
	["craft", "Craft", "Your ready pieces first, then components, then raw ore, which takes the most."],
	["mine", "Use my parts", "Use the ship pieces you have and buy the rest."]]
const WIDTHS: Array[float] = [150.0, 55.0, 75.0, 80.0, 330.0]

var library: ShipLibrary
var designs: Array[Dictionary] = [] # {"name", "ship" or "id" or "starter"}
var at := 0
var way := "buy"
var _model: Ship
var _data: Array = []
var _offers := {}
var _name := UiLook.label("", 26, Color.WHITE, true)
var _facts := UiLook.label("", 16, UiLook.DIM)
var _rows := VBoxContainer.new()
var _sums := VBoxContainer.new()
var _money := UiLook.label("", 22, Color.WHITE, true)
var _cards := {} # way -> {"card", "body"}
var _go: Button
var _parts: Button # sends the whole list to the refinery and the crafting table
var _parts_note := UiLook.label("", 16)
var _bill: Array[Dictionary] = []
var _look := 0.0
var _sent := "" # the design whose parts were ordered last
var _stock := ""
var _why := UiLook.label("", 17, UiLook.WARN)


func _init(of_game: Survival, saved: ShipLibrary) -> void:
	super(of_game)
	library = saved


func _build() -> void:
	var top := row(8)
	top.add_child(button("<", _turn.bind(-1)))
	var middle := VBoxContainer.new()
	middle.custom_minimum_size.x = 330
	middle.add_theme_constant_override("separation", 0)
	for l: Label in [_name, _facts]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		middle.add_child(l)
	top.add_child(middle)
	top.add_child(button(">", _turn.bind(1)))
	top.add_child(button("Edit design", func() -> void: game.edit_design.emit(_data)))
	top.add_child(button("New design", func() -> void: game.edit_design.emit([])))
	top.add_child(space())
	_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_money)
	top.add_child(button("Close  (F)", close))
	_body.add_child(top)
	var body := row(24)
	_body.add_child(body)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	left.add_child(_line(["Part", "Needs", "You have", "Cash", "Components"], [UiLook.DIM, UiLook.DIM, UiLook.DIM, UiLook.DIM, UiLook.DIM], 16))
	left.add_child(line())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(760, 430)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 5)
	scroll.add_child(_rows)
	left.add_child(scroll)
	left.add_child(line())
	left.add_child(_sums)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	right.add_child(UiLook.label("Three ways to pay", 19, UiLook.ACCENT, true))
	for w: Array in WAYS:
		var card := Button.new()
		card.toggle_mode = true
		card.focus_mode = Control.FOCUS_NONE
		card.custom_minimum_size.x = 430
		card.pressed.connect(func() -> void:
			click()
			way = w[0]
			_show_ways())
		var inside := VBoxContainer.new()
		inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_theme_constant_override("separation", 2)
		card.add_child(inside)
		inside.add_child(UiLook.label(w[1], 21, Color.WHITE, true))
		var about := UiLook.label(w[2], 15, UiLook.DIM)
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		about.custom_minimum_size.x = 400
		inside.add_child(about)
		var price := UiLook.label("", 23, Color.WHITE, true)
		var more := UiLook.label("", 16)
		more.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var note := UiLook.label("", 16)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		more.custom_minimum_size.x = 400
		note.custom_minimum_size.x = 400
		inside.minimum_size_changed.connect(func() -> void: card.custom_minimum_size.y = maxf(inside.get_combined_minimum_size().y + 24.0, 118.0))
		for l: Label in [price, more, note]:
			inside.add_child(l)
		_cards[w[0]] = {"card": card, "price": price, "more": more, "note": note}
		right.add_child(card)
	_parts = button("Refine and craft the parts", _make_parts)
	_parts.custom_minimum_size.y = 42
	right.add_child(_parts)
	_parts_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_parts_note.custom_minimum_size.x = 430
	right.add_child(_parts_note)
	_go = button("Build it", _order)
	UiLook.make_main(_go)
	_go.custom_minimum_size.y = 50
	right.add_child(_go)
	_why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_why.custom_minimum_size.x = 430
	right.add_child(_why)


static func _line(texts: Array, colors: Array, size := 18) -> HBoxContainer:
	var r := row()
	for i in texts.size():
		var c := cell(texts[i], WIDTHS[i], colors[i], i > 0, size if i < 4 else 15)
		if i == 4:
			c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.add_child(c)
	return r


func open() -> void:
	_list()
	super()


## The design from the shipyard first, then the ships it comes with, then the saved ones.
func _list() -> void:
	var before: String = designs[at].name if at < designs.size() else ""
	designs.clear()
	var hurt := game.to_mend()
	if hurt: # what stands here broken comes first
		designs.append({"name": "Repair %s" % hurt.get_meta("name", "your ship"), "mend": hurt, "ship": hurt.plan.data})
	if game.design.get("ship") is Array and not game.design.ship.is_empty():
		designs.append({"name": game.design.get("name", "Your design"), "ship": game.design.ship})
	for i: int in [2, 0, 1]:
		designs.append({"name": Starters.NAMES[i], "starter": i})
	for s in library.ships:
		designs.append({"name": s.name, "id": s.id})
	at = 0
	for i in designs.size() if hurt == null else 0:
		if designs[i].name == before:
			at = i


func show_design(name: String) -> void:
	for i in designs.size():
		if designs[i].name == name:
			at = i
			break
	refresh()


func _turn(by: int) -> void:
	at = posmod(at + by, designs.size())
	refresh()


func refresh() -> void:
	if designs[at].has("mend") and not is_instance_valid(designs[at].mend):
		_list()
	var d := designs[at]
	_data = d.ship if d.has("ship") else library.blueprint(d.id) if d.has("id") else Starters.blueprint(d.starter)
	if _model:
		_model.free()
	_model = Ship.new()
	_model.load_blueprint(_data)
	var bill := d.mend.plan.shopping(d.mend) as Array[Dictionary] if d.has("mend") else Market.bill(_model)
	_offers = game.offers(bill)
	_bill = bill
	_stock = _stock_now()
	var box := Printer.box_of(_model)
	_name.text = d.name
	_facts.text = "%d of %d      %d parts, %.0f × %.0f × %.0f m" % [at + 1, designs.size(), _model.parts.size(), box.size.x, box.size.y, box.size.z]
	if d.has("mend"):
		var needs: Array[Dictionary] = d.mend.plan.needs(d.mend)
		var gone := needs.filter(func(n: Dictionary) -> bool: return n.get("share", 0.0) >= 1.0).size()
		_facts.text = "%d missing, %d damaged, by its blueprint" % [gone, needs.size() - gone]
	_go.text = "Repair it" if d.has("mend") else "Build it"
	clear(_rows)
	for r in bill:
		var device := Market.DEVICES.has(r.type)
		var have := game.have(Market.item(r.type)) if device else 0
		_rows.add_child(_line([r.name, str(r.needs), str(have) if device else "–", Market.cash(r.cash), _made_of(r)],
			[UiLook.TEXT, UiLook.TEXT, UiLook.DIM if not device else GOOD if have >= r.needs else UiLook.WARN, UiLook.TEXT, UiLook.TEXT]))
	var sum := Market.total(bill)
	clear(_sums)
	var pieces := 0
	for r in bill:
		for name: String in r.make:
			pieces += ceili(r.make[name] - 0.001)
	_sums.add_child(_line(["Whole repair" if d.has("mend") else "Whole ship", "", "", Market.cash(sum), "%s components" % Market.number(pieces)], [Color.WHITE, UiLook.TEXT, UiLook.TEXT, Color.WHITE, Color.WHITE]))
	_money.text = "Money %s     " % Market.cash(game.money)
	if d.name == _sent and _offers.craft.can and _offers.craft.ore.is_empty(): # its parts are ready
		way = "craft"
		_sent = ""
	if not _offers[way].can:
		for w: Array in WAYS:
			if _offers[w[0]].can:
				way = w[0]
				break
	_show_ways()
	_show_parts()
	fit()


static func _made_of(r: Dictionary) -> String:
	var out: Array[String] = []
	for name: String in r.make:
		out.append("%s× %s" % [Market.number(ceili(r.make[name] - 0.001)), Items.title(Market.component(name)).to_lower()])
	for id: String in r.plain:
		out.append("%s kg %s" % [Market.number(ceili(r.plain[id])), Items.title(id).to_lower()])
	return ", ".join(out)


func _show_ways() -> void:
	for w: Array in WAYS:
		var offer: Dictionary = _offers[w[0]]
		var card: Dictionary = _cards[w[0]]
		card.card.set_pressed_no_signal(w[0] == way)
		card.price.text = Market.cash(offer.cash) if w[0] != "craft" else ""
		card.price.visible = w[0] != "craft"
		card.more.text = ""
		if w[0] == "craft":
			var pieces := 0
			var loose := 0
			for id: String in offer.parts:
				if Items.DEFS[id].has("comp"):
					loose += offer.parts[id]
				else:
					pieces += offer.parts[id]
			var uses: Array[String] = []
			if pieces:
				uses.append("%d ready pieces" % pieces)
			if loose:
				uses.append("%s components" % Market.number(loose))
			for id: String in offer.ore:
				uses.append("%s %s of %s kg" % [Items.title(id).trim_suffix(" ore"), Market.number(game.have(id)), Market.number(offer.ore[id])])
			card.more.text = ",  ".join(uses)
		elif w[0] == "mine":
			card.more.text = ", ".join(offer.parts.keys().map(func(id: String) -> String: return "%d %s" % [offer.parts[id], Items.title(id).to_lower()]))
		card.more.visible = card.more.text != ""
		card.note.text = ("Not enough ore" if w[0] == "craft" else offer.short) if not offer.can else "Money after %s" % Market.cash(game.money - offer.cash) if offer.cash > 0 else "You have everything"
		card.note.add_theme_color_override("font_color", UiLook.TEXT if offer.can else UiLook.WARN)
	var mended: Variant = designs[at].get("mend")
	var why := game.mend_trouble(mended) if mended else Printer.objection(_model)
	if why.is_empty() and not mended:
		why = game.hangar_busy()
	_why.text = why
	_go.disabled = not why.is_empty() or not _offers[way].can


## The button for the refinery and the crafting table, and what it would take or how far they are.
func _show_parts() -> void:
	var works := game.works()
	_parts.visible = works != null and not game.creative
	_parts_note.visible = _parts.visible
	if not _parts.visible:
		return
	var plan := game.parts_plan(_bill)
	var done: bool = plan.craft.is_empty() and plan.refine.is_empty()
	_parts.disabled = done or not plan.short.is_empty()
	var short: bool = not plan.short.is_empty()
	if short:
		_parts_note.text = "Missing " + ", ".join(plan.short.keys().map(func(id: String) -> String: return WorksScreen._some(id, plan.short[id])))
	elif not done:
		var kg: int = plan.ore.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0)
		_parts_note.text = "Takes %s kg of ore and about %s. Then choose Craft and build it" % [Market.number(kg), WorksScreen.clock(plan.time)]
	elif works.full("refinery") or works.full("crafter"):
		_parts_note.text = "The tray is full. Take something out of it at the refinery"
		short = true
	elif works.busy():
		_parts_note.text = "At work, ready in about %s" % WorksScreen.clock(plan.time)
	else:
		_parts_note.text = "All the parts are ready"
	_parts_note.add_theme_color_override("font_color", UiLook.WARN if short else UiLook.TEXT)


func _make_parts() -> void:
	if game.make_parts(_bill):
		_sent = designs[at].name
	refresh()


func _stock_now() -> String:
	return str(game.works().tray.slots if game.works() else []) + str(game.stores().map(func(s: Inventory) -> Array: return s.slots))


## What is made meanwhile shows up here.
func _process(delta: float) -> void:
	_look -= delta
	if not visible or _look > 0.0 or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_look = 1.0
	if _stock != _stock_now():
		refresh()
	else:
		_show_parts()


func _order() -> void:
	if designs[at].has("mend"):
		if is_instance_valid(designs[at].mend) and game.mend(designs[at].mend, _offers[way]):
			designs.clear()
			close()
		return
	if game.order(designs[at].name, _data, _offers[way]):
		close()


func _exit_tree() -> void:
	if _model:
		_model.free()
		_model = null
