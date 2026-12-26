class_name Encounters
extends RefCounted
## Other people's ships that turn up out there now and then, see KINDS. They mind their own business until one of them sees the
## player. Then they say over the radio that the player has to go, see Radio. If the player stays or
## shoots, the fighters and the frigate attack and the miners run. Nothing on screen points at them.

## How many of each ship come, at random between two numbers, how far from the player they turn up,
## and how often one kind is picked compared with the others.
const KINDS := {
	"escort": {"frigate": Vector2i(1, 1), "fighter": Vector2i(1, 3), "far": Vector2(1050, 1250), "often": 3.0, "passes": true}, # a frigate on its way
	"patrol": {"fighter": Vector2i(1, 4), "far": Vector2(1050, 1250), "often": 3.0, "passes": true}, # fighters alone
	"convoy": {"frigate": Vector2i(1, 1), "miner": Vector2i(1, 2), "fighter": Vector2i(0, 2), "far": Vector2(650, 900), "often": 3.0}, # miners who fill a frigate
	"diggers": {"miner": Vector2i(1, 2), "fighter": Vector2i(0, 1), "far": Vector2(650, 900), "often": 2.0}, # miners on their own
	"battle": {"frigate": Vector2i(0, 1), "fighter": Vector2i(1, 3), "far": Vector2(600, 850), "often": 2.0}, # red against blue. The numbers are for each side
	"wreck": {"wreck": Vector2i(1, 1), "fighter": Vector2i(0, 2), "far": Vector2(350, 600), "often": 2.0}, # a dead ship with its cargo, and sometimes guards
	"hunters": {"fighter": Vector2i(1, 3), "far": Vector2(1050, 1250), "often": 1.0}, # come for the player
}
## Where each has its place, from the middle of the group or from the ship that leads it.
const PLACES := {
	"wreck": [Vector3.ZERO],
	"frigate": [Vector3.ZERO],
	"miner": [Vector3(-82, 0, -36), Vector3(-82, 0, 36)],
	"fighter": [Vector3(52, -4, 18), Vector3(-30, 40, 30), Vector3(24, -46, 46), Vector3(40, 44, -30), Vector3(10, 60, 60)],
}
const FIRST := Vector2(30.0, 75.0) # seconds until something turns up, at random between these
const NEXT := Vector2(50.0, 130.0)
const HIVE_NEXT := Vector2(25.0, 55.0) # the same in the Hive, see Belt
const WILDER := 0.15 # how much less time passes in each region of the belt than in the one before
const HIVE_NEAR := 1200.0 # metres from its middle where that begins
const MOST := 2 # groups at the same time, but only one while the player is at a station
const AGAIN := 4.0 # seconds until it tries again when there was no room for a group
const STAY := 300.0 # seconds that miners stay in one place
const GONE := 2200.0 # metres, a bit more than an antenna reaches. Ships this far away are taken out of the game
const SEE_SHIP := 480.0 # metres at which they notice a ship
const SEE_PERSON := 130.0 # and someone in a suit
const NOTICE := 1.2 # seconds in sight before they are sure
const GIVE_UP := 25.0 # seconds without seeing the player
const PATIENCE := 18.0 # seconds between the first warning and the first shot. They only run while the player doesn't move away
const AGAIN_PATIENCE := 8.0 # and after any other warning
const DECISIONS := ["nothing", "wait", "attack", "leave"] # see decide()
const PROMISE := 12.0 # more seconds for a player who says that they are leaving
const GONE_FOR := 4.0 # seconds out of sight before they are content
const LEAVING := 2.0 # m/s away from them, that counts as leaving
const STEP := 4.0 # milliseconds that may go into making a ship in one step
const CRUISE := 16.0 # m/s
const LOAD := 300 # kg that a miner brings at least
const PIECE := 12 # kg in each piece it lets go
## What the player gets for beating a ship, in survival mode: "cash" at once, and what floats beside the
## wreck: so many kilograms of one of the ores, and by chance one of the finds.
const REWARDS := {
	"fighter": {"cash": 600, "kg": Vector2i(12, 25), "ores": ["ore_titanium", "ore_gold", "ore_uranium"], "chance": 0.35, "finds": ["part_cannon", "part_gyro", "part_thruster", "whisky"]},
	"miner": {"cash": 250, "kg": Vector2i(30, 50), "ores": ["ore_nickel", "ore_titanium", "ore_gold"], "chance": 0.25, "finds": ["part_drill", "meteorite", "whisky"]},
	"frigate": {"cash": 2500, "kg": Vector2i(60, 100), "ores": ["ore_gold", "ore_uranium", "ore_platinum"], "chance": 1.0, "finds": ["data_core", "part_railgun", "part_laser"]},
}
const POUR_GAP := 11.0 # metres between a miner's nose and the frigate

