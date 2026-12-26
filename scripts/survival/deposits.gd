class_name Deposits
extends Node3D
## The ore of Ceres: clusters that grow on the walls of its caves, and a few small ones on the ground. Each is a
## thing of its own, a frozen rock of nothing but ore, that turns real when somebody comes near. The shapes
## are simple and follow what these ores look like in mines: lumps of iron, sheets of copper, icicles,
## crystals of quartz and cubes of salt. Where they grow is in survival/ceres_caves.json.

const NEAR := 60.0 # metres: closer than this they are real
const FAR := 90.0 # and from here on they are only drawn
const SEEN := 500.0 # and not even that beyond this

var flight: Flight
var rock: BigRock
var _all: Array[Dictionary] = [] # {"part", "at" on the rock, "node", "ship", "gone"}


func _init(in_flight: Flight, on: BigRock) -> void:
	flight = in_flight
	rock = on
	var dice := RandomNumberGenerator.new()
	for d: Array in rock.deep.ore:
		dice.seed = _all.size() + 1
		var up := Vector3(d[3], d[4], d[5]).normalized()
		var aside := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.BACK).normalized()
		var part := cluster(int(d[6]), float(d[7]), dice)
		var node := MeshInstance3D.new()
		node.mesh = part.mesh()
		node.set_instance_shader_parameter("part_size", part.size)
		node.visibility_range_end = SEEN
		node.transform = Transform3D(Basis(aside, up, aside.cross(up)), Vector3(d[0], d[1], d[2]))
		add_child(node)
		_all.append({"part": part, "at": node.transform, "node": node, "ship": null, "gone": false})


## A cluster that grows up from the origin, about twice as wide as `size`.
static func cluster(kind: int, size: float, dice: RandomNumberGenerator) -> Part:
	var part := Part.create("rock", Transform3D())
	part.size = Vector3.ONE * ceilf(size * 3.2) * 2.0
	part.ore = Ore.solid(kind)
	part.whole = false
	match Ore.KINDS[kind]:
		"ore_iron":
			for i in 8:
				var wide := size * dice.randf_range(0.4, 0.75)
				part.solids.append(_lump(_about(dice, size * 0.95) + Vector3.UP * wide * dice.randf_range(0.0, 0.7), wide))
		"ore_copper":
			for i in 5:
				var foot := _about(dice, size * 0.6)
				var lean := _lean(dice, 0.55)
				var long := size * dice.randf_range(1.1, 1.9)
				part.solids.append(_spike(foot, lean, long, size * Vector2(0.34, 0.12), 4, 0.5))
				part.solids.append(_spike(foot + lean.y * long * 0.45, lean.rotated(lean.z, 0.8 if i % 2 == 0 else -0.8), long * 0.5, size * Vector2(0.22, 0.10), 4, 0.5))
		"ore_ice":
			for i in 9:
				var foot := _about(dice, size * 1.1)
				var long := size * dice.randf_range(1.6, 3.0) * (1.0 - foot.length() / size * 0.5)
				part.solids.append(_spike(foot, Basis(Vector3.UP, dice.randf() * TAU), long, Vector2.ONE * size * dice.randf_range(0.2, 0.34), 6, 0.0))
		"ore_silicon":
			for i in 9:
				var foot := _about(dice, size * 0.8)
				var lean := Basis(Quaternion(Vector3.UP, (Vector3.UP * size + foot * 0.9).normalized())) * Basis(Vector3.UP, dice.randf() * TAU)
				part.solids.append(_spike(foot, lean, size * dice.randf_range(0.9, 2.0), Vector2.ONE * size * dice.randf_range(0.14, 0.27), 6, 0.78))
		_:
			for i in 9:
				var half := Vector3.ONE * size * dice.randf_range(0.22, 0.5)
				if i < 2:
					half = size * Vector3(1.1, 0.22, 0.8) # the bed that the cubes grow on
				part.solids.append(_block(_about(dice, size * (0.3 if i < 2 else 0.9)) + Vector3.UP * half.y * dice.randf_range(0.2, 1.4), _lean(dice, 0.35), half))
	part.measure()
	return part


