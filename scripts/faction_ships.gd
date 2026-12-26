class_name FactionShips
extends RefCounted
## The designs of the red and the blue faction, as they are put together. This is slow, so the
## game loads them ready-made instead, see Factions; after a change here they have to be made
## again with tests/bake_ships.gd.

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

const BLUE := Color("1c4fae")
const DEEP := Color("14264f")
const WHITE := Color("e9ebea")
const LIGHT := Color("b9c0c6")
const RED := Color("a81218")
const DARK := Color("26282c")
const SAND := Color("c9b18a")
const YELLOW := Color("f2b51d")


static func build(side: String, kind: String) -> Ship:
	match side + " " + kind:
		"blue frigate": return blue_frigate()
		"blue miner": return blue_miner()
		"blue fighter": return blue_fighter()
		"red frigate": return red_frigate()
		"red miner": return red_miner()
		"red fighter": return red_fighter()
	return null


## A stub that sticks out of the side of a hull with steering thrusters, or guns, on it.
## `out` leads away from the hull. `devices` are [type, way, how far along]. Returns the hard points.
static func _pod(f: FrameYard, at: Vector3, out: Vector3, length: float, devices: Array) -> Array:
	var points := []
	f.bar(at, at + out * length, Vector3.BACK if absf(out.z) < 0.9 else Vector3.UP)
	for d: Array in devices:
		var way: Vector3 = d[1]
		points.append(f.mount(d[0], at + (out * length if way.dot(out) > 0.9 else out * d[2] + way * 0.1), way))
	return points


## A device on a short beam that lies on the outside of a hull, where there is no frame to
## carry it. `at` is on the hull and `along` the way the beam runs. Returns the hard point.
static func pad(f: FrameYard, type: String, at: Vector3, out: Vector3, along := Vector3.BACK, length := 1.4) -> Part:
	f.bar(at + out * 0.1 - along * length / 2.0, at + out * 0.1 + along * length / 2.0, out)
	return f.mount(type, at + out * 0.2, out, along if type == "dock" else Vector3.UP)


## A short beam in the floor at the height y, whose top is level with it, for what stands there.
static func _footing(f: FrameYard, from: Vector3, to: Vector3) -> void:
	f.bar(from - Y * 0.1, to - Y * 0.1)


## A seat on the floor, with someone in it.
static func _seat(f: FrameYard, at: Vector3) -> Part:
	return f.put("seat", at + Y * 0.7)


## A door in the upright side of a hull, at x = `w`, that opens inwards. `from` and `to` are the
## row of the hull it is in, `low` and `high` the edges of that side, and `y` the floor.
## Returns the strips that hull() needs for the side.
static func _hatch(f: FrameYard, w: float, z: float, from: float, to: float, low: float, high: float, y: float, coats: Array) -> Array:
	var out := X * signf(w)
	f.door(Vector3(w, y, z) - out * 0.1, Z, -out, [y - low - 0.2, high - y - 0.2], Y, coats, "OPEN")
	var a := z - FrameYard.DOOR / 2.0 + FrameYard.PIN - 0.02
	var b := z + FrameYard.DOOR / 2.0 + 0.2
	for part: Array in [[low, y], [y + FrameYard.DOOR_HIGH, high]]:
		if part[1] - part[0] > 0.35: # or the beam at the corner fills it
			f.sheet("plate", Vector3(w, part[0], (a + b) / 2.0), Vector3(w, part[1], (a + b) / 2.0), Z * (b - a), out, 0.1, coats)
	return [[(a - from) / (to - from), "plate"], [(b - from) / (to - from), ""], [1.0, "plate"]]


## A block of storage crates: `count` along x, y and z, around `at`.
static func _crates(f: FrameYard, at: Vector3, count: Vector3i) -> Array[Part]:
	var out: Array[Part] = []
	for z in count.z:
		for y in count.y:
			for x in count.x:
				out.append(f.put("crate", at + Vector3(x - (count.x - 1) / 2.0, y - (count.y - 1) / 2.0, z - (count.z - 1) / 2.0)))
	return out


## A fin: half a rectangle along `root`, that rises by `tip` at the end of it, with a beam there.
static func _fin(f: FrameYard, root: Vector3, along: Vector3, tip: Vector3, coat: Array) -> void:
	var foot := root + along
	f.bar(foot - tip.normalized() * 0.2, foot + tip, along)
	var n := along.cross(tip).normalized()
	f.triangle(foot - along.normalized() * 0.1, root, foot - along.normalized() * 0.1 + tip, n, 0.2, [coat, coat])
	f.loose[f.ship.parts[-1]] = true


## An arm on a strong hinge that lies along `out` when it is folded and hangs down when not.
## Returns the half of the hinge that takes the cable.
static func _clamp(f: FrameYard, at: Vector3, out: Vector3, length: float) -> Part:
	var turn := Basis((-Y).cross(-out), -Y, -out)
	var a := f.add("ram", Transform3D(turn, at + out * 0.345))
	a.setup = Hinge.clean("ram", {"closed": 0.0, "open": 90.0, "torque": 1.0, "speed": 0.4, "hold": true})
	var b := f.add("ram_b", Hinge.other_side("ram", a.xform, 90.0))
	var way := (b.xform.basis * Vector3.FORWARD).normalized()
	var from := b.xform.origin + way * 0.345
	f.bar(from, from + way * length, Z)
	f.bar(from + way * (length - 0.1) - out * 0.1, from + way * (length - 0.1) - out * 0.6, Z)
	return a


# --- Blue -----------------------------------------------------------------------------------

