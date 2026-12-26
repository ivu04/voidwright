class_name BeamMesh
extends RefCounted
## What beams look like: four rods at the corners and an open zigzag core, tucked in
## between them so that cables and pipes can run along all four sides.
##
## It is a list of straight bars. A whole beam shows all of them, see mesh(). A damaged
## one shows what is left of each: cut() for its solids and burned() for its voxels,
## put together by join(). Not changed after it is made, so worker threads can read it.

const ROD := 0.04 # the rods are square, this wide
const EDGE := 0.004 # their corners are cut off by this much
const MIDDLE := 0.1 - ROD * 0.5 # from the beam's middle line to the middle of a rod
const SINK := 0.056 # how far from the middle line the core lies
const REACH := SINK + 0.0065 # how far across the core goes: just into the rods
const BAY := 0.2 # about how long each zig and each zag is
const SLACK := 0.001
const COLD := Vector2(Chunk.COLD, 0.0) # UV where nothing was burned

static var _made := {} # [type, size] -> WeakRef
# Which corners the triangles around a bar use, 0 to 7 from the ring at its start and
# 8 to 15 from the one at its end, and those that close it off at either end.
static var _around := PackedInt32Array()
static var _along := PackedVector2Array() # x: which of the two rings
static var _ends: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]

var bars: Array[Bar] = []
var _whole := Shell.new() # every bar in turn
var _mesh: ArrayMesh


## Triangles to draw, and which stretches of bar they belong to.
class Shell:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array() # heat and scorch, see Chunk
	var colors := PackedColorArray() # which way the bar runs, around 0.5 (all 0.5 at its ends), and alpha 1 for the dark core
	var firm := false # hangs together for sure, so not every stretch has to be listed
	# One entry for each stretch:
	var ids := PackedInt32Array() # its bar
	var spans := PackedVector2Array() # from where to where, 0 to 1
	var firsts := PackedInt32Array() # its first corner in the lists above

	func begin(id: int, from: float, to: float) -> void:
		ids.append(id)
		spans.append(Vector2(from, to))
		firsts.append(points.size())

	## Copies some of another one's triangles.
	func add(other: Shell, first: int, last: int) -> void:
		points.append_array(other.points.slice(first, last))
		normals.append_array(other.normals.slice(first, last))
		uvs.append_array(other.uvs.slice(first, last))
		colors.append_array(other.colors.slice(first, last))

	func arrays() -> Array:
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = points
		out[Mesh.ARRAY_NORMAL] = normals
		out[Mesh.ARRAY_TEX_UV] = uvs
		out[Mesh.ARRAY_COLOR] = colors
		return out


## A straight bar with cut-off corners.
class Bar:
	var from: Vector3
	var way: Vector3 # to the other end
	var length: float
	var faces: Array[Vector3] # which way its two ends face
	# The rods that its two ends are fixed to, and where on them, 0 to 1.
	var on := PackedInt32Array([-1, -1])
	var on_at := PackedFloat32Array([0.0, 0.0])
	var core := false
	var rim := PackedVector3Array() # corners of its cross-section, around the origin
	var normals := PackedVector3Array() # of the triangles around it
	var colors := PackedColorArray()
	var first := 0 # its corners in the whole beam
	var last := 0
	var bounds: AABB
	var line: AABB # around its middle line
	# The same line closer to the middle of the beam, where slanted beams are sure to have voxels.
	var inner_from: Vector3
	var inner_way: Vector3

	## The cross-section at t (0 to 1), on a plane that faces this way.
	func ring(t: float, face: Vector3, wide := 1.0) -> PackedVector3Array:
		var lean := way / way.dot(face)
		return Transform3D(Basis(
			(Vector3(1, 0, 0) - lean * face.x) * wide,
			(Vector3(0, 1, 0) - lean * face.y) * wide,
			(Vector3(0, 0, 1) - lean * face.z) * wide), from + way * t) * rim


