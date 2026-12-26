class_name TightYard
extends FrameYard
## A yard for airtight ships. A hull is a row of rooms with one cross-section: a box, `w` to
## either side and 2.5 m high inside, that is walked on at the height `level`. Everything lies
## on a grid of 0.1 m, so that plates and beams meet face to face: nothing overlaps, and there
## is no gap to breathe through.
##
## `w` is 1.2, or 1.6 and more in steps of 0.1.
##
## From the outside in: plates, then beams (rails along the ship, rings across it). The floor
## lies on the lower rails, and what stands on it needs a beam that is level with it, see
## ground(). A wall between two rooms fills a ring. Doors press against their posts from the side
## they open to, so the air in a room that they open into keeps them shut.

const HIGH := 2.0 # from the floor to the beams overhead
const OPENING := 1.6 # metres between the posts of a door

var w := 1.2
var level := 0.0


func _init(half_width: float, floor_y: float) -> void:
	w = half_width
	level = floor_y


# --- Pieces -----------------------------------------------------------------------------------

## A plate that fills the space between two corners. Its height counts from the floor. `n` is
## the side that gets the first of the coats.
func slab(type: String, a: Vector3, b: Vector3, n: Vector3, coats := []) -> Part:
	var size := (b - a).abs()
	var flat := size.min_axis_index()
	var y := Vector3.ZERO
	y[flat] = signf(n[flat])
	var z := Vector3.BACK if flat != 2 else Vector3.UP
	var x := y.cross(z)
	var middle := (a + b) / 2.0 + Vector3.UP * level
	var part := add(type, Transform3D(Basis(x, y, z), middle), Vector3((x * size).length(), size[flat], (z * size).length()))
	return _paint(part, y, coats if not coats.is_empty() else [outside, inside])


## A beam along the middle line from `a` to `b`, whose height counts from the floor.
func stick(a: Vector3, b: Vector3) -> Part:
	return bar(a + Vector3.UP * level, b + Vector3.UP * level)


## Half a rectangle in an upright wall along the ship: its square corner, and where the other two are.
func gusset(foot: Vector3, side: Vector3, tip: Vector3, n: Vector3, coats := []) -> void:
	var up := Vector3.UP * level
	triangle(foot + up, side + up, tip + up, n, 0.1, coats)


## A plate over a slope that runs across the whole ship, from one height and place to another.
func slope(type: String, from: Vector2, to: Vector2, n: Vector3, coats := []) -> void:
	sheet(type, Vector3(0, from.y + level, from.x), Vector3(0, to.y + level, to.x), Vector3.RIGHT * (w * 2.0 + 0.2), n, 0.1, coats)


# --- Rooms --------------------------------------------------------------------------------------

## The four beams along the ship.
func rails(low_from: float, high_from: float, to: float) -> void:
	for m: float in [1.0, -1.0]:
		stick(Vector3(m * (w - 0.1), -0.2, low_from), Vector3(m * (w - 0.1), -0.2, to))
		stick(Vector3(m * (w - 0.1), HIGH + 0.1, high_from), Vector3(m * (w - 0.1), HIGH + 0.1, to))


## Beams all around, with their middle at z. Without `uprights` only above and below.
func ring(z: float, uprights := true) -> void:
	for y: float in [-0.2, HIGH + 0.1]:
		stick(Vector3(0.2 - w, y, z), Vector3(w - 0.2, y, z))
	if uprights:
		for m: float in [1.0, -1.0]:
			post(m, z)


## An upright beam at the side.
func post(m: float, z: float) -> void:
	stick(Vector3(m * (w - 0.1), 0, z), Vector3(m * (w - 0.1), HIGH, z))


## The plates over and under the rooms.
func roof(from: float, to: float, coats := []) -> void:
	slab("plate", Vector3(-w, HIGH + 0.2, from), Vector3(w, HIGH + 0.3, to), Vector3.UP, coats)


func belly(from: float, to: float, coats := []) -> void:
	slab("plate", Vector3(-w, -0.4, from), Vector3(w, -0.3, to), Vector3.DOWN, coats)


