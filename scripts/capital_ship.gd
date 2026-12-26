class_name CapitalShip
extends RefCounted
## The large white ship for the player, the Meridian, and the drones that ride on it. Its hull is
## a row of airtight rooms with one straight way through, from the engines to the bridge, and
## hatches on both sides. Around that stands everything else: two long tusks in front, a tower
## on the back, a keel, and wings like boxes that end in blades with an engine at every corner.
## In each of the four corners between hull and blades there is a berth for a drone.
##
## Heights count from the floor of the rooms. Everything lies on a grid of 0.1 m, see TightYard,
## so that nothing overlaps. Building it is slow, so the game loads it ready-made; after a change
## here it has to be made again with tests/bake_ships.gd.

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

const WHITE := Color("e9ebea")
const LIGHT := Color("b9c0c6")
const GREY := Color("4a4e54")
const ORANGE := Color("f0641e")

const TAIL := 28.6 # where the rooms end
const RINGS := [0.1, 2.0, 4.0, 8.0, 10.0, 12.0, 14.5, 15.7, 17.0, 19.0, 21.0, 23.5, 24.7, 26.0, 28.5]
const SPARS := [14.5, 15.7, 17.0, 19.0, 21.0, 23.5, 24.7, 26.0] # the frames of the wings, at the same places as rings
const OVER := 2.4 # how high the spars above the rooms are
const UNDER := -0.5 # and those below
const TIP := 7.4 # how far out the blades are
const BLADE := Vector2(-3.2, 5.1) # from the lower to the upper nacelle


const DRONE := "res://ships/white-drone.json"

static var _plan := [] # of the drone


## A drone that is ready to fly.
static func new_drone() -> Ship:
	var ship := Ship.new()
	if _plan.is_empty():
		_plan = JSON.parse_string(FileAccess.get_file_as_string(DRONE))
	ship.load_blueprint(_plan.duplicate(true))
	ship.refresh()
	ship.set_meta("name", Carriers.NAME)
	for part in ship.parts:
		if part.type == "tank":
			part.fuel = Parts.stat("tank", "fuel")
	return ship


static func _yard(half_width: float) -> TightYard:
	var f := TightYard.new(half_width, 0.0)
	f.outside = [WHITE, 0]
	f.inside = [LIGHT, 0]
	f.trim = [GREY, 1]
	f.weld = 0.05
	return f


## A closed box from corner to corner, with its frame inside. `rings` are the places of the frames
## between its ends, where its plates are cut as well. With `open` it has no plate below: its frame
## stands on what is there.
static func _box(f: TightYard, a: Vector3, b: Vector3, rings: Array, top := [], sides := [], ends := [], open := false) -> void:
	var from := a.z
	var low := a.y + (0.1 if open else 0.2)
	for z: float in rings + [b.z]:
		f.slab("plate", Vector3(a.x, b.y - 0.1, from), Vector3(b.x, b.y, z), Y, top)
		if not open:
			f.slab("plate", Vector3(a.x, a.y, from), Vector3(b.x, a.y + 0.1, z), -Y, sides)
		f.slab("plate", Vector3(a.x, a.y + 0.1, from), Vector3(a.x + 0.1, b.y - 0.1, z), -X, sides)
		f.slab("plate", Vector3(b.x - 0.1, a.y + 0.1, from), Vector3(b.x, b.y - 0.1, z), X, sides)
		from = z
	f.slab("plate", Vector3(a.x + 0.1, a.y + 0.1, a.z), Vector3(b.x - 0.1, b.y - 0.1, a.z + 0.1), -Z, ends)
	f.slab("plate", Vector3(a.x + 0.1, a.y + 0.1, b.z - 0.1), Vector3(b.x - 0.1, b.y - 0.1, b.z), Z, ends)
	for x: float in [a.x + 0.2, b.x - 0.2]:
		for y: float in [low, b.y - 0.2]:
			var long := b.z - a.z - 0.2
			var pieces := ceili(long / 6.0) # short ones share the load better
			for i in pieces:
				f.stick(Vector3(x, y, a.z + 0.1 + long * i / pieces), Vector3(x, y, a.z + 0.1 + long * (i + 1) / pieces))
	for z: float in [a.z + 0.2] + rings + [b.z - 0.2]:
		for y: float in [low, b.y - 0.2]:
			f.stick(Vector3(a.x + 0.3, y, z), Vector3(b.x - 0.3, y, z))
		if b.y - a.y > 1.05:
			for x: float in [a.x + 0.2, b.x - 0.2]:
				f.stick(Vector3(x, low + 0.1, z), Vector3(x, b.y - 0.3, z))