var flight: Flight
var on := true # whether they come by themselves
var groups: Array[Dictionary] = [] # see spawn()
var _wait := 0.0
var _zone := "" # where the player was: "safe", "out", or "" for not known
var _left: Array[Ship] = [] # wrecks and rocks of groups that are gone, until the player is far away
var _queue: Array[Callable] = [] # ships still to be made, a bit in each step, so that the game never stalls. Each is called until it no longer returns false
var _making: Ship # the first of them, as far as it is


func _init(of: Flight) -> void:
	flight = of
	_wait = randf_range(FIRST.x, FIRST.y)


func clear() -> void:
	_zone = ""
	groups.clear() # the ships go with the rest of the world
	_left.clear()
	_queue.clear()
	if is_instance_valid(_making):
		_making.free()
	_making = null
	_wait = randf_range(FIRST.x, FIRST.y)


## The world was moved, see Flight._recentre().
func shift(offset: Vector3) -> void:
	for g in groups:
		for key: String in ["from", "goal", "seen_at"]:
			g[key] += offset
		for p: Pilot in g.crew:
			p.last += offset


func step(delta: float) -> void:
	if not _queue.is_empty():
		if _queue[0].call() != false:
			_queue.pop_front()
	var others := flight.ships()
	var quarry := flight.quarry()
	var taken := flight.flown()
	if taken and taken.has_meta("npc") and is_adrift(taken): # its crew is dead and the player has it now
		taken.remove_meta("npc")
		_left.erase(taken)
	for g in groups:
		_step_group(g, delta, quarry, others)
	groups = groups.filter(func(g: Dictionary) -> bool: return g.coming > 0 or not g.crew.is_empty())
	_tidy_up()
	var hive := in_hive(quarry.at)
	_tell_zone(quarry.at)
	if on and _queue.is_empty() and groups.size() < MOST and _may_come(quarry.at) and (groups.is_empty() or not _at_home(quarry.at)):
		if hive:
			_wait = minf(_wait, HIVE_NEXT.y)
		_wait -= delta
		if _wait <= 0.0:
			var span := HIVE_NEXT if hive else NEXT * (1.0 - WILDER * _region(quarry.at))
			_wait = randf_range(span.x, span.y)
			if not spawn(some_kind()):
				_wait = AGAIN


## Ships only turn up while the player is among the asteroids. The test range has none, there they come anywhere.
func _may_come(place: Vector3) -> bool:
	return not is_instance_valid(flight.belt) or flight.belt.region_at(place) >= 0


## Whether a place is in the safe zone around Ceres.
func _safe(place: Vector3) -> bool:
	return is_instance_valid(flight.belt) and flight.belt.safe(place)


## Tells the player when they leave the safe zone or come back.
func _tell_zone(place: Vector3) -> void:
	if not is_instance_valid(flight.belt):
		_zone = ""
		return
	var out := place.distance_to(flight.belt.global_position) - Belt.SAFE
	var now := "safe" if out < 0.0 else "out" if out > 40.0 else _zone # not back and forth at the edge
	if _zone and now != _zone:
		flight.radio.notice("You are back in the safe zone." if now == "safe" else "You are leaving the safe zone.")
	_zone = now


## Whether a place is in the Hive or close to it, where there is always somebody about.
func in_hive(place: Vector3) -> bool:
	return is_instance_valid(flight.belt) and flight.belt.hive().distance_to(place) < HIVE_NEAR


## How far into the belt a place is: 0 in the first of Belt.REGIONS, near Ceres and between them.
func _region(place: Vector3) -> int:
	return maxi(flight.belt.region_at(place), 0) if is_instance_valid(flight.belt) else 0


# --- Turning up ------------------------------------------------------------------------