## One side of the hull, on the side `m`. `strips` are [where it ends, what it is]: "plate",
## "glass" for a window at eye level, or "door" for the hole of a hatch(). Windows have to end
## at a post. "strake" is plate with beams let into it at the heights in `strakes`, which lie against
## the uprights of the rings: whatever pulls at the hull from outside belongs on one, as the end
## of a beam tears out of a plate. A third entry says where the plates of a strip are cut, to share
## the load better, while its beams run on.
func side(m: float, from: float, strips: Array, coats := [], strakes := []) -> void:
	var x := [m * w, m * (w + 0.1)]
	for strip: Array in strips:
		var bands := [[-0.4, HIGH + 0.3, "plate"]]
		if strip[1] == "glass":
			bands = [[-0.4, 0.8, "plate"], [0.8, 1.7, "glass"], [1.7, HIGH + 0.3, "plate"]]
		elif strip[1] == "door":
			bands = [[-0.4, 0.0, "plate"], [HIGH - 0.1, HIGH + 0.3, "plate"]]
		elif strip[1] == "strake":
			bands = []
			var low := -0.4
			for y: float in strakes:
				if y - 0.1 > low + 0.05:
					bands.append([low, y - 0.1, "plate"])
				stick(Vector3(m * (w + 0.1), y, from), Vector3(m * (w + 0.1), y, strip[0]))
				low = y + 0.1
			bands.append([low, HIGH + 0.3, "plate"])
		for end: float in (strip[2] if strip.size() > 2 else []) + [strip[0]]:
			for band: Array in bands:
				slab(band[2], Vector3(x[0], band[0], from), Vector3(x[1], band[1], end), Vector3.RIGHT * m, coats)
			from = end


## Closes the end of the hull. It lies behind z, seen along `n`.
func cap(z: float, n: Vector3, type := "plate", coats := []) -> void:
	slab(type, Vector3(-w - 0.1, -0.4, z), Vector3(w + 0.1, HIGH + 0.3, z + n.z * (0.2 if type == "armor" else 0.1)), n, coats)


## The floor, with beams level with it at the places in `under`.
func ground(from: float, to: float, under := []) -> void:
	var a := from
	for z: float in under:
		stick(Vector3(0.2 - w, -0.1, z), Vector3(w - 0.2, -0.1, z))
		slab("plate", Vector3(-w, -0.1, a), Vector3(w, 0, z - 0.1), Vector3.UP, [inside, null])
		a = z + 0.1
	slab("plate", Vector3(-w, -0.1, a), Vector3(w, 0, to), Vector3.UP, [inside, null])


## A wall with a door in the middle that fills the ring at z. It opens towards `out`, and its
## hinges are on the side `hinge` (1 is right).
func room_wall(z: float, out: Vector3, hinge := -1.0, sign := "DOOR", coats := []) -> void:
	for m: float in [1.0, -1.0]:
		if w > 1.3: # at 1.2 the posts of the door stand right beside those of the ring
			slab("plate", Vector3(m * (OPENING / 2.0 + 0.2), 0, z - 0.05), Vector3(m * (w - 0.2), HIGH, z + 0.05), Vector3.BACK, [inside, inside])
	tight_door(Vector3(0, 0, z), Vector3.RIGHT * -hinge, out, sign, coats)


## A door in the side `m` of the hull, which opens into the room. side() has to leave the hole,
## from z - 0.8 to z + 0.8, and no ring may stand closer than 1.1 m. Its hinges are towards the bow,
## or towards the stern with a `hinge` of 1.
func hatch(m: float, z: float, coats := [], hinge := -1.0) -> void:
	var out := Vector3.LEFT * m
	tight_door(Vector3(m * (w - 0.1), 0, z), Vector3.BACK * -hinge, out, "OPEN", coats, true)