## The Halcyon: a tall command hull in front and a block of engines behind, joined by a thin
## spine that you can walk through. Two long outer hulls stand off to the sides on box-shaped
## wings, each with an engine, a railgun, a PDC and a connector below that carries a fighter.
static func blue_frigate() -> Ship:
	var f := FrameYard.new()
	var hull := [WHITE, 0]
	var room := [LIGHT, 0]
	var stripe := [BLUE, 2]
	f.outside = hull
	f.inside = room
	f.trim = [DEEP, 1]
	f.weld = 0.045
	const FLOOR := -1.05
	const BRIDGE := 1.6
	const HOLD := -4.0
	const SPINE := {0: 0.4, 1: 0.4, 2: 0.4, 3: 0.4, 4: 0.4, 5: 0.4, 6: 0.4, 7: 0.4}
	const HULL := {0: 0.2, 1: 0.2, 2: 0.1, 3: 0.2, 4: 0.2, 5: 0.2, 6: 0.1, 7: 0.2}
	var o := func(w: float, high: float, low: float, cut: float) -> PackedVector2Array:
		return FrameYard.outline(w, high, low, Vector2(cut, cut * 1.2))
	var side := [stripe, room]
	var blue := [[BLUE, 0], room]
	var glass := [[0.3, "plate"], [0.7, "glass"], [1.0, "plate"]]
	# Command hull: a hold below, the way in from outside in the middle, and the bridge on top.
	var bow: PackedVector2Array = o.call(1.5, 1.6, -2.2, 0.6)
	var tower: PackedVector2Array = o.call(2.6, 4.2, -4.2, 1.2)
	var tube: PackedVector2Array = o.call(1.3, 1.3, -1.3, 0.5)
	var doors := {}
	for m: float in [1.0, -1.0]:
		doors[m] = _hatch(f, 2.6 * m, -12.0, -15.0, -9.0, -2.76, 2.76, FLOOR, side)
	f.hull([[-21.0, bow], [-15.0, tower], [-9.0, tower], [-7.0, tube]],
		{"thick": HULL, "skin": {[0, 0]: [[0.42, "plate"], [0.72, "glass"], [1.0, "plate"]], [2, 1]: doors[1.0], [6, 1]: doors[-1.0]}, "coats": {2: side, 6: side, 0: blue, 4: blue}})
	f.wall(bow, -21.0, -Z, [], "armor", [[BLUE, 2], null])
	f.deck(-16.9, -15.8, 2.1, FLOOR, 2.36, [-16.3])
	f.deck(-15.8, -8.9, 2.3, FLOOR, 2.6, [-15.0, -12.0, -9.0])
	f.deck(-17.5, -15.9, 2.0, BRIDGE, 2.27, [-16.8])
	f.deck(-15.9, -11.0, 2.3, BRIDGE, 2.6, [-15.0, -12.5])
	f.deck(-11.0, -9.0, 1.1, BRIDGE, 2.6, [-9.0], -1.2) # the other half is open, to float down
	f.bulkhead(tower, -8.9, Z, [FrameYard.doorway(0.0, FLOOR)])
	f.door(Vector3(0, FLOOR, -9.0), X, -Z, [0.05, BRIDGE - 0.25 - FLOOR])
	f.bulkhead(FrameYard.outline(2.6, 4.2, BRIDGE, Vector2(1.2, 1.44), Vector2.ZERO), -12.4, Z, [FrameYard.doorway(0.0, BRIDGE)])
	f.door(Vector3(0, BRIDGE, -12.5), X, -Z, [0.05, 2.6], Y, [], "BRIDGE")
	# Spine, with a walkway and windows, and two stays above it.
	f.hull([[-7.0, tube], [-2.5, tube], [2.5, tube], [7.5, tube]], {"open": [0, 3], "skin": {[2, -1]: glass, [6, -1]: glass}, "coats": {0: [[BLUE, 5], room]}, "thick": SPINE})
	f.deck(-8.8, 9.5, 0.9, FLOOR, 0.0, [-6.9, -2.5, 2.5, 7.6])
	for m: float in [0.45, -0.45]:
		f.bars([Vector3(m, 2.0, -8.2), Vector3(m, 2.0, 0), Vector3(m, 2.0, 8.4)])
		for z: float in [-2.5, 2.5]:
			f.bar(Vector3(m, 1.3, z), Vector3(m, 1.9, z))
	for m: float in [0.9, -0.9]:
		f.bars([Vector3(m, -1.7, -8.0), Vector3(m, -1.7, -2.5), Vector3(m, -1.7, 2.5), Vector3(m, -1.7, 7.5)])
	# Engines: machinery to both sides of a walkway.
	var block: PackedVector2Array = o.call(3.4, 3.2, -3.2, 1.2)
	f.hull([[7.5, tube], [9.5, block], [13.5, block], [17.5, block]], {"thick": HULL, "coats": {2: side, 6: side, 0: blue, 4: blue}})
	f.wall(block, 17.5, Z, [], "armor", [[DARK, 0], room])
	f.bulkhead(block, 9.4, -Z, [FrameYard.doorway(0.0, FLOOR)])
	f.door(Vector3(0, FLOOR, 9.5), X, Z, [0.05, 3.2 - FLOOR], Y, [], "ENGINES")
	f.deck(9.6, 17.3, 1.3, FLOOR, 3.2, [9.5, 16.2])
	var reactors: Array[Part] = []
	var tanks: Array[Part] = []
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(0.05 * m, FLOOR - 0.15, 13.5), Vector3(3.2 * m, FLOOR - 0.15, 13.5))
		for x: float in [2.1, 0.8]: # props up the machines
			f.bar(Vector3(x * m, -3.0, 13.5), Vector3(x * m, FLOOR - 0.25, 13.5), Z)
		f.bar(Vector3(2.1 * m, FLOOR - 0.15, 9.6), Vector3(2.1 * m, FLOOR - 0.15, 13.4))
		f.bar(Vector3(2.1 * m, FLOOR - 0.15, 13.6), Vector3(2.1 * m, FLOOR - 0.15, 17.3))
		for z: float in [10.4, 11.9, 14.4]:
			reactors.append(f.put("reactor", Vector3(2.1 * m, FLOOR + 0.45, z)))
		f.put("gyro", Vector3(2.1 * m, FLOOR + 0.35, 15.8))
		for z: float in [10.4, 11.9, 14.4, 15.9]:
			tanks.append(f.put("tank", Vector3(2.1 * m, FLOOR - 0.25 - 0.42, z)))
	# Two large engines on nine hard points each, side by side.
	for x: float in [2.13, 1.4, 0.67, -0.67, -1.4, -2.13]:
		f.bar(Vector3(x, -3.0, 17.3), Vector3(x, 3.0, 17.3), Z)
		f.bar(Vector3(x, -2.9, 17.7), Vector3(x, 2.9, 17.7), Z)
	var engines := []
	for m: float in [1.0, -1.0]:
		var under := []
		for i in 9:
			under.append(Vector2((i % 3 - 1) * 0.73, (i / 3 - 1) * 0.73))
		engines.append(f.heavy(Vector3(1.4 * m, 0, 17.8), under)[4])
	# Hold.
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(m, HOLD - 0.1, -14.0), Vector3(m, HOLD - 0.1, -10.0))
	var crates := _crates(f, Vector3(0, HOLD + 1.0, -12.0), Vector3i(3, 2, 3))
	var access := f.access(Vector3(0, -4.3, -9.47), -Y)
	# Bridge and core.
	_footing(f, Vector3(-2.45, BRIDGE, -15.8), Vector3(2.45, BRIDGE, -15.8))
	_footing(f, Vector3(-2.6, BRIDGE, -13.9), Vector3(2.6, BRIDGE, -13.9))
	var seats := [_seat(f, Vector3(0, BRIDGE, -15.8)), _seat(f, Vector3(1.4, BRIDGE, -13.9)), _seat(f, Vector3(-1.4, BRIDGE, -13.9))]
	var targeters := []
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(1.9 * m, FLOOR - 0.15, -10.5), Vector3(1.9 * m, FLOOR - 0.15, -9.1))
		targeters.append(f.put("targeter", Vector3(1.9 * m, FLOOR + 0.35, -9.9)))
	var core := f.put("core", Vector3(1.7, FLOOR + 0.35, -15.0))
	for m: float in [-1.7, -0.8]:
		f.put("gyro", Vector3(m, FLOOR + 0.35, -15.0))
	# Pods with guns and steering in front, more steering on the wings behind.
	var line := []
	for m: float in [1.0, -1.0]:
		line.append(_pod(f, Vector3(2.4 * m, 0.4, -15.0), X * m, 2.2, [["cannon", -Z, 0.75], ["cannon", -Z, 1.6], ["thruster", Y, 1.6], ["thruster", -Y, 1.6], ["thruster", X * m, 0.0]]))
	for m: float in [1.0, -1.0]:
		line.append([pad(f, "thruster", Vector3(4.7 * m, 0.8, 11.5), Y), pad(f, "thruster", Vector3(4.7 * m, -0.8, 11.5), -Y)])
	# Outer hulls on wings, and connectors below them.
	var berths := []
	# Short wings on the command hull, with a railgun and a PDC at the end of each.
	for m: float in [1.0, -1.0]:
		var x := 6.4 * m
		var middle := FrameYard.outline(0.8, 0.7, -0.7, Vector2(0.3, 0.3), Vector2(0.3, 0.3), x)
		var tip := FrameYard.outline(0.5, 0.3, -0.4, Vector2(0.2, 0.2), Vector2(0.2, 0.2), x)
		f.hull([[-13.8, tip], [-11.6, middle], [-8.4, middle], [-5.6, tip]], {"coats": {2: side, 6: side, 0: [[BLUE, 5], room]}})
		f.wall(tip, -13.8, -Z, [], "plate", side)
		f.wall(tip, -5.6, Z, [], "plate", side)
		f.bar(Vector3(x - 0.45, -0.05, -13.7), Vector3(x + 0.45, -0.05, -13.7)) # behind the brake
		for z: float in [-10.8, -9.1]:
			f.bar(Vector3(2.9 * m, 0.0, z), Vector3(5.5 * m, 0.0, z))
		f.bar(Vector3(2.8 * m, 0.0, -11.3), Vector3(2.8 * m, 0.0, -8.6))
		for y: float in [0.1, -0.1]:
			f.sheet("plate", Vector3(4.1 * m, y, -10.9), Vector3(4.1 * m, y, -9.0), X * 2.8, Y * signf(y), 0.1, blue if y > 0.0 else [[WHITE, 0], room])
		var points: Array = line[0 if m > 0.0 else 1]
		points.append(pad(f, "pdc_rail" if m > 0.0 else "pdc", Vector3(x, 0.8, -10.0), Y))
		points.append(pad(f, "pdc" if m > 0.0 else "pdc_rail", Vector3(x, -0.8, -10.0), -Y))
		f.bar(Vector3(x + 1.0 * m, 0, -11.4), Vector3(x + 1.0 * m, 0, -8.6))
		points.append(f.mount("railgun", Vector3(x + 1.0 * m, 0, -11.4), -Z))
		points.append(pad(f, "thruster", Vector3(x, -0.05, -13.9), -Z, X, 0.8))
	for m: float in [1.0, -1.0]:
		var x := 9.6 * m
		var points: Array = line[2 if m > 0.0 else 3]
		var middle := FrameYard.outline(1.3, 1.4, -1.2, Vector2(0.6, 0.6), Vector2(0.4, 0.4), x)
		var end := FrameYard.outline(1.1, 0.9, -0.9, Vector2(0.4, 0.4), Vector2(0.3, 0.3), x)
		var tip := FrameYard.outline(0.5, 0.3, -0.4, Vector2(0.2, 0.2), Vector2(0.2, 0.2), x)
		f.hull([[-6.5, tip], [-1.0, middle], [4.0, middle], [9.5, middle], [13.5, middle], [16.5, end]], {"coats": {2: side, 6: side, 0: [[BLUE, 5], room]}, "thick": {6 if m > 0.0 else 2: 0.2}})
		f.wall(tip, -6.5, -Z, [], "plate", side)
		f.wall(end, 16.5, Z, [], "armor", [[DARK, 0], room])
		for y: float in [0.6, -0.6]: # along the hull, so that the wing holds on to a long piece of it
			f.bar(Vector3(3.6 * m, y, 9.4), Vector3(3.6 * m, y, 13.6))
		f.bar(Vector3(3.4 * m, 0, 13.35), Vector3(8.35 * m, 0, 9.65)) # across the wing, against being pushed askew
		for z: float in [9.5, 13.5]:
			for y: float in [0.6, -0.6]:
				f.bar(Vector3(3.7 * m, y, z), Vector3(8.2 * m, y, z))
			for far: float in [4.6, 6.6]:
				f.bar(Vector3(far * m, -0.5, z), Vector3(far * m, 0.5, z), Z)
		for y: float in [0.7, -0.7]:
			f.sheet("plate", Vector3(5.85 * m, y, 9.4), Vector3(5.85 * m, y, 13.6), X * 4.7, Y * signf(y), 0.1, blue if y > 0.0 else [[WHITE, 0], room])
			f.triangle(Vector3(8.2 * m, y, 9.4), Vector3(3.5 * m, y, 9.4), Vector3(8.2 * m, y, 4.0), Y * signf(y), 0.1, blue if y > 0.0 else [[WHITE, 0], room])
		f.sheet("plate", Vector3(3.6 * m, 0, 13.6), Vector3(8.1 * m, 0, 13.6), Y * 1.4, Z, 0.2, side)
		for y: float in [0.25, 0.0, -0.25]: # struts to the short wing in front
			f.bar(Vector3(6.7 * m, y, -8.6), Vector3(7.3 * m, y, -8.6))
			f.bar(Vector3(7.4 * m, y, -8.7), Vector3(8.3 * m, y, -1.0))
		points.append(pad(f, "thruster", Vector3(x, -0.05, -6.6), -Z, X, 0.8))
		for z: float in [2.0, 11.5]:
			points.append(pad(f, "thruster", Vector3(x + 1.4 * m, 0, z), X * m))
		for y: float in [0.45, 0.0, -0.45]:
			f.bar(Vector3(x - 0.9, y, 16.7), Vector3(x + 0.9, y, 16.7))
		for spot: Vector2 in [Vector2(-0.4, 0), Vector2(0.4, 0)]:
			points.append(f.mount("thruster", Vector3(x + spot.x, 0.0, 16.8), Z))
		points.append(pad(f, "pdc", Vector3(x, 1.5, 9.5), Y))
		berths.append(pad(f, "dock", Vector3(x, -1.3, 4.0), -Y, Z, 2.8))
	# Fins.
	_fin(f, Vector3(0, 4.3, -13.0), Vector3(0, 0, 4.0), Vector3(0, 3.0, 0), [BLUE, 2])
	_fin(f, Vector3(0, -4.3, -13.5), Vector3(0, 0, 4.5), Vector3(0, -3.6, 0), [BLUE, 2])
	_fin(f, Vector3(0, 3.3, 9.6), Vector3(0, 0, 3.9), Vector3(0, 1.8, 0), [BLUE, 2])
	_fin(f, Vector3(0, -3.3, 9.6), Vector3(0, 0, 3.9), Vector3(0, -1.8, 0), [BLUE, 2])
	# Lines: from the bridge through the spine to the engines.
	for s: Part in seats:
		f.cable(s, core)
	f.cable(reactors[0], targeters[0])
	f.cable(targeters[0], targeters[1])
	f.pipe(tanks[7], berths[0])
	f.pipe(berths[0], berths[1])
	f.pipe(crates[0], seats[0])
	f.pipe(crates[13], access)
	for i in range(1, reactors.size()):
		f.cable(reactors[i - 1], reactors[i])
	for i in range(1, tanks.size()):
		f.pipe(tanks[i - 1], tanks[i])
	f.chain(core, tanks[0], line[0] + line[1])
	f.cable(line[1][-1], reactors[0])
	var back: Array = line[2].duplicate()
	for e: Part in engines:
		back.append(e)
	f.chain(reactors[2], tanks[3], back + line[3])
	return f.finish()



