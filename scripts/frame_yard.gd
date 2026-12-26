class_name FrameYard
extends RefCounted
## Tools to build large ships in code. A hull is a row of outlines along the ship: beams run
## from corner to corner, a ring of beams stands at every outline, and plates close the faces.
## The space inside is free, for decks, walls with doors and everything else.
##
## An outline is a PackedVector2Array of [x, y], clockwise as seen from behind the ship, with
## a level face first. Outlines that follow each other need the same number of corners, and
## edges that run the same way.

const GRID := 0.1 # sizes are multiples of this
const HANG := 0.8 # metres of weld that hold a floor, a fin or an inner wall

var ship := Ship.new()
var jobs := [] # cables and pipes to lay, see Starters._connect()
var outside: Variant = null # paint for the outer side of plates, see Coat
var inside: Variant = null
var trim: Variant = null # for beams
var lean := false # a panel that leans more than it is wide becomes two triangles
var weld := 0.03 # how thick the welds are
var fine := false # plates to the centimetre instead of GRID, down to slivers
var widest := Parts.MAX_LENGTH # of one plate; several beside each other spread their load along a beam
var leaves := {} # part of a door that turns -> which door, as it must not be welded to what is around it
var loose := {} # walls and fins that hang on one beam only


# --- Single parts ----------------------------------------------------------------------------

func add(type: String, frame: Transform3D, size := Vector3.ZERO) -> Part:
	var part := Part.create(type, frame, size if fine or size == Vector3.ZERO else Parts.legal_size(type, size))
	ship.add_part(part, false)
	if type in Structure.BEAMS and trim != null:
		part.coat = [trim, null]
	return part


## A straight beam between two places, with one side towards `up`.
func bar(a: Vector3, b: Vector3, up := Vector3.UP) -> Part:
	var z := (b - a).normalized()
	if absf(z.dot(up)) > 0.95:
		up = Vector3.BACK if absf(z.z) < 0.9 else Vector3.RIGHT
	var x := up.cross(z).normalized()
	return add("beam", Transform3D(Basis(x, z.cross(x), z), (a + b) / 2.0), Vector3(0, 0, a.distance_to(b)))


## Moves all parts from number `first` on, so that a pod can be built where it is easiest.
func move(first: int, by: Vector3) -> void:
	for part: Part in ship.parts.slice(first):
		part.xform.origin += by


## Bars from one place to the next.
func bars(points: Array, up := Vector3.UP) -> void:
	for i in points.size() - 1:
		bar(points[i], points[i + 1], up)


func put(type: String, at: Vector3, degrees := Vector3.ZERO) -> Part:
	return add(type, Transform3D(Basis.from_euler(degrees * PI / 180.0), at))


## A hard point whose back lies at `at` and that looks along `out`, with a device on it.
## Returns the hard point.
func mount(type: String, at: Vector3, out: Vector3, up := Vector3.UP) -> Part:
	if absf(out.dot(up)) > 0.9:
		up = Vector3.BACK
	var point := add("hardpoint", Transform3D(Basis.looking_at(out, up), at + out * 0.18))
	add(type, Parts.mounted(type, point.xform))
	return point


## A large engine on as many hard points as the frame behind it can hold: `spots` are their
## places around the middle, `at` is where their backs are. Returns the hard points.
func heavy(at: Vector3, spots: Array, out := Vector3.BACK, up := Vector3.UP) -> Array:
	var points := []
	var turn := Basis.looking_at(out, up)
	for spot: Vector2 in spots:
		points.append(add("hardpoint", Transform3D(turn, at + turn * Vector3(spot.x, spot.y, 0) + out * 0.18)))
	add("heavy", Parts.mounted("heavy", Transform3D(turn, at + out * 0.18)))
	return points


func access(at: Vector3, out: Vector3) -> Part:
	return mount("access", at - out * (0.18 + Parts.RIM), out, Vector3.FORWARD)


## `over` are places that the cable has to go by.
func cable(a: Part, b: Part, over: Array[Vector3] = []) -> void:
	jobs.append(["cable", a, b, over])


func pipe(a: Part, b: Part) -> void:
	jobs.append(["pipe", a, b])