## Brings a group in, out of sight if it can. Returns false if there is no room for one here.
## `numbers` are how many of each ship come, for those that are not to be left to chance.
func spawn(kind: String, side: String = Factions.SIDES.pick_random(), numbers := {}) -> bool:
	var me: Vector3 = flight.quarry().at
	var home := _at_home(me)
	if home and kind == "hunters":
		return false
	for i in 40:
		var way := Vector3(randfn(0, 1), randfn(0, 1) * 0.5, randfn(0, 1)).normalized()
		if i < 25 and way.dot(-flight.astronaut.head_basis().z) > 0.4:
			continue # not before the player's eyes
		var span: Vector2 = KINDS[kind].far
		var from := me + way * randf_range(span.x, span.y)
		var goal := from
		if KINDS[kind].get("passes", false): # further off when the player is at the station
			var aside := way.cross(Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1))).normalized()
			goal = me + aside * (randf_range(620, 800) if home else randf_range(150, 380)) - way * 1100.0
		elif kind == "hunters":
			goal = me + way * 150.0
		if _may_come(me) and is_instance_valid(flight.belt) and minf(from.distance_to(flight.belt.global_position), goal.distance_to(flight.belt.global_position)) < Belt.INNER:
			continue # between Ceres and the belt it stays quiet
		if kind == "battle":
			var other := from + way.cross(Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1))).normalized() * 320.0
			if _open(from, other):
				_bring(kind, side, from, from, other, numbers)
				_bring(kind, Factions.SIDES[1 - Factions.SIDES.find(side)], other, other, from, numbers)
				groups[-1].foe = groups[-2]
				groups[-2].foe = groups[-1]
				return true
		elif _open(from, goal):
			_bring(kind, side, from, goal, goal, numbers)
			return true
	return false


## One of KINDS, some more often than others. A battle is two groups by itself.
func some_kind() -> String:
	var names := KINDS.keys().filter(func(k: String) -> bool: return k != "battle" or groups.is_empty())
	var often := func(k: String) -> float: # further out, more of them come for the player
		return KINDS[k].often * (1.0 + _region(flight.quarry().at) if k == "hunters" else 1.0)
	var pick: float = randf() * names.reduce(func(sum: float, k: String) -> float: return sum + often.call(k), 0.0)
	for k: String in names:
		pick -= often.call(k)
		if pick <= 0.0:
			return k
	return names[-1]


## Whether the player is at a station, where nobody comes to pick a fight.
func _at_home(place: Vector3) -> bool:
	return flight.survival != null and flight.survival.running and flight.survival.nearest(place).world_center().distance_to(place) < 250.0


## Whether the way between two places keeps clear of the ground, the station and other ships.
func _open(from: Vector3, to: Vector3) -> bool:
	for other: Ship in flight.ships():
		var near := Geometry3D.get_closest_point_to_segment(other.world_center(), from, to) if from != to else from
		if near.distance_to(other.world_center()) < other.radius() + (90.0 if other is Fixed else 60.0):
			return false
	if is_instance_valid(flight.belt): # most of its rocks are not there as ships
		for end: Vector3 in [from, to]:
			if not flight.belt.free_at(end, 100.0):
				return false
	return true


## `face` is where they look at first.
func _bring(kind: String, side: String, from: Vector3, goal: Vector3, face: Vector3, numbers: Dictionary) -> void:
	var frame := Basis.looking_at(face - from if face != from else Vector3(randfn(0, 1), 0, randfn(0, 1)).normalized())
	var g := {"kind": kind, "side": side, "crew": [] as Array[Pilot], "from": from, "goal": goal, "frame": frame, "coming": 0, "foe": null,
		"sure": 0.0, "alert": kind == "hunters", "lost": 0.0, "seen_at": goal if kind == "hunters" else from, "age": 0.0, "rock": null,
		"warned": false, "patience": 0.0, "warnings": 0, "promised": false, "unseen": INF, "ships": [] as Array[Ship]}
	groups.append(g)
	if KINDS[kind].has("miner"):
		g.coming += 1
		_queue.append(_add_rock.bind(g, Vector3(-112, 0, 0)))
	var hive := in_hive(flight.quarry().at)
	for what: String in ["wreck", "frigate", "miner", "fighter"]:
		var count: Vector2i = KINDS[kind].get(what, Vector2i.ZERO)
		if hive and what == "fighter": # they come in greater numbers
			count += Vector2i.ONE
		var spots: Array = PLACES[what]
		for i in mini(numbers.get(what, randi_range(count.x, count.y)), spots.size()):
			g.coming += 1
			_queue.append(_add.bind(g, what, spots[i], {}))