## The Heron: a cab with a walkway behind it, between two long racks of storage crates. It digs
## with a drill on either side of its chin.
static func blue_miner() -> Ship:
	var f := FrameYard.new()
	var room := [LIGHT, 0]
	var side := [[BLUE, 2], room]
	var blue := [[BLUE, 0], room]
	f.outside = [WHITE, 0]
	f.inside = room
	f.trim = [DEEP, 1]
	f.weld = 0.04
	const FLOOR := -1.05
	var o := func(w: float, high: float, low: float, cut: float) -> PackedVector2Array:
		return FrameYard.outline(w, high, low, Vector2(cut, cut))
	var cab: PackedVector2Array = o.call(1.9, 1.6, -1.6, 0.4)
	var nose: PackedVector2Array = o.call(1.1, -0.2, -1.4, 0.4)
	var hatch := _hatch(f, 1.9, -3.4, -5.0, -1.5, -1.2, 1.2, -1.0, side)
	f.hull([[-7.6, nose], [-5.0, cab], [-1.5, cab]], {"skin": {[0, 0]: [[0.12, "plate"], [0.9, "glass"], [1.0, "plate"]], [2, 1]: hatch}, "coats": {2: side, 6: side, 4: blue, 0: [[BLUE, 5], room]}})
	f.wall(nose, -7.6, -Z, [], "armor", [[BLUE, 2], null])
	f.bulkhead(cab, -1.5, Z, [FrameYard.doorway(0.0, FLOOR)], "plate", blue)
	f.door(Vector3(0, FLOOR, -1.6), X, -Z, [0.05, 1.5 - FLOOR])
	f.deck(-5.9, -1.4, 1.3, FLOOR, 1.35, [-5.0, -3.4, -1.6])
	# Rack: four beams along the ship, with frames across them that carry the crates.
	for m: float in [1.0, -1.0]:
		for y: float in [-1.2, 1.4]:
			f.bars([Vector3(0.9 * m, y, -4.95), Vector3(0.9 * m, y, -1.6), Vector3(0.9 * m, y, 2.2), Vector3(0.9 * m, y, 5.5), Vector3(0.9 * m, y, 9.1), Vector3(0.9 * m, y, 12.4)])
	for z: float in [2.2, 4.0, 5.5, 7.3]:
		for y: float in [-1.4, 1.6]:
			f.bar(Vector3(-3.2, y, z), Vector3(3.2, y, z))
		for m: float in [1.0, -1.0]:
			f.bar(Vector3(0.9 * m, -1.1, z), Vector3(0.9 * m, 1.3, z), Z)
			f.bar(Vector3(3.1 * m, -1.3, z), Vector3(3.1 * m, 1.5, z), Z)
	var racks := []
	for m: float in [1.0, -1.0]:
		for z: float in [3.1, 6.4]: # two short blocks bend less with the rack than a long one
			racks.append(_crates(f, Vector3(2.05 * m, -0.3, z), Vector3i(2, 2, 3)))
		for z: float in [-1.4, 1.2, 3.8, 6.4]: # the walls of the walkway, which keep the rack stiff
			f.sheet("plate", Vector3(0.8 * m, 0.1, z), Vector3(0.8 * m, 0.1, z + 2.6), Y * 2.6, X * -m, 0.1, [room, [WHITE, 0]])
		f.sheet("plate", Vector3(3.2 * m, 1.1, 1.8), Vector3(3.2 * m, 1.1, 7.7), Y * 1.0, X * m, 0.1, side)
		f.sheet("plate", Vector3(3.2 * m, -1.1, 1.8), Vector3(3.2 * m, -1.1, 7.7), Y * 0.8, X * m, 0.1, [[WHITE, 0], room])
	f.sheet("plate", Vector3(0, 1.7, 1.8), Vector3(0, 1.7, 7.7), X * 2.2, Y, 0.1, [[BLUE, 5], room])
	f.deck(-1.4, 9.0, 0.8, FLOOR, 0.0, [1.0, 4.0, 5.5, 7.3])
	# Engines.
	var block: PackedVector2Array = o.call(2.8, 1.9, -1.9, 0.7)
	f.hull([[9.0, block], [12.6, block]], {"coats": {2: side, 6: side, 0: blue, 4: blue}})
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(1.0 * m, -1.7, 9.1), Vector3(1.0 * m, 1.7, 9.1), Z)
	f.bulkhead(block, 9.0, -Z, [[-0.9, 0.9, FLOOR, 1.1]], "plate", blue)
	f.deck(9.0, 12.4, 0.9, FLOOR, 2.7, [9.4, 12.2])
	f.wall(block, 12.6, Z, [], "armor", [[DARK, 0], room])
	var reactors: Array[Part] = []
	var tanks: Array[Part] = []
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(1.7 * m, FLOOR - 0.15, 9.5), Vector3(1.7 * m, FLOOR - 0.15, 12.1))
		for z: float in [10.2, 11.7]:
			reactors.append(f.put("reactor", Vector3(1.7 * m, FLOOR + 0.45, z)))
		f.bar(Vector3(1.7 * m, 0.3, 9.2), Vector3(1.7 * m, 0.3, 12.4))
		for z: float in [10.2, 11.7]:
			tanks.append(f.put("tank", Vector3(1.7 * m, 0.4 + 0.42, z)))
	for z: float in [9.1, 12.5]:
		for m: float in [1.0, -1.0]:
			f.bar(Vector3(1.7 * m, -1.7, z), Vector3(1.7 * m, 1.7, z), Z)
	for x: float in [0.73, 0.0, -0.73]:
		f.bar(Vector3(x, -1.7, 12.5), Vector3(x, 1.7, 12.5), Z)
	f.bar(Vector3(-2.6, 0, 12.8), Vector3(2.6, 0, 12.8))
	var engines := []
	var under := []
	for i in 9:
		under.append(Vector2((i % 3 - 1) * 0.73, (i / 3 - 1) * 0.73))
	for y: float in [0.73, -0.73]:
		f.bar(Vector3(-1.1, y, 12.8), Vector3(1.1, y, 12.8))
	engines.append(f.heavy(Vector3(0, 0, 12.9), under)[4])
	for m: float in [1.0, -1.0]:
		engines.append(f.mount("thruster", Vector3(1.9 * m, 0, 12.9), Z))
	# Seat, core and gyros.
	_footing(f, Vector3(-1.75, FLOOR, -4.4), Vector3(1.75, FLOOR, -4.4))
	var seat := _seat(f, Vector3(0, FLOOR, -4.4))
	var core := f.put("core", Vector3(-1.2, FLOOR + 0.35, -5.0))
	f.put("gyro", Vector3(-1.0, FLOOR + 0.35, -2.4))
	f.bar(Vector3(-1.0, FLOOR - 0.15, -3.3), Vector3(-1.0, FLOOR - 0.15, -1.7))
	# Drills on two arms under the chin, and jets to steer with at both ends.
	f.bar(Vector3(-2.6, -1.8, -4.9), Vector3(2.6, -1.8, -4.9))
	var front := []
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(2.5 * m, -1.8, -4.8), Vector3(2.5 * m, -1.8, -7.0))
		f.bar(Vector3(2.5 * m, -1.7, -4.9), Vector3(2.5 * m, 0.6, -4.9), Z)
		f.bar(Vector3(2.4 * m, 0.5, -4.9), Vector3(1.8 * m, 0.5, -4.9))
		front.append(f.mount("drill", Vector3(2.5 * m, -1.8, -7.0), -Z))
		front.append(f.mount("jet", Vector3(2.5 * m, -1.9, -5.6), -Y))
		front.append(f.mount("jet", Vector3(2.6 * m, -0.8, -4.9), X * m))
		front.append(f.mount("jet", Vector3(2.5 * m, 0.6, -4.9), Y))
		front.append(f.mount("jet", Vector3(2.5 * m, -0.4, -5.0), -Z))
	var back := []
	for m: float in [1.0, -1.0]:
		back.append_array(_pod(f, Vector3(2.6 * m, 0, 9.1), X * m, 1.6, [["jet", -Z, 1.0], ["jet", Y, 1.0], ["jet", -Y, 1.0], ["jet", X * m, 0.0]]))
	_fin(f, Vector3(0, 2.0, 9.2), Z * 3.2, Y * 1.6, [BLUE, 2])
	var access := f.access(Vector3(3.2, -0.3, 1.9), X)
	f.cable(seat, core)
	f.chain(core, tanks[0], front)
	f.cable(core, reactors[0])
	for i in range(1, 4):
		f.cable(reactors[i - 1], reactors[i])
	f.pipe(tanks[0], tanks[1])
	f.pipe(tanks[1], tanks[3])
	f.pipe(tanks[3], tanks[2])
	f.chain(reactors[3], tanks[2], back + engines)
	f.pipe(racks[0][0], tanks[0])
	f.pipe(racks[0][3], seat)
	f.pipe(racks[0][8], racks[1][0])
	f.pipe(racks[1][8], racks[3][8])
	f.pipe(racks[2][8], racks[3][0])
	f.pipe(racks[0][1], access)
	return f.finish()


