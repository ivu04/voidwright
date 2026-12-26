class_name Pilot
extends RefCounted
## Flies one ship for somebody who is not the player: going places, keeping clear of things,
## and aiming. What it wants is decided in Encounters, or in Flight for a drone.

const TURN := 0.7 # of the full stick
const BURST := 0.6 # seconds of fire
const PAUSE := 2.0 # and between, so that there is time to react
const SPREAD := 0.012 # how far shots stray, in metres for each metre of distance
const RANGE := 350.0
const SPEED := {"cannon": Flight.BOLT_SPEED, "railgun": Flight.SLUG_SPEED, "laser": 1e9}

var ship: Ship
var flight: Flight
var kind := "fighter"
var sees := false # the player, a moment ago
var looked := false # whether that is from this very step
var allies: Array[Ship] = [] # not to be shot at
var struck := false # by the player, at some time
var last := Vector3.ZERO # where it was a moment ago
var _crewed := false # by people, unlike a drone
var _clock := randf() * (BURST + PAUSE) # each shoots in its own rhythm
var _look_wait := randf() * 0.3
var _mark := Vector3.ZERO # what it aims at, in the space of the ship it aims at
var _mark_on: Ship
var _stray := Vector3.ZERO
var _clear := false # nobody of its own is in the way
var _weave := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
var _weave_wait := 0.0
var _close: Array = [] # what is near enough to run into soon
var _close_at := -1000 # the step in which that was looked up
var _guns: Array = []
var _guns_at := -1000


func _init(of: Ship, by: Flight, what := "fighter") -> void:
	ship = of
	flight = by
	kind = what
	_crewed = ship.has_crew()


## Whether there is still somebody who can fly it.
func alive() -> bool:
	return is_instance_valid(ship) and not ship.is_queued_for_deletion() and ship.has_type("core") and (not _crewed or ship.has_crew())


func at() -> Vector3:
	return ship.world_center()


# --- Flying -------------------------------------------------------------------------

## Tries for a velocity, with the nose towards `face`. Only the ship's own thrusters do it.
func fly(wanted: Vector3, face: Vector3, up := Vector3.UP) -> void:
	var to_ship := ship.global_basis.orthonormalized().inverse()
	var off := to_ship * (wanted - ship.linear_velocity)
	var move := Vector3.ZERO
	for a in 3:
		if absf(off[a]) < 0.1:
			continue
		var way := Vector3.ZERO
		way[a] = signf(off[a])
		var can := ship.thrust_along(way) / ship.mass
		if can > 0.01:
			move[a] = clampf(off[a] / (can * 0.5), -1.0, 1.0)
	ship.dampers = false # it brakes by itself
	ship.manned = true
	ship.move_input = move
	var d := to_ship * face.normalized()
	var turn := Vector3.FORWARD.cross(d) * 2.5
	if d.z > 0.0:
		turn = turn.normalized() if turn.length() > 0.1 else Vector3.UP
	else:
		turn.z = -(to_ship * up).x * 0.8 # level with the others
	ship.turn_input = turn.limit_length(TURN)


## The velocity that takes it to a place and stops it there. `carried` is how fast the place itself
## moves, if not just like everything around it.
func towards(place: Vector3, most: float, carried := ship.flow) -> Vector3:
	var way := place - at()
	var far := way.length()
	if far < 0.05:
		return carried
	return carried + way / far * minf(most, sqrt(2.0 * _brakes() * 0.4 * far)) * minf(far, 1.0)


