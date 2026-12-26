class_name Radio
extends RefCounted
## Talking to other ships. With an antenna on your ship you are in contact with everybody within
## RANGE: you know that they are there, never where, and they know the same about you. Without one
## you still hear those who see you, and can answer them.
## Nothing here draws anything. The arm screen has a page for it (RadioPage), and the HUD shows what
## comes in.

signal changed # the log or the contacts
signal heard(entry: Dictionary) # something new came in, see `log`

const RANGE := 2000.0 # metres that an antenna reaches
const LOOSE := 100.0 # further than that before the contact is lost
const EVERY := 0.25 # seconds between looks at who is there
const NEAR := 60.0 # metres from their ship at which somebody in a suit can use its antenna
const AFTER := 25.0 # seconds that a contact without an antenna lasts after they last saw you
const KEEP := 200 # entries in the log
const LONGEST := 160 # letters in a message
const HAIL := Vector2(2.5, 7.0) # seconds until they say something about a new antenna
const ANSWER := Vector2(1.2, 2.6) # and until they answer
const PRESETS := ["Hello.", "Who are you?", "I'm leaving.", "I mean no harm.", "Leave, or I shoot."]
const COLORS := {"red": Color("ff7a6b"), "blue": Color("6fb7ff"), "unknown": Color("d9a5ff"), "me": UiLook.ACCENT, "home": Color("7be0a0")}
const NOTICES := "Home station"
const NAMES := {"escort": "%s escort", "patrol": "%s patrol", "convoy": "%s convoy", "diggers": "%s miners", "battle": "%s fighters", "wreck": "%s salvage crew", "hunters": "Unknown ship"}

var flight: Flight
var mind := RadioMind.new() # decides what the others say
var on_air := false # whether there is an antenna to use right now
var contacts: Array[Dictionary] = [] # {name, color, group}
var log: Array[Dictionary] = [] # {time: seconds of play, from: name, text, color, mine: from you, note: not said by anybody, notice: from the station, see notice()}
var count := 0 # of all entries there ever were

var _soon: Array = [] # [seconds, group, function] of what is about to be said
var _wait := 0.0
var _time := 0.0


func _init(of: Flight) -> void:
	flight = of


func clear() -> void:
	contacts.clear()
	log.clear()
	_soon.clear()
	on_air = false
	changed.emit()


## The ship whose antenna you can use: the one you are in, or your own one beside you.
func station() -> Ship:
	var here := flight.astronaut.global_position
	for ship: Ship in flight.ships():
		if ship.has_meta("npc") or ship is Fixed or not ship.has_type("antenna") or not ship.has_type("core"):
			continue
		if ship == flight.astronaut.seat_ship or here.distance_to(ship.world_center()) < ship.radius() + NEAR:
			return ship
	return null


func step(delta: float) -> void:
	_time += delta
	for one: Array in _soon.duplicate():
		one[0] -= delta
		if one[0] <= 0.0:
			_soon.erase(one)
			if one[1].crew.size() > 0:
				one[2].call()
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		_look()


## Who is in reach by now, and who no longer is.
func _look() -> void:
	var mine := station()
	if on_air != (mine != null):
		on_air = mine != null
		changed.emit()
	var groups := flight.encounters.groups
	for g in groups:
		if g.coming > 0 or g.crew.is_empty():
			continue
		var c := contact(g)
		if mine and _far(g, mine.world_center()) < RANGE + (LOOSE if c else 0.0):
			if c.is_empty():
				_add(g)
				_write({"text": "Radio contact: %s" % contact(g).name, "note": true})
			if not g.has("hailed"): # they notice the antenna as well, but not where it is
				g.hailed = true
				_later(g, HAIL, func() -> void:
					if not g.warned and not g.alert or g.kind == "hunters":
						say(g, "hail"))
		elif c and not (sees_you(g) or g.unseen < AFTER):
			_lose(c)
	for c in contacts.duplicate():
		if c.group.crew.is_empty() or not groups.any(func(g: Dictionary) -> bool: return is_same(g, c.group)):
			_lose(c)