static func _static_init() -> void:
	for i in 8:
		var j := (i + 1) % 8
		_around.append_array([i, 8 + j, j, i, 8 + i, 8 + j])
		_along.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 0), Vector2(0, 0), Vector2(1, 0), Vector2(1, 0)])
	for i in range(1, 7):
		_ends[0].append_array([0, i, i + 1])
		_ends[1].append_array([0, i + 1, i])


## The bars of this type and size of beam, shared by all who use them at the same time.
## Only for the main thread.
static func of(type: String, size: Vector3) -> BeamMesh:
	var key := [type, size]
	var out: BeamMesh = _made[key].get_ref() if _made.has(key) else null
	if out == null:
		out = BeamMesh.new(line(type, size))
		_made[key] = weakref(out)
	return out


## The middle line of a beam from end to end, with a point at every bend. See Parts.solids().
static func line(type: String, size: Vector3) -> PackedVector3Array:
	var half := size * 0.5
	match type:
		"corner":
			var top := half.y - half.x
			var front := half.x - half.z
			return [Vector3(0, top, half.z), Vector3(0, top, half.z - Parts.ANGLED_END), Vector3(0, Parts.ANGLED_END - half.y, front), Vector3(0, -half.y, front)]
		"angled":
			var rise := half.y - half.x
			return [Vector3(0, -rise, -half.z), Vector3(0, -rise, -rise), Vector3(0, rise, rise), Vector3(0, rise, half.z)]
	return [Vector3(0, 0, -half.z), Vector3(0, 0, half.z)]


func _init(path: PackedVector3Array) -> void:
	var rods := -1
	for i in path.size() - 1:
		var way := (path[i + 1] - path[i]).normalized()
		# Two runs meet on the plane halfway between them.
		var start := way if i == 0 else (way + (path[i] - path[i - 1]).normalized()).normalized()
		var end := way if i == path.size() - 2 else (way + (path[i + 2] - path[i + 1]).normalized()).normalized()
		rods = _run(path[i], path[i + 1], start, end, rods)
	_whole.uvs.resize(_whole.points.size())
	_whole.uvs.fill(COLD)


# --- Bars ---------------------------------------------------------------------------------

## One straight run of beam, with its ends facing `start` and `end`. The rods of the run
## before it start at `before` in the list. Returns where its own do.
func _run(from: Vector3, to: Vector3, start: Vector3, end: Vector3, before: int) -> int:
	const FRAME := 0.018 # width of the square frames at the ends
	const INSET := 0.018 # so that the slanted ends of the zigzag stay inside the beam
	var length := from.distance_to(to)
	var way := (to - from) / length
	var up := way.cross(Vector3.RIGHT)
	var lean := Vector2(-up.dot(start) / way.dot(start), -up.dot(end) / way.dot(end))
	var inner := 0.6 if absf(way.y) > 0.01 and absf(way.z) > 0.01 else 1.0
	# From across, up and along the run to a place in the part. Both ends are pushed onto their cut.
	var place := func(p: Vector2, s: float) -> Vector3:
		return from + Vector3(p.x, 0, 0) + up * p.y + way * (s + p.y * lerpf(lean.x, lean.y, s / length))
	var add := func(a: Vector2, s: float, b: Vector2, t: float) -> Bar:
		var bar := Bar.new()
		bar.from = place.call(a, s)
		bar.way = place.call(b, t) - bar.from
		bar.length = bar.way.length()
		bar.inner_from = place.call(a * Vector2(1, inner), s)
		bar.inner_way = place.call(b * Vector2(1, inner), t) - bar.inner_from
		bars.append(bar)
		return bar
	var rods := bars.size()
	for i in 4:
		var p := Vector2(MIDDLE if i & 2 else -MIDDLE, MIDDLE if i & 1 else -MIDDLE)
		var rod: Bar = add.call(p, 0.0, p, length)
		rod.faces = [start, end]
		if before >= 0:
			rod.on[0] = before + i
			rod.on_at[0] = 1.0
		_shape(rod, Vector3.RIGHT, ROD, ROD, EDGE)
	# The four sides of the core.
	var bays := maxi(1, roundi(length / BAY))
	var bay := (length - INSET * 2.0) / bays
	for side in 4:
		var out := Vector2.RIGHT.rotated(side * PI / 2.0).round()
		var across := Vector2(-out.y, out.x)
		var ends: Array[Vector2] = [out * SINK - across * REACH, out * SINK + across * REACH]
		var stretches := [[0, FRAME * 0.5, 1, FRAME * 0.5], [0, length - FRAME * 0.5, 1, length - FRAME * 0.5]]
		for i in bays:
			var turn := (i + side) & 1
			stretches.append([1 - turn, INSET + bay * i, turn, INSET + bay * (i + 1)])
		for i in stretches.size():
			var s: Array = stretches[i]
			var a := ends[s[0]]
			var b := ends[s[2]]
			var bar: Bar = add.call(a, s[1], b, s[3])
			bar.core = true
			bar.faces = [Vector3.RIGHT * across.x + up * across.y, Vector3.RIGHT * across.x + up * across.y]
			bar.on = [rods + (2 if a.x > 0.0 else 0) + (1 if a.y > 0.0 else 0), rods + (2 if b.x > 0.0 else 0) + (1 if b.y > 0.0 else 0)]
			bar.on_at = [s[1] / length, s[3] / length]
			_shape(bar, Vector3.RIGHT * out.x + up * out.y, 0.013 if i < 2 else 0.012, 0.018, 0.0025)
	return rods


