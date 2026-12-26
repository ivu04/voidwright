class_name Carriers
extends RefCounted
## Drones that ride on the connectors of a bigger ship. Any ship with a flight computer and no
## seat counts as one while it is connected to the ship you fly: one key lets all of them go,
## and calls them back. Out there they attack whoever the PDCs of their ship may shoot at (see
## Gunnery.foes_of()), stay near it while there is nobody, and come back to their own connector.
##
## The fighters of the factions ride on their frigates in the same way, but with someone in
## them; Encounters flies those once they are let go.

signal message(text: String)

const NAME := "Drone"
const REACH := 900.0 # metres from their ship that they go after somebody
const CLEAR := 2.5 # seconds that they only move away from where they were
const OUT := 9.0 # m/s while they do
const NEAR := 14.0 # metres in front of the connector where they line up to come back
const CLOSE := 2.6 # and from where the connector draws them in
const SPREAD := 34.0 # how far they stay from their ship when nobody is there

var wings: Array[Wing] = []
var _flight: Flight
var _to_make: Array = [] # [ship, connector] that still get their drone, one after the other
var _leaving := {} # ship -> [seconds left, the ship it left, which way, in the space of that ship]


## A drone that is out, and where it belongs.
class Wing:
	var ship: Ship
	var home: Ship
	var dock: Part # on home
	var own: Part # on the drone
	var pilot: Pilot
	var back := false # called back
	var wait := 0.0


func _init(flight: Flight) -> void:
	_flight = flight


func clear() -> void:
	wings.clear()
	_to_make.clear()
	_leaving.clear()


# --- Berths -----------------------------------------------------------------------------------

## Puts a drone on every connector that is set to carry one, once its ship is in the world.
## With `slowly` they come one after the other, so that the game does not stall.
func outfit(home: Ship, slowly := false) -> void:
	for dock: Part in home.docks:
		if dock.setup.get("drone", false):
			if slowly:
				_to_make.append([home, dock])
			else:
				_make(home, dock)


func _make(home: Ship, dock: Part) -> void:
	if not home.parts.has(dock) or _flight.docks.link_of(dock) != null:
		return
	var drone := CapitalShip.new_drone()
	if not berth(home, dock, drone):
		drone.free()


## Puts a ship that is not in the world yet on a connector of one that is. Returns whether it has a connector for that.
func berth(home: Ship, dock: Part, rider: Ship) -> bool:
	if rider.docks.is_empty():
		return false
	var own := rider.docks[0]
	var quarter := _best_quarter(dock, own)
	_flight.take_in(rider, home.global_transform * _seat(dock, own, quarter))
	_flight.docks.lock_now(home, dock, rider, own, quarter)
	return true


## Where a rider is on its connector, in the space of the ship that carries it.
static func _seat(dock: Part, own: Part, quarter: int) -> Transform3D:
	return dock.xform * Docks.mate(quarter) * own.xform.affine_inverse()


## The way to turn it so that both ships look the same way.
static func _best_quarter(dock: Part, own: Part) -> int:
	var best := 0
	for q in 4:
		if _seat(dock, own, q).basis.z.z > _seat(dock, own, best).basis.z.z + 0.01:
			best = q
	return best


## The drones that ride on a ship: [[drone, the connector of the ship, its own]].
func riders(home: Ship) -> Array:
	var out := []
	for l in _flight.docks.links:
		if l.locked and l.has(home) and is_instance_valid(l.a) and is_instance_valid(l.b):
			var other := l.other(home)
			if other != home and other.has_type("core") and not other.has_type("seat") and not other.has_meta("npc"):
				out.append([other, l.part_of(home), l.part_of(other)])
	return out


func out_from(home: Ship) -> Array[Wing]:
	return wings.filter(func(w: Wing) -> bool: return is_same(w.home, home) and is_instance_valid(w.ship))


# --- Orders -------------------------------------------------------------------------------------

## The key: lets them go, or calls them back when they are out.
func order(home: Ship) -> void:
	_adopt(home)
	var here := riders(home)
	var away := out_from(home)
	if not here.is_empty():
		for r: Array in here:
			launch(home, r[1], r[0], r[2])
		message.emit("%d drone%s launched" % [here.size(), "" if here.size() == 1 else "s"])
		if home.targeters.is_empty():
			message.emit("The drones have no targets without a targeting computer")
	elif not away.is_empty():
		var back := not away.all(func(w: Wing) -> bool: return w.back)
		for w in away:
			w.back = back
		message.emit("Drones are coming back" if back else "Drones stay out")
	else:
		message.emit("No drones on this ship")


## Drones that float about without orders, after a saved game was loaded, fly to the free berths.
func _adopt(home: Ship) -> void:
	for dock: Part in home.docks:
		if not dock.setup.get("drone", false) or _flight.docks.link_of(dock) != null or wings.any(func(w: Wing) -> bool: return w.dock == dock):
			continue
		for s: Ship in _flight.ships():
			if s.get_meta("name", "") == NAME and not s.docks.is_empty() and not s.has_meta("npc") and _flight.docks.link_of(s.docks[0]) == null \
					and not wings.any(func(w: Wing) -> bool: return w.ship == s) and s.world_center().distance_to(home.world_center()) < REACH:
				_send(home, dock, s, s.docks[0])
				break


func launch(home: Ship, dock: Part, drone: Ship, own: Part) -> void:
	_send(home, dock, drone, own)
	let_go(drone)


func _send(home: Ship, dock: Part, drone: Ship, own: Part) -> void:
	var w := Wing.new()
	w.ship = drone
	w.home = home
	w.dock = dock
	w.own = own
	w.pilot = Pilot.new(drone, _flight)
	w.pilot.allies = [home]
	wings.append(w)


