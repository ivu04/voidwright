class_name Shipyard
extends RefCounted
## Ready-made ships, a derelict and asteroids.


static func _put(ship: Ship, type: String, pos: Vector3, size := Vector3.ZERO, euler_degrees := Vector3.ZERO) -> void:
	ship.add_part(Part.create(type, Transform3D(Basis.from_euler(euler_degrees * PI / 180.0), pos), size))


## Same part on both sides of the ship.
static func _pair(ship: Ship, type: String, pos: Vector3, size := Vector3.ZERO, euler_degrees := Vector3.ZERO) -> void:
	var t := Transform3D(Basis.from_euler(euler_degrees * PI / 180.0), pos)
	ship.add_part(Part.create(type, t, size))
	ship.add_part(Part.create(type, Parts.mirrored(type, t), size))


## The same part on all four sides of a ship that is built around its Z axis.
## With `twins`, each side gets a mirrored pair.
static func _four(ship: Ship, type: String, pos: Vector3, size := Vector3.ZERO, euler_degrees := Vector3.ZERO, twins := false) -> void:
	var t := Transform3D(Basis.from_euler(euler_degrees * PI / 180.0), pos)
	for i in 4:
		var turn := Transform3D(Basis(Vector3.BACK, PI / 2.0 * i), Vector3.ZERO)
		ship.add_part(Part.create(type, turn * t, size))
		if twins:
			ship.add_part(Part.create(type, turn * Parts.mirrored(type, t), size))