## Works out the corners of a bar and adds it to the whole beam. It is `thick` along `up`.
func _shape(bar: Bar, up: Vector3, thick: float, wide: float, cut: float) -> void:
	var side := (bar.way / bar.length).cross(up)
	var a := thick * 0.5
	var b := wide * 0.5
	for c: Vector2 in [Vector2(a, b - cut), Vector2(a - cut, b), Vector2(cut - a, b), Vector2(-a, b - cut), Vector2(-a, cut - b), Vector2(cut - a, -b), Vector2(a - cut, -b), Vector2(a, cut - b)]:
		bar.rim.append(up * c.x + side * c.y)
	for i in 8:
		var n := (bar.rim[(i + 1) % 8] - bar.rim[i]).cross(bar.way).normalized()
		for j in 6:
			bar.normals.append(n)
	bar.colors.resize(_around.size())
	var way := bar.way / bar.length * 0.5
	bar.colors.fill(Color(way.x + 0.5, way.y + 0.5, way.z + 0.5, 1.0 if bar.core else 0.0))
	bar.line = AABB(bar.from, Vector3.ZERO).expand(bar.from + bar.way)
	bar.bounds = bar.line.grow(maxf(a, b))
	bar.first = _whole.points.size()
	var start := bar.ring(0.0, bar.faces[0])
	var end := bar.ring(1.0, bar.faces[1])
	_whole.points.append_array(_between(start, end))
	_whole.normals.append_array(bar.normals)
	_whole.colors.append_array(bar.colors)
	if not bar.core: # whose ends are inside the rods
		_close(_whole, start, 0, COLD)
		_close(_whole, end, 1, COLD)
	bar.last = _whole.points.size()


## The triangles from one ring to another.
static func _between(a: PackedVector3Array, b: PackedVector3Array) -> PackedVector3Array:
	var both := a + b
	var out := PackedVector3Array()
	out.resize(_around.size())
	for i in _around.size():
		out[i] = both[_around[i]]
	return out


## Closes a bar off, at its start (0) or its end (1). It shows bare metal.
static func _close(out: Shell, ring: PackedVector3Array, end: int, uv: Vector2) -> void:
	var way := (ring[2] - ring[0]).cross(ring[4] - ring[0])
	var order := _ends[end]
	var from := out.points.size()
	var to := from + order.size()
	out.points.resize(to)
	for i in order.size():
		out.points[from + i] = ring[order[i]]
	var normals := PackedVector3Array()
	normals.resize(order.size())
	normals.fill(way.normalized() * (end * 2.0 - 1.0))
	out.normals.append_array(normals)
	var uvs := PackedVector2Array()
	uvs.resize(order.size())
	uvs.fill(uv)
	out.uvs.append_array(uvs)
	var colors := PackedColorArray()
	colors.resize(order.size())
	colors.fill(Color(0.5, 0.5, 0.5, 0.0))
	out.colors.append_array(colors)