## Runs a cable and a pipe from one hard point to the next.
func chain(head: Part, tank: Part, points: Array) -> void:
	for i in points.size():
		cable(points[i - 1] if i > 0 else head, points[i])
		pipe(points[i - 1] if i > 0 else tank, points[i])


## A cold gas thruster on its pipe hard point, whose back lies at `at` on a beam. Returns the hard point.
func gas(at: Vector3, out: Vector3) -> Part:
	var up := Vector3.BACK if absf(out.y) > 0.9 else Vector3.UP
	var point := add("nozzle_point", Transform3D(Basis.looking_at(out, up), at + out * 0.05))
	add("cold", Parts.mounted("cold", point.xform))
	return point


## One pipe from `from` to the first of these, and the others branch off it: a pipe hard point has a
## single port.
func branches(from: Part, points: Array) -> void:
	pipe(from, points[0])
	for i in range(1, points.size()):
		jobs.append(["branch", points[i], points.slice(0, i)])


# --- Plates -------------------------------------------------------------------------------------

func _round_up(length: float) -> float:
	if fine:
		return maxf(ceilf(length * 100.0 - 0.35) / 100.0, 0.05)
	return maxf(ceilf(length / GRID - 0.35) * GRID, Parts.MIN_LENGTH)


func _paint(part: Part, n: Vector3, coats: Array) -> Part:
	if not Coat.takes(part) or coats[0] == null and coats[1] == null:
		return part
	part.coat = coats.duplicate() if part.xform.basis.y.dot(n) > 0.0 else [coats[1], coats[0]]
	return part


## A rectangle from `a` to `b` that spans `wide` around that line, and lies on the side of it
## that `n` points to.
func sheet(type: String, a: Vector3, b: Vector3, wide: Vector3, n: Vector3, thick := 0.1, coats := []) -> void:
	if type.is_empty():
		return
	thick = {"armor": 0.2, "glass": 0.1, "grate": 0.05}.get(type, thick)
	var x := wide.normalized()
	var z := (b - a).normalized()
	var y := z.cross(x)
	if y.dot(n) < 0.0:
		x = -x
		y = -y
	var length := a.distance_to(b)
	var width := wide.length()
	var along := ceili(length / Parts.MAX_LENGTH - 0.01)
	var beside := ceili(width / widest - 0.01)
	for i in along:
		for k in beside:
			var middle := a + z * length * (i + 0.5) / along + x * width * ((k + 0.5) / beside - 0.5)
			_paint(add(type, Transform3D(Basis(x, y, z), middle + y * thick / 2.0), Vector3(_round_up(width / beside), thick, _round_up(length / along))),
				n, coats if not coats.is_empty() else [outside, inside])


## Half a rectangle. `foot` is its square corner.
func triangle(foot: Vector3, side: Vector3, tip: Vector3, n: Vector3, thick := 0.1, coats := []) -> void:
	var x := (side - foot).normalized()
	var z := (foot - tip).normalized()
	var y := z.cross(x)
	var up := y if y.dot(n) > 0.0 else -y
	_paint(add("triangle", Transform3D(Basis(x, y, z), (side + tip) / 2.0 + up * thick / 2.0), Vector3(side.distance_to(foot), thick, tip.distance_to(foot))),
		n, coats if not coats.is_empty() else [outside, inside])


## A piece of hull on any three corners, made of the two right triangles it splits into.
func facet(a: Vector3, b: Vector3, c: Vector3, n: Vector3, thick := 0.1, coats := []) -> void:
	for i in 2: # c becomes the corner opposite the longest side
		if b.distance_to(c) > a.distance_to(b) or c.distance_to(a) > a.distance_to(b):
			var first := a
			a = b
			b = c
			c = first
	var foot := Geometry3D.get_closest_point_to_segment(c, a, b)
	for side: Vector3 in [a, b]:
		if side.distance_to(foot) > (0.04 if fine else 0.25):
			triangle(foot, side, c, n, thick, coats)


## Closes a flat face with four corners. The edges a0-a1 and b0-b1 run the same way. `strips`
## cuts it up from a to b: [[share of the way where it ends, type], ...], with "" for a hole.
func panel(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, n: Vector3, strips := [[1.0, "plate"]], grow := 0.0, thick := 0.1, coats := []) -> void:
	var u := (a1 - a0).normalized() if a0.distance_to(a1) > b0.distance_to(b1) else (b1 - b0).normalized()
	var from := 0.0
	for strip: Array in strips:
		var to: float = strip[0]
		_panel(a0.lerp(b0, from), a1.lerp(b1, from), a0.lerp(b0, to), a1.lerp(b1, to), n, u, strip[1], grow, thick, coats)
		from = to


