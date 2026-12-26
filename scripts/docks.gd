class_name Docks
extends RefCounted
## Connectors: two of them, on two ships, hold on to each other. Ships that are connected stay
## bodies of their own, tied together by a joint of the physics engine, so letting go is only
## taking that joint away. Whoever has the controls flies them all; the flight computers of the
## others wait, see Ship.led and Ship.haul().
##
## While they are connected, the lighter ship hands its ore to the heavier one, and gets
## propellant from it. Both go through the pipes that lead to the connectors.

signal message(text: String)

const REACH := 3.0 # metres between two connectors that can take hold of each other
const LEAN := 0.7 # radians that they may be off from facing each other
const SLOW := 3.0 # m/s
const SEEN := 40.0 # metres from which the pilot is told how far it is
const GAP := 0.01 # between two that are locked
const PULL := 1.6 # m/s, the fastest that one is drawn in
const TURN := 0.8 # rad/s
const PUSH := 0.5 # m/s when they let go
const PATIENCE := 9.0 # seconds to be drawn in
const EVERY := 0.25 # seconds between loads of cargo
const ORE := 25 # kg in a load
const FUEL := 60.0 # litres in a load
const KEEP := 0.25 # share of its propellant that the larger ship keeps for itself
const DEFAULTS := {"ore": true, "fuel": true, "drone": false} # drone: whether the ship comes with one here, see Carriers

var links: Array[Link] = []
var _flight: Flight
var _wait := 0.0


## Two connectors that hold each other. `b` is on the ship that is drawn in.
class Link:
	var a: Ship
	var b: Ship
	var pa: Part
	var pb: Part
	var quarter := 0 # how far b is turned, in quarter turns
	var locked := false
	var joint := RID()
	var made := [] # what the joint was made for
	var time := 0.0
	var lost := 0 # steps that a connector could not be found
	var ore := 0 # moved since it was last told
	var fuel := 0.0
	var idle := 0.0
	var quiet := false # between ships of others, of which nobody is told

	func has(ship: Ship) -> bool:
		return a == ship or b == ship

	func other(ship: Ship) -> Ship:
		return b if ship == a else a

	func part_of(ship: Ship) -> Part:
		return pa if ship == a else pb

	## Where b's ship space is, in the world, when they are locked.
	func goal() -> Transform3D:
		return a.global_transform * pa.xform * Docks.mate(quarter) * pb.xform.affine_inverse()


func _init(flight: Flight) -> void:
	_flight = flight


static func clean(data: Variant) -> Dictionary:
	var out := DEFAULTS.duplicate()
	for key: String in out:
		if data is Dictionary and data.get(key) is bool:
			out[key] = data[key]
	return out


## Where the other connector sits, in the space of one: face to face with it.
static func mate(quarter: int) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, quarter * PI / 2.0) * Basis(Vector3.UP, PI), Vector3(0, 0, -(Parts.DEFS.dock.size as Vector3).z - GAP))


# --- What there is ---------------------------------------------------------------------------

func link_of(part: Part) -> Link:
	for l in links:
		if l.pa == part or l.pb == part:
			return l
	return null


## The links with both ships there. While a ship breaks, one of them can be missing for a moment.
func _whole() -> Array[Link]:
	return links.filter(func(l: Link) -> bool: return l.lost == 0 and is_instance_valid(l.a) and is_instance_valid(l.b))


## Every ship that is connected to this one, by whatever way, itself included.
func cluster(ship: Ship) -> Array[Ship]:
	var out: Array[Ship] = [ship]
	var i := 0
	while i < out.size():
		for l in _whole():
			if l.locked and l.has(out[i]) and not l.other(out[i]) in out:
				out.append(l.other(out[i]))
		i += 1
	return out


static func can_hold(ship: Ship) -> bool:
	return not ship.docks.is_empty() and not ship is Fixed and not ship.has_meta("npc") and not ship.freeze