func _add_rock(g: Dictionary, place: Vector3) -> void:
	g.coming -= 1
	g.rock = Shipyard.asteroid(6.0, randi() % 1000)
	flight.take_in(g.rock, Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), g.from + g.frame * place))


## `job` starts empty and holds the ship while it is made.
func _add(g: Dictionary, kind: String, place: Vector3, job: Dictionary) -> bool:
	if job.is_empty():
		job.merge(Factions.begin(g.side, "frigate" if kind == "wreck" else kind))
		_making = job.ship
		return false
	if not Factions.go_on(job, STEP):
		return false
	_making = null
	g.coming -= 1
	var ship: Ship = job.ship
	var at: Vector3 = g.from + g.frame * place # it may have been moved since, see shift()
	ship.set_meta("npc", true)
	if kind == "wreck":
		_wreck(ship, Transform3D(g.frame * Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), at))
		return true
	var carrier := _frigate(g)
	var free: Array = carrier.ship.docks.filter(func(d: Part) -> bool: return flight.docks.link_of(d) == null) if kind == "fighter" and carrier else []
	if free.is_empty() or not flight.carriers.berth(carrier.ship, free[0], ship): # what finds room rides on the frigate
		flight.take_in(ship, Transform3D(g.frame, at))
	if KINDS[g.kind].get("passes", false):
		ship.linear_velocity = Orbits.flow(at) - g.frame.z * CRUISE
	ship.cracked.connect(func(_at: Vector3, _type: String, _ship: Ship) -> void:
		if g.foe == null and flight.quarry().at.distance_to(ship.world_center()) < 40.0: # someone is at the hull
			struck(ship))
	var pilot := Pilot.new(ship, flight, kind)
	pilot.set_meta("place", place)
	pilot.last = ship.world_center()
	pilot.set_meta("job", "dig")
	pilot.set_meta("clock", randf_range(8.0, 14.0) * (1 + g.crew.size()))
	g.crew.append(pilot)
	g.ships.append(ship)
	for p: Pilot in g.crew:
		p.allies = g.ships
	return true


## A ship that lost a fight long ago. Its hold is still full, and some of it has come out.
func _wreck(ship: Ship, at: Transform3D) -> void:
	for part in ship.parts.filter(func(p: Part) -> bool: return p.type == "core" or p.type == "seat"):
		ship.remove_part(part)
	ship.refresh()
	flight.take_in(ship, at)
	for i in 5: # holes, burnt a little at a time
		ship.hit_soon(Pilot.spot_on(ship, ship.world_center() + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * 200.0), Flight.SHOT_DAMAGE * 2.0, 1.2)
	ship.angular_velocity = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.02
	_left.append(ship)
	_leave_loot("frigate", ship.world_center() + at.basis.y.normalized() * (ship.radius() * 0.6), ship.linear_velocity)


# --- What they do -------------------------------------------------------------------------

