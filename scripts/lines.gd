class_name Lines
extends RefCounted
## Pipes (and later cables) that run from one port to another through the inside of a
## ship. A line is a dictionary:
##   "kind": "pipe" or "cable".
##   "a", "i": the part it starts at and which of its ports; "b", "k": where it ends.
##   "path": its corners in ship space, both ends included.
## Either end can also be:
##   on another line of its kind: the port is JOINED, "from" (first end) or "on" (last end)
##   is that other line, and the part is the one that line starts at, or null.
##   loose, for something to be connected to later: the port is LOOSE and the part is null.
## If a line has just one port, that is its first end. What a line is joined to always comes
## before it in Ship.lines.
##
## The stretch between two joints, or a joint and an end, is a section. Damage and the tools
## take sections away, not whole lines: see Ship.cut_section() and Ship.lose_end().
##
## The tools speak of an end as [part, port], [part, JOINED, line, place], or [null, LOOSE, {}, place].

const RADIUS := {"pipe": 0.045, "cable": 0.022}
const JOINED := -1
const LOOSE := -2
const SAME := 0.05 # metres between two spots on a line that count as one
const LOOK := {"pipe": "a_alu", "cable": "a_orange"}


## A port in ship space: [place, direction].
static func port(part: Part, index: int) -> Array:
	var p: Array = Parts.PORTS[part.type][index]
	return [part.xform * (p[0] as Vector3), part.xform.basis * (p[1] as Vector3)]


static func make(kind: String, a: Part, i: int, b: Part, k: int, corners: Array[Vector3]) -> Dictionary:
	var path: Array[Vector3] = [port(a, i)[0]]
	path.append_array(corners)
	path.append(port(b, k)[0])
	return {"kind": kind, "a": a, "i": i, "b": b, "k": k, "path": path}


static func loose_at(at: Vector3) -> Array:
	return [null, LOOSE, {}, at]


## Where an end is and which way it looks: [place, direction]. Only a port has one.
static func place(end: Array) -> Array:
	return [end[3], Vector3.ZERO] if end[1] < 0 else port(end[0], end[1])


## The end that a branch has on a line, at the spot nearest to a stretch in ship space.
static func branch(line: Dictionary, from: Vector3, to: Vector3) -> Array:
	const STEP := 0.05 # so that it does not creep along with every move of the hand
	var best := INF
	var at := Vector3.ZERO
	for n in line.path.size() - 1:
		var a: Vector3 = line.path[n]
		var b: Vector3 = line.path[n + 1]
		var two := Geometry3D.get_closest_points_between_segments(from, to, a, b)
		var gap := two[0].distance_to(two[1])
		if gap < best and a.distance_to(b) > 0.001:
			best = gap
			at = a + (b - a).normalized() * clampf(snappedf(a.distance_to(two[1]), STEP), 0.0, a.distance_to(b))
	return [line.a, JOINED, line, at]


## The loose ends of a line, as ends to connect to.
static func loose_ends(line: Dictionary) -> Array:
	var out := []
	if line.i == LOOSE:
		out.append([line.a, JOINED, line, line.path[0]])
	if line.k == LOOSE:
		out.append([line.a, JOINED, line, line.path[-1]])
	return out


## A line between two ends, see above. {} if they are in the same place.
static func between(kind: String, from: Array, to: Array, corners: Array[Vector3]) -> Dictionary:
	if from[1] < 0 and to[1] >= 0:
		corners = corners.duplicate()
		corners.reverse()
		return between(kind, to, from, corners)
	if from[1] >= 0 and to[1] >= 0:
		return make(kind, from[0], from[1], to[0], to[1], corners)
	var path: Array[Vector3] = [place(from)[0]]
	path.append_array(corners)
	if from[1] < 0 and path.size() > 1 and path[1].distance_to(path[0]) < 0.02:
		path.remove_at(1)
	if path.size() > 1 and path[-1].distance_to(to[3]) < 0.02:
		path.pop_back()
	path.append(to[3])
	var out := {"kind": kind, "a": from[0], "i": from[1], "b": to[0], "k": to[1], "path": path}
	if from[1] == JOINED:
		out["from"] = from[2]
	if to[1] == JOINED:
		out["on"] = to[2]
	return {} if length(out) < 0.02 else out