## The nearest free connector of another ship: {"own", "ship", "part", "gap", "angle", "speed",
## "quarter", "ready"}, or nothing. With `only` it is for that connector.
func nearest(ship: Ship, only: Part = null) -> Dictionary:
	var best := {}
	if not can_hold(ship):
		return best
	var mine := ship.docks.filter(func(p: Part) -> bool: return link_of(p) == null and (only == null or p == only))
	if mine.is_empty():
		return best
	var together := cluster(ship)
	for other: Ship in _flight.ships():
		if other in together or not can_hold(other) or _whole().any(func(l: Link) -> bool: return l.has(ship) and l.has(other)):
			continue
		if other.world_center().distance_to(ship.world_center()) > other.radius() + ship.radius() + SEEN:
			continue
		for theirs in other.docks:
			if link_of(theirs):
				continue
			for own: Part in mine:
				var here := (ship.global_transform * own.xform).affine_inverse() * other.global_transform * theirs.xform
				var gap := here.origin.distance_to(mate(0).origin)
				if gap > SEEN or gap >= best.get("gap", INF):
					continue
				var at := other.to_global(theirs.xform.origin)
				best = {"own": own, "ship": other, "part": theirs, "gap": gap, "angle": here.basis.z.angle_to(Vector3.FORWARD),
					"speed": (Astronaut._velocity_at(other, at) - Astronaut._velocity_at(ship, at)).length(), "quarter": _quarter(here.basis)}
				best["ready"] = gap < REACH and best.angle < LEAN and best.speed < SLOW
	return best


## The quarter turn that is closest to how the other one is turned.
static func _quarter(turned: Basis) -> int:
	var best := 0
	for q in 4:
		if mate(q).basis.x.dot(turned.x) > mate(best).basis.x.dot(turned.x):
			best = q
	return best


static func title(ship: Ship) -> String:
	return ship.get_meta("name", "the other ship")


## What the key would do for the ship you fly, or how far there is still to go.
func prompt(ship: Ship) -> String:
	if ship == null or ship.docks.is_empty():
		return ""
	var pulling := _whole().filter(func(l: Link) -> bool: return l.has(ship) and not l.locked)
	if not pulling.is_empty():
		return "Connecting to %s      P  let go" % title(pulling[0].other(ship))
	var near := nearest(ship)
	if near.get("ready", false):
		return "P  connect to %s" % title(near.ship)
	if not near.is_empty():
		var trouble := "too fast, %.1f m/s" % near.speed if near.gap < REACH and near.speed >= SLOW else "%.1f m/s" % near.speed
		return "Connector of %s      %.1f m      %d° off      %s" % [title(near.ship), near.gap, roundi(rad_to_deg(near.angle)), trouble]
	var mine := _whole().filter(func(l: Link) -> bool: return l.has(ship))
	return "" if mine.is_empty() else "P  disconnect %s" % title(mine[-1].other(ship))


## The same for a connector that somebody looks at.
func prompt_at(ship: Ship, part: Part) -> String:
	var l := link_of(part)
	if l in _whole():
		return "P  disconnect %s" % title(l.other(ship))
	var near := nearest(ship, part)
	return "P  connect to %s" % title(near.ship) if near.get("ready", false) else "No other connector within %d m of this one" % REACH


# --- Holding on and letting go ----------------------------------------------------------------

## The P key. In the seat it is for the whole ship: a connector that is close goes first, and
## then the last one that was connected. Returns whether there was anything to do.
func toggle(ship: Ship, part: Part = null) -> bool:
	var held := _whole().filter(func(l: Link) -> bool: return l.has(ship) and (part == null or l.pa == part or l.pb == part))
	var pulling := held.filter(func(l: Link) -> bool: return not l.locked)
	var near := nearest(ship, part) if pulling.is_empty() else {}
	if near.get("ready", false):
		connect_to(ship, near)
	elif not held.is_empty():
		var l: Link = pulling[0] if not pulling.is_empty() else held[-1]
		message.emit("Disconnected from %s" % title(l.other(ship)))
		release(l)
	else:
		if not ship.docks.is_empty():
			message.emit("No connector close enough: it has to face another one within %d m" % REACH)
		return false
	return true