## A small tower. The nose is at -Z, and so is "up" for the crew: while the main
## engines burn, thrust presses everyone down onto the decks.
static func starter() -> Ship:
	var s := Ship.new()
	var flat := Vector3(90, 0, 0) # a plate lying as a deck
	# Frame: four uprights joined by three rings.
	for x in [-1.6, 1.6]:
		for y in [-1.6, 1.6]:
			_put(s, "beam", Vector3(x, y, -0.5), Vector3(0, 0, 6.0))
	for z in [-3.4, -0.7, 2.1]:
		for side in [-1.6, 1.6]:
			_put(s, "beam", Vector3(0, side, z), Vector3(0, 0, 3.0), Vector3(0, 90, 0))
			_put(s, "beam", Vector3(side, 0, z), Vector3(0, 0, 3.0), Vector3(90, 0, 0))
	# Decks. The upper one has a hatch in the corner.
	_put(s, "plate", Vector3(0, 0, 1.95), Vector3(3.4, 0, 3.4), flat)
	_put(s, "plate", Vector3(-0.6, 0, -0.85), Vector3(2.2, 0, 3.4), flat)
	_put(s, "plate", Vector3(1.1, -0.6, -0.85), Vector3(1.2, 0, 2.2), flat)
	# Hull. The upper deck has a doorway on one side and windows on two.
	_put(s, "plate", Vector3(0, 1.75, -0.5), Vector3(3.4, 0, 6.0))
	_put(s, "plate", Vector3(0, -1.75, 0.9), Vector3(3.4, 0, 3.2))
	_pair(s, "plate", Vector3(1.15, -1.75, -2.1), Vector3(1.1, 0, 2.8))
	_pair(s, "plate", Vector3(1.75, 0, 0.9), Vector3(3.4, 0, 3.2), Vector3(0, 0, 90))
	_pair(s, "glass", Vector3(1.75, 0, -2.1), Vector3(1.4, 0, 2.8), Vector3(0, 0, 90))
	for y in [-1.2, 1.2]:
		_pair(s, "plate", Vector3(1.75, y, -2.1), Vector3(1.0, 0, 2.8), Vector3(0, 0, 90))
	# Nose: slanted windows between angled beams, with triangles closing the corners.
	_four(s, "corner", Vector3(0.7, 1.05, -3.95), Vector3(0, 1.3, 1.3), Vector3.ZERO, true)
	_four(s, "beam", Vector3(0, 0.6, -4.6), Vector3(0, 0, 1.2), Vector3(0, 90, 0))
	_four(s, "glass", Vector3(0, 1.25, -4.06), Vector3(1.5, 0, 1.5), Vector3(-45, 0, 0))
	_four(s, "triangle", Vector3(1.25, 1.25, -4.06), Vector3(1.0, 0, 1.5), Vector3(-45, 0, 0), true)
	_put(s, "glass", Vector3(0, 0, -4.75), Vector3(1.6, 0, 1.6), flat)
	_put(s, "beam", Vector3(0.6, 0.6, -5.3), Vector3(0, 0, 1.2)) # antenna mast
	_put(s, "plate", Vector3(0.6, 0.45, -5.75), Vector3(0.5, 0, 0.5), Vector3(25, 0, 0))
	# Upper deck: pilot seat facing the nose, and the core.
	_put(s, "beam", Vector3(-0.2, 0.1, -1.0), Vector3(0, 0, 1.0), Vector3(0, 90, 0)) # everything is welded to a beam, seats too
	_put(s, "seat", Vector3(-0.2, 0.1, -1.35))
	_put(s, "core", Vector3(-1.1, 1.3, -1.3))
	# Lower deck: power and gyro, each against an upright.
	_put(s, "reactor", Vector3(-1.0, 1.2, 1.2))
	_put(s, "reactor", Vector3(1.0, -1.2, 1.2))
	_put(s, "gyro", Vector3(-1.1, -1.3, 1.5))
	# Main engines under the uprights.
	for x in [-1.6, 1.6]:
		for y in [-1.6, 1.6]:
			_put(s, "thruster", Vector3(x, y, 3.0))
	# Outriggers carry the guns and the manoeuvring thrusters.
	# They are doubled, because turning hard with full thrust would snap single beams.
	for z in [0.5, 0.7]:
		for y in [-1.9, 1.9]:
			_put(s, "beam", Vector3(0, y, z), Vector3(0, 0, 6.6), Vector3(0, 90, 0))
		_pair(s, "beam", Vector3(3.4, 0, z), Vector3(0, 0, 4.0), Vector3(90, 0, 0))
	for y in [-1.75, 1.75]:
		_pair(s, "triangle", Vector3(2.6, y, -0.85), Vector3(1.6, 0.3, 2.5)) # swept leading edges
		_pair(s, "triangle", Vector3(2.6, y, 1.4), Vector3(1.6, 0.3, 1.2), Vector3(180, 0, 0))
	for y in [-1.2, 1.2]:
		_pair(s, "cannon", Vector3(3.4, y, -0.5))
		_pair(s, "armor", Vector3(3.6, y, 0.6), Vector3(1.2, 0, 1.4), Vector3(0, 0, 90))
	_pair(s, "thruster", Vector3(3.4, 0, -0.1), Vector3.ZERO, Vector3(0, 180, 0))
	_pair(s, "thruster", Vector3(4.0, 0, 0.5), Vector3.ZERO, Vector3(0, 90, 0))
	_pair(s, "thruster", Vector3(3.4, -2.5, 0.5), Vector3.ZERO, Vector3(90, 0, 0))
	_pair(s, "thruster", Vector3(3.4, 2.5, 0.5), Vector3.ZERO, Vector3(-90, 0, 0))
	# Landing legs.
	for y in [1.0, -1.0]:
		var turn := Vector3(0, 0, 0 if y > 0.0 else 180)
		_pair(s, "corner", Vector3(0.7, y * 2.5, 2.5), Vector3(0, 1.4, 1.4), turn)
		_pair(s, "plate", Vector3(0.7, y * 3.1, 3.25), Vector3(0.8, 0, 0.8), flat)
	s.refresh()
	return s