## The same line from its last end to its first.
static func turned(line: Dictionary) -> Dictionary:
	var path: Array[Vector3] = line.path.duplicate()
	path.reverse()
	var out := {"kind": line.kind, "a": line.b, "i": line.k, "b": line.a, "k": line.i, "path": path}
	if line.has("on"):
		out["from"] = line.on
	if line.has("from"):
		out["on"] = line.from
	if line.has("slot"):
		out["slot"] = line.slot
	return out


## How far along a line the spot nearest to a point is, in metres.
static func along(line: Dictionary, point: Vector3) -> float:
	var best := INF
	var out := 0.0
	var sum := 0.0
	for n in line.path.size() - 1:
		var on := Geometry3D.get_closest_point_to_segment(point, line.path[n], line.path[n + 1])
		if on.distance_to(point) < best:
			best = on.distance_to(point)
			out = sum + line.path[n].distance_to(on)
		sum += line.path[n].distance_to(line.path[n + 1])
	return out


## The path from one distance along a line to another.
static func stretch(line: Dictionary, from: float, to: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var sum := 0.0
	for n in line.path.size() - 1:
		var a: Vector3 = line.path[n]
		var b: Vector3 = line.path[n + 1]
		var far := a.distance_to(b)
		if far > 0.0 and sum + far > from and sum < to:
			if out.is_empty():
				out.append(a.lerp(b, maxf(0.0, (from - sum) / far)))
			out.append(a.lerp(b, minf(1.0, (to - sum) / far)))
		sum += far
	return out


## What is left of a line without the stretch between two distances: none, one or two lines
## with a loose end there, as [before it or null, after it or null].
static func without(line: Dictionary, from: float, to: float) -> Array:
	const LEAST := 0.03
	var before: Variant = null
	var after: Variant = null
	if from > LEAST:
		before = line.duplicate()
		before.path = stretch(line, 0.0, from)
		before.erase("on")
		before.b = null
		before.k = LOOSE
	if length(line) - to > LEAST:
		after = line.duplicate()
		after.path = stretch(line, to, INF)
		after.erase("from")
		after.a = null
		after.i = LOOSE
		if after.k >= 0:
			after = turned(after)
	return [before, after]


## The lines that have nothing to do with some parts: they don't end at one, or on a line that does.
static func clear_of(lines: Array[Dictionary], some: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for l in lines:
		if (l.i >= 0 and some.has(l.a)) or (l.k >= 0 and some.has(l.b)):
			continue
		if ["from", "on"].all(func(key: String) -> bool: return not l.has(key) or out.any(func(o: Dictionary) -> bool: return is_same(o, l[key]))):
			out.append(l)
	return out


## Whether some of these parts take a line along when they move.
static func moves_with(line: Dictionary, moving: Dictionary) -> bool:
	return moving.has(line.a) or moving.has(line.b) or (line.has("on") and moves_with(line.on, moving)) or (line.has("from") and moves_with(line.from, moving))


static func length(line: Dictionary) -> float:
	var sum := 0.0
	for n in line.path.size() - 1:
		sum += line.path[n].distance_to(line.path[n + 1])
	return sum


## Which port of a part is nearest to a point in ship space, or -1 if it has none.
static func nearest_port(part: Part, point: Vector3) -> int:
	var best := -1
	var least := INF
	for i in Parts.PORTS.get(part.type, []).size():
		var d := point.distance_to(port(part, i)[0])
		if d < least:
			least = d
			best = i
	return best


static func gap(line: Dictionary, point: Vector3) -> float:
	var best := INF
	for n in line.path.size() - 1:
		best = minf(best, Geometry3D.get_closest_point_to_segment(point, line.path[n], line.path[n + 1]).distance_to(point))
	return best


## All the lines as one mesh: a surface for each kind, and one for the collars at the ends.
static func mesh(lines: Array[Dictionary], fat := 1.0) -> ArrayMesh:
	var out := ArrayMesh.new()
	for kind: String in RADIUS:
		var tubes := Tubes.new()
		var collars := Tubes.new()
		var any := false
		for line in lines:
			if line.kind != kind:
				continue
			any = true
			var r: float = RADIUS[kind] * fat
			# A short straight piece out of each port, so nothing goes in at a slant.
			var path: Array[Vector3] = []
			path.assign(line.path)
			if line.has("from"):
				_clamp(collars, line.from, path[0], r)
			elif line.i == LOOSE:
				_plug(collars, path[0], path[1], r)
			elif line.i >= 0:
				var out_a: Vector3 = path[0] + port(line.a, line.i)[1] * minf(0.12, path[0].distance_to(path[1]))
				path.insert(1, out_a)
				_tube(collars, [path[0], path[0].lerp(out_a, 0.35)], r * 1.35)
			if line.has("on"):
				_clamp(collars, line.on, path[-1], r)
			elif line.get("k") == LOOSE:
				_plug(collars, path[-1], path[-2], r)
			elif line.has("b"): # one that is still being laid has no other end yet
				var out_b: Vector3 = path[-1] + port(line.b, line.k)[1] * minf(0.12, path[-1].distance_to(path[-2]))
				path.insert(path.size() - 1, out_b)
				_tube(collars, [path[-1], path[-1].lerp(out_b, 0.35)], r * 1.35)
			_tube(tubes, _rounded(path, r * 2.5), r)
		if any:
			tubes.add_to(out)
			out.surface_set_material(out.get_surface_count() - 1, Looks.paint(LOOK[kind]))
			collars.add_to(out)
			out.surface_set_material(out.get_surface_count() - 1, Looks.paint("a_dark"))
	return out


## The cap on a loose end.
static func _plug(into: Tubes, at: Vector3, before: Vector3, r: float) -> void:
	var way := (before - at).normalized()
	_tube(into, [at - way * r * 0.6, at + way * r * 2.4], r * 1.5)


## The sleeve around a line where a branch leaves it.
static func _clamp(into: Tubes, line: Dictionary, at: Vector3, r: float) -> void:
	var best := INF
	var way := Vector3.ZERO
	for n in line.path.size() - 1:
		var gap := Geometry3D.get_closest_point_to_segment(at, line.path[n], line.path[n + 1]).distance_to(at)
		if gap < best and line.path[n].distance_to(line.path[n + 1]) > 0.001:
			best = gap
			way = (line.path[n + 1] - line.path[n]).normalized()
	_tube(into, [at - way * r * 2.2, at + way * r * 2.2], r * 1.5)


## The same path with its corners bent round.
static func _rounded(path: Array[Vector3], bend: float) -> Array[Vector3]:
	var points: Array[Vector3] = [path[0]]
	for p in path: # the same place twice has no direction
		if p.distance_to(points[-1]) > 0.005:
			points.append(p)
	if points.size() < 2:
		return points
	var out: Array[Vector3] = [points[0]]
	for n in range(1, points.size() - 1):
		var before := points[n - 1] - points[n]
		var after := points[n + 1] - points[n]
		var reach := minf(bend, minf(before.length(), after.length()) * 0.45)
		var from := points[n] + before.normalized() * reach
		var to := points[n] + after.normalized() * reach
		for step in 6:
			var t := step / 5.0
			out.append(from.lerp(points[n], t).lerp(points[n].lerp(to, t), t))
	out.append(points[-1])
	return out


static func _tube(into: Tubes, path: Array[Vector3], r: float) -> void:
	const SIDES := 10
	if path.size() < 2:
		return
	var side := Vector3.ZERO
	var last := path.size() - 1
	for n in path.size():
		var way := (path[mini(n + 1, last)] - path[maxi(n - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT)
		side = (side - way * side.dot(way)).normalized()
		var up := way.cross(side)
		var ring := PackedVector3Array()
		for s in SIDES + 1:
			ring.append(side * cos(TAU * s / SIDES) + up * sin(TAU * s / SIDES))
		if n == 0:
			_cap(into, path[0], (path[0] - path[1]).normalized(), ring, r, false)
		var first := into.points.size()
		for out in ring:
			into.points.append(path[n] + out * r)
		into.normals.append_array(ring)
		if n < last:
			for i in range(first, first + SIDES):
				into.index.append_array([i, i + SIDES + 2, i + SIDES + 1, i, i + 1, i + SIDES + 2])
		else:
			_cap(into, path[last], (path[last] - path[last - 1]).normalized(), ring, r, true)


static func _cap(into: Tubes, middle: Vector3, way: Vector3, ring: PackedVector3Array, r: float, far: bool) -> void:
	var first := into.points.size()
	into.points.append(middle)
	into.normals.append(way)
	for out in ring:
		into.points.append(middle + out * r)
		into.normals.append(way)
	for i in range(first + 1, first + ring.size()):
		into.index.append_array([first, i + 1, i] if far else [first, i, i + 1])


## Tubes on their way to become one surface of a mesh. A SurfaceTool takes ten times as long,
## and a ship makes all its lines again when it loses one in a fight.
class Tubes:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var index := PackedInt32Array()

	func add_to(mesh: ArrayMesh) -> void:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = index
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
