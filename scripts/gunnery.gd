class_name Gunnery
extends RefCounted
## Aims the PDCs for the targeting computers. A computer follows at most TRACKS ships at a time, so more of them need more
## computers. Every PDC picks a piece of one of those ships that it can see from where it
## stands, among the kinds of things chosen on the arm screen. What it cannot see it leaves
## alone. It leads its target by how both ships move, and never quite hits the middle.

const TRACKS := 2 # ships that one targeting computer follows
const RANGE := {"pdc": 340.0, "pdc_rail": 650.0}
const SPEED := {"pdc": Flight.ROUND_SPEED, "pdc_rail": Flight.SLUG_SPEED}
const STRAY := {"pdc": 0.004, "pdc_rail": 0.004} # how far off it aims, in metres for each metre of distance
const SCATTER := {"pdc": 0.003, "pdc_rail": 0.0} # and every single shot
const BURST := {"pdc": [1.3, 0.7], "pdc_rail": [1.0, 0.0]} # seconds of fire, and between
const ON_TARGET := 0.03 # radians it may still be off when it fires
const LOOK := 0.35 # seconds between two looks of one gun
const WATCH := 0.4 # and between two looks around of a ship
const MOST_LOOKS := 5 # by all guns together in one physics step, because each is slow
const TRIES := 4 # places that a gun tries in one look
const SHOWN := 260.0 # metres within which one sees the guns move

## What a PDC can be told to shoot at, the most wanted first: [name, part types].
const KINDS := {
	"weapons": ["Weapons", ["cannon", "railgun", "laser", "cannon_swivel", "railgun_swivel", "laser_swivel", "pdc", "pdc_rail"]],
	"engines": ["Engines", ["thruster", "heavy", "huge", "jet", "cold"]],
	"reactors": ["Reactors", ["reactor"]],
	"computers": ["Computers", ["core", "targeter"]],
	"tanks": ["Fuel and cargo", ["tank", "crate", "dock"]],
	"structure": ["Structure", ["beam", "corner", "angled", "plate", "triangle", "armor", "glass", "grate"]],
}
const WHO := {"attackers": "Only who attacks you", "all": "Every other crew's ship"}
const DEFAULTS := {"on": true, "who": "attackers", "kinds": ["weapons", "engines", "reactors", "computers", "tanks", "structure"]}

var flight: Flight
var _looks := 0
var _watch := {} # ship -> {"wait", "tracks": [{"ship" or null, "at", "v"}]}


func _init(of: Flight) -> void:
	flight = of


## The settings of a targeting computer.
static func clean(data: Variant) -> Dictionary:
	var out := DEFAULTS.duplicate(true)
	if data is Dictionary:
		if data.get("on") is bool:
			out.on = data.on
		if WHO.has(data.get("who")):
			out.who = data.who
		if data.get("kinds") is Array:
			out.kinds = KINDS.keys().filter(func(k: String) -> bool: return k in data.kinds)
	return out


func clear() -> void:
	_watch.clear()


# --- Every step -----------------------------------------------------------------------

func step(delta: float) -> void:
	_looks = MOST_LOOKS
	var all := flight.ships()
	for old: Variant in _watch.keys():
		if not is_instance_valid(old):
			_watch.erase(old)
	for ship: Ship in all:
		if ship.pdcs.is_empty() or ship.freeze:
			continue
		var tracks := _follow(ship, all, delta)
		var shown := ship.world_center().distance_to(flight.astronaut.global_position) < SHOWN + ship.radius()
		for part in ship.pdcs:
			_run(ship, part, tracks, all, delta)
			if shown:
				Pdc.pose(part)


func _run(ship: Ship, part: Part, tracks: Array, all: Array, delta: float) -> void:
	var live := part.live
	var strength := maxf(ship.power_ratio, 0.3)
	Pdc.begin_step(part)
	live["wait"] = maxf(live.get("wait", 0.0) - delta, 0.0)
	live["radar"] = wrapf(live.get("radar", 0.0) + Pdc.RADAR_SPEED * delta, 0.0, TAU)
	if part.type == "pdc":
		live["heat"] = move_toward(live.get("heat", 0.0), 0.0, delta * 1.5)
		live["spin"] = wrapf(live.get("spin", 0.0) + live.heat * 34.0 * delta, 0.0, TAU)
	if tracks.is_empty():
		live.erase("goal")
		Pdc.turn(part, 0.0, Pdc.REST, delta, 0.25)
		return
	_look(ship, part, tracks, all, delta)
	if not live.has("goal"):
		return
	var goal: Dictionary = live.goal
	var on := _ship_of(goal.track)
	if goal.track.ship != null and on == null:
		live.erase("goal")
		return
	var from := ship.global_transform * Pdc.cabin(part).origin
	var place := _place(goal)
	var far := from.distance_to(place)
	# Where it will be when a shot gets there, as seen from this ship.
	var v := (Astronaut._velocity_at(on, place) if on else goal.track.v as Vector3) - ship.linear_velocity
	var ahead := place
	for i in 2:
		ahead = place + v * from.distance_to(ahead) / SPEED[part.type]
	live["shake"] = live.get("shake", 0.0) - delta
	if live.shake <= 0.0:
		live.shake = randf_range(0.25, 0.6)
		live["stray"] = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * STRAY[part.type]
	var way := (ahead + (live.stray as Vector3) * far - from).normalized()
	var to := Pdc.angles(part, ship.global_basis.inverse() * way)
	if to.is_empty():
		live.erase("goal")
		return
	var off := Pdc.turn(part, to[0], to[1], delta, strength)
	var burst: Array = BURST[part.type]
	live["clock"] = fmod(live.get("clock", randf() * 2.0) + delta, burst[0] + burst[1])
	if goal.seen and off < ON_TARGET and far < RANGE[part.type] and live.clock < burst[0] and live.wait <= 0.0:
		_fire(ship, part)