## A door that presses against its posts, the beam above it and the floor. `at` is the middle of the
## doorstep, in the plane of the posts. The other words are those of door().
func tight_door(at: Vector3, right: Vector3, out: Vector3, sign := "DOOR", coats := [], outside_door := false) -> void:
	var up := Vector3.UP
	var half := OPENING / 2.0
	for m: float in [1.0, -1.0]:
		stick(at + right * m * (half + 0.1), at + right * m * (half + 0.1) + up * HIGH)
	# In a hinge the pin runs along X, the halves lie along Z, and it opens towards Y.
	var turn := Basis(out.cross(-right), out, -right)
	var root := at + up * level
	var fixed: Array[Part] = []
	for h: float in [0.1, HIGH - 0.1]:
		var a := add("barrel", Transform3D(turn, root - right * (half - PIN / 2.0) + up * h))
		a.setup = Hinge.clean("barrel", {"closed": 0.0, "open": 90.0, "torque": 0.8, "speed": 0.5, "hold": true})
		fixed.append(a)
	for a in fixed:
		leaves[add("barrel_b", Hinge.other_side("barrel", a.xform))] = fixed[0]
	for x: float in [0.1, 0.3]: # closes what is left between the two hinges
		stick(at - right * (half - x) + up * 0.2, at - right * (half - x) + up * (HIGH - 0.2))
	# Beams are lattices, so a plate keeps the stars from showing through there.
	var edge := at - right * half - out * 0.1
	slab("plate", edge, edge + right * 0.4 - out * 0.1 + up * (HIGH - 0.1), -out, [] if outside_door else [inside, inside])
	var stile := at - right * (half - PIN * 2.0 - 0.1)
	leaves[stick(stile + up * 0.1, stile + up * (HIGH - 0.1))] = fixed[0]
	var from := at - right * (half - PIN) + out * 0.1
	var paint: Array = coats if not coats.is_empty() else [inside, inside]
	leaves[slab("plate", from, from + right * (OPENING - 0.2) + out * 0.1 + up * (HIGH + 0.1), out, paint)] = fixed[0]
	# A button on both sides, each on a small plate that lies on a beam: a post, or outside a beam that
	# is also a handle. Its hard point is welded to a short beam on that plate, just below it.
	var spots := []
	for face: Vector3 in [out, -out]:
		var side := -1.0 if face == out else 1.0
		var middle := right * side * (half + 0.15)
		var deep := 0.1
		if outside_door and face == -out:
			stick(at + right * (half + 0.1) - out * 0.3 + up * 0.6, at + right * (half + 0.1) - out * 0.3 + up * 1.6)
			middle = right * side * (half + 0.1)
			deep = 0.4
		var corner := at + middle + face * deep + up * 1.1
		slab("plate", corner - right * 0.2 - up * 0.2, corner + right * 0.2 + up * 0.2 + face * 0.1, face, paint)
		stick(corner - right * 0.2 - up * 0.1 + face * 0.2, corner + right * 0.2 - up * 0.1 + face * 0.2)
		var frame := Transform3D(Basis.looking_at(face, up), root + middle + up * 1.2 + face * (deep + 0.115))
		spots.append(add("point", frame))
		add("button", Parts.mounted("button", frame)).setup = PushButton.clean({"mode": "timer", "text": sign, "color": 3})
	cable(spots[0], fixed[1])
	cable(fixed[1], fixed[0])
	# This one is on the other side of the opening, so its cable goes up the post and over the door.
	var over: Array[Vector3] = []
	for m: float in [1.0, -1.0]:
		over.append(root + right * m * (half + 0.1) + up * (HIGH - 0.1))
	cable(spots[1], fixed[1], over)


# --- Noses ---------------------------------------------------------------------------------------