## A wedge in front of a box, or behind it with `way` = Z: from the edge at the height `edge` down
## to the height `foot`, `deep` metres out.
static func _wedge(f: TightYard, left: float, right: float, foot: float, edge: float, z: float, deep: float, way := -Z, coats := []) -> void:
	var up := signf(edge - foot)
	for side: Array in [[left, -X], [right, X]]:
		var n: Vector3 = side[1]
		var x: float = side[0] - n.x * 0.1
		f.gusset(Vector3(x, foot, z), Vector3(x, foot, z) + way * deep, Vector3(x, edge, z), n)
	var out := (way * absf(edge - foot) + Y * up * deep).normalized()
	var top := Vector3((left + right) / 2.0, edge, z)
	var tip := Vector3((left + right) / 2.0, foot, z) + way * deep
	f.sheet("plate", top, tip, X * (right - left), out, 0.1, coats)
	# Its frame: a beam along the foot of the box, and one under both edges of the slope.
	f.stick(Vector3(left + 0.1, foot + 0.1 * up, z) + way * 0.1, Vector3(right - 0.1, foot + 0.1 * up, z) + way * 0.1)
	var down := (tip - top).normalized()
	var high := absf(edge - foot)
	for x: float in [left + 0.2, right - 0.2]:
		var aside := X * (x - top.x) - out * 0.1
		f.bar(top + aside + down * (0.2 * high / deep + 0.03), tip + aside - down * (0.2 * deep / high + 0.03), out)


## A brace between two beams that run the same way across the ship or up it, one frame apart along z:
## it leaves the frame at `from.z` where that is at `from` and meets the one at `to.z`. Its edges just touch them.
static func _brace(f: TightYard, from: Vector3, to: Vector3) -> void:
	var way := signf(to.z - from.z)
	var across := Vector3(to.x - from.x, to.y - from.y, 0).length()
	var deep := absf(to.z - from.z) - 0.2
	for i in 4: # it leans, so its own width takes up a little less than 0.1 m at each end
		var lean := Vector2(across, deep).normalized().x
		deep = absf(to.z - from.z) - 0.2 - 0.2 * lean
	var gap := (absf(to.z - from.z) - deep) / 2.0
	f.stick(from + Z * way * gap, to - Z * way * gap)


static func _mirror(m: float, inner: float, outer: float) -> Vector2:
	return Vector2(minf(inner * m, outer * m), maxf(inner * m, outer * m))


