class_name Feet
extends RefCounted
## Magnetic landing feet. The pilot switches them on with L. Close to anything solid, they draw the
## ship in and line it up, and then hold it there with a joint of the physics engine until L is
## pressed again. Whatever holds the astronaut's boots holds them too: hulls, stations and rock.
## A foot is a plate with Part.foot set; it points away from the middle of its ship.

signal message(text: String)

const REACH := 1.5 # metres from which they pull
const LEAN := 0.6 # radians that the ship may be off from standing straight
const SLOW := 3.0 # m/s
const PULL := 1.0 # m/s, the fastest that the ship is drawn in
const TURN := 0.5 # rad/s
const NEAR := 0.3 # metres that a foot may be off the ground and still hold, for the ground is uneven
const SETTLE := 0.4 # seconds without getting any closer, after which the ship stands as well as it can
const EVERY := 0.25 # seconds between looks at whether there is still something to hold on to
const LAMPS := ["a_led", "a_amber", "a_green"] # waiting, pulling, holding

var _flight: Flight
var _grips := {} # Ship -> Grip, for every ship whose feet are on


class Grip:
	var feet: Array[Part] = []
	var revision := -1 # of the ship when they were counted
	var lamps: Array[MeshInstance3D] = []
	var state := -1 # number in LAMPS
	var on: Ship # what they hold on to or pull towards
	var place := Transform3D() # of the ship, in the space of that
	var joint := RID()
	var made := [] # what the joint was made for
	var best := INF # how far off it was at the least
	var still := 0.0 # seconds since then
	var wait := 0.0
	var resting: Array[Ship] = [] # whose engines rest while this holds


func _init(flight: Flight) -> void:
	_flight = flight


static func clean(data: Variant) -> float:
	return clampf(float(data), 0.0, 1.0) if data is float or data is int else 0.0


static func of(ship: Ship) -> Array[Part]:
	return ship.parts.filter(func(p: Part) -> bool: return p.foot > 0.0)


## Which way a foot points, in ship space.
static func _down(ship: Ship, foot: Part) -> Vector3:
	var way := foot.xform.basis.y.normalized()
	return way if way.dot(foot.center() - ship.center_of_mass) > 0.0 else -way


# --- Switching ------------------------------------------------------------------------------

## The L key.
func toggle(ship: Ship) -> void:
	if _grips.has(ship):
		var held := ship.held
		forget(ship)
		message.emit("Landing feet let go" if held else "Landing feet off")
		if held:
			_flight.sound.play("joint", ship.world_center(), ship, -2.0, 0.8)
	elif switch_on(ship):
		message.emit("Landing feet on: come within %.1f m of a surface, feet first" % REACH)
	else:
		message.emit("This ship has no magnetic landing feet")


func switch_on(ship: Ship) -> bool:
	if of(ship).is_empty() or ship is Fixed:
		return false
	_grips[ship] = Grip.new()
	ship.feet_on = true
	if not ship.tree_exiting.is_connected(_gone):
		ship.tree_exiting.connect(_gone.bind(ship))
	return true


## Switches the feet of a ship off, and lets go of it where others stand on it.
func forget(ship: Ship) -> void:
	_gone(ship)
	var g: Grip = _grips.get(ship)
	if g:
		_let_go(ship, g)
		_dark(g)
		_grips.erase(ship)
	ship.feet_on = false


func clear() -> void:
	for ship: Variant in _grips:
		_untie(_grips[ship])
	_grips.clear()


## A ship leaves the world, and its body with it: the joints have to go first.
func _gone(ship: Ship) -> void:
	for one: Variant in _grips:
		if is_same(one, ship) or is_same(_grips[one].on, ship):
			_untie(_grips[one])


func prompt(ship: Ship) -> String:
	var g: Grip = _grips.get(ship)
	if g == null:
		return ""
	if ship.held:
		return "Landing feet hold on      L  let go"
	return "Landing feet pull      L  let go" if g.state == 1 else ""


# --- Every step ------------------------------------------------------------------------------