## How hard it can slow down in its worst direction, m/s².
func _brakes() -> float:
	var least := INF
	for way: Vector3 in [Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
		least = minf(least, ship.thrust_along(way) / ship.mass)
	return clampf(least, 0.4, 12.0)


## The same velocity, turned away from whatever is close. `but` is what it wants to be near.
func clear_of(wanted: Vector3, others: Array, but: Array = []) -> Vector3:
	var here := at()
	var step := Engine.get_physics_frames()
	if absi(step - _close_at) >= 10:
		_close_at = step
		var mates := flight.docks.cluster(ship) # what it is connected to
		_close = others.filter(func(s: Ship) -> bool:
			return s != ship and not s in mates and s.mass >= 20.0 and here.distance_to(s.world_center()) < s.radius() + ship.radius() + 180.0)
	for other: Variant in _close:
		if not is_instance_valid(other) or other in but or other.parts.is_empty():
			continue
		var way: Vector3 = here - other.world_center()
		var margin := 60.0 if other is Fixed else 22.0
		var gap: float = way.length() - other.radius() - ship.radius()
		if gap > margin + 60.0:
			continue
		var out := way.normalized()
		# Look a few seconds ahead, because a ship does not stop at once.
		var closing: float = -(wanted - other.linear_velocity).dot(out)
		var closing_now: float = -(ship.linear_velocity - other.linear_velocity).dot(out)
		var soon := gap - maxf(closing_now, 0.0) * 2.0
		if soon < margin:
			wanted += out * (maxf(closing, 0.0) + (margin - soon) * 0.4)
	return wanted


# --- Looking ------------------------------------------------------------------------

## Looks for the player now and then. `quarry` is what Flight.quarry() says.
func look(delta: float, quarry: Dictionary, reach: float) -> bool:
	_look_wait -= delta
	looked = _look_wait <= 0.0
	if _look_wait > 0.0:
		return sees
	_look_wait = 0.3
	var to: Vector3 = quarry.at - at()
	var far := to.length()
	# Whoever is behind it has to come closer to be noticed.
	if to.dot(-ship.global_basis.z) < 0.0:
		reach *= 0.5
	sees = far < reach and _in_sight(quarry, to / maxf(far, 0.01), far)
	return sees


func _in_sight(quarry: Dictionary, way: Vector3, far: float) -> bool:
	var hit := flight.first_hit(at(), way, far, ship.get_rid())
	return hit.is_empty() or hit.ship == quarry.ship or hit.t > far - 1.5


# --- Fighting -----------------------------------------------------------------------

## The guns it can fight with. Drills and grinders are not.
func guns() -> Array:
	var step := Engine.get_physics_frames()
	if absi(step - _guns_at) >= 10:
		_guns_at = step
		_guns = Flight.guns_of(ship).filter(func(type: String) -> bool: return not type in Parts.DIGGERS)
	return _guns


## Turns the guns on the player and fires. Returns where it aims.
func aim(delta: float, quarry: Dictionary) -> Vector3:
	_clock += delta
	var has := guns()
	var target: Ship = quarry.ship
	if _clock >= BURST + PAUSE or _mark_on != target:
		_clock = fmod(_clock, BURST + PAUSE)
		_mark_on = target
		_mark = spot_on(target, at()) if target else Vector3(randfn(0, 0.2), randfn(0, 0.4), randfn(0, 0.2))
		ship.weapon = has.pick_random() if not has.is_empty() else ""
	var place: Vector3 = target.to_global(_mark) if target else quarry.at + _mark
	var far := at().distance_to(place)
	place += (quarry.v - ship.linear_velocity) * far / SPEED.get(Swivel.kind(ship.weapon), Flight.BOLT_SPEED)
	if Engine.get_physics_frames() % 6 == 0: # every shot goes a little elsewhere
		_stray = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * far * SPREAD
		var hit := flight.first_hit(at(), (place - at()).normalized(), far, ship.get_rid())
		_clear = hit.is_empty() or hit.ship == target or not (hit.ship in allies or hit.ship.has_meta("npc"))
	ship.aim_point = place + _stray
	var ahead := (place - at()).normalized().dot(-ship.global_basis.z.normalized())
	ship.trigger = not has.is_empty() and _clear and _clock < BURST and far < RANGE and ahead > 0.96
	return place


## Some place on the outside of a ship that can be seen from `eye`, in the space of that ship.
## From out there nobody can tell where the core is, so any part of the hull will do.
static func spot_on(target: Ship, eye: Vector3) -> Vector3:
	var middle := target.world_center()
	var way := (middle - eye).normalized()
	var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var other := side.cross(way)
	for i in 14:
		var turn := randf() * TAU
		var aside := (side * cos(turn) + other * sin(turn)) * sqrt(randf()) * target.radius()
		var hit := target.pick(eye, (middle + aside - eye).normalized())
		if not hit.is_empty():
			return hit.point
	return target.parts.pick_random().center()


## Circles the player and shoots, never quite predictable.
func attack(delta: float, quarry: Dictionary, others: Array) -> void:
	var place := aim(delta, quarry)
	_weave_wait -= delta
	if _weave_wait <= 0.0:
		_weave_wait = randf_range(2.0, 5.0)
		_weave = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
	var to: Vector3 = quarry.at - at()
	var far := to.length()
	var way := to / maxf(far, 0.01)
	var near: float = 45.0 + (quarry.ship.radius() if quarry.ship else 0.0)
	var wanted: Vector3 = quarry.v + (_weave - way * _weave.dot(way)) * 10.0
	if far > near * 2.0:
		wanted += way * minf(45.0, (far - near) * 0.25)
	elif far < near:
		wanted -= way * 10.0
	fly(clear_of(wanted, others), place - at(), ship.global_basis.y)


## The pilot is dead and the ship is not: nobody holds the controls any more and the throttle goes
## back to 0. All else, the dampers too, stays as it was.
func drop_controls() -> void:
	ship.move_input = Vector3.ZERO
	ship.turn_input = Vector3.ZERO
	ship.trigger = false
	ship.cruise = 0.0


## Lets go of everything, for whoever takes the ship next.
func leave() -> void:
	if is_instance_valid(ship):
		ship.move_input = Vector3.ZERO
		ship.turn_input = Vector3.ZERO
		ship.trigger = false
		ship.dampers = true
		ship.weapon = ""
