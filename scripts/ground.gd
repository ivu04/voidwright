class_name Ground
extends RefCounted
## Rock that breaks along uneven facets instead of cubes. A chunk of it keeps a depth at every corner of its voxels:
## metres below the surface, or less than zero above it. Hits lower the depths, and the
## surface runs wherever the depth is zero, see mesh(). Chunks beside each other hold
## the same depths where they touch, so there is no seam between them.

const DEPTH := 1.0 # deeper than this many voxels is all the same

static var _loops: Array = [] # for each way that 8 corners can be in or out: loops of voxel edges
static var _edges: Array[Vector2i] = [] # the two corners of each edge of a voxel


## The depths of untouched rock. `solids` are all its pieces, `covered` tells whether a
## place is inside something else that belongs to the same rock. The rock goes on a little
## way past `sides`, where it meets another part, so that both have the same surface there.
static func survey(chunk: Chunk, solids: Array[Convex], sides: Array[Plane], covered: Callable) -> PackedFloat32Array:
	var most := chunk.cell * DEPTH
	var room := chunk.box().grow(most)
	var near: Array[Convex] = []
	for s in solids:
		if s.bounds.intersects(room):
			near.append(s)
	# The faces that lie open, not against another piece.
	var open := [] # [plane, corners]
	for s in near:
		for i in s.faces.size():
			var area := AABB(s.faces[i][0], Vector3.ZERO)
			var middle := Vector3.ZERO
			for p in s.faces[i]:
				area = area.expand(p)
				middle += p / s.faces[i].size()
			if not area.grow(0.001).intersects(room):
				continue
			var beyond := middle + s.planes[i].normal * 0.01
			if sides.any(func(w: Plane) -> bool: return absf(w.distance_to(middle)) < 0.005 and w.normal.dot(s.planes[i].normal) > 0.99):
				continue
			if covered.call(beyond) or solids.any(func(o: Convex) -> bool: return o != s and o.bounds.has_point(beyond) and o.distance_to(beyond) <= 0.0):
				continue
			open.append([s.planes[i], s.faces[i]])
	var out := PackedFloat32Array()
	out.resize(chunk.heat.size())
	if open.is_empty(): # deep inside
		out.fill(most)
		return out
	var n := 0
	for z in chunk.nz + 1:
		for y in chunk.ny + 1:
			for x in chunk.nx + 1:
				var p := chunk.origin + Vector3(x, y, z) * chunk.cell
				for w in sides:
					var past := w.distance_to(p)
					if past > 0.0 and past < chunk.cell * 1.8:
						p -= w.normal * (past + 0.001)
				var depth := most
				for face: Array in open:
					var plane: Plane = face[0]
					if absf(plane.distance_to(p)) < depth:
						depth = minf(depth, _gap(p, plane, face[1]))
				var inside := false
				for s in near:
					if s.bounds.grow(0.002).has_point(p) and s.distance_to(p) <= 0.002:
						inside = true
						break
				out[n] = depth if inside else -depth
				n += 1
	return out


## From a point to a flat piece with corners in order around it.
static func _gap(p: Vector3, plane: Plane, face: PackedVector3Array) -> float:
	var best := INF
	var left := false
	var right := false
	for i in face.size():
		var a := face[i]
		var b := face[(i + 1) % face.size()]
		var side := (b - a).cross(p - a).dot(plane.normal)
		left = left or side > 0.0
		right = right or side < 0.0
		best = minf(best, Geometry3D.get_closest_point_to_segment(p, a, b).distance_to(p))
	return best if left and right else absf(plane.distance_to(p))


## Which voxels count as solid, for lumps and collisions: those that are deep on the whole.
static func full(depths: PackedFloat32Array, i: int, chunk: Chunk) -> bool:
	var row := chunk.nx + 1
	var layer := row * (chunk.ny + 1)
	var x := i % chunk.nx
	var c := x + row * ((i / chunk.nx) % chunk.ny) + layer * (i / (chunk.nx * chunk.ny))
	return depths[c] + depths[c + 1] + depths[c + row] + depths[c + row + 1] \
		+ depths[c + layer] + depths[c + layer + 1] + depths[c + layer + row] + depths[c + layer + row + 1] > 0.0


## Takes the outer shell of a chunk away, which closes the surface of a piece that
## has nothing beside it any more.
static func close(depths: PackedFloat32Array, chunk: Chunk) -> void:
	var n := 0
	for z in chunk.nz + 1:
		for y in chunk.ny + 1:
			for x in chunk.nx + 1:
				if x == 0 or y == 0 or z == 0 or x == chunk.nx or y == chunk.ny or z == chunk.nz:
					depths[n] = minf(depths[n], 0.0)
				n += 1