func _fire(ship: Ship, part: Part) -> void:
	var live := part.live
	live.wait = Pdc.EVERY[part.type]
	live["heat"] = 1.0
	var way := ship.global_basis * Pdc.aim(part)
	way = (way + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * SCATTER[part.type]).normalized()
	ship.fired.emit(ship.global_transform * Pdc.muzzle(part), way, ship, part.type)


# --- Who to shoot at ----------------------------------------------------------------------

## The ships that this one follows now, the nearest first.
func _follow(ship: Ship, all: Array, delta: float) -> Array:
	if not _watch.has(ship):
		_watch[ship] = {"wait": randf() * WATCH, "tracks": []}
	var w: Dictionary = _watch[ship]
	w.wait -= delta
	if w.wait <= 0.0:
		w.wait = WATCH
		w.tracks = _choose(ship, all)
	return w.tracks


func _choose(ship: Ship, all: Array) -> Array:
	if not ship.has_type("core"):
		return []
	var out := []
	var most := TRACKS * ship.targeters.size()
	if most == 0:
		return []
	var foes := foes_of(ship)
	var here := ship.world_center()
	foes = foes.filter(func(f: Dictionary) -> bool:
		return f.at.distance_to(here) < RANGE.pdc_rail + (f.ship.radius() if f.ship else 0.0))
	foes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.distance_to(here) < b.at.distance_to(here))
	for f: Dictionary in foes:
		if out.size() >= most:
			break
		if _open(ship, f, all):
			out.append(f)
	return out


## The ships that a ship's guns may shoot at, as {"ship" (null for someone in a suit), "at", "v"}.
func foes_of(ship: Ship) -> Array:
	var theirs := ship.has_meta("npc")
	if theirs or flight.enemies.has(ship):
		return [flight.quarry()] if not theirs or flight.encounters.is_after_you(ship) else []
	if ship.targeters.is_empty() or not ship.targeters[0].setup.on:
		return []
	var found: Array[Ship] = flight.enemies.duplicate()
	for other: Ship in flight.ships():
		if other.has_meta("npc") and not flight.encounters.is_adrift(other) and (ship.targeters[0].setup.who == "all" or flight.encounters.is_after_you(other)):
			found.append(other)
	if ship.targeters[0].setup.who == "all" and is_instance_valid(flight.frigate):
		found.append(flight.frigate)
	return found.filter(func(s: Ship) -> bool: return s != ship and s.has_type("core")).map(func(s: Ship) -> Dictionary:
		return {"ship": s, "at": s.world_center(), "v": s.linear_velocity})


## Whether nothing big lies between two ships.
func _open(ship: Ship, foe: Dictionary, all: Array) -> bool:
	var from := ship.world_center()
	for other: Ship in all:
		if other == ship or other == foe.ship or other.radius() < 4.0:
			continue
		var near := Geometry3D.get_closest_point_to_segment(other.world_center(), from, foe.at)
		if near.distance_to(other.world_center()) > other.radius():
			continue
		var way: Vector3 = (foe.at - from).normalized()
		var hit := other.pick(from, way)
		if not hit.is_empty() and hit.t < from.distance_to(foe.at):
			return false
	return true


# --- What of it -----------------------------------------------------------------------------

static func _ship_of(track: Dictionary) -> Ship:
	return track.ship if is_instance_valid(track.ship) and not track.ship.is_queued_for_deletion() else null


## The place in the world that a goal stands for now.
func _place(goal: Dictionary) -> Vector3:
	var on := _ship_of(goal.track)
	return on.to_global(goal.spot) if on else flight.astronaut.global_position