func connect_to(ship: Ship, near: Dictionary) -> void:
	var l := Link.new()
	l.a = ship
	l.pa = near.own
	l.b = near.ship
	l.pb = near.part
	if _weight(cluster(ship)) < _weight(cluster(near.ship)): # the light one is drawn in
		l.a = near.ship
		l.pa = near.part
		l.b = ship
		l.pb = near.own
	l.quarter = _quarter((l.a.global_basis * l.pa.xform.basis).inverse() * l.b.global_basis * l.pb.xform.basis)
	links.append(l)
	_flight.sound.play("remove", l.a.to_global(l.pa.xform.origin), l.a, -4.0, 0.7)


## Two that are where they belong already, for a saved game.
func lock_now(a: Ship, pa: Part, b: Ship, pb: Part, quarter: int) -> void:
	var l := Link.new()
	l.a = a
	l.pa = pa
	l.b = b
	l.pb = pb
	l.quarter = quarter
	l.quiet = b.has_meta("npc")
	links.append(l)
	_lock(l)


static func _weight(some: Array[Ship]) -> float:
	return some.reduce(func(sum: float, s: Ship) -> float: return sum + s.mass, 0.0)


func release(l: Link) -> void:
	links.erase(l)
	_untie(l)
	for s: Variant in [l.a, l.b]: # if it holds on to more, _share_controls() sorts that out
		_free(s)
	if l.locked and is_instance_valid(l.a) and is_instance_valid(l.b) and l.a != l.b and l.a.parts.has(l.pa) and l.b.parts.has(l.pb):
		var way := (l.a.global_basis * l.pa.xform.basis * Vector3.FORWARD).normalized()
		var one := cluster(l.a)
		var two := cluster(l.b)
		if not l.b in one: # they may be connected some other way
			var all := _weight(one) + _weight(two)
			for s in one:
				s.linear_velocity -= way * PUSH * _weight(two) / all
			for s in two:
				s.linear_velocity += way * PUSH * _weight(one) / all
		_flight.sound.play("joint", l.a.to_global(l.pa.xform.origin), l.a, 0.0, 0.7)


func clear() -> void:
	for l in links.duplicate():
		_untie(l)
	links.clear()


func _untie(l: Link) -> void:
	if l.joint.is_valid():
		PhysicsServer3D.free_rid(l.joint)
	l.joint = RID()
	l.made = []


## Drops all links of a ship that is taken away.
func forget(ship: Ship) -> void:
	for l in links.duplicate():
		if l.has(ship):
			_untie(l)
			links.erase(l)
			_free(l.a)
			_free(l.b)


## A ship leaves the world, and its body with it: the joint has to go first.
func _gone(ship: Ship) -> void:
	for l in links:
		if l.has(ship):
			_untie(l)


## Puts the lighter side exactly in place, and ties the two together.
func _lock(l: Link) -> void:
	var shift := l.goal() * l.b.global_transform.affine_inverse()
	for s in _side(l):
		s.global_transform = (shift * s.global_transform).orthonormalized()
		s.reset_physics_interpolation()
		s.linear_velocity = Astronaut._velocity_at(l.a, s.world_center())
		s.angular_velocity = l.a.angular_velocity
	l.locked = true
	_tie(l)


## What moves when b is drawn in.
func _side(l: Link) -> Array[Ship]:
	return cluster(l.b) if not l.locked else [l.b] as Array[Ship]