static func _about(dice: RandomNumberGenerator, reach: float) -> Vector3:
	return Vector3(reach * sqrt(dice.randf()), 0, 0).rotated(Vector3.UP, dice.randf() * TAU)


static func _lean(dice: RandomNumberGenerator, most: float) -> Basis:
	return Basis(Quaternion(Vector3(dice.randf_range(-1, 1), 0, dice.randf_range(-1, 1)).normalized(), dice.randf_range(-most, most))) * Basis(Vector3.UP, dice.randf() * TAU)


## A ball with twelve sides.
static func _lump(at: Vector3, wide: float) -> Convex:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var out := Convex.from_box(AABB(at - Vector3.ONE * wide * 1.5, Vector3.ONE * wide * 3.0))
	for a: float in [-1.0, 1.0]:
		for b: float in [-g, g]:
			for n: Vector3 in [Vector3(0, a, b), Vector3(a, b, 0), Vector3(b, 0, a)]:
				n = n.rotated(Vector3.UP, at.x * 5.0).normalized()
				out = out.clip(Plane(n, n.dot(at) + wide * 0.86))
	return out


## A crystal or an icicle: `sides` around it, straight up to a share of its length, and from there on to a point.
## It begins a little below its foot.
static func _spike(foot: Vector3, turn: Basis, long: float, half: Vector2, sides: int, straight: float) -> Convex:
	const ROOT := 0.5 # metres
	var up := turn.y
	var out := Convex.from_box(AABB(foot - Vector3.ONE * long * 2.0, Vector3.ONE * long * 4.0))
	out = out.clip(Plane(-up, -up.dot(foot - up * ROOT)))
	for i in sides:
		var way := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var off := half.x * absf(way.x) + half.y * absf(way.z) if sides == 4 else half.x
		var side := turn * way
		if straight > 0.0:
			out = out.clip(Plane(side, side.dot(foot) + off))
		var tip := long * (1.0 - straight)
		var slant := (side * tip + up * off).normalized()
		out = out.clip(Plane(slant, slant.dot(foot + up * long)))
	return out


static func _block(at: Vector3, turn: Basis, half: Vector3) -> Convex:
	var out := Convex.from_box(AABB(at - Vector3.ONE * half.length() * 1.1, Vector3.ONE * half.length() * 2.2))
	for axis in 3:
		for side: float in [-1.0, 1.0]:
			var n := turn[axis] * side
			out = out.clip(Plane(n, n.dot(at) + half[axis]))
	return out


## Makes the ones near people and their ships real, or takes them back.
func step() -> void:
	const TURNS := 12
	var now := Engine.get_physics_frames()
	var people := flight.belt.people()
	for i in range(now % TURNS, _all.size(), TURNS):
		var d := _all[i]
		if d.gone:
			continue
		var here: Vector3 = rock.global_transform * (d.at as Transform3D).origin
		var gap := INF
		for p in people:
			gap = minf(gap, p.distance_to(here))
		if d.ship == null:
			if gap < NEAR:
				_wake(d)
		elif not is_instance_valid(d.ship) or d.ship.parts.is_empty():
			d.ship = null
			d.gone = true
		elif not _whole(d):
			# What nobody left on the wall falls off, or floats away.
			var root: Vector3 = d.ship.to_local(here)
			if not d.ship.parts.any(func(p: Part) -> bool: return p.distance_to(root) < 1.5):
				d.ship.in_orbit = false
				d.ship.freeze = false
				d.gone = true
		elif gap > FAR:
			d.ship.queue_free()
			d.ship = null
			d.node.visible = true


func _wake(d: Dictionary) -> void:
	var ship := Ship.new()
	ship.add_part((d.part as Part).copy())
	ship.refresh()
	ship.in_orbit = true # it stays where it is, and nothing has to be worked out
	ship.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	ship.freeze = true
	flight.take_in(ship, rock.global_transform * d.at)
	ship.linear_velocity = Vector3.ZERO
	d.ship = ship
	d.node.visible = false


func _whole(d: Dictionary) -> bool:
	var ship: Ship = d.ship
	return ship.parts.size() == 1 and ship.parts[0].chunks.is_empty() and ship.parts[0].solids.size() == d.part.solids.size()