static func sees_you(g: Dictionary) -> bool:
	return g.sure >= Encounters.NOTICE


static func _far(g: Dictionary, from: Vector3) -> float:
	return g.crew.reduce(func(least: float, p: Pilot) -> float: return minf(least, p.at().distance_to(from)), INF)


## The entry of a group in `contacts`, or an empty one.
func contact(g: Dictionary) -> Dictionary:
	for c in contacts:
		if is_same(c.group, g):
			return c
	return {}


func _add(g: Dictionary) -> void:
	var unknown: bool = g.kind == "hunters"
	var plain: String = NAMES[g.kind] if unknown else NAMES[g.kind] % g.side.capitalize()
	var name := plain
	var i := 2
	while contacts.any(func(c: Dictionary) -> bool: return c.name == name):
		name = "%s %d" % [plain, i]
		i += 1
	contacts.append({"name": name, "color": COLORS.unknown if unknown else COLORS[g.side], "group": g})
	changed.emit()


func _lose(c: Dictionary) -> void:
	contacts = contacts.filter(func(o: Dictionary) -> bool: return not is_same(o, c))
	_write({"text": "Contact lost: %s" % c.name, "note": true})


func _later(g: Dictionary, span: Vector2, what: Callable) -> void:
	_soon.append([randf_range(span.x, span.y), g, what])


func _write(entry: Dictionary) -> void:
	entry.merge({"time": _time, "from": "", "color": UiLook.DIM, "mine": false, "note": false, "notice": false})
	log.append(entry)
	if log.size() > KEEP:
		log.pop_front()
	count += 1
	changed.emit()
	if not entry.mine:
		heard.emit(entry)


## An entry of the log as BBCode, for a RichTextLabel.
static func styled(entry: Dictionary) -> String:
	var text: String = entry.text.replace("[", "[lb]")
	if entry.note:
		return "[color=#%s]%s[/color]" % [entry.color.to_html(false), text]
	return "[color=#%s][b]%s[/b][/color]  %s" % [entry.color.to_html(false), entry.from, text]


# --- What the others say ----------------------------------------------------------------

## A group says something about one of the things in RadioMind. You hear it if you are in contact, or
## if they see you. Everything the others say comes through here.
func say(g: Dictionary, about: String) -> void:
	if g.crew.is_empty() or contact(g).is_empty() and not sees_you(g):
		return
	tell(g, mind.line(g.kind, Encounters.armed(g), about))


## The same in their own words.
func tell(g: Dictionary, text: String) -> void:
	if text.is_empty():
		return
	if contact(g).is_empty():
		_add(g)
	var c := contact(g)
	_write({"from": c.name, "color": c.color, "text": text})


## A message from the station on Ceres. It always gets through, and nobody waits for an answer.
func notice(text: String) -> void:
	_write({"from": NOTICES, "color": COLORS.home, "text": text, "notice": true})


# --- What you say ------------------------------------------------------------------------

## Sends a message to one of `contacts`. Returns false if that is not possible.
func send(to: Dictionary, text: String) -> bool:
	text = text.strip_edges().left(LONGEST)
	if text.is_empty() or to.is_empty() or contact(to.group).is_empty():
		return false
	_write({"from": "You to %s" % to.name, "text": text, "color": COLORS.me, "mine": true})
	var g: Dictionary = to.group
	_soon = _soon.filter(func(one: Array) -> bool: return not (is_same(one[1], g) and one.size() > 3)) # one answer to several quick messages
	_later(g, ANSWER, _answer.bind(g, text))
	_soon[-1].append(true)
	return true


func _answer(g: Dictionary, text: String) -> void:
	var reply := mind.reply(g, text)
	var done := flight.encounters.decide(g, reply.do)
	say(g, reply.about if done else reply.get("else", reply.about))
