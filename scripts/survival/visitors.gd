class_name Visitors
extends Node
## Friendly people who come to the home station while you are there: a ship lands on a pad, its crew
## walks to a trade terminal and carries crates, and then they leave. You earn a share of what
## they trade, and can talk and trade with them, see TalkScreen. Nothing of this is saved.

const FIRST := Vector2(25.0, 50.0) # seconds until somebody comes, at random between these
const NEXT := Vector2(70.0, 140.0) # with one landing pad. With more of them, sooner
const MOST := 3 # ships at the same time, and one for each landing pad
const HERE := 350.0 # metres from the station: they only come while you are closer
const GONE := 900.0 # and go without a trace when you are this far away
const LOADING := 4.0 # milliseconds that may go into making a ship in one step
const SPOT := Vector3(8.5, 0, -16.5) # where a ship stands on a pad: on one half, so that yours still fits
const HOVER := 32.0 # metres over the pad, higher than any roof
const FROM := Vector2(190.0, 120.0) # how far out and up they begin
const COMING := 15.0 # seconds from there to over the pad
const DOWN := 10.0 # and from there to the ground
const WAITS := 30.0 # seconds that they wait for a free pad
const SHARE := 0.08 # of a trade is yours
const TRADE := Vector2i(600, 2400) # $ that one is worth
const SHIPS := [["Mole", 2, 3.0], ["Talon", 1, 1.0]] # name, number in Starters, how often
const NAMES := ["Rosa", "Teo", "Ines", "Bruno", "Mika", "Olga", "Dario", "Nadia", "Kofi", "Lena", "Pavel", "Yara", "Sami", "Greta", "Hugo", "Aiko"]
const CRAFT := ["Long Way Round", "Second Breakfast", "Dusty", "Patience", "Loose Change", "Old Faithful", "Copper Penny", "Slow Boat", "Tuesday", "Good Enough"]
const COATS := [Color(0.85, 0.45, 0.12), Color(0.22, 0.45, 0.32), Color(0.78, 0.68, 0.45), Color(0.15, 0.5, 0.52)]
const SUITS := ["orange", "green", "sand", "teal"]
const FOR_SALE := ["ore_nickel", "ore_titanium", "ore_silicon", "ore_salt", "comp_steel", "comp_circuit", "comp_motor", "comp_computer", "comp_cell", "part_cold", "part_gyro", "part_thruster"]
const WISHES := ["ore_ice", "ore_iron", "ore_copper", "ore_silicon", "ore_nickel", "comp_steel", "comp_tube", "comp_wire", "comp_circuit", "comp_motor"]

var game: Survival
var on := true # whether they come by themselves
## The visits: {"ship", "name", "stage": "making", "coming", "down", "here", "up", "leaving", "time": in it, "pad": StationPiece,
## "people", "suit", "height": of the ship's origin when it stands, "wide": half its width, "long": half its length, "count": parts}
var visits: Array[Dictionary] = []

var _wait := 0.0
var _paths: StationPaths
var _look := 0.0


func _init(of_game: Survival) -> void:
	game = of_game


func start() -> void:
	clear()
	game.station.changed_pieces.connect(_new_ways)
	_wait = randf_range(FIRST.x, FIRST.y)


## The world goes away, and all that is in it with it.
func clear() -> void:
	for v in visits:
		if v.stage == "making" and is_instance_valid(v.ship):
			v.ship.free()
	visits.clear()
	_paths = null


func _exit_tree() -> void:
	clear()


func _new_ways() -> void:
	_paths = null
	for person in people():
		person.lose_way()


func paths() -> StationPaths:
	if _paths == null:
		_paths = StationPaths.new(game.station)
	return _paths


func people() -> Array[Visitor]:
	var out: Array[Visitor] = []
	for v in visits:
		out.append_array(v.people)
	return out


func _running() -> bool:
	return game.running and game.flight.active and is_instance_valid(game.station)


func _me() -> Vector3:
	return game.station.to_local(game.flight.astronaut.global_position)