# --- What a beam shows ----------------------------------------------------------------------

## A whole beam.
func mesh(material: Material) -> ArrayMesh:
	if _mesh:
		return _mesh
	const FAR_OFF := 0.008 # metres; where this is smaller than a pixel, bars lose their cut-off corners
	var shell := Shell.new()
	shell.add(_whole, 0, _whole.points.size())
	var far := PackedInt32Array()
	for bar in bars:
		far.append_array(range(bar.first + _around.size(), bar.last))
		# From afar a bar has four sides.
		var a := bar.ring(0.0, bar.faces[0])
		var b := bar.ring(1.0, bar.faces[1])
		for k in range(0, 8, 2):
			var at := shell.points.size()
			for ring: PackedVector3Array in [a, b]:
				for m: int in [k, k + 2]:
					shell.points.append((ring[m % 8] + ring[(m + 1) % 8]) * 0.5)
			for m in 4:
				shell.normals.append(bar.normals[(k + 1) * 6])
				shell.uvs.append(COLD)
				shell.colors.append(bar.colors[0])
			far.append_array([at, at + 3, at + 1, at, at + 2, at + 3])
	var arrays := shell.arrays()
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(range(_whole.points.size()))
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {FAR_OFF: far})
	_mesh.surface_set_material(0, material)
	return _mesh


## What a solid piece of the beam shows: each bar, broken off where it leaves the piece.
func cut(solid: Convex) -> Shell:
	const ENOUGH := 8 # bars of the core that hold the rods together for sure
	var out := Shell.new()
	var area := solid.bounds.grow(SLACK)
	var planes: Array[Plane] = []
	var slanted: Array[Plane] = [] # the others are the sides of the area
	for plane in solid.planes:
		plane.d += SLACK
		planes.append(plane)
		if plane.normal.abs()[plane.normal.abs().max_axis_index()] < 0.9999:
			slanted.append(plane)
	var whole := PackedInt32Array()
	for id in bars.size():
		var bar := bars[id]
		if not area.intersects(bar.line):
			continue
		var broken := not area.encloses(bar.line)
		for plane in slanted:
			if broken:
				break
			broken = plane.is_point_over(bar.from) or plane.is_point_over(bar.from + bar.way)
		if not broken:
			whole.append(id)
		else:
			_break(out, id, planes)
	out.firm = whole.size() > ENOUGH + 4
	var first := 0 # corners of the bars in a row that are whole
	var last := 0
	for id in whole:
		var bar := bars[id]
		if out.firm:
			if bar.first != last:
				out.add(_whole, first, last)
				first = bar.first
			last = bar.last
			if bar.core:
				continue
		out.begin(id, 0.0, 1.0)
		if not out.firm:
			out.add(_whole, bar.first, bar.last)
	out.add(_whole, first, last)
	return out


## The stretch of a bar behind these planes, cut along them.
func _break(out: Shell, id: int, planes: Array[Plane]) -> void:
	const LEAST := 0.015
	var bar := bars[id]
	# In from well before one end, and back from well past the other.
	var before := bar.from - bar.way * 9.0
	var after := bar.from + bar.way * 10.0
	var enters := Geometry3D.segment_intersects_convex(before, after, planes)
	var leaves := Geometry3D.segment_intersects_convex(after, before, planes)
	if enters.is_empty() or leaves.is_empty():
		return
	var along := bar.way / (bar.length * bar.length)
	var from := along.dot(enters[0] - bar.from)
	var to := along.dot(leaves[0] - bar.from)
	if (minf(to, 1.0) - maxf(from, 0.0)) * bar.length < LEAST:
		return
	out.begin(id, maxf(from, 0.0), minf(to, 1.0))
	var a := bar.ring(maxf(from, 0.0), _blunt(bar, enters[1] if from > 0.0 else bar.faces[0]))
	var b := bar.ring(minf(to, 1.0), _blunt(bar, leaves[1] if to < 1.0 else bar.faces[1]))
	_link(out, bar, _between(a, b), COLD, COLD)
	_close(out, a, 0, COLD)
	_close(out, b, 1, COLD)