func _panel(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, n: Vector3, u: Vector3, type: String, grow: float, thick: float, coats: Array) -> void:
	if type.is_empty():
		return
	if lean and type == "plate" and minf(u.dot(a1 - a0), u.dot(b1 - a0)) < maxf(0.0, u.dot(b0 - a0)) - 0.05: # it leans more than it is wide
		facet(a0, a1, b0, n, thick, coats)
		facet(a1, b0, b1, n, thick, coats)
		return
	var v := n.cross(u).normalized()
	if v.dot(b0 - a0) < 0.0:
		v = -v
	var deep := v * v.dot(b0 - a0)
	var at := [0.0, u.dot(a1 - a0), u.dot(b0 - a0), u.dot(b1 - a0)]
	var low := maxf(at[0], at[2])
	var high := minf(at[1], at[3])
	var ends := []
	for pair: Array in [[at[0], at[2], 1.0], [at[1], at[3], -1.0]]: # what slants at either end
		var gap := absf(pair[0] - pair[1])
		ends.append(gap)
		if gap < (0.04 if fine else 0.3): # too little for a triangle
			if pair[2] > 0.0:
				low -= gap / 2.0
			else:
				high += gap / 2.0
	if high - low > (0.03 if fine else 0.12):
		sheet(type, a0 + u * (low + high) / 2.0, a0 + u * (low + high) / 2.0 + deep, u * (high - low + grow * 2.0), n, thick, coats)
	for i in 2:
		if ends[i] < (0.04 if fine else 0.3):
			continue
		var near: float = [low, high][i]
		var wide_at_a: bool = at[0] < at[2] if i == 0 else at[1] > at[3]
		var way := -1.0 if i == 0 else 1.0
		var foot := a0 + u * near + (Vector3.ZERO if wide_at_a else deep)
		var tip := a0 + u * near + (deep if wide_at_a else Vector3.ZERO)
		triangle(foot, foot + u * way * (ends[i] + grow), tip, n, thick if type != "armor" else 0.2, coats)


# --- Hulls --------------------------------------------------------------------------------------

## A box with cut corners: half as wide as `w`, from `low` to `high`. `cut` is how much the
## upper corners lose, `cut_low` the same for the lower ones.
static func outline(w: float, high: float, low: float, cut: Vector2, cut_low := Vector2.INF, x := 0.0) -> PackedVector2Array:
	if cut_low == Vector2.INF:
		cut_low = cut
	return [Vector2(x - w + cut.x, high), Vector2(x + w - cut.x, high), Vector2(x + w, high - cut.y), Vector2(x + w, low + cut_low.y),
		Vector2(x + w - cut_low.x, low), Vector2(x - w + cut_low.x, low), Vector2(x - w, low + cut_low.y), Vector2(x - w, high - cut.y)] as PackedVector2Array


static func _at(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)