## Lets a ship go from whatever it rides on. Until it is clear, away() flies it.
func let_go(rider: Ship) -> void:
	for l in _flight.docks.links.duplicate():
		if l.locked and l.has(rider):
			var home: Ship = l.other(rider)
			_leaving[rider] = [CLEAR, home, l.part_of(home).xform.basis * Vector3.FORWARD]
			_flight.docks.release(l)


## Whether a ship is still busy with getting away from its berth, which this does for it.
func away(pilot: Pilot, delta: float) -> bool:
	if not _leaving.has(pilot.ship):
		return false
	var l: Array = _leaving[pilot.ship]
	l[0] -= delta
	if l[0] <= 0.0 or not is_instance_valid(l[1]):
		_leaving.erase(pilot.ship)
		return false
	var home: Ship = l[1]
	pilot.ship.trigger = false
	pilot.fly(home.linear_velocity + (home.global_basis * l[2]).normalized() * OUT, -pilot.ship.global_basis.z, pilot.ship.global_basis.y)
	return true


# --- Every step ----------------------------------------------------------------------------------

func step(delta: float) -> void:
	if not _to_make.is_empty() and Engine.get_physics_frames() % 12 == 0:
		var next: Array = _to_make.pop_front()
		if is_instance_valid(next[0]) and not next[0].is_queued_for_deletion():
			_make(next[0], next[1])
	for ship: Variant in _leaving.keys():
		if not is_instance_valid(ship):
			_leaving.erase(ship)
	var all := _flight.ships()
	for w: Wing in wings.duplicate():
		if not is_instance_valid(w.ship) or w.ship.is_queued_for_deletion() or not w.ship.has_type("core"):
			wings.erase(w)
		elif _flight.flown() == w.ship: # somebody else has it now
			w.pilot.leave()
			wings.erase(w)
		elif _docked(w):
			w.pilot.leave()
			wings.erase(w)
		elif not away(w.pilot, delta):
			_fly(w, delta, all)


func _docked(w: Wing) -> bool:
	var l := _flight.docks.link_of(w.own)
	return l != null and l.locked


func _fly(w: Wing, delta: float, all: Array) -> void:
	w.ship.trigger = false
	if not is_instance_valid(w.home) or not w.home.has_type("core"): # nothing to come back to
		w.pilot.fly(Vector3.ZERO, -w.ship.global_basis.z, w.ship.global_basis.y)
		return
	w.pilot.allies.assign([w.home] + out_from(w.home).map(func(o: Wing) -> Ship: return o.ship))
	if w.back:
		_come_back(w, delta, all)
		return
	var best := {}
	for foe: Dictionary in _flight.gunnery.foes_of(w.home):
		if foe.ship and foe.at.distance_to(w.home.world_center()) < REACH and (best.is_empty() or foe.at.distance_to(w.pilot.at()) < best.at.distance_to(w.pilot.at())):
			best = foe
	if not best.is_empty():
		w.pilot.attack(delta, best, all)
		return
	var side := (w.home.global_basis * _way_out(w)).normalized()
	var place := w.home.to_global(w.dock.xform.origin) + side * SPREAD
	w.pilot.fly(w.pilot.clear_of(w.pilot.towards(place, 30.0, w.home.linear_velocity), all, [w.home]), -w.home.global_basis.z, w.home.global_basis.y)


func _way_out(w: Wing) -> Vector3:
	return (w.dock.xform.basis * Vector3.FORWARD).normalized()


## Lines up in front of its connector, moves in, and lets that do the rest.
func _come_back(w: Wing, delta: float, all: Array) -> void:
	if not w.home.parts.has(w.dock) or not w.ship.parts.has(w.own):
		w.back = false
		message.emit("A drone has lost its connector")
		return
	var held := _flight.docks.link_of(w.own)
	if held != null: # being drawn in
		return
	if _flight.docks.link_of(w.dock) != null: # someone else is there
		w.back = false
		message.emit("The berth of a drone is taken")
		return
	var goal := w.home.global_transform * _seat(w.dock, w.own, _best_quarter(w.dock, w.own))
	var side := (w.home.global_basis * _way_out(w)).normalized()
	var spot := goal * w.ship.center_of_mass
	var off := w.pilot.at() - spot
	var before := off.dot(side)
	var aside := (off - side * before).length()
	var carried := Astronaut._velocity_at(w.home, spot)
	var turned := (w.ship.global_basis.orthonormalized().inverse() * goal.basis.orthonormalized()).get_rotation_quaternion().get_angle()
	w.wait -= delta
	if before < NEAR * 0.7 and aside > 2.5: # around the ship first, not through it
		var around := (off - side * before).normalized() * (w.home.radius() + 12.0)
		w.pilot.fly(w.pilot.towards(spot + around + side * NEAR * 2.0, 25.0, carried) if before < 0.0 else w.pilot.towards(w.pilot.at() + side * NEAR, 12.0, carried), -goal.basis.z, goal.basis.y)
		return
	var stop := NEAR if aside > 0.8 or absf(wrapf(turned, -PI, PI)) > 0.15 else CLOSE * 0.8
	var far := off.length()
	var most := 30.0 if far > NEAR * 3.0 else 6.0 if far > NEAR * 1.2 else 2.0
	var wanted := w.pilot.towards(spot + side * stop, most, carried)
	w.pilot.fly(w.pilot.clear_of(wanted, all, [w.home]) if far > NEAR * 2.0 else wanted, -goal.basis.z, goal.basis.y)
	if w.wait <= 0.0 and stop < NEAR and before < CLOSE:
		w.wait = 2.0
		_flight.docks.connect_to(w.home, {"own": w.dock, "ship": w.ship, "part": w.own})