func _step_group(g: Dictionary, delta: float, quarry: Dictionary, others: Array) -> void:
	g.age += delta
	for key: String in ["from", "goal", "seen_at"]: # they keep level with the belt
		g[key] += Orbits.flow(g[key]) * delta
	g.ships.assign(g.ships.filter(func(s: Variant) -> bool: return is_instance_valid(s)))
	var crew: Array[Pilot] = []
	var lost := 0
	for p: Pilot in g.crew:
		if not p.alive():
			if is_instance_valid(p.ship) and p.ship.has_type("core"): # only its crew is dead
				p.drop_controls()
				g.ships.erase(p.ship)
			else:
				p.leave()
			_reward(p, g)
			lost += 1
			if is_instance_valid(p.ship):
				_left.append(p.ship)
		elif flight.astronaut.seat_ship == p.ship: # the player took it: now it is theirs
			p.leave()
			p.ship.remove_meta("npc")
			g.ships.erase(p.ship)
		else:
			p.last = p.at()
			crew.append(p)
	g.crew = crew
	if lost and randf() < 0.5:
		flight.radio.say(g, "loss")
	if crew.is_empty():
		if g.coming == 0 and is_instance_valid(g.rock):
			_left.append(g.rock)
		return
	if g.coming == 0 and crew.all(func(p: Pilot) -> bool: return p.at().distance_to(quarry.at) > GONE):
		for p in crew:
			p.ship.queue_free()
		crew.clear()
		if is_instance_valid(g.rock):
			_left.append(g.rock)
		return
	var foes := _foes(g)
	_watch(g, delta, quarry)
	var frigate := _frigate(g)
	for p in crew:
		if Engine.get_physics_frames() % 600 == 0:
			_top_up(p.ship)
		p.ship.trigger = false
		if p.kind == "fighter" and flight.docks.cluster(p.ship).size() > 1: # rides on the frigate until there is something to do
			if not g.alert and foes.is_empty() and frigate and frigate.ship in flight.docks.cluster(p.ship):
				continue
			flight.carriers.let_go(p.ship)
		if flight.carriers.away(p, delta):
			continue
		if g.alert:
			_fight(g, p, delta, quarry, others)
		elif not foes.is_empty():
			var foe := _nearest(foes, p.at())
			var target := {"ship": foe, "at": foe.world_center(), "v": foe.linear_velocity}
			if p.kind == "frigate":
				p.fly(p.clear_of(p.ship.flow, others), p.aim(delta, target) - p.at())
			else:
				p.attack(delta, target, others)
		elif g.age < STAY and (g.kind in ["diggers", "wreck"] or (g.kind == "convoy" and frigate)):
			if p == frigate:
				p.fly(p.clear_of(p.towards(g.goal, 8.0), others, g.ships), -g.frame.z)
			elif p.kind == "miner":
				_mine(g, p, frigate, delta, others)
			else: # keeps watch
				p.fly(p.clear_of(p.towards(g.goal + g.frame * (p.get_meta("place") as Vector3), 14.0), others), -g.frame.z)
		else:
			_travel(g, p, frigate, others)


## The ships of the other side in a battle.
func _foes(g: Dictionary) -> Array:
	if g.foe == null:
		return []
	var out: Array = g.foe.crew.filter(func(p: Pilot) -> bool: return p.alive()).map(func(p: Pilot) -> Ship: return p.ship)
	if out.is_empty() and g.foe.coming == 0: # won
		g.foe = null
	return out


static func _nearest(ships: Array, to: Vector3) -> Ship:
	var best: Ship = ships[0]
	for ship: Ship in ships:
		if ship.world_center().distance_to(to) < best.world_center().distance_to(to):
			best = ship
	return best


func _frigate(g: Dictionary) -> Pilot:
	for p: Pilot in g.crew:
		if p.kind == "frigate":
			return p
	return null


## Whether any of them has something to shoot with.
static func armed(g: Dictionary) -> bool:
	return g.crew.any(func(p: Pilot) -> bool: return p.kind != "miner")


## Whether any of them sees the player right now.
func _spot(g: Dictionary, delta: float, quarry: Dictionary) -> bool:
	var reach := SEE_SHIP if quarry.ship else SEE_PERSON
	if g.alert:
		reach *= 1.7 # they know what to look for
	elif g.warned:
		reach *= 1.3
	var seen := false
	for p: Pilot in g.crew:
		if p.look(delta, quarry, reach):
			seen = true
			if p.looked: # in between they only know where the player was
				g.seen_at = quarry.at
	if seen:
		g.sure = minf(g.sure + delta, NOTICE)
		g.lost = 0.0
		g.unseen = 0.0
	else:
		g.sure = maxf(g.sure - delta * 0.5, 0.0)
		g.lost += delta
		g.unseen += delta
	return seen


## Looks out for the player. First comes a warning, and shots only when the player stays.
func _watch(g: Dictionary, delta: float, quarry: Dictionary) -> void:
	if _safe(quarry.at): # they keep the peace there
		if g.alert or g.warned:
			flight.radio.say(g, "safe")
		g.alert = false
		g.warned = false
		g.sure = 0.0
		g.unseen += delta
		return
	if _spot(g, delta, quarry):
		if g.sure >= NOTICE and not g.alert:
			_warn(g, delta, quarry)
	elif g.alert:
		if g.lost > GIVE_UP:
			g.alert = false
			g.warned = false
			g.sure = 0.0
			if g.kind == "hunters":
				flight.radio.say(g, "good")
	elif g.warned and g.unseen > GONE_FOR: # the player went
		g.warned = false
		flight.radio.say(g, "good")