## The Swift: a needle with a long canopy, and wings that sweep back to a gun and an engine each.
static func blue_fighter() -> Ship:
	var f := FrameYard.new()
	var room := [LIGHT, 1]
	var side := [[BLUE, 2], room]
	f.outside = [WHITE, 1]
	f.inside = room
	f.trim = [DEEP, 1]
	f.weld = 0.05
	const TAIL := 3.8
	var body := FrameYard.outline(1.0, 1.1, -0.9, Vector2(0.45, 0.45))
	var nose := FrameYard.outline(0.6, 0.1, -0.6, Vector2(0.2, 0.2))
	f.hull([[-4.8, nose], [-1.2, body], [TAIL, body]], {"skin": {[0, 0]: [[0.35, "plate"], [1.0, "glass"]]}, "coats": {2: side, 6: side, 0: [[BLUE, 5], room]}})
	f.wall(nose, -4.8, -Z, [], "plate", side)
	f.wall(body, TAIL, Z, [], "plate", [[DARK, 0], room])
	f.bar(Vector3(-0.8, -0.8, -0.6), Vector3(0.8, -0.8, -0.6))
	var seat := f.put("seat", Vector3(0, 0.0, -0.6))
	# Behind the pilot: the reactor and the core below, fuel above.
	f.bar(Vector3(0, -0.8, TAIL - 0.2), Vector3(0, -0.8, -0.5))
	var core := f.put("core", Vector3(0, -0.3, 0.3))
	var reactors := [f.put("reactor", Vector3(0, -0.2, 1.5)), f.put("reactor", Vector3(0, -0.2, 2.95))]
	for z: float in [0.9, 1.9]:
		f.bar(Vector3(-0.9, 0.4, z), Vector3(0.9, 0.4, z))
	var tank := f.put("tank", Vector3(0, 0.5 + 0.42, 1.4))
	# Wings.
	var chains := [[], []]
	for m: float in [1.0, -1.0]:
		var points: Array = chains[0 if m > 0.0 else 1]
		f.bars([Vector3(0.9 * m, 0, 2.3), Vector3(2.45 * m, 0, 2.65), Vector3(4.0 * m, 0, 3.0)])
		f.bars([Vector3(0.9 * m, 0, 0.0), Vector3(2.45 * m, 0, 1.1), Vector3(4.0 * m, 0, 2.2)])
		f.bar(Vector3(0.9 * m, 0, 1.2), Vector3(4.0 * m, 0, 2.6))
		f.facet(Vector3(1.1 * m, 0.1, -1.6), Vector3(1.1 * m, 0.1, 2.5), Vector3(3.9 * m, 0.1, 3.2), Y, 0.1, [[BLUE, 0], [WHITE, 1]])
		f.facet(Vector3(1.1 * m, -0.1, -1.6), Vector3(1.1 * m, -0.1, 2.5), Vector3(3.9 * m, -0.1, 3.2), -Y, 0.1, [[WHITE, 1], [WHITE, 1]])
		f.bar(Vector3(4.1 * m, 0, 0.6), Vector3(4.1 * m, 0, 4.2))
		points.append(f.mount("cannon", Vector3(4.1 * m, 0, 0.6), -Z))
		for z: float in [1.4, 3.6]:
			points.append(f.mount("jet", Vector3(4.1 * m, 0.1, z), Y))
			points.append(f.mount("jet", Vector3(4.1 * m, -0.1, z), -Y))
			points.append(f.mount("jet", Vector3(4.2 * m, 0, z), X * m))
		points.append(f.mount("thruster", Vector3(4.1 * m, 0, 4.2), Z))
		for y: float in [0.45, -0.35]:
			points.append(f.mount("thruster", Vector3(0.4 * m, y, TAIL + 0.3), Z))
		points.append(f.mount("jet", Vector3(3.3 * m, 0, 1.6), -Z))
	for y: float in [0.45, -0.35]:
		f.bar(Vector3(-0.9, y, TAIL - 0.1), Vector3(0.9, y, TAIL - 0.1))
		f.bar(Vector3(-0.9, y, TAIL + 0.2), Vector3(0.9, y, TAIL + 0.2))
	_fin(f, Vector3(0, 1.2, 1.2), Z * 2.5, Y * 1.5, [BLUE, 2])
	pad(f, "dock", Vector3(0, 1.2, 0.2), Y, X, 1.2) # to ride on the frigate
	f.cable(seat, core)
	f.cable(core, reactors[0])
	f.cable(reactors[0], reactors[1])
	f.chain(core, tank, chains[0])
	f.chain(reactors[1], tank, chains[1])
	return f.finish()