## A small warship to fight: armoured bow, open truss amidships, bridge on top.
static func frigate() -> Ship:
	var s := Ship.new()
	var wall := Vector3(0, 0, 90)
	# Four long rails in two halves, tied together by frames.
	for x in [-1.6, 1.6]:
		for y in [-1.2, 1.2]:
			for z in [-3.0, 5.0]:
				_put(s, "beam", Vector3(x, y, z), Vector3(0, 0, 8.0))
	for z in [-6.9, -3.0, 0.9, 1.1, 5.0, 8.9]:
		for side in [-1.0, 1.0]:
			_put(s, "beam", Vector3(0, side * 1.4, z), Vector3(0, 0, 3.4), Vector3(0, 90, 0))
			_put(s, "beam", Vector3(side * 1.8, 0, z), Vector3(0, 0, 3.0), Vector3(90, 0, 0))
	# Bow: solid wedges behind sloping armour.
	_pair(s, "triangle", Vector3(0.95, 0, -9.0), Vector3(1.9, 2.4, 4.0))
	for side in [-1.0, 1.0]:
		_pair(s, "triangle", Vector3(0.75, side * 1.3, -8.4), Vector3(1.5, 0.2, 2.8))
	# Armoured sides fore and aft, and thinner plates above and below.
	for z in [-4.95, -1.05, 6.95]:
		_pair(s, "armor", Vector3(2.0, 0, z), Vector3(3.0, 0, 3.8), wall)
		_put(s, "plate", Vector3(0, 1.55, z), Vector3(3.8, 0, 3.8))
		_put(s, "plate", Vector3(0, -1.55, z), Vector3(3.8, 0, 3.8))
	# Amidships the frame is open, crossed by braces, with the reactors inside.
	_pair(s, "beam", Vector3(1.8, 0, 3.05), Vector3(0, 0, 4.2), Vector3(-38, 0, 0))
	_pair(s, "reactor", Vector3(1.0, -0.8, 2.2))
	_pair(s, "reactor", Vector3(1.0, -0.8, 6.9))
	_put(s, "beam", Vector3(0, -1.2, 3.0), Vector3(0, 0, 3.6))
	_put(s, "core", Vector3(-1.1, 0.7, -1.0))
	_pair(s, "gyro", Vector3(1.1, 0.7, 6.4))
	# Bridge: sloping window, triangles on both sides, seat behind it.
	for x in [-1.1, 1.1]:
		for z in [5.1, 8.7]:
			_put(s, "beam", Vector3(x, 2.3, z), Vector3(0, 0, 1.6), Vector3(90, 0, 0))
		_put(s, "beam", Vector3(x, 3.0, 6.9), Vector3(0, 0, 3.4))
	for z in [5.1, 8.7]:
		_put(s, "beam", Vector3(0, 3.0, z), Vector3(0, 0, 2.0), Vector3(0, 90, 0))
	_put(s, "plate", Vector3(0, 3.15, 6.9), Vector3(2.4, 0, 3.8))
	_pair(s, "plate", Vector3(1.25, 2.4, 6.9), Vector3(1.6, 0, 3.8), wall)
	_pair(s, "triangle", Vector3(1.25, 2.4, 4.2), Vector3(1.6, 0, 1.6), wall)
	_put(s, "glass", Vector3(0, 2.4, 4.15), Vector3(2.4, 0, 2.3), Vector3(-45, 0, 0))
	_pair(s, "beam", Vector3(1.1, 2.31, 4.24), Vector3(0, 0, 2.3), Vector3(-45, 0, 0))
	_put(s, "plate", Vector3(0, 2.35, 8.85), Vector3(2.4, 0, 1.5), Vector3(90, 0, 0))
	_put(s, "seat", Vector3(0, 2.3, 6.2))
	_put(s, "beam", Vector3(0, 1.7, 6.55), Vector3(0, 0, 1.0), Vector3(0, 90, 0)) # what the seat is welded to
	_put(s, "beam", Vector3(0.6, 4.0, 8.0), Vector3(0, 0, 1.6), Vector3(90, 0, 0)) # mast
	_put(s, "beam", Vector3(0.6, 4.5, 8.2), Vector3(0, 0, 1.4), Vector3(0, 90, 0))
	# Radiators with swept edges, on spars that run right through the hull.
	for z in [5.3, 8.6]:
		_put(s, "beam", Vector3(0, 0, z), Vector3(0, 0, 9.0), Vector3(0, 90, 0))
	_pair(s, "plate", Vector3(3.3, 0.15, 6.95), Vector3(2.4, 0, 3.6))
	_pair(s, "triangle", Vector3(3.3, 0.15, 4.1), Vector3(2.4, 0, 2.2))
	# Guns: two on top, two below, on a beam across the bow, and one under each radiator.
	for y in [-1.8, 1.8]:
		_put(s, "beam", Vector3(0, y, -4.0), Vector3(0, 0, 2.8), Vector3(0, 90, 0))
		_put(s, "beam", Vector3(0, y * 0.95, -3.0), Vector3(0, 0, 2.2))
		_pair(s, "cannon", Vector3(0.9, y * 1.02, -5.0))
	_pair(s, "cannon", Vector3(4.2, -0.3, 5.0))
	# Main engines at the end of the rails, and two more on the last frame.
	for x in [-1.6, 1.6]:
		for y in [-1.2, 1.2]:
			_put(s, "thruster", Vector3(x, y, 9.5))
	for y in [-1.4, 1.4]:
		_put(s, "thruster", Vector3(0, y, 9.5))
	# Manoeuvring thrusters near the bow and on the radiator spars.
	_put(s, "beam", Vector3(0, 0, -6.6), Vector3(0, 0, 5.0), Vector3(0, 90, 0))
	_pair(s, "thruster", Vector3(3.0, 0, -6.6), Vector3.ZERO, Vector3(0, 90, 0))
	_pair(s, "thruster", Vector3(5.0, 0, 8.6), Vector3.ZERO, Vector3(0, 90, 0))
	for way in [-1.0, 1.0]:
		_pair(s, "thruster", Vector3(2.35, way * 0.6, -6.6), Vector3.ZERO, Vector3(-90 * way, 0, 0))
		_pair(s, "thruster", Vector3(4.15, way * 0.6, 8.6), Vector3.ZERO, Vector3(-90 * way, 0, 0))
	_pair(s, "thruster", Vector3(4.2, 0, 4.7), Vector3.ZERO, Vector3(0, 180, 0))
	s.refresh()
	return s