func _warn(g: Dictionary, delta: float, quarry: Dictionary) -> void:
	if g.kind == "hunters": # they are here for the player
		turn_on(g)
	elif not g.warned:
		g.warned = true
		g.promised = false
		g.patience = AGAIN_PATIENCE if g.warnings else PATIENCE
		flight.radio.say(g, "again" if g.warnings else "warn")
		g.warnings += 1
	else:
		if g.foe == null and not _leaving(g, quarry): # in a battle they have no time for the player, until the player joins it
			g.patience -= delta
		if g.patience <= 0.0:
			turn_on(g)


## Whether the player gets further away from the nearest of them.
func _leaving(g: Dictionary, quarry: Dictionary) -> bool:
	var near: Pilot = g.crew[0]
	for p: Pilot in g.crew:
		if p.at().distance_to(quarry.at) < near.at().distance_to(quarry.at):
			near = p
	var out: Vector3 = (quarry.at - near.at()).normalized()
	return (quarry.v - near.ship.linear_velocity).dot(out) > LEAVING


## Carries out what a group has decided after talking to the player, one of DECISIONS. Returns false,
## and does nothing, if it can't be done now.
func decide(g: Dictionary, what: String) -> bool:
	match what:
		"nothing":
			return true
		"wait": # a little longer, once for each warning
			if not g.warned or g.promised:
				return false
			g.promised = true
			g.patience += PROMISE
			return true
		"attack": # somebody they see
			if g.alert or not g.warned or not armed(g):
				return false
			turn_on(g, false)
			return true
		"leave": # the place where they work
			if g.alert or g.age >= STAY or not g.kind in ["convoy", "diggers", "wreck"]:
				return false
			g.age = STAY
			return true
	return false


## No more warnings.
func turn_on(g: Dictionary, aloud := true) -> void:
	if g.alert:
		return
	g.alert = true
	g.warned = false
	g.warnings += 1
	if aloud:
		flight.radio.say(g, "angry")


## The player hit one of their ships: all of them know where from.
func struck(ship: Ship) -> void:
	for g in groups:
		if ship in g.ships:
			var knew: bool = g.alert
			turn_on(g, false)
			g.lost = 0.0
			g.sure = NOTICE
			g.seen_at = flight.quarry().at
			g.unseen = 0.0
			if not knew:
				flight.radio.say(g, "hit")
			for p: Pilot in g.crew:
				if p.ship == ship:
					p.struck = true


## Whether a ship belongs to a group that is after the player and knows where they are.
func is_after_you(ship: Ship) -> bool:
	return groups.any(func(g: Dictionary) -> bool: return g.alert and g.lost < 2.0 and ship in g.ships)


## Pays for a ship that is beaten, if the player had a part in it. What is lost in a battle
## between others is there for the taking too, but nobody pays for it.
func _reward(p: Pilot, g: Dictionary) -> void:
	var game := flight.survival
	if game == null or not game.running or not (p.struck or g.kind == "battle"):
		return
	var at := p.last
	var v := Vector3.ZERO
	var out := 3.0
	if is_instance_valid(p.ship):
		at = p.at()
		v = p.ship.flow + (p.ship.linear_velocity - p.ship.flow).limit_length(2.0) # slow enough to be fetched
		out += p.ship.radius()
	at += (flight.quarry().at - at).limit_length(out) # on the player's side of the wreck
	var left := _leave_loot(p.kind, at, v)
	var whole := is_instance_valid(p.ship) and p.ship.has_type("core")
	if p.struck:
		game.money += REWARDS[p.kind].cash
		game.message.emit("%s beaten: +%s. Beside the %s: %s" % [p.kind.capitalize(), Market.cash(REWARDS[p.kind].cash), "ship" if whole else "wreck", left])