## Now and then a gun looks whether it still sees its target, and finds another if not.
func _look(ship: Ship, part: Part, tracks: Array, all: Array, delta: float) -> void:
	var live := part.live
	live["look"] = live.get("look", randf() * LOOK) - delta
	if live.look > 0.0 or _looks <= 0:
		return
	_looks -= 1
	live.look = LOOK * randf_range(0.8, 1.2)
	if live.has("goal"):
		var goal: Dictionary = live.goal
		var on := _ship_of(goal.track)
		var known := tracks.any(func(t: Dictionary) -> bool: return is_same(t.ship, goal.track.ship))
		if known and (on == null or on.parts.has(goal.part)) and _wants(ship, goal.part):
			live["held"] = live.get("held", 0) + 1
			var hit := _sight(ship, part, _place(goal), on, all)
			goal.seen = hit.get("open", false) and (on == null or hit.part == goal.part)
			if goal.seen and live.held < 14: # and then something else has a turn
				return
		live.erase("goal")
	live["held"] = 0
	# The guns share out the targets.
	var first: int = ship.pdcs.find(part) % tracks.size()
	for i in tracks.size():
		var track: Dictionary = tracks[(first + i) % tracks.size()]
		var goal := _pick(ship, part, track, all)
		if not goal.is_empty():
			live["goal"] = goal
			return


## Whether the guns of this ship go for a part.
func _wants(ship: Ship, what: Part) -> bool:
	if what == null:
		return true
	return _types(ship).has(what.type)


func _types(ship: Ship) -> Dictionary:
	var out := {}
	var kinds: Array = [] if ship.targeters.is_empty() else ship.targeters[0].setup.kinds
	for kind: String in kinds:
		for type: String in KINDS[kind][1]:
			out[type] = KINDS.keys().find(kind)
	return out


## Something on a ship that this gun sees and wants, or {}.
func _pick(ship: Ship, part: Part, track: Dictionary, all: Array) -> Dictionary:
	var foe := _ship_of(track)
	if foe == null:
		if track.ship != null:
			return {}
		return {"track": track, "part": null, "spot": Vector3.ZERO, "seen": true} if _sight(ship, part, flight.astronaut.global_position, null, all).get("open", false) else {}
	var types := _types(ship)
	if types.is_empty():
		return {}
	var here := ship.global_transform * Pdc.cabin(part).origin
	# Machines first, going through all of them bit by bit.
	var eye := foe.to_local(here)
	var toward := (eye - foe.center_of_mass).normalized()
	var some := foe.parts.filter(func(p: Part) -> bool: return types.has(p.type) and not Parts.is_structure(p.type))
	if not some.is_empty():
		var worth := {}
		for p: Part in some: # what is wanted most, and then what is on this side of the ship
			worth[p] = types[p.type] * 1000.0 - (p.xform.origin - foe.center_of_mass).dot(toward)
		some.sort_custom(func(a: Part, b: Part) -> bool: return worth[a] < worth[b])
		var at: int = part.live.get("next", 0)
		for i in mini(TRIES, some.size()):
			var p: Part = some[(at + i) % some.size()]
			var hit := _sight(ship, part, foe.to_global(p.center()), foe, all)
			if hit.get("open", false) and hit.part == p:
				part.live["next"] = 0 if randf() < 0.5 else at + i + 1
				return {"track": track, "part": p, "spot": p.center(), "seen": true}
		part.live["next"] = (at + TRIES) % some.size()
	if not types.has("plate"):
		return {}
	# The hull: whatever is hit first somewhere on this side.
	for i in TRIES:
		var spot := Pilot.spot_on(foe, here)
		var hit := _sight(ship, part, foe.to_global(spot), foe, all)
		if hit.get("open", false) and types.has(hit.part.type):
			return {"track": track, "part": hit.part, "spot": spot, "seen": true}
	return {}


## Looks from a gun to a place: {"open": whether nothing is in the way, "part": what of `foe` is
## seen there}. Glass and gratings do not hide anything.
func _sight(ship: Ship, gun: Part, place: Vector3, foe: Ship, all: Array) -> Dictionary:
	const CLEAR := ["glass", "grate"]
	var from := ship.global_transform * Pdc.cabin(gun).origin
	var way := (place - from).normalized()
	var far := from.distance_to(place)
	var turned := Pdc.angles(gun, ship.global_basis.inverse() * way)
	if turned.is_empty() or far > RANGE[gun.type] * 1.15:
		return {}
	var start: Vector3 = from + way * (Pdc.MUZZLE[gun.type] + 0.05)
	var own := ship.pick(start, way)
	if not own.is_empty() and own.t < far:
		return {}
	var out := {"open": true, "part": null}
	var end := far
	if foe:
		var hit := foe.pick(start, way, CLEAR)
		if hit.is_empty() or hit.t > far + 1.0:
			hit = foe.pick(start, way)
		if hit.is_empty():
			return {}
		out.part = hit.part
		end = hit.t
	for other: Ship in all:
		if other == ship or other == foe or other.radius() < 1.5:
			continue
		var near := Geometry3D.get_closest_point_to_segment(other.world_center(), start, start + way * end)
		if near.distance_to(other.world_center()) > other.radius():
			continue
		var hit := other.pick(start, way)
		if not hit.is_empty() and hit.t < end:
			return {}
	return out


# --- For the screens --------------------------------------------------------------------------

## What the guns of a ship follow now.
func tracked(ship: Ship) -> Array:
	return _watch[ship].tracks if _watch.has(ship) else []