## Adds a stretch of bar without its ends.
static func _link(out: Shell, bar: Bar, points: PackedVector3Array, uv_a: Vector2, uv_b: Vector2) -> void:
	out.points.append_array(points)
	out.normals.append_array(bar.normals)
	out.colors.append_array(bar.colors)
	out.uvs.append_array(Transform2D(uv_b - uv_a, Vector2.ZERO, uv_a) * _along)


## A cut that runs almost along the bar would make it a needle, so this turns it.
static func _blunt(bar: Bar, face: Vector3) -> Vector3:
	const STEEPEST := 0.5
	var way := bar.way / bar.length
	face *= signf(face.dot(way))
	return (face + way * maxf(STEEPEST - face.dot(way), 0.0) * 2.0).normalized()


## The side of a box that a point lies on, or `own` if it is inside.
static func _side(box: AABB, p: Vector3, own: Vector3) -> Vector3:
	for axis in 3:
		if absf(p[axis] - box.position[axis]) < 1e-4 or absf(p[axis] - box.end[axis]) < 1e-4:
			var n := Vector3.ZERO
			n[axis] = 1.0
			return n
	return own


## What is left of the bars inside a chunk, with its heat on them.
func burned(chunk: Chunk) -> Shell:
	const UNEVEN := 0.05
	var out := Shell.new()
	var box := chunk.box()
	var most := Vector3i(chunk.nx - 1, chunk.ny - 1, chunk.nz - 1)
	var row := chunk.nx + 1
	var layer := row * (chunk.ny + 1)
	for id in bars.size():
		var bar := bars[id]
		if not box.intersects(bar.bounds):
			continue
		var enters: Variant = box.intersects_segment(bar.from, bar.from + bar.way)
		if enters == null:
			continue
		var leaves: Vector3 = box.intersects_segment(bar.from + bar.way, bar.from)
		var from := bar.from.distance_to(enters) / bar.length
		var to := bar.from.distance_to(leaves) / bar.length
		var steps := maxi(roundi((to - from) * bar.length / chunk.cell), 1)
		var step := (to - from) / steps
		# Heat at every step along the bar.
		var uvs := PackedVector2Array()
		var corner: Vector3 = (enters - chunk.origin) / chunk.cell
		for i in steps + 1:
			var c := Vector3i((corner + bar.way * step / chunk.cell * i).round())
			var k := c.x + row * c.y + layer * c.z
			uvs.append(Vector2(chunk.heat[k], chunk.scorch[k]))
		# Between the steps the bar is there or not, just as the voxels around it.
		var cell := (bar.inner_from + bar.inner_way * (from + step * 0.5) - chunk.origin) / chunk.cell
		var first := -1 # where the stretch begins that is still there
		for i in steps + 1:
			if i < steps:
				var c := Vector3i(cell + bar.inner_way * step / chunk.cell * i).clamp(Vector3i.ZERO, most)
				if chunk.hp[c.x + chunk.nx * (c.y + chunk.ny * c.z)] > 0.0:
					if first < 0:
						first = i
					continue
			if first < 0:
				continue
			out.begin(id, from + step * first, from + step * i)
			# Rings along the stretch, as far apart as the heat changes evenly.
			var rings: Array[PackedVector3Array] = []
			var marks := PackedVector2Array() # and the heat there
			if first > 0:
				rings = _stump(bar, from + step * first, step, id * 64 + first)
				marks = [uvs[first], uvs[first]]
			else:
				rings.append(bar.ring(from, _blunt(bar, _side(box, enters, bar.faces[0]))))
				marks.append(uvs[0])
			var k := first + 1
			while k < i:
				if uvs[k].distance_squared_to((marks[-1] + uvs[k + 1]) * 0.5) > UNEVEN * UNEVEN:
					rings.append(bar.ring(from + step * k, bar.way))
					marks.append(uvs[k])
				k += 1
			if i < steps:
				var stump := _stump(bar, from + step * i, -step, id * 64 + i)
				rings.append_array([stump[1], stump[0]])
				marks.append_array([uvs[i], uvs[i]])
			else:
				rings.append(bar.ring(to, _blunt(bar, _side(box, leaves, bar.faces[1]))))
				marks.append(uvs[i])
			for r in rings.size() - 1:
				_link(out, bar, _between(rings[r], rings[r + 1]), marks[r], marks[r + 1])
			# The core's own ends are inside the rods.
			if first > 0 or from > 0.0 or not bar.core:
				_close(out, rings[0], 0, marks[0])
			if i < steps or to < 1.0 or not bar.core:
				_close(out, rings[-1], 1, marks[-1])
			first = -1
	return out