func _tie(l: Link) -> void:
	var now := [l.a, l.b, l.pa.xform, l.pb.xform, l.a.center_of_mass, l.b.center_of_mass]
	if l.made == now or l.a._editing or l.b._editing: # taken out of the world for a moment
		return
	_untie(l)
	l.made = now
	for s: Ship in [l.a, l.b]:
		if not s.tree_exiting.is_connected(_gone):
			s.tree_exiting.connect(_gone.bind(s))
		s.sleeping = false
	l.joint = PhysicsServer3D.joint_create()
	fix(l.joint, l.a, l.pa.xform * mate(l.quarter), l.b, l.pb.xform)
	PhysicsServer3D.joint_disable_collisions_between_bodies(l.joint, true)


## Makes a joint that keeps a place on one ship where a place on another one is.
static func fix(joint: RID, a: Ship, at: Transform3D, b: Ship, place: Transform3D) -> void:
	PhysicsServer3D.joint_make_generic_6dof(joint, a.get_rid(), at, b.get_rid(), place)
	for axis in 3:
		for flag: int in [PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_LINEAR_LIMIT, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_LIMIT]:
			PhysicsServer3D.generic_6dof_joint_set_flag(joint, axis, flag, true)
		for limit: int in [PhysicsServer3D.G6DOF_JOINT_LINEAR_LOWER_LIMIT, PhysicsServer3D.G6DOF_JOINT_LINEAR_UPPER_LIMIT, PhysicsServer3D.G6DOF_JOINT_ANGULAR_LOWER_LIMIT, PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT]:
			PhysicsServer3D.generic_6dof_joint_set_param(joint, axis, limit, 0.0)


# --- Every step ----------------------------------------------------------------------------

## Called after the pilot's hands were read and before the ships move.
func step(delta: float) -> void:
	for l in links.duplicate():
		if not _find(l):
			continue
		if l.locked:
			_tie(l)
		else:
			_draw_in(l, delta)
	_share_controls()
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		for l in _whole():
			if l.locked:
				_pass_on(l)
		_light_up()


## Ships break, and are welded together: finds out where the connectors are now.
func _find(l: Link) -> bool:
	const STEPS := 5 # a piece that broke off is not in the world at once
	var ships: Array = []
	for side in 2:
		var ship: Variant = l.a if side == 0 else l.b
		var part := l.pa if side == 0 else l.pb
		if is_instance_valid(ship) and not ship.is_queued_for_deletion() and ship.parts.has(part):
			continue
		if ships.is_empty():
			ships = _flight.ships()
		var now := ships.filter(func(s: Ship) -> bool: return s.parts.has(part))
		if now.is_empty():
			l.lost += 1
			_untie(l)
			if l.lost > STEPS:
				_free(l.a)
				_free(l.b)
				links.erase(l)
				if not l.quiet:
					message.emit("A connector is gone")
			return false
		_free(ship)
		if side == 0:
			l.a = now[0]
		else:
			l.b = now[0]
	l.lost = 0
	if l.a == l.b: # welded together meanwhile
		_untie(l)
		links.erase(l)
		_free(l.a)
		return false
	return true


func _free(ship: Variant) -> void:
	if is_instance_valid(ship):
		ship.led = false
		ship.haul({})


## Draws b towards its place: straight in front first, then in.
func _draw_in(l: Link, delta: float) -> void:
	l.time += delta
	var goal := l.goal()
	var way := (l.a.global_basis * l.pa.xform.basis * Vector3.FORWARD).normalized()
	var turn := Quaternion((goal.basis * l.b.global_basis.inverse()).orthonormalized())
	var angle := turn.get_angle()
	if angle > PI:
		angle -= TAU
	var here := l.b.to_global(l.pb.xform.origin)
	var there := goal * l.pb.xform.origin
	var off := there - here
	var aside := (off - way * off.dot(way)).length()
	if off.length() < 0.05 and absf(angle) < 0.03:
		_lock(l)
		message.emit("Connected to %s" % title(l.b if _flight.flown() == l.a else l.a))
		_flight.sound.play("joint", here, l.a, 2.0, 0.55)
		_flight.sound.play("place", here, l.a, 0.0, 0.6)
		return
	if l.time > PATIENCE or off.length() > REACH * 2.0:
		links.erase(l)
		_free(l.a)
		_free(l.b)
		message.emit("Could not connect: something is in the way")
		return
	off += way * minf(aside * 1.2 + absf(angle) * 1.2, 1.0)
	var spin := l.a.angular_velocity + (turn.get_axis() * clampf(angle * 3.0, -TURN, TURN) if absf(angle) > 0.0005 else Vector3.ZERO)
	var speed := Astronaut._velocity_at(l.a, here) + (off * 3.0).limit_length(PULL)
	for s in _side(l):
		s.sleeping = false
		s.angular_velocity = s.angular_velocity.move_toward(spin, 3.0 * delta)
		s.linear_velocity = s.linear_velocity.move_toward(speed + spin.cross(s.world_center() - here), 6.0 * delta)