## Lets go of what REWARDS has for a kind of ship. Returns what it is, in words.
func _leave_loot(kind: String, at: Vector3, v: Vector3) -> String:
	var gets: Dictionary = REWARDS[kind]
	var id: String = gets.ores.pick_random()
	var left := randi_range(gets.kg.x, gets.kg.y)
	while left > 0:
		var count := mini(left, PIECE)
		left -= count
		var aside := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1))
		flight.loot.drop(id, count, at + aside, v + aside * 0.1)
	var found: String = Items.DEFS[id].name
	if randf() < gets.chance:
		var find: String = gets.finds.pick_random()
		flight.loot.drop(find, 1, at, v)
		found += " and a " + Items.DEFS[find].name
	return found.to_lower()


func _fight(g: Dictionary, p: Pilot, delta: float, quarry: Dictionary, others: Array) -> void:
	var there: Vector3 = g.seen_at
	var known: bool = g.lost < 2.0
	match p.kind:
		"miner": # away from here
			var way := (p.at() - there).normalized()
			p.fly(p.clear_of(p.ship.flow + way * 40.0, others), way)
		"frigate": # too heavy to chase anyone, but its guns turn
			var wanted := p.clear_of(p.ship.flow, others)
			p.fly(wanted, p.aim(delta, quarry) - p.at() if known else there - p.at())
		_:
			if known:
				p.attack(delta, quarry, others)
			else: # looks where the player was last
				var way := there - p.at()
				p.fly(p.clear_of(p.towards(there, 30.0), others), way if way.length() > 30.0 else p.ship.global_basis * Vector3(-1, 0, -1))


## In formation along the course, and straight on past the end of it.
func _travel(g: Dictionary, p: Pilot, frigate: Pilot, others: Array) -> void:
	if g.goal.distance_to(g.crew[0].at()) < 100.0: # done here
		g.goal += -g.frame.z * 4000.0
	var lead: Pilot = frigate if frigate else g.crew[0]
	var way: Vector3 = (g.goal - lead.at()).normalized()
	if p == lead:
		p.fly(p.clear_of(p.ship.flow + way * CRUISE, others, g.ships), way)
		return
	var frame := Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT)
	var place := lead.at() + frame * (p.get_meta("place") as Vector3)
	p.fly(p.clear_of(p.towards(place, 25.0, lead.ship.linear_velocity), others), way)


## Digs for a while, takes the ore to the frigate, lets it go there and comes back.
func _mine(g: Dictionary, p: Pilot, frigate: Pilot, delta: float, others: Array) -> void:
	var place: Vector3 = p.get_meta("place")
	var clock: float = p.get_meta("clock") - delta
	p.set_meta("clock", clock)
	match p.get_meta("job"):
		"dig":
			if not is_instance_valid(g.rock) or g.rock.parts.is_empty(): # nothing left of it
				g.age = STAY
				return
			var rock: Ship = g.rock
			var side: Vector3 = (g.frame * Vector3(0.6, 0, -0.8 if place.z < 0.0 else 0.8)).normalized()
			var nose := p.ship.radius()
			if not p.has_meta("face"): # how far out the ground is on this side
				var ground := rock.pick(rock.world_center() + side * 60.0, -side)
				p.set_meta("face", 60.0 - ground.t if not ground.is_empty() else 6.0)
			var spot: Vector3 = rock.world_center() + side * (p.get_meta("face") + nose + 5.0)
			var to := rock.world_center() - p.at()
			p.fly(p.clear_of(p.towards(spot, 14.0, rock.linear_velocity), others, g.ships + [rock]), to) # each has its own side of the rock
			var close := p.at().distance_to(spot) < 4.0
			if not close:
				p.set_meta("clock", maxf(clock, 8.0))
			elif clock > 0.0 or frigate == null: # with nowhere to bring it they fill their own hold
				p.ship.weapon = "drill"
				p.ship.aim_point = rock.world_center()
				p.ship.trigger = to.normalized().dot(-p.ship.global_basis.z) > 0.97
			elif not g.crew.any(func(o: Pilot) -> bool: return o.get_meta("job") != "dig"): # there is room for one at the frigate
				p.set_meta("job", "haul")
		"haul":
			var hatch := _hatch(p, frigate, place)
			var out: Vector3 = hatch[1]
			var spot: Vector3 = hatch[0] + out * (POUR_GAP + p.ship.radius())
			p.fly(p.clear_of(p.towards(spot, 9.0, frigate.ship.linear_velocity), others, [frigate.ship]), -out)
			if p.at().distance_to(spot) < 3.0 and (-out).dot(-p.ship.global_basis.z) > 0.97:
				p.set_meta("job", "pour")
				p.set_meta("clock", 0.0)
				p.set_meta("left", _unload(p.ship))
		"pour":
			var hatch := _hatch(p, frigate, place)
			var out: Vector3 = hatch[1]
			var spot: Vector3 = hatch[0] + out * (POUR_GAP + p.ship.radius())
			p.fly(p.towards(spot, 5.0, frigate.ship.linear_velocity), -out)
			var left: Array = p.get_meta("left") # [id, kg] each
			if clock <= 0.0 and not left.is_empty():
				p.set_meta("clock", 0.25)
				var stack: Array = left[-1]
				var count := mini(PIECE, stack[1])
				stack[1] -= count
				if stack[1] <= 0:
					left.pop_back()
				var mouth: Vector3 = hatch[0] + out * POUR_GAP
				var aside := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.25
				flight.loot.drop(stack[0], count, mouth + aside, frigate.ship.linear_velocity - out * 3.0 + aside)
				if left.is_empty():
					p.set_meta("clock", 6.0) # until the last piece is in
			elif clock <= 0.0:
				p.set_meta("job", "dig")
				p.set_meta("clock", randf_range(12.0, 22.0))
			# The frigate draws the pieces in.
			var stores: Array[Inventory] = []
			for part in frigate.ship.parts:
				if part.type == "crate" and part.store:
					stores.append(part.store)
			stores.append(Inventory.new(1)) # there is always room for one more
			flight.beams.intakes.append({"at": hatch[0], "dir": out, "v": frigate.ship.linear_velocity, "stores": stores, "quiet": true, "speed": 4.0})