# --- Coming and going -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not _running():
		return
	var far := game.station.world_center().distance_to(game.flight.astronaut.global_position)
	for v: Dictionary in visits.duplicate():
		if far > GONE:
			_forget(v, true)
		else:
			_step(v, delta)
	if on and far < HERE and visits.size() < MOST:
		_wait -= delta
		if _wait <= 0.0:
			_wait = randf_range(NEXT.x, NEXT.y) / clampf(game.station.count_of("pad"), 1, MOST)
			invite()


## Somebody sets out for the station. Returns false if no landing pad is free.
func invite() -> bool:
	var free := game.station.pieces.filter(func(p: StationPiece) -> bool: return p.kind == "pad" and visits.all(func(v: Dictionary) -> bool: return v.pad != p) and _spot_free(p))
	if free.is_empty():
		return false
	var pick: float = randf() * SHIPS.reduce(func(sum: float, s: Array) -> float: return sum + s[2], 0.0)
	var kind: Array = SHIPS[0]
	for s: Array in SHIPS:
		pick -= s[2]
		if pick <= 0.0:
			kind = s
			break
	var used := visits.map(func(v: Dictionary) -> String: return v.name)
	var ship := Ship.new()
	var one := randi() % SUITS.size()
	visits.append({"ship": ship, "loading": ship.start_loading(Starters.blueprint(kind[1])), "name": CRAFT.filter(func(n: String) -> bool: return not n in used).pick_random(), "stage": "making", "time": 0.0,
		"pad": free.pick_random(), "people": [] as Array[Visitor], "suit": SUITS[one], "coat": COATS[one], "blocked": 0.0, "at": Vector3.ZERO, "earned": 0})
	return true


## Whether nothing stands where a ship would land.
func _spot_free(pad: StationPiece, but: Ship = null) -> bool:
	var zone := pad.at * AABB(SPOT + Vector3(-6.5, -1.0, -8.5), Vector3(13.0, 11.0, 17.0))
	if zone.has_point(_me()):
		return false
	return game.flight.ships().all(func(s: Ship) -> bool: return s is Fixed or s == but or s.world_center().distance_to(game.station.to_global(zone.get_center())) > s.radius() + 15.0 \
		or not s.parts.any(func(p: Part) -> bool: return zone.has_point(game.station.to_local(s.to_global(p.center())))))


## Whether another ship is close to a place on the way.
func _way_free(ship: Ship, at: Vector3) -> bool:
	var there := game.station.to_global(at)
	return game.flight.ships().all(func(s: Ship) -> bool: return s is Fixed or s == ship or s.world_center().distance_to(there) > s.radius() + ship.radius() + 2.0)


func _go(v: Dictionary, stage: String) -> void:
	v.stage = stage
	v.time = 0.0


