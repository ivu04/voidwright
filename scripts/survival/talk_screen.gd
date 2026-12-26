class_name TalkScreen
extends SurvivalScreen
## Talking to a visitor of the station: what they say, what they sell and what they would buy.

const HELLO := ["Hello! Nice place you have here.", "Good landing pad. Not everyone keeps theirs this clean.", "Hi. We are only here to trade, we won't be long.", "Is this your station? I like it."]

var person: Visitor
var _name := UiLook.label("", 28, Color.WHITE, true)
var _money := UiLook.label("", 20, Color.WHITE, true)
var _says := UiLook.label("", 20)
var _offers := VBoxContainer.new()


func _build() -> void:
	_body.custom_minimum_size.x = 640
	var top := row(12)
	top.add_child(_name)
	top.add_child(space())
	_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_money)
	_body.add_child(top)
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_says.custom_minimum_size = Vector2(640, 58)
	_body.add_child(_says)
	_body.add_child(line())
	_offers.add_theme_constant_override("separation", 10)
	_body.add_child(_offers)
	_body.add_child(line())
	var foot := row()
	foot.add_child(button("Any news?", func() -> void: _says.text = game.visitors.news()))
	foot.add_child(space())
	foot.add_child(button("Goodbye  (F)", close))
	_body.add_child(foot)


func talk_to(who: Visitor) -> void:
	person = who
	person.talking = true
	_says.text = HELLO.pick_random()
	open()


func close() -> void:
	if is_instance_valid(person):
		person.talking = false
	person = null
	super()


func refresh() -> void:
	if person == null:
		return
	_name.text = "%s of %s" % [person.title, person.get_meta("ship", "")]
	_money.text = "" if game.creative else "Money %s" % Market.cash(game.money)
	clear(_offers)
	_offer(person.goods, true)
	_offer(person.wish, false)


## How much of an offer you can take up now.
func most(offer: Dictionary, buying: bool) -> int:
	if buying:
		return mini(offer.count, mini(game.room(offer.id), offer.count if game.creative else game.money / maxi(offer.price, 1)))
	return mini(offer.count, game.have(offer.id))


func _offer(offer: Dictionary, buying: bool) -> void:
	var r := row()
	r.add_child(picture(offer.id))
	var unit := " kg" if Items.is_ore(offer.id) else ""
	if offer.count <= 0:
		r.add_child(cell("Nothing left to sell" if buying else "Has all they wanted", 440, UiLook.DIM, false, 19))
		_offers.add_child(r)
		return
	var about := "%s %d%s of %s, %s each" % ["Sells" if buying else "Wants", offer.count, unit, Items.title(offer.id).to_lower(), Market.cash(offer.price)]
	r.add_child(cell(about, 340, UiLook.TEXT, false, 19))
	r.add_child(space())
	var count := most(offer, buying)
	var b := button("%s %d for %s" % ["Buy" if buying else "Sell", count, Market.cash(count * offer.price)] if count > 0 else "You can't buy this now" if buying else "You have none", deal.bind(offer, buying))
	b.disabled = count == 0
	r.add_child(b)
	_offers.add_child(r)


func deal(offer: Dictionary, buying: bool) -> void:
	var count := most(offer, buying)
	if count <= 0:
		return
	if buying:
		game.give(offer.id, count)
	else:
		game.take(offer.id, count)
	if not game.creative:
		game.money += count * offer.price * (-1 if buying else 1)
	offer.count -= count
	_says.text = ["Good deal. Thank you!", "Pleasure doing business.", "That helps a lot, thanks."].pick_random()
	game.flight.sound.play_close("cash", -6.0)
	game.save()
	refresh()