## A long dead freighter: a truss with plated holds, plenty to cut apart.
static func derelict() -> Ship:
	var s := Ship.new()
	for x in [-2.0, 2.0]:
		for y in [-2.0, 2.0]:
			for z in [-12.0, 0.0, 12.0]:
				_put(s, "beam", Vector3(x, y, z), Vector3(0, 0, 12))
	for i in 13:
		var z := -17.4 + i * 2.9
		for side in [-1.0, 1.0]:
			_put(s, "beam", Vector3(0, side * 2.2, z), Vector3(0, 0, 4.2), Vector3(0, 90, 0))
			_put(s, "beam", Vector3(side * 2.2, 0, z), Vector3(0, 0, 4.2), Vector3(90, 0, 0))
	for i in 6:
		if i == 3:
			continue # a gap, so you can see and fly into the truss
		var z := -14.5 + i * 5.8
		for side in [-1.0, 1.0]:
			_put(s, "plate", Vector3(side * 2.35, 0, z), Vector3(4.4, 0, 5.6), Vector3(0, 0, 90))
			_put(s, "armor" if i % 2 == 0 else "plate", Vector3(0, side * (2.4 if i % 2 == 0 else 2.35), z), Vector3(4.4, 0, 5.6))
	for z in [-14.5, 8.7]:
		_put(s, "reactor", Vector3(0, -1.6, z))
	s.refresh()
	return s


## A lumpy ball made of wedges that meet in the middle, so its surface has no gaps.
static func asteroid(size: float, seed_value: int, share := Ore.SHARE, rich := 1.0) -> Ship:
	const SPLIT := 3 # each side of an icosahedron's 20 faces is divided into this many
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.11
	var stretch := Vector3(1.0, 0.8, 1.15).rotated(Vector3.ONE.normalized(), seed_value)
	var surface := func(way: Vector3) -> Vector3:
		var p := way.normalized() * size
		return p * (1.0 + 0.75 * noise.get_noise_3dv(p)) * stretch.abs().max(Vector3.ONE * 0.7)
	var g := (1.0 + sqrt(5.0)) / 2.0
	var tips := [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
		Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
	var solids: Array[Convex] = []
	for i in 12:
		for j in range(i + 1, 12):
			for k in range(j + 1, 12):
				if tips[i].distance_to(tips[j]) > 2.1 or tips[j].distance_to(tips[k]) > 2.1 or tips[i].distance_to(tips[k]) > 2.1:
					continue
				var at := func(u: int, v: int) -> Vector3:
					return surface.call(tips[i] * (SPLIT - u - v) + tips[j] * u + tips[k] * v)
				for u in SPLIT:
					for v in SPLIT - u:
						solids.append(_wedge(at.call(u, v), at.call(u + 1, v), at.call(u, v + 1)))
						if u + v < SPLIT - 1:
							solids.append(_wedge(at.call(u + 1, v), at.call(u + 1, v + 1), at.call(u, v + 1)))
	var part := Part.create("rock", Transform3D())
	part.size = Vector3.ONE * ceilf(size * 1.8) * 2.0
	part.ore = Ore.make(size, seed_value, share, rich)
	part.whole = false
	part.solids = solids
	part.measure()
	var s := Ship.new()
	s.add_part(part)
	s.refresh()
	return s


## The solid between the origin and a triangle.
static func _wedge(a: Vector3, b: Vector3, c: Vector3) -> Convex:
	var out := Convex.from_box(AABB(-Vector3.ONE * 50.0, Vector3.ONE * 100.0))
	for f: Array in [[a, b, c, Vector3.ZERO], [Vector3.ZERO, a, b, c], [Vector3.ZERO, b, c, a], [Vector3.ZERO, c, a, b]]:
		var n: Vector3 = (f[1] - f[0]).cross(f[2] - f[0]).normalized()
		if n.dot(f[3] - f[0]) > 0.0:
			n = -n
		out = out.clip(Plane(n, n.dot(f[0])))
	return out