# --- Red ------------------------------------------------------------------------------------

## The Bulwark: a wide, flat body with two long prongs, and room for a fighter between them. The
## bridge stands on its back. One deck from the engines through the gunnery to the guns. Armoured
## blisters on its flanks carry railguns and an engine each, six PDCs cover it all around, and
## fighters hang below it on connectors.
static func red_frigate() -> Ship:
	var f := FrameYard.new()
	var room := [LIGHT, 0]
	var red := [[RED, 0], room]
	var dark := [[DARK, 0], room]
	f.outside = [RED, 3]
	f.inside = room
	f.trim = [DARK, 1]
	f.widest = 3.0
	f.weld = 0.045
	const FLOOR := -1.25
	const ROOF := 1.8 # the floor of the bridge
	const ARM := 4.4 # the middle of a prong
	const GATES := [-3.9, 0.0, 3.7] # the ways into the prongs and out between them
	var body := FrameYard.outline(6.0, 1.7, -1.7, Vector2(1.6, 0.9))
	var hull := {0: 0.2, 1: 0.2, 2: 0.2, 3: 0.2, 4: 0.2, 5: 0.2, 6: 0.2, 7: 0.2}
	var both := {0: red, 2: dark, 4: dark, 6: dark}
	f.hull([[2.0, body], [5.0, body], [8.0, body], [13.0, body], [19.0, body]], {"halved": [0, 1, 2, 3, 4], "split": [3, 4], "thick": hull, "coats": both, "skin": {[0, 2]: [[0.24, "plate"], [0.504, ""], [1.0, "plate"]]}})
	for m: float in [1.0, -1.0]: # around the way up to the bridge
		f.sheet("plate", Vector3(2.6 * m, 1.7, 9.2), Vector3(2.6 * m, 1.7, 10.52), X * 3.6, Y, 0.1, red)
	f.wall(body, 19.0, Z, [], "armor", dark)
	var ways := GATES.map(func(x: float) -> Array: return FrameYard.doorway(x, FLOOR))
	f.wall(body, 2.0, -Z, ways, "plate", red)
	for x: float in GATES:
		f.door(Vector3(x, FLOOR, 2.1), X, Z, [0.05, 1.5 - FLOOR], Y, red if x == 0.0 else [], "OPEN" if x == 0.0 else "GUNS")
	f.deck(2.2, 7.9, 1.9, FLOOR, 0.0, [2.1, 5.0, 8.0])
	for z: float in [2.1, 5.0, 8.0]:
		f.bar(Vector3(-2.2, FLOOR - 0.15, z), Vector3(2.2, FLOOR - 0.15, z))
	f.deck(8.1, 18.8, 1.5, FLOOR, 5.1, [9.5, 11.0, 12.4, 14.5, 16.0, 18.0])
	for m: float in [1.0, -1.0]:
		f.sheet("grate", Vector3(4.0 * m, FLOOR - 0.05, 2.2), Vector3(4.0 * m, FLOOR - 0.05, 3.4), X * 2.2, Y, 0.05, [null, null])
	f.bulkhead(body, 7.9, -Z, [FrameYard.doorway(0.0, FLOOR)])
	f.door(Vector3(0, FLOOR, 8.0), X, Z, [0.05, 1.5 - FLOOR], Y, [], "GUNNERY")
	f.bulkhead(body, 12.9, -Z, [FrameYard.doorway(0.0, FLOOR)])
	f.door(Vector3(0, FLOOR, 13.0), X, Z, [0.05, 1.5 - FLOOR], Y, [], "ENGINES")
	# Prongs.
	for m: float in [1.0, -1.0]:
		var x := ARM * m
		var prong := FrameYard.outline(1.6, 1.5, -1.5, Vector2(0.6, 0.5), Vector2(0.3, 0.3), x)
		var tip := FrameYard.outline(1.0, 0.7, -0.9, Vector2(0.36, 0.3), Vector2(0.3, 0.3), x)
		var inner := 6 if m > 0.0 else 2
		var glass := [[0.35, "plate"], [0.65, "glass"], [1.0, "plate"]]
		f.hull([[-13.0, tip], [-9.0, prong], [-3.5, prong], [2.0, prong]], {"thick": hull, "coats": {0: red, 4: dark, inner: [[YELLOW, 4], room], 8 - inner: red}, "skin": {[8 - inner, 1]: glass, [8 - inner, 2]: glass}})
		f.wall(tip, -13.0, -Z, [], "armor", dark)
		f.deck(-10.4, 1.9, 1.1, FLOOR, 1.3, [-9.0, -6.2, -3.5, -0.7], x, x)
		f.sheet("armor", Vector3(x + 1.6 * m, 0, -8.8), Vector3(x + 1.6 * m, 0, -3.6), Y * 1.4, X * m, 0.2, dark)
	# Bridge.
	var low := FrameYard.outline(2.2, 3.5, 1.5, Vector2(0.7, 0.7), Vector2.ZERO)
	var high := FrameYard.outline(2.2, 4.6, 1.5, Vector2(0.7, 0.7), Vector2.ZERO)
	f.hull([[4.6, low], [8.0, high], [12.0, high]], {"coats": {0: dark, 2: red, 6: red}, "skin": {[4, -1]: [[1.0, ""]], [2, 0]: [[0.3, "plate"], [0.75, "glass"], [1.0, "plate"]], [6, 0]: [[0.3, "plate"], [0.75, "glass"], [1.0, "plate"]]}})
	f.panel(Vector3(-1.5, 3.5, 4.6), Vector3(1.5, 3.5, 4.6), Vector3(-2.2, 2.8, 4.6), Vector3(2.2, 2.8, 4.6), -Z, [[1.0, "plate"]], 0.0, 0.1, dark)
	f.sheet("glass", Vector3(-2.2, 2.3, 4.6), Vector3(2.2, 2.3, 4.6), Y * 1.0, -Z)
	f.wall(high, 12.0, Z, [], "plate", dark)
	var seats := []
	f.bar(Vector3(-2.2, 1.9, 6.2), Vector3(2.2, 1.9, 6.2))
	f.bar(Vector3(-2.2, 1.9, 8.0), Vector3(2.2, 1.9, 8.0))
	for at: Vector3 in [Vector3(0, 2.0, 6.2), Vector3(1.4, 2.0, 8.0), Vector3(-1.4, 2.0, 8.0)]:
		seats.append(_seat(f, at))
	for m: float in [1.0, -1.0]:
		_fin(f, Vector3(2.0 * m, 4.0, 8.8), Z * 3.1, Vector3(0.7 * m, 2.0, 0), [DARK, 1])
	# Gunnery: the flight computer, what aims the PDCs and what turns the ship.
	var core := f.put("core", Vector3(-2.3, FLOOR + 0.35, 9.5))
	f.put("gyro", Vector3(-3.4, FLOOR + 0.35, 9.5))
	f.put("gyro", Vector3(3.4, FLOOR + 0.35, 9.5))
	f.put("gyro", Vector3(2.3, FLOOR + 0.35, 9.5))
	var targeters := []
	for m: float in [1.0, -1.0]:
		targeters.append(f.put("targeter", Vector3(2.3 * m, FLOOR + 0.35, 11.0)))
		f.put("gyro", Vector3(4.5 * m, FLOOR + 0.35, 9.5))
	# Engine room: machines on both sides of the way through.
	var reactors: Array[Part] = []
	var more: Array[Part] = []
	var tanks: Array[Part] = []
	for m: float in [1.0, -1.0]:
		for x: float in [2.4, 3.7]:
			f.bar(Vector3(x * m, FLOOR - 0.15, 16.1), Vector3(x * m, FLOOR - 0.15, 17.9))
			reactors.append(f.put("reactor", Vector3(x * m, FLOOR + 0.45, 17.0)))
			f.bar(Vector3(x * m, FLOOR - 0.15, 13.6), Vector3(x * m, FLOOR - 0.15, 15.8))
			more.append(f.put("reactor", Vector3(x * m, FLOOR + 0.45, 15.0)))
			f.bar(Vector3(x * m, 0.55, 13.1), Vector3(x * m, 0.55, 18.9))
			for z: float in [14.6, 17.0]:
				tanks.append(f.put("tank", Vector3(x * m, 0.65 + 0.42, z)))
		for x: float in [0.8, 2.4, 3.7]:
			for z: float in [13.0, 18.9] if x > 1.0 else [18.9]:
				f.bar(Vector3(x * m, -1.5, z), Vector3(x * m, 1.5, z), Z)
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(3.8 * m, FLOOR - 0.15, 10.2), Vector3(3.8 * m, FLOOR - 0.15, 12.0))
		reactors.append(f.put("reactor", Vector3(3.8 * m, FLOOR + 0.45, 11.2)))
	# Beams along the floor and the roof, which carry the push of the engines to the front.
	for y: float in [1.6, -1.6]:
		for m: float in [1.0, -1.0]:
			for run: Vector2 in [Vector2(2.2, 4.9), Vector2(5.1, 7.9), Vector2(8.1, 12.9), Vector2(13.1, 18.8)]:
				f.bar(Vector3(3.35 * m, y, run.x), Vector3(3.35 * m, y, run.y))
			f.bar(Vector3(0.8 * m, y, 13.1), Vector3(0.8 * m, y, 18.8))
	# Large engines.
	var engines := []
	for y: float in [-0.73, 0.0, 0.73]:
		for m: float in [1.0, -1.0]:
			f.bar(Vector3(1.65 * m, y, 19.1), Vector3(5.8 * m, y, 19.1))
		f.bar(Vector3(-1.6, y, 19.1), Vector3(1.6, y, 19.1))
	for m: float in [1.0, -1.0, 0.0]:
		var under := []
		for i in 9:
			under.append(Vector2((i % 3 - 1) * 0.73, (i / 3 - 1) * 0.73))
		engines.append(f.heavy(Vector3(3.2 * m, 0, 19.2), under)[4])
	# Cargo, in two blocks beside the way through.
	var stores := []
	for m: float in [1.0, -1.0]:
		for x: float in [3.0, 4.0]:
			f.bar(Vector3(x * m, -1.6, 5.3), Vector3(x * m, -1.6, 7.4))
		stores.append(_crates(f, Vector3(3.5 * m, -0.5, 6.38), Vector3i(2, 2, 3)))
	var access := f.access(Vector3(3.0, 1.9, 2.56), Y)
	# Guns in the tips of the prongs; steering at both ends.
	var lines := []
	for m: float in [1.0, -1.0]:
		var line := []
		f.bar(Vector3(ARM * m - 1.0, -0.1, -13.3), Vector3(ARM * m + 1.0, -0.1, -13.3))
		for x: float in [0.4, -0.4]:
			line.append(f.mount("cannon", Vector3(ARM * m + x, -0.1, -13.4), -Z))
		line.append(pad(f, "pdc", Vector3(ARM * m, 1.7, -3.5), Y))
		line.append_array(_pod(f, Vector3(5.8 * m, 0, -9.0), X * m, 2.4, [["thruster", -Z, 0.8], ["thruster", -Z, 1.7], ["thruster", Y, 0.9], ["thruster", -Y, 0.9], ["thruster", X * m, 0.0]]))
		lines.append(line)
	for m: float in [1.0, -1.0]:
		lines.append(_pod(f, Vector3(5.8 * m, 0, 18.9), X * m, 2.4, [["thruster", -Z, 0.8], ["thruster", -Z, 1.7], ["thruster", Y, 0.9], ["thruster", -Y, 0.9], ["thruster", X * m, 0.0]]))
	# Blisters on the flanks, with a railgun in front and a PDC on top.
	for m: float in [1.0, -1.0]:
		var x := 7.4 * m
		var blister := FrameYard.outline(0.8, 1.0, -1.0, Vector2(0.4, 0.4), Vector2(0.4, 0.4), x)
		var beak := FrameYard.outline(0.6, 0.5, -0.6, Vector2(0.2, 0.2), Vector2(0.2, 0.2), x)
		f.hull([[2.6, beak], [5.0, blister], [8.0, blister], [12.9, blister], [15.0, beak]], {"thick": hull, "coats": {0: red, 4: dark, 2: [[YELLOW, 4], room] if m > 0.0 else dark, 6: dark if m > 0.0 else [[YELLOW, 4], room]}})
		f.wall(beak, 2.6, -Z, [], "armor", dark)
		f.wall(beak, 15.0, Z, [], "armor", dark)
		f.bar(Vector3(x - 0.5, 0, 14.9), Vector3(x + 0.5, 0, 14.9))
		f.bar(Vector3(x - 0.7, 0, 15.3), Vector3(x + 0.7, 0, 15.3))
		lines[2 if m > 0.0 else 3].append(f.mount("thruster", Vector3(x, 0, 15.4), Z))
		for z: float in [5.0, 8.0, 12.8]:
			for y: float in [0.45, -0.45]:
				f.bar(Vector3(6.2 * m, y, z), Vector3(6.6 * m - 0.2 * m, y, z))
		var line: Array = lines[0 if m > 0.0 else 1]
		f.bar(Vector3(x - 0.5, 0, 2.7), Vector3(x + 0.5, 0, 2.7))
		f.bar(Vector3(x - 0.7, 0, 2.3), Vector3(x + 0.7, 0, 2.3))
		line.append(f.mount("railgun", Vector3(x, 0, 2.2), -Z))
		line.append(pad(f, "pdc", Vector3(x, 1.2, 8.0), Y))
		for z: float in [6.5, 11.0]:
			lines[2 if m > 0.0 else 3].append(pad(f, "thruster", Vector3(x + 1.0 * m, 0, z), X * m))
	var guards := [pad(f, "pdc_rail", Vector3(0, 4.7, 10.0), Y), pad(f, "pdc_rail", Vector3(4.0, -1.9, 16.0), -Y)]
	# A bridge between the prongs, and connectors for fighters below it and below the body.
	for z: float in [-6.2, -3.5]:
		for y: float in [0.5, -0.9]:
			f.bar(Vector3(-2.7, y, z), Vector3(2.7, y, z))
		f.bar(Vector3(0, -0.8, z), Vector3(0, 0.4, z), Z)
	for y: float in [0.6, -1.0]:
		f.sheet("plate", Vector3(0, y, -6.3), Vector3(0, y, -3.4), X * 5.2, Y if y > 0.0 else -Y, 0.1, [[YELLOW, 4], room] if y > 0.0 else dark)
	var berths := [pad(f, "dock", Vector3(0, -1.1, -4.85), -Y, Z, 2.8), pad(f, "dock", Vector3(0, -1.9, 9.5), -Y, Z, 2.8)]
	for s: Part in seats:
		f.cable(s, core)
	f.cable(core, reactors[0])
	reactors.append_array(more)
	for i in range(1, reactors.size()):
		f.cable(reactors[i - 1], reactors[i])
	for i in range(1, tanks.size()):
		f.pipe(tanks[i - 1], tanks[i])
	f.chain(reactors[3], tanks[7], lines[3] + [engines[1]])
	f.chain(reactors[0], tanks[0], lines[2] + [engines[0], engines[2]])
	f.chain(reactors[1], tanks[2], lines[0])
	f.chain(reactors[2], tanks[5], lines[1])
	f.cable(reactors[0], targeters[0])
	f.cable(targeters[0], targeters[1])
	f.cable(targeters[0], guards[0])
	f.cable(targeters[1], guards[1])
	f.pipe(tanks[1], berths[1])
	f.pipe(berths[1], berths[0])
	f.pipe(stores[0][0], access)
	f.pipe(stores[0][2], seats[0])
	f.pipe(stores[0][6], stores[1][6])
	return f.finish()