## Where a bar is burned through: rounded off and never quite straight. The last ring
## comes first, then the one behind it.
static func _stump(bar: Bar, at: float, step: float, luck: int) -> Array[PackedVector3Array]:
	const ROUND := 0.012
	var h := hash(luck)
	var tilt := Vector3(h & 255, (h >> 8) & 255, (h >> 16) & 255) / 255.0 - Vector3.ONE * 0.5
	at += step * 0.2 * ((h >> 24) & 255) / 255.0
	return [bar.ring(at, _blunt(bar, bar.way / bar.length + tilt * 0.8), 0.65), bar.ring(at + signf(step) * ROUND / bar.length, bar.way)]


## Puts what the pieces of a damaged beam show together. Short bits of bar that are
## not fixed to anything any more are left out.
func join(shells: Array[Shell]) -> Shell:
	const LEAST := 0.6 # metres of bar
	const NEAR := 0.03
	# Every stretch belongs to a group. `group` leads to its first member, step by step.
	var group := PackedInt32Array()
	var ids := PackedInt32Array()
	var spans := PackedVector2Array()
	var on_bar := {} # bar -> its stretches
	for shell in shells:
		var first := ids.size()
		ids.append_array(shell.ids)
		spans.append_array(shell.spans)
		for i in range(first, ids.size()):
			group.append(first if shell.firm else i)
			if on_bar.has(ids[i]):
				on_bar[ids[i]].append(i)
			else:
				on_bar[ids[i]] = [i]
	for i in ids.size():
		var bar := bars[ids[i]]
		var slack := NEAR / bar.length
		var span := spans[i]
		for other: int in on_bar[ids[i]]:
			if other != i and absf(spans[other].x - span.y) < slack:
				group[_head(group, other)] = _head(group, i)
		for end in 2:
			var rod := bar.on[end]
			if rod < 0 or not on_bar.has(rod) or (span.x > slack if end == 0 else span.y < 1.0 - slack):
				continue
			var at := bar.on_at[end]
			slack = NEAR / bars[rod].length
			for other: int in on_bar[rod]:
				if at > spans[other].x - slack and at < spans[other].y + slack:
					group[_head(group, other)] = _head(group, i)
	var lengths := {}
	var longest := -1
	for i in ids.size():
		var g := _head(group, i)
		lengths[g] = lengths.get(g, 0.0) + (spans[i].y - spans[i].x) * bars[ids[i]].length
		if longest < 0 or lengths[g] > lengths[longest]:
			longest = g
	var out := Shell.new()
	var n := 0
	for shell in shells:
		# Copy everything between the bits that are left out.
		var first := 0
		for i in shell.ids.size() if not shell.firm else 0:
			var g := _head(group, n + i)
			if g != longest and lengths[g] < LEAST:
				out.add(shell, first, shell.firsts[i])
				first = shell.firsts[i + 1] if i + 1 < shell.ids.size() else shell.points.size()
		out.add(shell, first, shell.points.size())
		n += shell.ids.size()
	return out


static func _head(group: PackedInt32Array, i: int) -> int:
	while group[i] != i:
		group[i] = group[group[i]]
		i = group[i]
	return i