## Called after the connectors, and before the ships move.
func step(delta: float) -> void:
	for ship: Variant in _grips.keys():
		var g: Grip = _grips[ship]
		if not is_instance_valid(ship) or ship.is_queued_for_deletion():
			_untie(g)
			_grips.erase(ship)
			continue
		if not ship.is_inside_tree() or ship.freeze or ship._editing:
			continue
		if g.revision != ship._revision:
			g.revision = ship._revision
			g.feet = of(ship)
			_dark(g)
			if g.feet.is_empty():
				forget(ship)
				message.emit("The landing feet are gone")
				continue
		if g.on != null and (not is_instance_valid(g.on) or g.on.is_queued_for_deletion() or not g.on.is_inside_tree()):
			_let_go(ship, g)
		if ship.held:
			_hold(ship, g, delta)
		else:
			_draw_in(ship, g, delta)
		_light_up(ship, g)


## What is under the feet: {"on", "points", "ways", "gaps"}, with an entry for each foot that is
## over the ship that most of them are over. Places and directions are in the world.
func _under(ship: Ship, g: Grip, reach: float) -> Dictionary:
	const BACK := 0.05 # metres inside the foot where the rays begin
	var space := ship.get_world_3d().direct_space_state
	var found := {}
	var skip: Array[RID] = []
	for s in _flight.docks.cluster(ship):
		skip.append(s.get_rid())
	for foot in g.feet:
		var way := _down(ship, foot)
		var sole := ship.to_global(foot.xform.origin + way * foot.size.y / 2.0)
		way = (ship.global_basis * way).normalized()
		var query := PhysicsRayQueryParameters3D.create(sole - way * BACK, sole + way * reach, 1, skip)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var node: Node = hit.collider
		while node and not node is Ship:
			node = node.get_parent()
		if node == null:
			continue
		if not found.has(node):
			found[node] = {"on": node, "points": [], "soles": [], "ways": [], "normals": [], "gaps": []}
		var f: Dictionary = found[node]
		f.points.append(hit.position)
		f.soles.append(sole)
		f.ways.append(way)
		f.normals.append(hit.normal)
		f.gaps.append((hit.position - sole).dot(way))
	var best := {}
	for node: Ship in found:
		if best.is_empty() or found[node].points.size() > best.points.size():
			best = found[node]
	return best


## The way out of a surface that goes through these places, the closest there is to `up`.
static func _normal(points: Array, normals: Array, up: Vector3) -> Vector3:
	var sum := Vector3.ZERO
	for i in points.size():
		for j in range(i + 1, points.size()):
			for k in range(j + 1, points.size()):
				var n: Vector3 = (points[j] - points[i]).cross(points[k] - points[i])
				sum += n if n.dot(up) > 0.0 else -n
	if sum.length() < 0.01: # one or two feet, or all in a row
		for n: Vector3 in normals:
			sum += n
	return sum.normalized() if sum.length() > 0.001 else up


## How many feet have to find something before they pull.
static func _enough(g: Grip) -> int:
	return mini(g.feet.size(), 2)


func _draw_in(ship: Ship, g: Grip, delta: float) -> void:
	var found := _under(ship, g, REACH)
	g.state = 0
	if found.is_empty() or found.points.size() < _enough(g):
		_start_again(g)
		return
	var on: Ship = found.on
	var down := Vector3.ZERO
	for way: Vector3 in found.ways:
		down += way
	down = down.normalized()
	var middle := Vector3.ZERO # of the feet
	var gap := 0.0
	for i in found.soles.size():
		middle += found.soles[i] / found.soles.size()
		gap += found.gaps[i] / found.gaps.size()
	var up := _normal(found.points, found.normals, -down)
	var lean := (-down).angle_to(up)
	var ground := Astronaut._velocity_at(on, middle)
	var speed := (Astronaut._velocity_at(ship, middle) - ground).length()
	var away := (ship.global_basis * ship.move_input).dot(-down) > 0.5 # the pilot wants to leave
	if lean > LEAN or speed > SLOW or away:
		_start_again(g)
		return
	g.state = 1
	g.on = on
	var off := gap + lean * 2.0
	g.still += delta
	if off < g.best - 0.01:
		g.best = off
		g.still = 0.0
	if g.still > SETTLE and found.gaps.min() < NEAR:
		_take_hold(ship, g)
		return
	var axis := (-down).cross(up)
	var spin := on.angular_velocity
	if axis.length() > 0.001:
		spin += axis.normalized() * minf(lean * 3.0, TURN)
	var wanted := ground + down * clampf(gap * 3.0, 0.1, PULL)
	for s in _flight.docks.cluster(ship):
		s.sleeping = false
		s.angular_velocity = s.angular_velocity.move_toward(spin, 3.0 * delta)
		s.linear_velocity = s.linear_velocity.move_toward(wanted + spin.cross(s.world_center() - middle), 8.0 * delta)