static func build() -> Ship:
	var f := _yard(2.4)
	var orange := [[ORANGE, 0], [LIGHT, 0]]
	var racing := [[ORANGE, 5], [LIGHT, 0]]
	var both := [[ORANGE, 0], [ORANGE, 0]]
	var dark := [[GREY, 0], [LIGHT, 0]]
	_rooms(f, orange, racing, both, dark)
	# --- What stands in the rooms ---
	var seats := [f.stand("seat", Vector3(0, 0, -0.5)), f.stand("seat", Vector3(1.5, 0, 2.9)), f.stand("seat", Vector3(-1.5, 0, 2.9))]
	for m: float in [1.0, -1.0]: # a bunk on both sides, and a locker behind each
		f.stick(Vector3(2.3 * m, 0.4, 8.1), Vector3(2.3 * m, 0.4, 9.9))
		for z: float in [8.4, 9.7]:
			f.stick(Vector3(2.2 * m, 0.4, z), Vector3(1.5 * m, 0.4, z))
		f.stick(Vector3(1.4 * m, 0.4, 8.3), Vector3(1.4 * m, 0.4, 9.8))
		f.slab("plate", Vector3(1.3 * m, 0.5, 8.3), Vector3(2.4 * m, 0.6, 9.8), Y, both)
	var stores: Array[Part] = []
	for m: float in [1.0, -1.0]:
		stores.append(f.stand("crate", Vector3(1.7 * m, 0, 11.0)))
		for z: float in [13.2, 14.2, 15.2, 16.2]:
			var low := f.stand("crate", Vector3(1.7 * m, 0, z))
			f.put("crate", Vector3(1.7 * m, 1.5, z))
			stores.append(low)
	var core := f.stand("core", Vector3(1.8, 0, 19.9))
	var targeters := []
	for at: Vector3 in [Vector3(1.8, 0, 18.95), Vector3(1.8, 0, 18.0), Vector3(-1.8, 0, 18.0), Vector3(-1.8, 0, 18.95), Vector3(-1.8, 0, 19.9)]:
		targeters.append(f.stand("targeter", at))
	var reactors: Array[Part] = []
	var tanks: Array[Part] = []
	for m: float in [1.0, -1.0]:
		f.overhead(1.8 * m, 17.0, 19.0)
		f.overhead(1.8 * m, 19.0, 21.0)
		for z: float in [17.9, 19.9, 20.75]:
			f.hang("gyro", 1.8 * m, z - (0.3 if z > 20.5 else 0.0) + (0.0 if z < 19.5 or z > 20.5 else -0.4))
		for run: Array in [[21.0, 23.5], [23.5, 24.7], [24.7, 26.0], [26.0, 28.5]]:
			f.overhead(1.7 * m, run[0], run[1])
		for z: float in [22.3, 23.8, 25.3, 26.8]:
			reactors.append(f.stand("reactor", Vector3(1.7 * m, 0, z)))
			tanks.append(f.hang("tank", 1.7 * m, z))
	for m: float in [1.0, -1.0]: # two more in the wings
		reactors.append(f.put("reactor", Vector3(3.8 * m, UNDER + 0.1 + 0.5, 21.0)))
	var lines := _outside(f, tanks, orange, racing, dark)
	# --- Cables and pipes ---
	for s: Part in seats:
		f.cable(s, core)
	for i in range(1, 8):
		f.cable(reactors[i - 1], reactors[i])
		f.pipe(tanks[i - 1], tanks[i])
	for i in range(8, tanks.size()): # those in the wings hang on the ones inside
		f.pipe(tanks[i - 1] if i % 4 != 0 else tanks[2 if i < 12 else 6], tanks[i])
	f.cable(reactors[2], reactors[8])
	f.cable(reactors[6], reactors[9])
	f.cable(core, reactors[0])
	f.cable(reactors[0], targeters[0])
	for i in range(1, targeters.size()):
		f.cable(targeters[i - 1], targeters[i])
	for i in lines.right.size():
		f.chain(reactors[1 + i], tanks[i], lines.right[i])
	for i in lines.left.size():
		f.chain(reactors[5 + i], tanks[4 + i], lines.left[i])
	for i in lines.guards.size():
		f.cable(targeters[-1] if i == 0 else lines.guards[i - 1], lines.guards[i])
	f.pipe(tanks[7], lines.berths[0])
	for i in range(1, lines.berths.size()):
		f.pipe(lines.berths[i - 1], lines.berths[i])
	for i in range(1, stores.size()):
		f.pipe(stores[i - 1], stores[i])
	f.pipe(stores[0], seats[0])
	f.pipe(stores[-1], lines.access)
	f.pipe(lines.access, lines.berths[-1]) # one net for ore and propellant, so that both go through the port
	for berth: Part in lines.berths.slice(0, 4):
		var made: Array = f.ship.parts.filter(func(p: Part) -> bool: return p.type == "dock" and p.center().distance_to(berth.center()) < 0.6)
		made[0].setup.drone = true
	var ship := f.finish()
	ShipLights.fit(ship)
	return ship