## One ship of those that are connected flies them all: the one with somebody at the
## controls, or else the heaviest that has a flight computer.
func _share_controls() -> void:
	var seen := {}
	for l in _whole():
		for one: Ship in [l.a, l.b]:
			if seen.has(one):
				continue
			var all := cluster(one)
			for s in all:
				seen[s] = true
			var head: Ship = null
			for s in all:
				if s.has_type("core") and (head == null or s.mass + (1e9 if s.manned else 0.0) > head.mass + (1e9 if head.manned else 0.0)):
					head = s
			for s in all:
				s.led = s != head
				if s.led:
					s.cruise = 0.0
					s.trigger = false
					s.haul({})
			if head:
				head.haul(_train(head, all) if all.size() > 1 else {})
	for l in _whole(): # what is drawn in does not steer against it
		if not l.locked:
			for s in _side(l):
				s.led = true


## The mass, middle and resistance to turning of several ships as one, in the space of `head`.
static func _train(head: Ship, all: Array[Ship]) -> Dictionary:
	var total := _weight(all)
	var into := head.global_transform.affine_inverse()
	var middle := Vector3.ZERO
	for s in all:
		middle += into * s.world_center() * s.mass / total
	var moment := Vector3.ZERO
	for s in all:
		var r := into * s.world_center() - middle
		var b := into.basis * s.global_basis
		for a in 3:
			var row := Vector3(b.x[a], b.y[a], b.z[a])
			moment[a] += s.inertia.dot(row * row) + s.mass * (r.length_squared() - r[a] * r[a])
	return {"mass": total, "center": middle, "inertia": moment}


# --- Cargo and propellant ----------------------------------------------------------------------

## Crates of other ships that a pipe leads to from this part, by way of connectors.
func crates_beyond(part: Part, ship: Ship) -> Array[Part]:
	var out: Array[Part] = []
	var been := [ship]
	_look_beyond(part, ship, out, been)
	return out


func _look_beyond(part: Part, ship: Ship, out: Array[Part], been: Array) -> void:
	for l in _whole():
		if not l.locked or not l.has(ship) or l.other(ship) in been:
			continue
		# The seat sees all storage, so it needs no pipe of its own. A chest is only itself.
		if part.type == "chest" or part.type != "seat" and ship.wired and ship._nets.pipe.get(part, 0) != ship._nets.pipe.get(l.part_of(ship), -1):
			continue
		var other := l.other(ship)
		been.append(other)
		out.append_array(other.crates_for(l.part_of(other)))
		_look_beyond(l.part_of(other), other, out, been)