## The Ox: a cab low in front of a big closed hold with crates on both sides of the way through.
## Two arms reach forward around the cab with a drill each.
static func red_miner() -> Ship:
	var f := FrameYard.new()
	var room := [LIGHT, 0]
	var red := [[RED, 0], room]
	var dark := [[DARK, 0], room]
	var stripes := [[YELLOW, 4], room]
	f.outside = [RED, 3]
	f.inside = room
	f.trim = [DARK, 1]
	f.widest = 3.0
	f.weld = 0.045
	const FLOOR := -1.25
	var o := func(w: float, high: float, low: float, cut: float) -> PackedVector2Array:
		return FrameYard.outline(w, high, low, Vector2(cut, cut))
	var face: PackedVector2Array = o.call(1.3, 0.3, -1.7, 0.4)
	var cab: PackedVector2Array = o.call(1.9, 1.7, -1.8, 0.5)
	var hold: PackedVector2Array = o.call(3.3, 1.9, -1.9, 0.8)
	var hatch := _hatch(f, -1.9, -5.0, -6.6, -3.0, -1.3, 1.2, -1.0, dark)
	f.hull([[-8.6, face], [-6.6, cab], [-3.0, cab]], {"skin": {[0, 0]: [[0.15, "plate"], [0.95, "glass"], [1.0, "plate"]], [6, 1]: hatch}, "coats": {0: stripes, 2: dark, 6: dark, 4: dark}})
	f.wall(face, -8.6, -Z, [], "armor", dark)
	f.hull([[-3.0, hold], [2.0, hold], [7.0, hold], [11.0, hold]], {"coats": {0: red, 4: dark, 2: [[RED, 3], room], 6: [[RED, 3], room]}, "thick": {0: 0.2, 4: 0.2}})
	f.wall(hold, -3.0, -Z, [FrameYard.doorway(0.0, FLOOR)], "plate", red)
	f.door(Vector3(0, FLOOR, -2.9), X, Z, [0.05, 1.7 - FLOOR], Y, [], "HOLD")
	f.wall(hold, 11.0, Z, [], "armor", dark)
	f.bulkhead(hold, 6.9, -Z, [FrameYard.doorway(0.0, FLOOR)])
	f.door(Vector3(0, FLOOR, 7.0), X, Z, [0.05, 1.7 - FLOOR], Y, [], "ENGINES")
	f.deck(-7.4, -3.1, 1.4, FLOOR, 1.8, [-6.5, -4.8, -3.1])
	f.deck(-2.9, 6.9, 0.9, FLOOR, 0.0, [-2.7, -1.6, 0.4, 2.9, 4.9, 6.6])
	for z: float in [-2.7, -1.6, 0.4, 2.9, 4.9, 6.6]: # in halves, so that the two loads do not pull at each other
		for m: float in [1.0, -1.0]:
			f.bar(Vector3(0.05 * m, FLOOR - 0.15, z), Vector3(0.95 * m, FLOOR - 0.15, z))
	for m: float in [1.0, -1.0]: # carry the floor, and beside it the crates
		f.bars([Vector3(0.6 * m, -1.6, -2.9), Vector3(0.6 * m, -1.6, 2.0), Vector3(0.6 * m, -1.6, 6.9)])
		for x: float in [1.5, 2.4]:
			f.bar(Vector3(x * m, -1.8, -1.9), Vector3(x * m, -1.8, 0.7))
			f.bar(Vector3(x * m, -1.8, 2.6), Vector3(x * m, -1.8, 5.2))
	f.deck(7.1, 10.8, 0.9, FLOOR, 3.1, [7.3, 9.0, 10.6])
	# Cargo.
	var racks := []
	for m: float in [1.0, -1.0]:
		for z: float in [-0.6, 3.9]: # two short blocks bend less with the hull than a long one
			racks.append(_crates(f, Vector3(2.02 * m, -0.7, z), Vector3i(2, 2, 3)))
	# Engines.
	var reactors: Array[Part] = []
	var tanks: Array[Part] = []
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(2.0 * m, FLOOR - 0.15, 7.4), Vector3(2.0 * m, FLOOR - 0.15, 10.5))
		f.bar(Vector3(2.0 * m, 0.25, 7.1), Vector3(2.0 * m, 0.25, 10.9))
		for z: float in [8.2, 9.8]:
			reactors.append(f.put("reactor", Vector3(2.0 * m, FLOOR + 0.45, z)))
			tanks.append(f.put("tank", Vector3(2.0 * m, 0.35 + 0.42, z)))
		for z: float in [7.0, 10.9]:
			f.bar(Vector3(2.0 * m, -1.7, z), Vector3(2.0 * m, 1.7, z), Z)
	for y: float in [0.73, 0.0, -0.73]:
		f.bar(Vector3(-3.1, y, 11.3), Vector3(3.1, y, 11.3))
	for x: float in [0.73, 0.0, -0.73]:
		f.bar(Vector3(x, -1.7, 10.9), Vector3(x, 1.7, 10.9), Z)
	var under := []
	for i in 9:
		under.append(Vector2((i % 3 - 1) * 0.73, (i / 3 - 1) * 0.73))
	var engines: Array = [f.heavy(Vector3(0, 0, 11.4), under)[4]]
	for m: float in [1.0, -1.0]:
		engines.append(f.mount("thruster", Vector3(2.2 * m, 0, 11.4), Z))
	# Seat, core and gyro.
	_footing(f, Vector3(-1.8, FLOOR, -5.9), Vector3(1.8, FLOOR, -5.9))
	var seat := _seat(f, Vector3(0, FLOOR, -5.9))
	f.bar(Vector3(1.2, FLOOR - 0.15, -4.7), Vector3(1.2, FLOOR - 0.15, -3.2))
	var core := f.put("core", Vector3(1.2, FLOOR + 0.35, -4.2))
	f.bar(Vector3(-1.3, FLOOR - 0.15, -4.7), Vector3(-1.3, FLOOR - 0.15, -3.2))
	f.put("gyro", Vector3(-1.3, FLOOR + 0.35, -3.6))
	# Arms, armoured on the outside, with the drills and everything that steers in front.
	var front := []
	for m: float in [1.0, -1.0]:
		for y: float in [0.6, -0.8]:
			f.bar(Vector3(2.9 * m, y, -2.95), Vector3(2.9 * m, y, -8.0))
		f.bar(Vector3(2.9 * m, -0.7, -3.2), Vector3(2.9 * m, 0.5, -3.2), Z)
		f.bar(Vector3(2.9 * m, -1.0, -8.1), Vector3(2.9 * m, 0.8, -8.1), Z)
		f.bar(Vector3(2.9 * m, -0.7, -5.4), Vector3(2.9 * m, 0.5, -5.4), Z)
		f.sheet("armor", Vector3(3.0 * m, -0.1, -7.5), Vector3(3.0 * m, -0.1, -3.1), Y * 1.6, X * m, 0.2, stripes)
		f.sheet("plate", Vector3(2.8 * m, -0.1, -8.2), Vector3(2.8 * m, -0.1, -5.6), Y * 1.4, X * -m, 0.1, dark)
		front.append(f.mount("drill", Vector3(2.9 * m, -0.6, -8.2), -Z))
		front.append(f.mount("jet", Vector3(2.9 * m, 0.4, -8.2), -Z))
		front.append(f.mount("jet", Vector3(2.9 * m, 0.7, -7.0), Y))
		front.append(f.mount("jet", Vector3(2.9 * m, -0.9, -7.0), -Y))
		front.append(f.mount("jet", Vector3(3.0 * m, -0.1, -7.9), X * m))
	var back := []
	for m: float in [1.0, -1.0]:
		back.append_array(_pod(f, Vector3(3.1 * m, 0, 2.0), X * m, 1.4, [["jet", -Z, 0.9], ["jet", X * m, 0.0]]))
		back.append_array(_pod(f, Vector3(3.1 * m, 0, 10.9), X * m, 1.4, [["jet", -Z, 0.9], ["jet", Y, 0.9], ["jet", -Y, 0.9], ["jet", X * m, 0.0]]))
	var access := f.access(Vector3(0, 2.1, 2.46), Y)
	f.cable(seat, core)
	f.chain(core, tanks[0], front)
	f.cable(core, reactors[0])
	for i in range(1, 4):
		f.cable(reactors[i - 1], reactors[i])
	f.pipe(tanks[0], tanks[1])
	f.pipe(tanks[1], tanks[3])
	f.pipe(tanks[3], tanks[2])
	f.chain(reactors[3], tanks[2], back + engines)
	f.pipe(racks[1][10], tanks[0])
	f.pipe(racks[0][2], seat)
	f.pipe(racks[0][0], racks[2][1])
	f.pipe(racks[0][10], racks[1][2])
	f.pipe(racks[2][11], racks[3][3])
	f.pipe(racks[0][6], access)
	return f.finish()