## Builds a hull. `rows` are [z, outline]. In `o`:
## - "skin": {[face, row]: strips} for panel(), where face counts the edges of the outline
##   and row the stretches; [face, -1] is for all of them. Plates where it says nothing.
## - "coats": {face: [outer, inner]}
## - "thick": {face: metres}
## - "open": rows without a ring of beams
## - "skip": {row: faces} where the ring there has no beam, for a view ahead
## - "bare": {stretch: corners} without a beam along them, for the same
func hull(rows: Array, o := {}) -> void:
	var count: int = rows[0][1].size()
	for i in rows.size():
		if not i in o.get("open", []):
			_ring(rows[i][1], rows[i][0] + (0.1 if i == 0 else -0.1 if i == rows.size() - 1 else 0.0), i in o.get("halved", []), i in o.get("split", []), o.get("skip", {}).get(i, []))
	for i in rows.size() - 1:
		var p: PackedVector2Array = rows[i][1]
		var q: PackedVector2Array = rows[i + 1][1]
		var normals: Array[Vector3] = []
		for k in count:
			var along := p[(k + 1) % count] - p[k]
			if along.length() < 0.01:
				along = q[(k + 1) % count] - q[k]
			if along.length() < 0.01: # two corners in one place
				normals.append(Vector3.ZERO)
				continue
			var flat := Vector3(along.x, along.y, 0).normalized()
			normals.append(flat.cross(_at(q[k], rows[i + 1][0]) - _at(p[k], rows[i][0])).normalized())
			var out := Vector3(-along.y, along.x, 0)
			if normals[k].dot(out) < 0.0:
				normals[k] = -normals[k]
		for k in count:
			var a := _at(p[k], rows[i][0])
			var b := _at(q[k], rows[i + 1][0])
			if normals[(k + count - 1) % count] == Vector3.ZERO or k in o.get("bare", {}).get(i, []):
				continue
			# The beam at this corner lies flush under the level or upright face beside it.
			var face := k if k % 2 == 0 else (k + count - 1) % count
			var n := normals[face]
			var t := n.cross((b - a).normalized()).normalized()
			var mid := (p[face] + p[(face + 1) % count]) / 2.0
			if t.dot(_at(mid, rows[i][0]) - a) < 0.0:
				t = -t
			var into := n * -0.1 + t * 0.1
			bar(a + into, b + into, n)
		for k in count:
			if normals[k] == Vector3.ZERO:
				continue
			var next := (k + 1) % count
			var skin: Array = o.get("skin", {}).get([k, i], o.get("skin", {}).get([k, -1], [[1.0, "plate"]]))
			panel(_at(p[k], rows[i][0]), _at(p[next], rows[i][0]), _at(q[k], rows[i + 1][0]), _at(q[next], rows[i + 1][0]), normals[k], skin,
				0.0 if fine else 0.03, o.get("thick", {}).get(k, 0.1), o.get("coats", {}).get(k, []))


## `halved` leaves its lowest beam in two, so that loads to both sides do not pull at each other.
## `split` does the same with the highest.
func _ring(p: PackedVector2Array, z: float, halved := false, split := false, skip := []) -> void:
	for k in p.size():
		if k in skip:
			continue
		var a := p[k]
		var b := p[(k + 1) % p.size()]
		if a.distance_to(b) < 0.01:
			continue
		var way := (b - a).normalized()
		var out := Vector2(-way.y, way.x)
		var short := 0.2 if k % 2 == 0 else 0.12
		if (halved and k == 4) or (split and k == 0):
			bar(_at(a + way * short - out * 0.1, z), _at((a + b) / 2.0 - way * 0.05 - out * 0.1, z), Vector3(out.x, out.y, 0))
			bar(_at((a + b) / 2.0 + way * 0.05 - out * 0.1, z), _at(b - way * short - out * 0.1, z), Vector3(out.x, out.y, 0))
		elif a.distance_to(b) - short * 2.0 > 0.39:
			bar(_at(a + way * short - out * 0.1, z), _at(b - way * short - out * 0.1, z), Vector3(out.x, out.y, 0))