## The hull itself: bridge, lobby with the hatches, quarters, hold, computers and engine room.
static func _rooms(f: TightYard, orange: Array, racing: Array, both: Array, dark: Array) -> void:
	for run: Array in [[-2.0, 0.0, 2.0], [2.0, 2.0, 4.0], [4.0, 4.0, 8.0], [8.0, 8.0, 12.0], [12.0, 12.0, 17.0], [17.0, 17.0, 21.0], [21.0, 21.0, 24.7], [24.7, 24.7, TAIL]]:
		f.rails(run[0], run[1], run[2])
	for z: float in RINGS:
		f.ring(z)
	f.low_nose(0.0, "armor", [], orange, true)
	f.belly(-2.0, 0.1)
	var from := 0.0
	for z: float in RINGS.slice(1, -1) + [TAIL]:
		f.roof(from, z, racing if z < 5.0 else [])
		f.belly(maxf(from, 0.1), z)
		from = z
	for m: float in [1.0, -1.0]:
		f.side(m, 0.0, [[2.0, "glass"], [4.0, "glass"], [5.2, "plate"], [6.8, "door"], [8.0, "plate"], [10.0, "glass"], [12.0, "plate"],
			[TAIL, "plate", [14.5, 17.0, 19.0, 21.0, 23.5, 26.0]]])
		f.hatch(m, 6.0, both, -m)
		for run: Array in [[-1.8, 3.9], [3.9, 9.3], [9.3, 13.4], [13.4, 16.6], [16.6, 20.3]]: # a sill to step on, that also stiffens the hull where the hatches are
			f.stick(Vector3(2.6 * m, -0.1, run[0]), Vector3(2.6 * m, -0.1, run[1]))
	f.cap(TAIL, Z, "armor", dark)
	f.ground(-2.0, TAIL, [-0.5, 2.9, 6.0, 9.0, 11.0, 13.2, 14.2, 15.2, 16.2, 18.0, 18.8, 19.9, 22.3, 23.8, 25.3, 26.8])
	f.room_wall(4.0, -Z, 1.0, "BRIDGE", both)
	f.room_wall(8.0, Z, -1.0, "QUARTERS", both)
	f.room_wall(12.0, Z, -1.0, "HOLD", both)
	f.room_wall(17.0, Z, -1.0, "GUNNERY", both)
	f.room_wall(21.0, Z, -1.0, "ENGINES", both)