func _start_again(g: Grip) -> void:
	g.on = null
	g.best = INF
	g.still = 0.0


func _take_hold(ship: Ship, g: Grip) -> void:
	g.place = g.on.global_transform.affine_inverse() * ship.global_transform
	g.wait = EVERY
	g.state = 2
	ship.cruise = 0.0
	for s in _flight.docks.cluster(ship):
		s.linear_velocity = Astronaut._velocity_at(g.on, s.world_center())
		s.angular_velocity = g.on.angular_velocity
	_rest(ship, g, true)
	_tie(ship, g)
	_flight.sound.play("joint", ship.world_center(), ship, 2.0, 0.5)
	_flight.sound.play("place", ship.world_center(), ship, 0.0, 0.6)
	message.emit("Landing feet hold on")


func _hold(ship: Ship, g: Grip, delta: float) -> void:
	g.wait -= delta
	if g.wait <= 0.0: # the ground can be shot, mined or broken away from under it
		g.wait = EVERY
		var found := _under(ship, g, NEAR * 2.0)
		if found.is_empty() or found.on != g.on:
			_let_go(ship, g)
			message.emit("The landing feet lost their hold")
			return
	ship.cruise = 0.0
	_rest(ship, g, true)
	_tie(ship, g)


## The engines of a ship that is held have nothing to do, nor have those of what is connected to it.
func _rest(ship: Ship, g: Grip, on: bool) -> void:
	for s: Variant in g.resting:
		if is_instance_valid(s):
			s.held = false
	g.resting.clear()
	if on:
		g.resting.append_array(_flight.docks.cluster(ship))
	for s in g.resting:
		s.held = true


func _let_go(ship: Ship, g: Grip) -> void:
	_untie(g)
	_rest(ship, g, false)
	g.state = 0
	_start_again(g)


func _untie(g: Grip) -> void:
	if g.joint.is_valid():
		PhysicsServer3D.free_rid(g.joint)
	g.joint = RID()
	g.made = []


func _tie(ship: Ship, g: Grip) -> void:
	var now := [g.on, ship.center_of_mass, g.on.center_of_mass]
	if g.made == now or g.on._editing: # taken out of the world for a moment
		return
	_untie(g)
	g.made = now
	if not g.on.tree_exiting.is_connected(_gone):
		g.on.tree_exiting.connect(_gone.bind(g.on))
	ship.sleeping = false
	g.joint = PhysicsServer3D.joint_create()
	Docks.fix(g.joint, g.on, g.place, ship, Transform3D())


# --- Looks -----------------------------------------------------------------------------------

## A lamp along both edges of every foot: blue while it waits, amber when it pulls, green when it holds.
func _light_up(ship: Ship, g: Grip) -> void:
	if g.lamps.is_empty():
		for foot in g.feet:
			for side: float in [1.0, -1.0]:
				var lamp := MeshInstance3D.new()
				var box := BoxMesh.new()
				box.size = Vector3(0.02, 0.05, foot.size.z)
				lamp.mesh = box
				lamp.transform = foot.xform * Transform3D(Basis(), Vector3(side * (foot.foot + 0.01), 0, 0))
				ship.add_child(lamp)
				g.lamps.append(lamp)
	for lamp in g.lamps:
		lamp.material_override = Looks.paint(LAMPS[g.state])


func _dark(g: Grip) -> void:
	for lamp: Variant in g.lamps:
		if is_instance_valid(lamp):
			lamp.queue_free()
	g.lamps.clear()


# --- Saving ----------------------------------------------------------------------------------

## The numbers of the ships whose feet are on. They take hold again by themselves.
func to_data(ships: Array) -> Array:
	return range(ships.size()).filter(func(i: int) -> bool: return _grips.has(ships[i]))


func from_data(data: Variant, ships: Array[Ship]) -> void:
	for i: Variant in data if data is Array else []:
		if (i is float or i is int) and i >= 0 and i < ships.size() and not _grips.has(ships[int(i)]):
			switch_on(ships[int(i)])