func _step(v: Dictionary, delta: float) -> void:
	var ship: Ship = v.ship
	if v.stage == "making":
		if ship.go_on_loading(v.loading, LOADING):
			_set_out(v)
		return
	if not is_instance_valid(ship) or ship.is_queued_for_deletion() or ship.parts.size() < v.count:
		_wrecked(v)
		return
	if game.flight.astronaut.seat_ship == ship:
		game.flight.astronaut.stand()
		game.message.emit("%s is not your ship" % v.name)
	if not v.pad in game.station.pieces: # it was sold under way
		if v.stage in ["coming", "down"]:
			_go(v, "leaving")
	elif v.stage != "leaving":
		v.spot = v.pad.at * SPOT + Vector3(0, v.height, 0)
		v.turn = v.pad.turned()
	var over: Vector3 = v.spot + Vector3(0, HOVER, 0)
	var out: Vector3 = Vector3(v.spot.x - game.station.center_of_mass.x, 0, v.spot.z - game.station.center_of_mass.z).normalized()
	var far := over + out * FROM.x + Vector3(0, FROM.y, 0)
	var stand := Basis(Vector3.UP, deg_to_rad(v.turn))
	var before: Vector3 = v.at
	var goes := true
	match v.stage:
		"coming":
			var t := clampf(v.time / COMING, 0.0, 1.0)
			_put(v, over.lerp(far, pow(1.0 - t, 2.0)), Basis.looking_at(-out).slerp(stand, smoothstep(0.55, 1.0, t)))
			if t >= 1.0:
				goes = _spot_free(v.pad, ship) and _way_free(ship, over.lerp(v.spot, 0.5))
				if goes:
					_go(v, "down")
				else:
					v.blocked += delta
					if v.blocked > WAITS:
						game.flight.radio.notice("%s: no room to land here. Another time." % v.name)
						_go(v, "leaving")
		"down":
			var t := clampf(v.time / DOWN, 0.0, 1.0)
			var next := over.lerp(v.spot, smoothstep(0.0, 1.0, t))
			goes = _way_free(ship, next) and _spot_free(v.pad, ship)
			if goes:
				_put(v, next, stand)
				if t >= 1.0:
					_go(v, "here")
					_get_out(v)
		"here":
			goes = false
			if v.people.is_empty() and v.time > 3.0:
				goes = _way_free(ship, v.spot + Vector3(0, 6, 0))
				if goes:
					_seat(v, v.suit)
					_go(v, "up")
		"up":
			var t := clampf(v.time / DOWN, 0.0, 1.0)
			var next: Vector3 = v.spot.lerp(over, t * t)
			goes = _way_free(ship, next)
			if goes:
				_put(v, next, stand)
				if t >= 1.0:
					_go(v, "leaving")
					v["left"] = v.at
		"leaving":
			var t := clampf(v.time / COMING, 0.0, 1.0)
			var begin: Vector3 = v.get_or_add("left", v.at)
			_put(v, begin.lerp(far, t * t), stand.slerp(Basis.looking_at(out), smoothstep(0.0, 0.5, t)))
			if t >= 1.0:
				_forget(v, true)
				return
	if goes or v.stage == "here":
		v.time += delta
	_burn(v, before, delta)


## The ship is ready and begins its way.
func _set_out(v: Dictionary) -> void:
	var ship: Ship = v.ship
	v.erase("loading")
	ship.set_meta("name", v.name)
	ship.set_meta("npc", true) # not one of yours
	for part in ship.parts:
		if part.type in Structure.SHEETS and part.type != "glass" and randf() < 0.5:
			Coat.put(null, part, Coat.outside(ship, part), [v.coat, 0])
	var box := Printer.box_of(ship)
	v["height"] = -box.position.y + 0.02
	v["wide"] = box.size.x / 2.0
	v["long"] = box.size.z / 2.0
	v["count"] = ship.parts.size()
	v["spot"] = v.pad.at * SPOT + Vector3(0, v.height, 0)
	v["turn"] = v.pad.turned()
	v["pace"] = Vector3.ZERO
	ship.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	ship.freeze = true
	var way: Vector3 = Vector3(v.spot.x - game.station.center_of_mass.x, 0, v.spot.z - game.station.center_of_mass.z).normalized()
	v.at = v.spot + Vector3(0, HOVER + FROM.y, 0) + way * FROM.x
	game.flight.take_in(ship, game.station.global_transform * Transform3D(Basis.looking_at(-way), v.at))
	_seat(v, v.suit)
	_go(v, "coming")
	game.flight.radio.notice("%s here, coming in to trade." % v.name)


func _seat(v: Dictionary, suit: String) -> void:
	for part: Part in v.ship.parts:
		if part.type == "seat":
			Crew.seat(v.ship, part, suit)
			return


func _put(v: Dictionary, at: Vector3, turn: Basis) -> void:
	v.at = at
	v.ship.global_transform = game.station.global_transform * Transform3D(turn, at)