## Where on the frigate a miner lets its ore go: [place on the hull, the way out from it].
func _hatch(p: Pilot, frigate: Pilot, place: Vector3) -> Array:
	var ship := frigate.ship
	if not p.has_meta("hatch"):
		var out := Vector3(-1, 0, 0)
		var from := ship.center_of_mass + Vector3(0, 0, -3.0 if place.z < 0.0 else 3.5)
		var hit := ship.pick(ship.global_transform * (from + out * 60.0), ship.global_basis * -out)
		p.set_meta("hatch", hit.point if not hit.is_empty() else from + out * 3.0)
	var out := (ship.global_basis * Vector3(-1, 0, 0)).normalized()
	return [ship.global_transform * (p.get_meta("hatch") as Vector3) + out * 0.4, out]


## Takes the ore out of a ship's crates, as [id, kg] each. There is always some.
static func _unload(ship: Ship) -> Array:
	var out := []
	var sum := 0
	for part in ship.parts:
		if part.store == null:
			continue
		for i in part.store.slots.size():
			var id: String = part.store.slots[i].get("id", "")
			if id and Items.is_ore(id) and sum < LOAD:
				var stack := part.store.take(i)
				out.append([stack.id, stack.count])
				sum += stack.count
	if sum < LOAD:
		out.append(["ore_iron", LOAD - sum])
	return out


## They know where to find fuel.
static func _top_up(ship: Ship) -> void:
	for part in ship.parts:
		if part.type == "tank":
			part.fuel = Parts.stat("tank", "fuel")


## Takes away what is left of groups that are gone once nobody is near.
## A ship was taken away: nobody misses it, and there is no reward.
func forget(ship: Ship) -> void:
	_left.erase(ship)
	for g in groups:
		g.ships.erase(ship)
		for p: Pilot in g.crew.duplicate():
			if p.ship == ship:
				p.leave()
				g.crew.erase(p)


## Whether a ship is left without anybody of its crew.
func is_adrift(ship: Ship) -> bool:
	return ship in _left


## A ship that has nobody left to fly it. It stays until the player is far away.
func leave_behind(ship: Ship) -> void:
	_left.append(ship)


func _tidy_up() -> void:
	if Engine.get_physics_frames() % 120 != 0:
		return
	var me := flight.astronaut.global_position
	var kept: Array[Ship] = []
	for ship: Variant in _left:
		if not is_instance_valid(ship) or ship.has_meta("built") or ship == flight.astronaut.seat_ship:
			continue
		if ship.world_center().distance_to(me) > GONE and ship != flight.astronaut.ship:
			ship.queue_free()
		else:
			kept.append(ship)
	_left = kept