## Writes the surface into a chunk: its points, their normals, and for each the two
## corners it lies between and how far along.
static func mesh(chunk: Chunk) -> void:
	_prepare()
	var d := chunk.depths
	var row := chunk.nx + 1
	var layer := row * (chunk.ny + 1)
	var steps := PackedInt32Array()
	for c in 8:
		steps.append((c & 1) + (c >> 1 & 1) * row + (c >> 2) * layer)
	for z in chunk.nz:
		for y in chunk.ny:
			for x in chunk.nx:
				var base := x + row * y + layer * z
				var kind := 0
				for c in 8:
					if d[base + steps[c]] > 0.0:
						kind |= 1 << c
				if kind == 0 or kind == 255:
					continue
				for loop: PackedInt32Array in _loops[kind]:
					var spots := PackedVector3Array()
					var ends: Array[Vector3] = []
					for e in loop:
						var a := base + steps[_edges[e].x]
						var b := base + steps[_edges[e].y]
						var t := d[a] / (d[a] - d[b])
						spots.append(chunk.origin + (_place(a, row, layer)).lerp(_place(b, row, layer), t) * chunk.cell)
						ends.append(Vector3(a, b, t))
					for side in chunk.sides:
						_trim(spots, ends, side)
					for k in range(1, spots.size() - 1):
						var out := (spots[k] - spots[0]).cross(spots[k + 1] - spots[0])
						if out.length_squared() < 1e-14:
							continue
						out = out.normalized()
						for v: int in [0, k + 1, k]:
							chunk.points.append(spots[v])
							chunk.normals.append(out)
							chunk.ends.append(ends[v])


## Cuts off what lies past a plane.
static func _trim(spots: PackedVector3Array, ends: Array[Vector3], plane: Plane) -> void:
	var far := PackedFloat32Array()
	var past := false
	for p in spots:
		far.append(plane.distance_to(p))
		past = past or far[-1] > 0.0
	if not past:
		return
	var kept := PackedVector3Array()
	var kept_ends: Array[Vector3] = []
	for i in spots.size():
		var k := (i + 1) % spots.size()
		if far[i] <= 0.0:
			kept.append(spots[i])
			kept_ends.append(ends[i])
		if (far[i] <= 0.0) != (far[k] <= 0.0):
			kept.append(spots[i].lerp(spots[k], far[i] / (far[i] - far[k])))
			kept_ends.append(ends[i])
	spots.clear()
	spots.append_array(kept)
	ends.assign(kept_ends)


static func _place(corner: int, row: int, layer: int) -> Vector3:
	return Vector3(corner % row, (corner % layer) / row, corner / layer)


## How easily the rock gives way at a corner, so that it breaks unevenly. The same for
## every chunk that has this corner.
static func grain(p: Vector3) -> float:
	var n := sin(p.x * 12.9898 + p.y * 78.233 + p.z * 37.719) * 43758.5453
	return 0.65 + 0.7 * (n - floorf(n))


## Works out the loops for all 256 kinds of voxel, once. On each face of a voxel, a line
## cuts off every run of corners that are inside. The lines join up into loops.
static func _prepare() -> void:
	if not _loops.is_empty():
		return
	var numbers := {}
	for a in 8:
		for axis in 3:
			if not a & (1 << axis):
				numbers[Vector2i(a, a | 1 << axis)] = _edges.size()
				_edges.append(Vector2i(a, a | 1 << axis))
	var all := []
	for kind in 256:
		var next := {}
		for axis in 3:
			for side in 2:
				var u := 1 << (axis + 1) % 3
				var v := 1 << (axis + 2) % 3
				var ring := [0, u, u | v, v]
				if side == 0:
					ring.reverse()
				ring = ring.map(func(c: int) -> int: return c | side << axis)
				for i in 4:
					# Into the rock between corners i and i + 1: find where it comes out again.
					if kind >> ring[i] & 1 or not kind >> ring[(i + 1) % 4] & 1:
						continue
					var k := i + 1
					while kind >> ring[(k + 1) % 4] & 1:
						k += 1
					next[_number(numbers, ring[i], ring[(i + 1) % 4])] = _number(numbers, ring[k % 4], ring[(k + 1) % 4])
		var loops := []
		while not next.is_empty():
			var loop := PackedInt32Array()
			var e: int = next.keys()[0]
			while next.has(e):
				loop.append(e)
				var to: int = next[e]
				next.erase(e)
				e = to
			loops.append(loop)
		all.append(loops)
	_loops = all


static func _number(numbers: Dictionary, a: int, b: int) -> int:
	return numbers[Vector2i(mini(a, b), maxi(a, b))]