## Fires the thrusters that would push it the way it is pushed, for the looks and the sound.
func _burn(v: Dictionary, before: Vector3, delta: float) -> void:
	var ship: Ship = v.ship
	var pace: Vector3 = (v.at - before) / delta
	var push: Vector3 = (pace - v.pace) / delta
	v.pace = pace
	if ship._throttles.size() != ship._thrusters.size():
		return
	if v.stage == "here":
		if v.time > 0.2:
			return
		ship._throttles.fill(0.0)
	else:
		var want := (game.station.global_basis * (push + Vector3.UP * 1.2)).limit_length(4.0) / 4.0
		for i in ship._thrusters.size():
			var along := -(ship.global_basis * ship._thrusters[i].xform.basis.z)
			ship._throttles[i] = clampf(along.dot(want) - 0.05, 0.0, 1.0)
	ship._update_flames()


func _forget(v: Dictionary, with_ship: bool) -> void:
	for person: Visitor in v.people:
		_part_from(person)
	if is_instance_valid(v.ship):
		if v.stage == "making":
			v.ship.free()
		elif with_ship:
			game.flight.take_out(v.ship)
	visits.erase(v)


func _part_from(person: Visitor) -> void:
	if game.talk.person == person:
		game.talk.close()
	person.queue_free()


## Something broke their ship. It stays as a wreck, and they get a lift from somebody.
func _wrecked(v: Dictionary) -> void:
	game.message.emit("%s was damaged. Its crew calls for a lift and leaves" % v.name)
	if is_instance_valid(v.ship) and not v.ship.is_queued_for_deletion():
		_seat(v, "")
		v.ship.freeze = false
		game.flight.encounters.leave_behind(v.ship)
	_forget(v, false)


# --- What they do here ------------------------------------------------------------------------------

## Where people get in and out: beside the ship, on the side of the rest of the pad.
func _door(v: Dictionary) -> Vector3:
	return v.pad.at * (SPOT + Vector3(v.wide + 0.9, 0, 0))


func _get_out(v: Dictionary) -> void:
	_seat(v, "")
	var used := people().map(func(p: Visitor) -> String: return p.title)
	for i in 1 + int(randf() < 0.6):
		var person := Visitor.new()
		person.title = NAMES.filter(func(n: String) -> bool: return not n in used).pick_random()
		used.append(person.title)
		person.suit = v.suit
		person.set_meta("ship", v.name)
		person.position = _door(v) + Vector3(0, Visitor.SOLES, i * 1.2)
		_pack(person)
		game.station.add_child(person)
		v.people.append(person)
		if i == 0:
			_to_trade(v, person)
		for load in randi_range(1, 2):
			_to_carry(v, person, i == 0)
		person.errands.append({"to": _door(v), "near": 3.0, "time": 0.8, "look": v.pad.at * SPOT, "do": _get_in.bind(v, person), "lost": _get_in.bind(v, person)})
	game.flight.sound.play("servo", v.ship.world_center(), v.ship, -4.0)


func _get_in(v: Dictionary, person: Visitor) -> void:
	v.people.erase(person)
	_part_from(person)
	v.time = 0.0
	if v.people.is_empty() and v.earned > 0:
		game.message.emit("The crew of %s is done. You earned %s" % [v.name, Market.cash(v.earned)])


## To a trade terminal, and there they buy or sell something.
func _to_trade(v: Dictionary, person: Visitor) -> void:
	var terminals := game.station.pieces.filter(func(p: StationPiece) -> bool: return p.kind == "terminal")
	var one: StationPiece = terminals.pick_random()
	person.errands.append({"to": one.at * Vector3(0, 0, 1.0), "look": one.at.origin, "time": randf_range(7.0, 12.0), "do": _deal.bind(v, person),
		"lost": func() -> void: game.message.emit("%s can't find a way from the landing pad to a trade terminal" % person.title)})


func _deal(v: Dictionary, person: Visitor) -> void:
	var share := int(randi_range(TRADE.x, TRADE.y) * SHARE)
	v.earned += share
	if not game.creative:
		game.money += share
	game.flight.sound.play("cash", game.station.to_global(person.position), game.station, -10.0)