## Closes an outline at `z` with plates that lie on the side `n` of it. `holes` are doorways
## from the lowest up and from left to right, each as [left, right, low, high], see doorway().
func wall(p: PackedVector2Array, z: float, n: Vector3, holes := [], type := "plate", coats := []) -> void:
	# From top to bottom: a strip between the upper corners, the middle, one between the lower ones.
	var up := [_at(p[0], z), _at(p[1], z), _at(p[7], z), _at(p[2], z)]
	var down := [_at(p[5], z), _at(p[4], z), _at(p[6], z), _at(p[3], z)]
	# A floor may lie below the lower corners. Then the doorways also go through the lowest strip.
	var deep := holes.any(func(h: Array) -> bool: return h[2] < p[6].y - 0.02)
	for four: Array in [up] if deep else [up, down]:
		if absf(four[0].y - four[2].y) > 0.1:
			panel(four[0], four[1], four[2], four[3], n, [[1.0, type]], 0.0, 0.1, coats)
	var left := p[7].x
	var right := p[2].x
	var high := p[7].y
	var low := p[6].y
	# Doorways side by side share a band of the wall, with others above or below in their own.
	var bands := []
	for hole: Array in holes:
		if bands.is_empty() or absf(bands[-1][0][2] - hole[2]) > 0.01:
			bands.append([hole])
		else:
			bands[-1].append(hole)
	var from := low
	for i in bands.size():
		var band: Array = bands[i]
		var to: float = high if i == bands.size() - 1 else (band[0][3] + bands[i + 1][0][2]) / 2.0
		var x := left
		for hole: Array in band:
			_block(x, hole[0], from, to, z, n, type, coats)
			_block(hole[0], hole[1], hole[3], to, z, n, type, coats)
			_block(hole[0], hole[1], from, hole[2], z, n, type, coats)
			x = hole[1]
		_block(x, right, from, to, z, n, type, coats)
		from = to
	if deep:
		var floor_y := p[5].y
		var x := p[5].x
		for hole: Array in holes:
			if hole[2] < low:
				_block(x, hole[0], floor_y, low, z, n, type, coats)
				_block(hole[0], hole[1], floor_y, hole[2], z, n, type, coats)
				x = hole[1]
		_block(x, p[4].x, floor_y, low, z, n, type, coats)
		for side: Array in [[p[5].x, p[6].x], [p[4].x, p[3].x]]:
			triangle(Vector3(side[0], low, z), Vector3(side[1], low, z), Vector3(side[0], floor_y, z), n, 0.1, coats)
	if holes.is_empty():
		_block(left, right, low, high, z, n, type, coats)


## The same for a wall inside a hull, which does not have to carry it.
func bulkhead(p: PackedVector2Array, z: float, n: Vector3, holes := [], type := "plate", coats := []) -> void:
	var before := ship.parts.size()
	wall(p, z, n, holes, type, coats)
	for part in ship.parts.slice(before):
		loose[part] = true


func _block(left: float, right: float, low: float, high: float, z: float, n: Vector3, type: String, coats: Array) -> void:
	if right - left > 0.15 and high - low > 0.3: # there is always a beam where less than that is open
		sheet(type, Vector3((left + right) / 2.0, low, z), Vector3((left + right) / 2.0, high, z), Vector3(right - left, 0, 0), n, 0.1, coats)


## A floor of grating from z to z, `w` to either side, that is walked on at the height `y`. It
## lies on beams across the ship at the places in `under`, whose ends are at `reach`, with a
## piece of its own on each of them. With no reach the beams are there already. `x` is the
## middle of the floor, `beam_x` that of the beams.
func deck(from: float, to: float, w: float, y: float, reach: float, under: Array, x := 0.0, beam_x := 0.0) -> void:
	const THICK := 0.05
	for i in under.size():
		if reach > 0.0:
			bar(Vector3(beam_x - reach, y - THICK - 0.1, under[i]), Vector3(beam_x + reach, y - THICK - 0.1, under[i]))
		var a: float = from if i == 0 else (under[i - 1] + under[i]) / 2.0
		var b: float = to if i == under.size() - 1 else (under[i] + under[i + 1]) / 2.0
		sheet("grate", Vector3(x, y - THICK, a), Vector3(x, y - THICK, b), Vector3(w * 2.0, 0, 0), Vector3.UP, 0.1, [null, null])


# --- Doors --------------------------------------------------------------------------------------------

const DOOR := 1.5 # metres between the two posts
const DOOR_HIGH := 2.0
const PIN := 0.295 # from the post to the pin of the hinge
const GAP := 0.05 # so that the door is not welded to its frame