## Everything around the rooms. Adds the tanks in the wings to `tanks`, and returns the hard points:
## what pushes and shoots on both sides, the guards that need no pipe, the berths and the access port.
static func _outside(f: TightYard, tanks: Array[Part], orange: Array, racing: Array, dark: Array) -> Dictionary:
	var out := {"right": [], "left": [], "guards": [], "berths": []}
	var tusks := {}
	for m: float in [1.0, -1.0]:
		# Tusks, on spars under the hull.
		for z: float in [-1.8, -0.9, 0.1, 2.0, 4.0, 8.0]:
			f.stick(Vector3(0, UNDER, z), Vector3(1.3 * m, UNDER, z))
			f.stick(Vector3(1.3 * m, UNDER, z), Vector3(4.4 * m, UNDER, z))
		var x := _mirror(m, 2.9, 4.4)
		_box(f, Vector3(x.x, -1.7, -12.0), Vector3(x.y, -0.6, 9.0), [-7.6, -3.0, -1.9, 0.1, 4.0, 8.0], [], [], orange)
		f.stick(Vector3(x.x, -1.15, -12.1), Vector3(x.y, -1.15, -12.1))
		var line := [f.mount("railgun", Vector3(3.28 * m, -1.15, -12.2), -Z), f.mount("thruster", Vector3(4.02 * m, -1.15, -12.2), -Z)]
		line.append(FactionShips.pad(f, "thruster", Vector3(3.65 * m, -0.6, -8.6), Y))
		line.append(FactionShips.pad(f, "thruster", Vector3(3.65 * m, -1.7, -8.6), -Y))
		line.append(FactionShips.pad(f, "thruster", Vector3(4.4 * m, -1.15, -8.6), X * m))
		line.append(FactionShips.pad(f, "pdc", Vector3(3.65 * m, -0.6, -6.0), Y))
		tusks[m] = line
		for run: Array in [[-1.7, -1.0], [-0.8, 0.0], [0.2, 1.9], [2.1, 3.9], [4.1, 7.9]]: # carry some of what pulls at them along the hull
			for far: float in [0.9, 1.8]:
				f.stick(Vector3(far * m, UNDER, run[0]), Vector3(far * m, UNDER, run[1]))
	# A platform between their tips.
	for z: float in [-9.4, -7.8]:
		f.stick(Vector3(-2.9, -1.2, z), Vector3(2.9, -1.2, z))
	f.slab("plate", Vector3(-2.9, -1.1, -9.6), Vector3(2.9, -1.0, -7.6), Y, orange)
	out.guards.append(FactionShips.pad(f, "pdc_rail", Vector3(0, -1.0, -8.6), Y))
	# Wings: two layers of spars across the whole ship, with fuel between them.
	for z: float in SPARS:
		for m: float in [1.0, -1.0]:
			for y: float in [OVER, UNDER]:
				var joint := 4.9 if z > 15.0 else 3.9 # in one piece the front one would take all of a turn
				f.stick(Vector3(0, y, z), Vector3(1.3 * m, y, z))
				f.stick(Vector3(1.3 * m, y, z), Vector3(joint * m, y, z))
				if joint < 7.0:
					f.stick(Vector3(joint * m, y, z), Vector3((TIP - 0.1) * m, y, z))
			f.stick(Vector3(4.9 * m, UNDER + 0.1, z), Vector3(4.9 * m, OVER - 0.1, z))
			f.stick(Vector3(TIP * m, BLADE.x + 0.1, z), Vector3(TIP * m, BLADE.y - 0.1, z))
	for m: float in [1.0, -1.0]:
		for far: float in [3.8, 6.1]:
			for z: float in [19.0, 23.5]:
				tanks.append(f.put("tank", Vector3(far * m, UNDER + 0.1 + 0.42, z)))
	for m: float in [1.0, -1.0]:
		var from := 14.4
		for z: float in [17.0, 19.0, 21.0, 23.5, 26.1]:
			f.slab("plate", Vector3(1.5 * m, OVER + 0.1, from), Vector3((TIP - 0.1) * m, OVER + 0.2, z), Y, racing if from > 18.0 and from < 22.0 else [])
			f.slab("plate", Vector3(1.2 * m, UNDER - 0.2, from), Vector3((TIP - 0.1) * m, UNDER - 0.1, z), -Y)
			from = z
		for side: Array in [[OVER, Y, 1.5], [UNDER, -Y, 1.2]]:
			var y: float = side[0] + side[1].y * 0.1
			f.gusset(Vector3(side[2] * m, y, 14.4), Vector3((TIP - 0.1) * m, y, 14.4), Vector3(side[2] * m, y, 9.4), side[1])
			f.bar(Vector3((TIP - 0.4) * m, side[0], 14.345), Vector3(1.9 * m, side[0], 10.0))
		# Beams along the hull, that tie the spars together.
		for y: float in [OVER, UNDER]:
			from = 9.2
			for z: float in SPARS:
				f.stick(Vector3(0.9 * m, y, from), Vector3(0.9 * m, y, z - 0.1))
				from = z + 0.1
		for i in range(1, SPARS.size()): # against being pushed askew
			for y: float in [OVER, UNDER]:
				if i == 1: # the front one takes most of a turn
					_brace(f, Vector3(7.1 * m, y, SPARS[1]), Vector3(5.0 * m, y, SPARS[0]))
					_brace(f, Vector3(2.7 * m, y, SPARS[1]), Vector3(4.4 * m, y, SPARS[0]))
				else:
					_brace(f, Vector3(7.1 * m, y, SPARS[i]), Vector3(2.7 * m, y, SPARS[i - 1]))
			_brace(f, Vector3(TIP * m, OVER + 0.3, SPARS[i]), Vector3(TIP * m, BLADE.y - 0.3, SPARS[i - 1]))
			_brace(f, Vector3(TIP * m, UNDER - 0.3, SPARS[i]), Vector3(TIP * m, BLADE.x + 0.3, SPARS[i - 1]))
	# Blades, with a nacelle at both ends.
	for m: float in [1.0, -1.0]:
		var lines: Array = out.right if m > 0.0 else out.left
		var side := X * m
		f.slab("armor", Vector3((TIP + 0.1) * m, BLADE.x - 0.1, 14.4), Vector3((TIP + 0.3) * m, BLADE.y + 0.1, 19.0), side)
		f.slab("armor", Vector3((TIP + 0.1) * m, BLADE.x - 0.1, 19.0), Vector3((TIP + 0.3) * m, BLADE.y + 0.1, 26.1), side, racing)
		out.guards.append(FactionShips.pad(f, "pdc", Vector3((TIP + 0.3) * m, 0.95, 20.0), side))
		for up: float in [1.0, -1.0]:
			var keel := BLADE.y if up > 0.0 else BLADE.x
			var foot := keel + 0.1 * up
			var mid := foot + 1.0 * up
			var high := foot + 2.0 * up
			var joints := [14.5, 17.0, 19.0, 21.0, 23.5, 24.7, 26.5] # in pieces that meet on the posts, as one long beam would take all of the push
			for i in range(1, joints.size()):
				f.stick(Vector3(TIP * m, keel, joints[i - 1]), Vector3(TIP * m, keel, joints[i]))
			f.gusset(Vector3((TIP + 0.1) * m, foot, 14.4), Vector3((TIP + 0.1) * m, foot, 10.8), Vector3((TIP + 0.1) * m, foot - 3.2 * up, 14.4), side, orange)
			var x := _mirror(m, TIP - 1.0, TIP + 1.0)
			_box(f, Vector3(x.x, minf(foot, high), 13.0), Vector3(x.y, maxf(foot, high), 26.5), [15.0, 17.0, 19.0, 21.0, 23.5], racing if up > 0.0 else [], [], dark)
			_wedge(f, x.x, x.y, foot + 0.9 * up, high, 13.0, 1.8, -Z, orange)
			# Behind it the engine, on beams that pass its push on to the keel.
			for off: float in [-0.73, -0.365, 0.0, 0.365, 0.73]:
				f.stick(Vector3(TIP * m + off, foot - (0.2 * up if off == 0.0 else -0.1 * up), 26.6), Vector3(TIP * m + off, high - 0.1 * up, 26.6))
				f.stick(Vector3(x.x + 0.1, mid + off, 26.8), Vector3(x.y - 0.1, mid + off, 26.8))
			var under := []
			for i in 9:
				under.append(Vector2((i % 3 - 1) * 0.73, (i / 3 - 1) * 0.73))
			var line := [f.heavy(Vector3(TIP * m, mid, 26.9), under)[4]]
			for z: float in [24.6, 15.8]:
				line.append(FactionShips.pad(f, "thruster", Vector3(TIP * m, high, z), Y * up))
				line.append(FactionShips.pad(f, "thruster", Vector3((TIP + 1.0) * m, mid, z), side))
			# Its front: a gun and a brake.
			f.stick(Vector3(x.x, foot + 0.45 * up, 12.9), Vector3(x.y, foot + 0.45 * up, 12.9))
			line.append(f.mount("railgun" if up > 0.0 else "cannon", Vector3((TIP - 0.4) * m, foot + 0.45 * up, 12.8), -Z))
			line.append(f.mount("thruster", Vector3((TIP + 0.4) * m, foot + 0.45 * up, 12.8), -Z))
			# A fin along the outer edge.
			f.stick(Vector3((TIP + 0.8) * m, high + 0.1 * up, 21.0), Vector3((TIP + 0.8) * m, high + 0.1 * up, 23.6))
			f.gusset(Vector3((TIP + 0.7) * m, high + 0.2 * up, 23.6), Vector3((TIP + 0.7) * m, high + 0.2 * up, 21.0), Vector3((TIP + 0.7) * m, high + 1.8 * up, 23.6), side, orange)
			lines.append(line)
			# A berth in the corner between the hull and the blade.
			out.berths.append(FactionShips.pad(f, "dock", Vector3(4.5 * m, OVER + 0.2 if up > 0.0 else UNDER - 0.2, 20.0), Y * up, Z, 2.8))
		lines.append(tusks[m])
	# Tower: two steps, with a mast.
	_box(f, Vector3(-1.5, 2.5, 9.4), Vector3(1.5, 3.9, 22.0), [12.0, 14.5, 17.0, 19.0], racing, [], dark)
	_wedge(f, -1.5, 1.5, 2.5, 3.9, 9.4, 2.4, -Z, orange)
	_box(f, Vector3(-1.0, 3.9, 12.0), Vector3(1.0, 5.1, 18.0), [14.5], orange, [], dark, true)
	_wedge(f, -1.0, 1.0, 3.9, 5.1, 12.0, 1.8)
	f.stick(Vector3(0.6, 5.2, 12.4), Vector3(-0.6, 5.2, 12.4))
	f.stick(Vector3(0, 5.3, 12.4), Vector3(0, 8.6, 12.4))
	for step: Array in [[6.4, 1.2], [7.4, 0.8]]:
		for m: float in [1.0, -1.0]:
			f.stick(Vector3(0.1 * m, step[0], 12.4), Vector3(step[1] * m, step[0], 12.4))
	WhiteShips.lock_antenna(f, Vector3(0, 8.3, 12.4), Z)
	out.guards.append(FactionShips.pad(f, "pdc", Vector3(0, 5.1, 16.2), Y))
	out.guards.append(FactionShips.pad(f, "pdc_rail", Vector3(0, 3.9, 20.4), Y))
	# Keel.
	_box(f, Vector3(-1.2, -2.0, 10.0), Vector3(1.2, -0.6, 25.0), [12.5, 14.5, 17.0, 19.0, 21.0, 23.5], [], [], dark)
	_wedge(f, -1.2, 1.2, -0.6, -2.0, 10.0, 2.2, -Z, orange)
	_wedge(f, -1.2, 1.2, -0.7, -2.0, 25.0, 1.4, Z, orange)
	out.guards.append(FactionShips.pad(f, "pdc", Vector3(0, -2.0, 12.6), -Y))
	out.guards.append(FactionShips.pad(f, "pdc_rail", Vector3(0, -2.0, 23.4), -Y))
	out["access"] = FactionShips.pad(f, "access", Vector3(0, -2.0, 17.6), -Y)
	# A connector at the stern, for a ship to come alongside.
	for y: float in [0.6, 1.4]:
		f.stick(Vector3(-2.3, y, TAIL + 0.3), Vector3(2.3, y, TAIL + 0.3))
	out.berths.append(f.mount("dock", Vector3(0, 1.0, TAIL + 0.4), Z))
	return out


