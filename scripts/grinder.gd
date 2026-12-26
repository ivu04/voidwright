class_name Grinder
extends Node3D
## Grinding pieces down to what they are made of, see Market.salvage(). The grinder in the hand does
## one piece at a time, see Tools; the one on a ship eats what is in front of its mouth, all at once.
## How far a piece is ground down stays with it, in Part.ground.

const SHIP_SPEED := 2.5 # times as fast as by hand
const REACH := 0.75 # metres in front of the wheels
const BITES := 3 # pieces at once
const PULL := 5.0 # metres from which small loose pieces are drawn in
const PULL_SPEED := 2.0
const LIGHT := 0.4 # what weighs less than this share of the ship is held and drawn in
const AXLE := Vector3(0, 0, -0.25) # of its two wheels, as in models/source/grinder_ship.py
const FASTEST := 22.0 # radians a second

var biting := false # a grinder of the ship you are in has something between its teeth
var turning := false # or it runs free
var _flight: Flight
var _guns := {} # Part -> {"ship", "speed", "on", "sparks", "biting"}
var _owed := {} # item -> the fraction of one that was not given yet


func _init(flight: Flight) -> void:
	_flight = flight


## Seconds to grind a whole piece down by hand.
static func time(part: Part) -> float:
	return clampf(0.6 + part.mass() * 0.25, 0.8, 10.0)


## Why a piece can't be ground down, or "".
static func trouble(ship: Ship, part: Part) -> String:
	if part.type == "rock":
		return "The grinder is for metal. The pickaxe and the laser break rock"
	if ship is Fixed:
		return "This is part of the station"
	return ""


## What a piece gives, for the line under the crosshair: "6 steel plate, 4 bolts". The three it has most of.
static func gives(part: Part) -> String:
	var out: Array[String] = []
	var from := Market.salvage(part.type, part.mass())
	var ids := from.keys().filter(func(id: String) -> bool: return from[id] >= 0.5)
	ids.sort_custom(func(a: String, b: String) -> bool: return from[a] > from[b])
	for id: String in ids:
		if out.size() == 3:
			out.append("more")
			break
		else:
			out.append(("%d kg of %s" if Items.is_ore(id) else "%d %s") % [roundi(from[id]), Items.title(id).to_lower()])
	return ", ".join(out)


## Works on a piece for a moment. Returns true when nothing is left of it.
static func work(part: Part, delta: float) -> bool:
	part.ground = minf(part.ground + delta / time(part), 1.0)
	return part.ground >= 1.0


## Whole items out of a piece. What is left over counts for the next one.
func take_out(part: Part) -> Dictionary:
	var out := {}
	var from := Market.salvage(part.type, part.mass())
	for id: String in from:
		var all: float = from[id] + _owed.get(id, 0.0)
		var whole := floori(all + 0.0001)
		_owed[id] = maxf(all - whole, 0.0)
		if whole > 0:
			out[id] = whole
	return out


# --- On a ship ----------------------------------------------------------------------------------

## Called while the trigger is held, once a step.
func fire(ship: Ship, gun: Part, delta: float) -> void:
	if not _guns.has(gun) or _guns[gun].ship != ship:
		_guns[gun] = {"ship": ship, "speed": 0.0, "on": 0, "sparks": _make_sparks(ship), "biting": false}
	var g: Dictionary = _guns[gun]
	g.on = 2
	g.biting = false
	var mouth := gun.xform * Vector3(0, 0, -gun.size.z / 2.0)
	var way := -gun.xform.basis.z
	var side := gun.xform.basis.x
	var stores: Array[Inventory] = []
	for crate in ship.crates_for(gun):
		stores.append(crate.store)
	# Whatever floats loose in front of it goes in too.
	_flight.beams.intakes.append({"at": ship.to_global(mouth), "dir": ship.global_basis * way, "v": Astronaut._velocity_at(ship, ship.to_global(mouth)), "stores": stores, "quiet": ship != _flight.flown()})
	var friends := _flight.docks.cluster(ship) # itself, and what is connected to it
	var found: Array[Array] = [] # [gap, ship, part]
	for other: Ship in _flight.ships():
		if other in friends or other is Fixed or other.has_type("rock"):
			continue
		var middle := ship.to_global(mouth)
		if _flight.shielded(other, middle, false):
			continue
		if other.world_center().distance_to(middle) > other.radius() + PULL + 1.0:
			continue
		var to := other.global_transform.affine_inverse() * ship.global_transform
		var nearest := INF
		var spots: Array[Vector3] = []
		for k: float in [-0.25, 0.0, 0.25]:
			spots.append(to * (mouth + way * 0.1 + side * k))
		var ahead := (to.basis * way).normalized()
		for part in other.parts:
			var gap := INF
			for spot in spots:
				gap = minf(gap, part.distance_to(spot))
			if (part.center() - spots[1]).dot(ahead) < -0.6 - part.extent().length() / 2.0:
				continue # behind the mouth
			nearest = minf(nearest, gap)
			if gap < REACH:
				found.append([gap, other, part])
		if nearest < PULL and other.mass < ship.mass * LIGHT and (nearest < REACH or (other.world_center() - middle).normalized().dot(ship.global_basis * way) > 0.6):
			_hold(ship, other, middle, nearest, delta)
	if found.is_empty():
		return
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	g.biting = true
	for bite: Array in found.slice(0, BITES):
		var other: Ship = bite[1]
		if other.has_meta("npc") and ship == _flight.flown():
			_flight.encounters.struck(other)
		if other.parts.has(bite[2]) and work(bite[2], delta * SHIP_SPEED):
			_flight.grind_down(other, bite[2], stores, ship != _flight.flown())
			if not is_instance_valid(other) or other.is_queued_for_deletion():
				break