## The Razor: an armoured wedge between two blades, with the guns side by side at their tips.
static func red_fighter() -> Ship:
	var f := FrameYard.new()
	var room := [DARK, 1]
	var red := [[RED, 1], room]
	var dark := [[DARK, 0], room]
	f.outside = [RED, 3]
	f.inside = room
	f.trim = [DARK, 1]
	f.weld = 0.05
	const TAIL := 3.0
	var body := FrameYard.outline(1.8, 0.9, -0.7, Vector2(1.0, 0.4))
	var nose := FrameYard.outline(0.9, 0.0, -0.4, Vector2(0.45, 0.18))
	f.hull([[-3.8, nose], [-0.8, body], [TAIL, body]], {"open": [0], "skin": {[0, 0]: [[0.45, "plate"], [1.0, "glass"]]}, "thick": {1: 0.2, 7: 0.2}, "coats": {0: [[RED, 5], room], 4: dark, 2: dark, 6: dark}})
	f.bar(Vector3(-0.8, -0.2, -3.7), Vector3(0.8, -0.2, -3.7))
	f.sheet("armor", Vector3(-1.0, -0.2, -3.8), Vector3(1.0, -0.2, -3.8), Y * 0.4, -Z, 0.2, dark)
	f.wall(body, TAIL, Z, [], "armor", dark)
	f.bar(Vector3(-1.6, -0.6, -0.5), Vector3(1.6, -0.6, -0.5))
	var seat := f.put("seat", Vector3(0, 0.2, -0.5))
	f.bar(Vector3(0, -0.6, -0.4), Vector3(0, -0.6, TAIL - 0.2))
	var core := f.put("core", Vector3(0, -0.1, 0.4))
	var reactors := [f.put("reactor", Vector3(0, 0.0, 1.6)), null]
	f.bar(Vector3(-1.0, -0.6, 0.1), Vector3(-1.0, -0.6, TAIL - 0.2))
	f.bar(Vector3(1.0, -0.6, 0.1), Vector3(1.0, -0.6, TAIL - 0.2))
	reactors[1] = f.put("reactor", Vector3(-1.02, 0.0, 1.6))
	var tank := f.put("tank", Vector3(1.02, -0.08, 1.6))
	for y: float in [0.1]:
		f.bar(Vector3(-1.7, y, TAIL - 0.1), Vector3(1.7, y, TAIL - 0.1))
		f.bar(Vector3(-1.7, y, TAIL + 0.3), Vector3(1.7, y, TAIL + 0.3))
	var chains := [[], []]
	for m: float in [1.0, -1.0]:
		var points: Array = chains[0 if m > 0.0 else 1]
		# Blade: two beams ahead of the wing, closed with plates.
		f.bars([Vector3(2.7 * m, 0.1, -3.9), Vector3(2.7 * m, 0.1, 0.3), Vector3(2.7 * m, 0.1, TAIL)])
		for z: float in [-0.7, 1.2, TAIL - 0.2]:
			f.bar(Vector3(1.6 * m, 0.1, z), Vector3(2.6 * m, 0.1, z))
		f.facet(Vector3(1.9 * m, 0.2, -0.9), Vector3(2.9 * m, 0.2, -0.9), Vector3(2.9 * m, 0.2, -3.7), Y, 0.1, red)
		f.facet(Vector3(1.9 * m, 0.0, -0.9), Vector3(2.9 * m, 0.0, -0.9), Vector3(2.9 * m, 0.0, -3.7), -Y, 0.1, dark)
		f.sheet("plate", Vector3(2.35 * m, 0.2, -0.9), Vector3(2.35 * m, 0.2, TAIL), X * 1.1, Y, 0.1, red)
		f.sheet("plate", Vector3(2.35 * m, 0.0, -0.9), Vector3(2.35 * m, 0.0, TAIL), X * 1.1, -Y, 0.1, dark)
		f.sheet("armor", Vector3(2.8 * m, 0.1, -3.9), Vector3(2.8 * m, 0.1, -0.6), Y * 0.5, X * m, 0.2, [[YELLOW, 4], room])
		f.bar(Vector3(1.9 * m, 0.1, -4.0), Vector3(3.5 * m, 0.1, -4.0))
		for x: float in [2.3, 3.1]:
			points.append(f.mount("cannon", Vector3(x * m, 0.1, -4.1), -Z))
		for z: float in [-0.3, 2.4]:
			points.append(f.mount("jet", Vector3(2.8 * m, 0.1, z), X * m))
		for z: float in [-1.6, 2.3]:
			points.append(f.mount("jet", Vector3(2.7 * m, 0.2, z), Y))
			points.append(f.mount("jet", Vector3(2.7 * m, 0.0, z), -Y))
		points.append(f.mount("jet", Vector3(1.95 * m, 0.1, -0.8), -Z))
		points.append(f.mount("thruster", Vector3(2.7 * m, 0.1, TAIL), Z))
		for x: float in [0.4, 1.2]:
			points.append(f.mount("thruster", Vector3(x * m, 0.1, TAIL + 0.4), Z))
		_fin(f, Vector3(0.75 * m, 1.0, 0.6), Z * 2.3, Vector3(0.6 * m, 1.4, 0), [RED, 1])
	pad(f, "dock", Vector3(0, 1.0, 1.2), Y, X, 1.2) # to ride on the frigate
	f.cable(seat, core)
	f.cable(core, reactors[0])
	f.cable(reactors[0], reactors[1])
	f.chain(core, tank, chains[0])
	f.chain(reactors[1], tank, chains[1])
	return f.finish()