## A door on hinges, with a button on both sides. `at` is the middle of the doorstep in the
## middle of the posts, `right` leads from the hinged post to the other one, and the door
## opens towards `out`. The plates of the wall belong on the far side from `out`, see
## doorway(). `posts` are how far the two posts reach below and above the step.
func door(at: Vector3, right: Vector3, out: Vector3, posts := [0.2, 2.2], up := Vector3.UP, coats := [], sign := "DOOR") -> Array:
	var left_post := bar(at - right * (DOOR / 2.0 + 0.1) - up * posts[0], at - right * (DOOR / 2.0 + 0.1) + up * posts[1], out)
	var right_post := bar(at + right * (DOOR / 2.0 + 0.1) - up * posts[0], at + right * (DOOR / 2.0 + 0.1) + up * posts[1], out)
	# In a hinge the pin runs along X, the halves lie along Z, and it opens towards Y.
	var turn := Basis(out.cross(-right), out, -right)
	var fixed: Array[Part] = []
	for h: float in [0.35, DOOR_HIGH - 0.35]:
		var a := add("barrel", Transform3D(turn, at - right * (DOOR / 2.0 - PIN / 2.0) + up * h))
		a.setup = Hinge.clean("barrel", {"closed": 0.0, "open": 95.0, "torque": 0.8, "speed": 0.5, "hold": true})
		leaves[add("barrel_b", Hinge.other_side("barrel", a.xform))] = left_post
		fixed.append(a)
	bar(at - right * DOOR / 2.0 + up * (DOOR_HIGH + 0.1), at + right * DOOR / 2.0 + up * (DOOR_HIGH + 0.1), out) # the lintel, which also takes the cables across
	var stile := at - right * (DOOR / 2.0 - PIN * 2.0 - 0.1)
	leaves[bar(stile + up * GAP, stile + up * (DOOR_HIGH - GAP), out)] = left_post
	# The leaf, on the side away from where it opens, from the pin to just before the other post.
	var from := PIN + 0.02
	var width := floorf((DOOR - from - GAP) / GRID) * GRID
	sheet("plate", at + right * (from + width / 2.0 - DOOR / 2.0) - out * 0.1 + up * GAP, at + right * (from + width / 2.0 - DOOR / 2.0) - out * 0.1 + up * (DOOR_HIGH - GAP), right * width, -out, 0.1, coats)
	leaves[ship.parts[-1]] = left_post
	var spots := []
	for side: Vector3 in [out, -out]:
		var frame := Transform3D(Basis.looking_at(side, up), right_post.xform.origin - up * up.dot(right_post.xform.origin - at) + up * 1.1 + side * 0.115)
		var point := add("point", frame)
		var button := add("button", Parts.mounted("button", frame))
		button.setup = PushButton.clean({"mode": "timer", "text": sign, "color": 3})
		spots.append(point)
	cable(spots[0], spots[1])
	var over: Array[Vector3] = [at + right * (DOOR / 2.0 - 0.1) + up * (DOOR_HIGH + 0.1), at - right * (DOOR / 2.0 - 0.1) + up * (DOOR_HIGH + 0.1)]
	cable(spots[0], fixed[1], over)
	cable(fixed[1], fixed[0])
	return [left_post, right_post]


## The hole that wall() has to leave for a door in the middle of x, with its step at y.
static func doorway(x: float, y: float, hinged_left := true) -> Array:
	var m := 1.0 if hinged_left else -1.0
	var a := x - m * (DOOR / 2.0 - PIN + 0.02)
	var b := x + m * (DOOR / 2.0 + 0.2) # the post stays bare, for the button
	return [minf(a, b), maxf(a, b), y, y + DOOR_HIGH]


# --- Finishing ----------------------------------------------------------------------------------------

## Welds everything that touches a beam, lays the cables and pipes, and hands over the ship.
func finish() -> Ship:
	var hangs := {} # floor or wall -> the one beam that carries it, so that it does not carry the hull
	var runs := ship.open_seams().filter(func(run: Array) -> bool: return leaves.get(run[2]) == leaves.get(run[3]))
	for run: Array in runs:
		var held: Part = run[3]
		if held.type == "grate" or loose.has(held):
			var middle: Vector3 = (run[0] + run[1]) / 2.0
			var off: float = middle.distance_to(held.center()) - run[0].distance_to(run[1])
			if not hangs.has(held) or off < hangs[held][1]:
				hangs[held] = [run[2], off]
	for run: Array in runs:
		if hangs.has(run[3]):
			if is_same(hangs[run[3]][0], run[2]):
				var middle: Vector3 = (run[0] + run[1]) / 2.0
				var half: Vector3 = (run[1] - run[0]).limit_length(HANG) / 2.0
				ship.welds.append(Weld.make(run[2], run[3], middle - half, middle + half, weld))
		else:
			ship.welds.append(Weld.make(run[2], run[3], run[0], run[1], weld))
	Starters._connect(ship, jobs)
	for part in ship.parts:
		if part.node and Parts.is_structure(part.type):
			Coat.show(part.node, part.coat, part.plating)
	ship.refresh()
	return ship