## A drone: a flight computer, a reactor and a tank in a box, with short wings that carry an
## autocannon each. It holds on with a connector on its belly.
static func drone() -> Ship:
	var f := _yard(1.6)
	var orange := [[ORANGE, 0], [LIGHT, 0]]
	var dark := [[GREY, 0], [LIGHT, 0]]
	const BOW := -2.4
	const STERN := 2.0
	for x: float in [0.6, -0.6]:
		for y: float in [0.6, -0.6]:
			f.stick(Vector3(x, y, BOW), Vector3(x, y, STERN))
	for z: float in [BOW - 0.1, STERN + 0.1]: # frames that close both ends
		for y: float in [0.6, -0.6]:
			f.stick(Vector3(-0.7, y, z), Vector3(0.7, y, z))
	for m: float in [1.0, -1.0]:
		f.slab("armor", Vector3(0.7 * m, -0.7, BOW - 0.2), Vector3(0.9 * m, 0.7, -0.9), X * m, orange)
		f.slab("plate", Vector3(0.7 * m, -0.7, -0.9), Vector3(0.8 * m, 0.7, STERN + 0.2), X * m)
	f.slab("plate", Vector3(-0.7, 0.7, BOW - 0.2), Vector3(0.7, 0.8, STERN + 0.2), Y, [[ORANGE, 5], [LIGHT, 0]])
	f.slab("plate", Vector3(-0.7, -0.8, BOW - 0.2), Vector3(0.7, -0.7, STERN + 0.2), -Y)
	f.slab("armor", Vector3(-0.7, -0.7, BOW - 0.4), Vector3(0.7, 0.7, BOW - 0.2), -Z, dark)
	_wedge(f, -0.7, 0.7, 0.0, 0.7, BOW - 0.4, 0.9, -Z, orange)
	f.stick(Vector3(0, -0.6, BOW), Vector3(0, -0.6, STERN)) # what is inside stands on it
	var core := f.put("core", Vector3(0, -0.1, -2.0))
	f.put("gyro", Vector3(0, -0.1, -1.2))
	var tank := f.put("tank", Vector3(0, -0.08, -0.1))
	var reactor := f.put("reactor", Vector3(0, 0, 1.3))
	var points := []
	f.stick(Vector3(-0.7, -0.4, BOW - 0.5), Vector3(0.7, -0.4, BOW - 0.5))
	for m: float in [1.0, -1.0]:
		for z: float in [0.0, 0.7, 1.4]: # posts behind the roots of the wings
			f.stick(Vector3(0.6 * m, -0.5, z), Vector3(0.6 * m, 0.5, z))
		f.stick(Vector3(0.9 * m, 0, -0.8), Vector3(0.9 * m, 0, 2.1))
		f.stick(Vector3(1.0 * m, 0, 1.4), Vector3(1.7 * m, 0, 1.4))
		f.stick(Vector3(1.0 * m, 0, 0.7), Vector3(1.7 * m, 0, 0.7))
		f.stick(Vector3(1.0 * m, 0, 0.0), Vector3(1.7 * m, 0, 0.0))
		f.stick(Vector3(1.8 * m, 0, -0.6), Vector3(1.8 * m, 0, 1.8))
		for up: float in [1.0, -1.0]:
			f.slab("plate", Vector3(0.8 * m, 0.1 * up, -0.1), Vector3(1.9 * m, 0.2 * up, 1.5), Y * up, orange if up > 0.0 else [])
		points.append(f.mount("cannon", Vector3(1.8 * m, 0, -0.6), -Z))
		points.append(f.mount("jet", Vector3(1.9 * m, 0, 0.7), X * m))
		points.append(f.mount("thruster", Vector3(1.8 * m, 0, 1.8), Z))
		for up: float in [1.0, -1.0]: # on the roof and below, in front and behind
			f.stick(Vector3(0.45 * m, 0.9 * up, -2.3 if m > 0.0 else 1.0), Vector3(0.45 * m, 0.9 * up, -1.6 if m > 0.0 else 1.9))
			points.append(f.mount("jet", Vector3(0.45 * m, 1.0 * up, -1.95 if m > 0.0 else 1.45), Y * up))
		points.append(f.mount("jet", Vector3(0.37 * m, -0.4, BOW - 0.6), -Z))
	points.append(FactionShips.pad(f, "dock", Vector3(0, -0.8, -0.2), -Y, X, 1.4))
	f.cable(core, reactor)
	f.chain(reactor, tank, points)
	var ship := f.finish()
	ShipLights.fit(ship)
	return ship