## Draws a light piece to the mouth and keeps it there. The ship feels it too.
func _hold(ship: Ship, other: Ship, middle: Vector3, gap: float, delta: float) -> void:
	var at := other.world_center()
	var to := middle - at
	var wanted := Astronaut._velocity_at(ship, at) + to.normalized() * (PULL_SPEED if gap > REACH * 0.5 else 0.3)
	var push := (wanted - other.linear_velocity).limit_length(12.0 * delta) * other.mass
	other.apply_central_impulse(push)
	ship.apply_central_impulse(-push)
	other.angular_velocity = other.angular_velocity.lerp(ship.angular_velocity, 1.0 - exp(-3.0 * delta))


## Called at the start of every step, before the ships fire.
func step() -> void:
	biting = false
	turning = false
	for gun: Part in _guns.keys():
		var g: Dictionary = _guns[gun]
		if not is_instance_valid(g.ship) or not is_instance_valid(g.sparks) or not g.ship.parts.has(gun):
			if is_instance_valid(g.sparks):
				g.sparks.queue_free()
			_guns.erase(gun)
			continue
		g.on -= 1
		if g.on <= 0:
			g.biting = false
		g.sparks.emitting = g.biting
		g.sparks.position = gun.xform * Vector3(0.17 if randf() < 0.5 else -0.17, randf_range(-0.1, 0.1), -gun.size.z / 2.0 - 0.02)
		if is_same(g.ship, _flight.flown()):
			biting = biting or g.biting
			turning = turning or g.on > 0


func _process(delta: float) -> void:
	for gun: Part in _guns:
		var g: Dictionary = _guns[gun]
		g.speed = move_toward(g.speed, FASTEST * (0.6 if g.biting else 1.0) if g.on > 0 else 0.0, 25.0 * delta)
		if g.speed > 0.0 and gun.node:
			var wheels: Node3D = gun.node.get_node_or_null("wheels")
			if wheels:
				wheels.rotate_x(g.speed * delta)


func clear() -> void:
	_guns.clear() # the nodes belong to the ships
	_owed.clear()
	biting = false
	turning = false


static func _make_sparks(ship: Ship) -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	var bit := BoxMesh.new()
	bit.size = Vector3(0.018, 0.018, 0.05)
	bit.material = Beams._glow(Color(1.0, 0.5, 0.2))
	sparks.mesh = bit
	sparks.emitting = false
	sparks.local_coords = false
	sparks.amount = 60
	sparks.lifetime = 0.45
	sparks.spread = 180.0
	sparks.gravity = Vector3.ZERO
	sparks.particle_flag_align_y = false
	sparks.initial_velocity_min = 2.0
	sparks.initial_velocity_max = 8.0
	sparks.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ship.add_child(sparks)
	return sparks


# --- Looks ----------------------------------------------------------------------------------------

## Puts the wheels into the grinder of a ship.
static func dress(part: Part) -> void:
	if part.node.has_node("wheels"):
		return
	var m := MeshInstance3D.new()
	m.name = "wheels"
	m.mesh = Looks.mesh("devices", "grinder_drum")
	m.position = AXLE
	part.node.add_child(m)
