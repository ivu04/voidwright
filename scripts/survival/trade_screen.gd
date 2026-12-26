class_name TradeScreen
extends SurvivalScreen
## The terminal in the shop: sells ore, components and devices, buys devices.

const WIDTHS := {"name": 170.0, "have": 90.0, "price": 70.0, "slider": 210.0, "many": 80.0, "sum": 90.0}

var buying := false
var amounts := {} # id -> how many are chosen
var _tabs: Array[Button] = []
var _money := UiLook.label("", 22, Color.WHITE, true)
var _where := UiLook.label("", 17, UiLook.DIM)
var _heads: Array[Label] = []
var _rows := VBoxContainer.new()
var _all: Button
var _after := UiLook.label("", 18)
var _go: Button
var _lines := {} # id -> [many, sum] labels


func _build() -> void:
	var top := row(8)
	for text: String in ["Sell", "Buy"]:
		var tab := button(text, _switch.bind(text == "Buy"))
		tab.toggle_mode = true
		tab.custom_minimum_size = Vector2(110, 42)
		_tabs.append(tab)
		top.add_child(tab)
	top.add_child(space())
	_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_money)
	top.add_child(button("Close  (F)", close))
	_body.add_child(top)
	_body.add_child(_where)
	var heads := row()
	var gap := Control.new()
	gap.custom_minimum_size.x = 66
	heads.add_child(gap)
	for h: Array in [["Item", "name"], ["You have", "have"], ["Price", "price"], ["", "slider"], ["", "many"], ["", "sum"]]:
		var l := cell(h[0], WIDTHS[h[1]], UiLook.DIM, h[1] != "name", 16)
		_heads.append(l)
		heads.add_child(l)
	_body.add_child(heads)
	_body.add_child(line())
	_rows.add_theme_constant_override("separation", 4)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(866, 430)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	_body.add_child(scroll)
	_body.add_child(line())
	var foot := row()
	_all = button("Sell ore and finds", _choose_all)
	foot.add_child(_all)
	_after.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_after)
	foot.add_child(space())
	_go = button("", _deal)
	UiLook.make_main(_go)
	_go.custom_minimum_size = Vector2(220, 46)
	foot.add_child(_go)
	_body.add_child(foot)


func _switch(to_buy: bool) -> void:
	buying = to_buy
	amounts.clear()
	refresh()


func open() -> void:
	amounts.clear()
	super()


func _ids() -> Array:
	if buying:
		return Market.DEVICES.keys().map(Market.item)
	return Market.ORE.keys() + (Market.FINDS.keys() + Market.COMPONENTS.keys().map(Market.component) + Market.DEVICES.keys().map(Market.item)).filter(func(id: String) -> bool: return game.have(id) > 0)


func refresh() -> void:
	for i in 2:
		_tabs[i].set_pressed_no_signal((i == 1) == buying)
	var ship := game.tethered()
	if ship == null:
		_where.text = "Your suit and the cargo containers here. To trade from a ship, plug the yellow tether on the landing pad into its access port"
	elif not game.flight.stores_of(game.tether.port, ship).is_empty():
		_where.text = "Your suit, the cargo containers here and the storage of %s, which is on the tether" % ship.get_meta("name", "the ship")
	else:
		_where.text = "Your suit and the cargo containers here. The access port that the tether is in has no pipe to storage"
	if not buying and game.works():
		_where.text += ". Also the tray of the works"
	_heads[4].text = "Buying" if buying else "Selling"
	_heads[5].text = "You pay" if buying else "You get"
	_all.visible = not buying
	clear(_rows)
	_lines.clear()
	for id: String in _ids():
		var r := row()
		var have := game.have(id)
		var price := Market.price(id) if buying else Market.worth(id)
		var most := mini(game.room(id), game.money / maxi(price, 1)) if buying else have
		amounts[id] = mini(amounts.get(id, 0), most)
		r.add_child(picture(id))
		r.add_child(cell(Items.title(id), WIDTHS.name, UiLook.TEXT, false, 19))
		r.add_child(cell(_many(id, have), WIDTHS.have))
		r.add_child(cell(Market.cash(price), WIDTHS.price))
		var slider := HSlider.new()
		slider.custom_minimum_size = Vector2(WIDTHS.slider, 30)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.max_value = maxi(most, 1)
		slider.step = 1
		slider.editable = most > 0
		slider.value = amounts[id]
		slider.value_changed.connect(func(v: float) -> void:
			amounts[id] = int(v)
			_count())
		r.add_child(slider)
		var many := cell("", WIDTHS.many)
		var sum := cell("", WIDTHS.sum, GOOD)
		r.add_child(many)
		r.add_child(sum)
		_lines[id] = [many, sum]
		if most == 0:
			r.modulate.a = 0.45
		_rows.add_child(r)
	_count()


static func _many(id: String, count: int) -> String:
	return "%s kg" % Market.number(count) if Items.is_ore(id) else str(count)


func _total() -> int:
	var sum := 0
	for id: String in _lines:
		sum += amounts.get(id, 0) * (Market.price(id) if buying else Market.worth(id))
	return sum


func _count() -> void:
	for id: String in _lines:
		var count: int = amounts.get(id, 0)
		_lines[id][0].text = _many(id, count)
		_lines[id][1].text = Market.cash(count * (Market.price(id) if buying else Market.worth(id))) if count > 0 else "–"
	var sum := _total()
	_money.text = "Money %s     " % Market.cash(game.money)
	var after := game.money - sum if buying else game.money + sum
	_after.text = "Money after %s" % Market.cash(after)
	_after.add_theme_color_override("font_color", UiLook.WARN if after < 0 else UiLook.TEXT)
	_go.text = "%s for %s" % ["Buy" if buying else "Sell", Market.cash(sum)]
	_go.disabled = sum == 0 or after < 0


## What can only be sold or refined. Components and ship pieces were work to make, so those take a hand.
func _choose_all() -> void:
	for id: String in _lines:
		if Market.ORE.has(id) or Market.FINDS.has(id):
			amounts[id] = game.have(id)
	refresh()


func _deal() -> void:
	var list := {}
	for id: String in _lines:
		if amounts.get(id, 0) > 0:
			list[id] = amounts[id]
	if buying:
		if not game.buy(list):
			game.message.emit("That does not fit in your suit and ships")
			return
	else:
		game.sell(list)
	amounts.clear()
	refresh()