## One load of ore from the lighter ship to the heavier one, and one of propellant the other way.
func _pass_on(l: Link) -> void:
	var big := l.a if l.a.mass >= l.b.mass else l.b
	var small := l.other(big)
	var ore := 0
	var fuel := 0.0
	if l.pa.setup.ore and l.pb.setup.ore:
		ore = _move_ore(small.crates_for(l.part_of(small)), big.crates_for(l.part_of(big)))
	if l.pa.setup.fuel and l.pb.setup.fuel:
		fuel = _move_fuel(big.tanks_for(l.part_of(big)), small.tanks_for(l.part_of(small)))
	l.ore += ore
	l.fuel += fuel
	if ore > 0 or fuel > 0.0:
		l.idle = 0.0
		if fuel > 0.0: # engines that ran dry answer again
			small.balance()
		return
	l.idle += EVERY
	if l.idle < 1.0:
		return
	if l.ore > 0:
		message.emit("%s kg of ore went to %s" % [Market.number(l.ore), title(big)])
	if l.fuel >= 1.0:
		message.emit("%s got %s L of propellant" % [title(small).capitalize() if not small.has_meta("name") else title(small), Market.number(roundi(l.fuel))])
	l.ore = 0
	l.fuel = 0.0


static func _move_ore(from: Array, to: Array) -> int:
	for crate in from:
		for i in crate.store.slots.size():
			var id: String = crate.store.slots[i].get("id", "")
			if id.is_empty() or not Items.is_ore(id):
				continue
			for other in to:
				var most := mini(mini(ORE, crate.store.slots[i].count), other.store.room(id))
				if most > 0:
					crate.store.take(i, most)
					other.store.add(id, most)
					return most
	return 0


static func _move_fuel(from: Array, to: Array) -> float:
	if from.is_empty() or to.is_empty():
		return 0.0
	var each := Parts.stat("tank", "fuel")
	var spare := Ship._fuel_in(from) - each * from.size() * KEEP
	var room := each * to.size() - Ship._fuel_in(to)
	var most := minf(FUEL, minf(spare, room))
	if most < 0.5:
		return 0.0
	var left := most
	for tank in from:
		var some := minf(tank.fuel, left)
		tank.fuel -= some
		left -= some
	left = most
	for tank in to:
		var some := minf(each - tank.fuel, left)
		tank.fuel += some
		left -= some
	return most


# --- Looks -----------------------------------------------------------------------------------

## The lamps on every connector: blue while it waits, amber when another one is in reach or
## being drawn in, green when it is locked.
func _light_up() -> void:
	for ship: Ship in _flight.ships():
		for part in ship.docks:
			var l := link_of(part)
			var color := "a_led"
			if l:
				color = "a_green" if l.locked else "a_amber"
			elif nearest(ship, part).get("ready", false):
				color = "a_amber"
			if part.node and part.node.get_meta("lamps", "") != color:
				part.node.set_meta("lamps", color)
				for i in part.node.mesh.get_surface_count():
					if part.node.mesh.surface_get_material(i).resource_name == "a_led":
						part.node.set_surface_override_material(i, Looks.paint(color))


# --- Saving ------------------------------------------------------------------------------------

## [ship, place of its connector, the other ship, place, quarter turns], with numbers for ships.
func to_data(ships: Array) -> Array:
	var out := []
	for l in _whole():
		if l.locked and l.a in ships and l.b in ships:
			var p := l.pa.xform.origin
			var q := l.pb.xform.origin
			out.append([ships.find(l.a), p.x, p.y, p.z, ships.find(l.b), q.x, q.y, q.z, l.quarter])
	return out


func from_data(data: Variant, ships: Array[Ship]) -> void:
	for d: Variant in data if data is Array else []:
		if not Ship._numbers(d, 9) or d[0] < 0 or d[4] < 0 or d[0] >= ships.size() or d[4] >= ships.size() or int(d[0]) == int(d[4]):
			continue
		var a := ships[int(d[0])]
		var b := ships[int(d[4])]
		var pa := _at(a, Vector3(d[1], d[2], d[3]))
		var pb := _at(b, Vector3(d[5], d[6], d[7]))
		if pa and pb and link_of(pa) == null and link_of(pb) == null and not b in cluster(a):
			lock_now(a, pa, b, pb, posmod(int(d[8]), 4))


static func _at(ship: Ship, place: Vector3) -> Part:
	for part in ship.docks:
		if part.xform.origin.distance_to(place) < 0.05:
			return part
	return null