## A crate from the ship to a container or a cargo room, or the other way.
func _to_carry(v: Dictionary, person: Visitor, back: bool) -> void:
	var stores := game.station.pieces.filter(func(p: StationPiece) -> bool: return p.kind in Station.CONTAINERS or p.kind == "store")
	if stores.is_empty():
		return
	var one: StationPiece = stores.pick_random()
	var there: Vector3 = one.box.get_center() * Vector3(1, 0, 1)
	var ends := [{"to": there, "near": 4.0, "look": there, "time": 1.5}, {"to": _door(v), "near": 3.0, "look": v.pad.at * SPOT, "time": 1.5}]
	if not back:
		ends.reverse()
	ends[0]["do"] = func() -> void: person.carrying = true
	ends[1]["do"] = func() -> void: person.carrying = false
	person.errands.append_array(ends)


## What somebody has to sell to you and would like to have.
func _pack(person: Visitor) -> void:
	var id: String = FOR_SALE.pick_random()
	var part := id.begins_with("part_")
	person.goods = {"id": id, "count": randi_range(20, 60) if Items.is_ore(id) else randi_range(1, 3) if part else randi_range(4, 12),
		"price": ceili(Market.price(id) * 0.8) if part else ceili(Market.worth(id) * randf_range(1.15, 1.5)) + 1}
	id = WISHES.filter(func(w: String) -> bool: return w != id).pick_random()
	person.wish = {"id": id, "count": randi_range(40, 100) if Items.is_ore(id) else randi_range(5, 15), "price": ceili(Market.worth(id) * randf_range(1.2, 1.6))}


## What is parked near the station, seen from above.
func _parked() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for s: Ship in game.flight.ships():
		if s is Fixed or s.world_center().distance_to(game.station.world_center()) > s.radius() + game.station.radius():
			continue
		var to := game.station.global_transform.affine_inverse() * s.global_transform
		for part in s.parts:
			var b := to * part.xform * part.bounds
			if b.position.y < StationPaths.HEAD and b.end.y > StationPaths.STEP:
				out.append(Rect2(b.position.x, b.position.z, b.size.x, b.size.z))
	return out


func _process(delta: float) -> void:
	if not _running():
		return
	var all := people()
	if all.is_empty():
		return
	var me := _me()
	for person in all:
		person.step(delta, paths(), me, _parked)


# --- Talking -------------------------------------------------------------------------------------------

## The person that somebody looks at from close by, or null.
func aimed() -> Visitor:
	var a := game.flight.astronaut
	if not _running() or a.seated():
		return null
	var best := 0.86
	var out: Visitor = null
	var from := game.station.to_local(a.eye())
	var way := game.station.global_basis.inverse() * -a.head_basis().z
	for person in people():
		for high: float in [0.45, -0.1]:
			var to := person.position + Vector3(0, high, 0) - from
			if to.length() < Astronaut.REACH and to.normalized().dot(way) > best:
				best = to.normalized().dot(way)
				out = person
	return out


## Something about the world that is true.
func news() -> String:
	var lines: Array[String] = []
	for region: Dictionary in Belt.REGIONS:
		lines.append("If you fly out to %s, %d km from Ceres, you find %s." % [region.name, int(region.from / 1000.0), region.says[0].to_lower() + region.says.substr(1)])
	for outpost in game.outposts:
		var card: String = StorageRoom.KINDS[outpost.get_meta("id")].card
		lines.append("There is a locked vault at %s. The %s that opens it is%s." % [outpost.get_meta("name"), Items.title(card).to_lower(), game._where_is(card).replace(", kept", " kept")])
	lines.append("Stay away from %s if you are alone. There is always somebody about, and they shoot." % Belt.HIVE_NAME)
	lines.append("Nobody picks a fight within %d km of Ceres. Past that, keep your eyes open." % int(Belt.SAFE / 1000.0))
	lines.append("A second refinery saves a lot of waiting. You can put one up at your station desk.")
	return lines.pick_random()