## A windscreen that slopes down over 2 m in front of z to a low front. With `strakes` there is a
## beam in both sides, see side(), at a height of 0.1 and with an upright behind its middle.
func low_nose(z: float, type: String, coats := [], low := [], strakes := false) -> void:
	var tip := z - 2.0
	const EDGE := 0.7 # how high the front is
	for m: float in [1.0, -1.0]:
		var x := Vector3.RIGHT * m
		if strakes:
			slab("plate", x * w + Vector3(0, -0.4, tip), x * (w + 0.1) + Vector3(0, 0, z), x, coats)
			slab("plate", x * w + Vector3(0, 0.2, tip), x * (w + 0.1) + Vector3(0, EDGE, z), x, coats)
			stick(x * (w + 0.1) + Vector3(0, 0.1, tip), x * (w + 0.1) + Vector3(0, 0.1, z))
			stick(x * (w - 0.1) + Vector3(0, 0, z - 1.0), x * (w - 0.1) + Vector3(0, 1.0, z - 1.0))
		else:
			slab("plate", x * w + Vector3(0, -0.4, tip), x * (w + 0.1) + Vector3(0, EDGE, z), x, coats)
		gusset(x * w + Vector3(0, EDGE, z), x * w + Vector3(0, EDGE, tip), x * w + Vector3(0, HIGH + 0.2, z), x, coats)
		stick(x * (w - 0.1) + Vector3(0, 0, tip + 0.1), x * (w - 0.1) + Vector3(0, EDGE - 0.2, tip + 0.1))
		# The beam below the edge of the glass.
		var down := Vector3(0, -0.6, -0.8)
		var top := x * (w - 0.1) + Vector3(0, HIGH + 0.2, z) + Vector3(0, -0.08, 0.06)
		bar(top + down * 0.15 + Vector3.UP * level, top + down * 2.35 + Vector3.UP * level, Vector3(0, 0.8, -0.6))
	stick(Vector3(-w, EDGE - 0.1, tip + 0.1), Vector3(w, EDGE - 0.1, tip + 0.1))
	stick(Vector3(0.2 - w, -0.2, tip + 0.1), Vector3(w - 0.2, -0.2, tip + 0.1))
	slope("glass", Vector2(z, HIGH + 0.2), Vector2(tip, EDGE), Vector3(0, 0.8, -0.6))
	slab(type, Vector3(-w - 0.1, -0.4, tip), Vector3(w + 0.1, EDGE, tip - (0.2 if type == "armor" else 0.1)), Vector3.FORWARD, low if not low.is_empty() else coats)


## Glass from the roof down to the feet, 1.2 m in front of z, and below it glass that slopes back.
func high_nose(z: float, coats := []) -> void:
	var tip := z - 1.2
	const EDGE := 0.6
	for m: float in [1.0, -1.0]:
		var x := Vector3.RIGHT * m
		slab("glass", x * w + Vector3(0, EDGE, tip), x * (w + 0.1) + Vector3(0, HIGH + 0.3, z), x)
		gusset(x * w + Vector3(0, EDGE, z), x * w + Vector3(0, EDGE, tip), x * w + Vector3(0, -0.3, z), x, coats)
		stick(x * (w - 0.1) + Vector3(0, EDGE + 0.2, tip + 0.1), x * (w - 0.1) + Vector3(0, HIGH, tip + 0.1))
		stick(x * (w - 0.1) + Vector3(0, EDGE + 0.1, tip + 0.2), x * (w - 0.1) + Vector3(0, EDGE + 0.1, z))
	stick(Vector3(-w, EDGE + 0.1, tip + 0.1), Vector3(w, EDGE + 0.1, tip + 0.1))
	stick(Vector3(0.2 - w, HIGH + 0.1, tip + 0.1), Vector3(w - 0.2, HIGH + 0.1, tip + 0.1))
	slab("glass", Vector3(-w - 0.1, EDGE, tip), Vector3(w + 0.1, HIGH + 0.3, tip - 0.1), Vector3.FORWARD)
	slope("glass", Vector2(z, -0.3), Vector2(tip, EDGE), Vector3(0, -0.8, -0.6))


# --- What stands and hangs in them ------------------------------------------------------------------

## A device on the floor, with the middle of its foot at `at`.
func stand(type: String, at: Vector3, degrees := Vector3.ZERO) -> Part:
	return put(type, at + Vector3.UP * (level + Parts.DEFS[type].size.y / 2.0), degrees)


## A device that hangs from a beam along the ship, which reaches from one ring to the next.
func hang(type: String, x: float, z: float, degrees := Vector3.ZERO) -> Part:
	return put(type, Vector3(x, level + HIGH - Parts.DEFS[type].size.y / 2.0, z), degrees)


## Such a beam, between the rings at these two places.
func overhead(x: float, from: float, to: float) -> void:
	stick(Vector3(x, HIGH + 0.1, from + 0.1), Vector3(x, HIGH + 0.1, to - 0.1))
