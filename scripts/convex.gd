class_name Convex
extends RefCounted
## A solid convex piece of material with flat faces. Never changed after it is
## made, so worker threads can read it safely.

const EPS := 0.0005
const SHARP := 0.6 # metres: closer than this closest() is exact

var faces: Array[PackedVector3Array] = [] # corners of each face, in order around it
var planes: Array[Plane] = [] # one per face, pointing outwards
var bounds := AABB()
var is_box := false
var volume := 0.0
var center := Vector3.ZERO
# Worked out once, when first needed on the main thread.
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _shape: Shape3D
var shell: BeamMesh.Shell # what a piece of a beam shows


static func from_box(b: AABB) -> Convex:
	var c := Convex.new()
	for axis in 3:
		for side in 2:
			var n := Vector3.ZERO
			n[axis] = 1.0 if side else -1.0
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = b.size[(axis + 1) % 3] * 0.5
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = b.size[(axis + 2) % 3] * 0.5
			var m := b.get_center() + n * b.size[axis] * 0.5
			c.faces.append(PackedVector3Array([m - u - v, m + u - v, m + u + v, m - u + v]))
			c.planes.append(Plane(n, n.dot(m)))
	c.bounds = b
	c.is_box = true
	c.volume = b.get_volume()
	c.center = b.get_center()
	return c


## The part of this solid behind a plane, or null if nothing is left there.
func clip(plane: Plane) -> Convex:
	var low := INF
	var high := -INF
	for f in faces:
		for p in f:
			var d := plane.distance_to(p)
			low = minf(low, d)
			high = maxf(high, d)
	if high <= EPS:
		return self
	if low >= -EPS:
		return null
	var out := Convex.new()
	var rim := PackedVector3Array()
	for i in faces.size():
		var f := faces[i]
		var kept := PackedVector3Array()
		var last := f[f.size() - 1]
		var last_d := plane.distance_to(last)
		for p in f:
			var d := plane.distance_to(p)
			if (d > 0.0) != (last_d > 0.0):
				var cut := last.lerp(p, last_d / (last_d - d))
				kept.append(cut)
				rim.append(cut)
			if d <= 0.0:
				kept.append(p)
			last = p
			last_d = d
		kept = _tidy(kept)
		if kept.size() >= 3:
			out.faces.append(kept)
			out.planes.append(planes[i])
	var cap := _ring(rim, plane.normal)
	if cap.size() >= 3:
		out.faces.append(cap)
		out.planes.append(plane)
	if out.faces.size() < 4:
		return null
	out._measure()
	return out if out.volume > 1e-7 else null


## Drops corners that fall on top of the one before, as when a cut runs exactly through a corner.
static func _tidy(ring: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in ring.size():
		if ring[i].distance_squared_to(ring[i - 1]) > 1e-10:
			out.append(ring[i])
	return out


## Puts points that lie on a plane in order around their middle, without repeats.
static func _ring(points: PackedVector3Array, normal: Vector3) -> PackedVector3Array:
	var unique := PackedVector3Array()
	var mid := Vector3.ZERO
	for p in points:
		var fresh := true
		for q in unique:
			if p.distance_squared_to(q) < 1e-9:
				fresh = false
				break
		if fresh:
			unique.append(p)
			mid += p
	if unique.size() < 3:
		return unique
	mid /= unique.size()
	var u := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := normal.cross(u)
	var order := []
	for p in unique:
		order.append([atan2((p - mid).dot(v), (p - mid).dot(u)), p])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out := PackedVector3Array()
	for o in order:
		out.append(o[1])
	return out


func _measure() -> void:
	bounds = AABB(faces[0][0], Vector3.ZERO)
	var mid := Vector3.ZERO
	var n := 0
	for f in faces:
		for p in f:
			bounds = bounds.expand(p)
			mid += p
			n += 1
	mid /= n
	volume = 0.0
	center = Vector3.ZERO
	for f in faces:
		for i in range(1, f.size() - 1):
			var v := absf((f[0] - mid).dot((f[i] - mid).cross(f[i + 1] - mid))) / 6.0
			volume += v
			center += (f[0] + f[i] + f[i + 1] + mid) * 0.25 * v
	center = center / volume if volume > 0.0 else mid


## Splits off the parts outside a box. Returns [pieces outside, the piece inside or null].
func carve_box(b: AABB) -> Array:
	var outside: Array[Convex] = []
	if not bounds.intersects(b):
		outside.append(self)
		return [outside, null]
	var rest: Convex = self
	for axis in 3:
		for side in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var plane := Plane(n, b.end[axis] if side > 0.0 else -b.position[axis])
			var cut := rest.clip(-plane)
			if cut == rest:
				outside.append(rest)
				return [outside, null]
			if cut:
				outside.append(cut)
			rest = rest.clip(plane)
			if rest == null:
				return [outside, null]
			if is_box:
				rest = Convex.from_box(rest.bounds)
	if is_box:
		for i in outside.size():
			outside[i] = Convex.from_box(outside[i].bounds)
	return [outside, rest]


## Distance to the surface; negative inside. Exact for boxes, a close lower
## bound near the corners of other shapes.
func distance_to(p: Vector3) -> float:
	if is_box:
		var over := (p - center).abs() - bounds.size * 0.5
		var out := over.max(Vector3.ZERO).length()
		return out if out > 0.0 else over[over.max_axis_index()]
	var best := -INF
	for plane in planes:
		best = maxf(best, plane.distance_to(p))
	return best


## {"gap", "point", "normal"} for the nearest spot on the surface.
func closest(p: Vector3) -> Dictionary:
	if is_box:
		var half := bounds.size * 0.5
		var d := p - center
		var over := d.abs() - half
		var axis := over.max_axis_index()
		var n := Vector3.ZERO
		n[axis] = 1.0 if d[axis] >= 0.0 else -1.0
		var out := over.max(Vector3.ZERO).length()
		return {"gap": out if out > 0.0 else over[axis], "point": center + d.clamp(-half, half), "normal": n}
	var best := -INF
	var normal := Vector3.UP
	for plane in planes:
		var d := plane.distance_to(p)
		if d > best:
			best = d
			normal = plane.normal
	if best > 0.0 and best < SHARP:
		return _nearest(p)
	return {"gap": best, "point": p - normal * best, "normal": normal}


## The same for a point outside but close by, exactly: past a sharp edge the planes alone are nearer than
## the solid is, which would be a wall that nobody sees.
func _nearest(p: Vector3) -> Dictionary:
	var best := INF
	var there := p
	for i in planes.size():
		if planes[i].distance_to(p) <= 0.0:
			continue
		var face: PackedVector3Array = faces[i]
		var normal := planes[i].normal
		var on := planes[i].project(p)
		var inside := true
		for k in face.size():
			var a := face[k]
			var b := face[(k + 1) % face.size()]
			var out := (b - a).cross(normal)
			var within := out.normalized().dot(center - a)
			if absf(within) < 0.0005 or within * out.dot(on - a) < 0.0: # past this edge, or the face is only a line
				inside = false
				var q := Geometry3D.get_closest_point_to_segment(p, a, b)
				var d := p.distance_squared_to(q)
				if d < best:
					best = d
					there = q
		if inside:
			var d := p.distance_squared_to(on)
			if d < best:
				best = d
				there = on
	return {"gap": sqrt(best), "point": there, "normal": p.direction_to(there) * -1.0}


## Where a ray enters: {"t", "normal"} or {}.
func raycast(from: Vector3, dir: Vector3) -> Dictionary:
	var near := -INF
	var far := INF
	var normal := Vector3.ZERO
	for plane in planes:
		var speed := plane.normal.dot(dir)
		var d := plane.distance_to(from)
		if absf(speed) < 1e-8:
			if d > 0.0:
				return {}
			continue
		var t := -d / speed
		if speed < 0.0:
			if t > near:
				near = t
				normal = plane.normal
		else:
			far = minf(far, t)
		if near > far:
			return {}
	return {"t": near, "normal": normal} if near >= 0.0 and near < INF else {}


## True if two solids share some surface, not just an edge or a corner.
func touches(other: Convex) -> bool:
	const GAP := 0.004
	const SHARE := 0.015
	var low := bounds.position.max(other.bounds.position)
	var high := bounds.end.min(other.bounds.end)
	var span := high - low
	var narrow := span.min_axis_index()
	if span[narrow] < -GAP:
		return false
	if is_box and other.is_box:
		return span[(narrow + 1) % 3] > SHARE and span[(narrow + 2) % 3] > SHARE
	return not (_separated(other, GAP) or other._separated(self, GAP))


func _separated(other: Convex, gap: float) -> bool:
	for plane in planes:
		var low := INF
		for f in other.faces:
			for p in f:
				low = minf(low, plane.distance_to(p))
			if low <= gap:
				break
		if low > gap:
			return true
	return false


## Shape of the slice at a position along an axis: [area, middle, inertia_u,
## inertia_v, half_width_u, half_width_v], or [] where there is no material.
func section(axis: int, at: float) -> Array:
	if at <= bounds.position[axis] or at >= bounds.end[axis]:
		return []
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	if is_box:
		var w := bounds.size[u]
		var h := bounds.size[v]
		return [w * h, Vector2(center[u], center[v]), w * h * w * w / 12.0, w * h * h * h / 12.0, w / 2.0, h / 2.0]
	var rim := PackedVector3Array()
	for f in faces:
		var last := f[f.size() - 1]
		for p in f:
			if (p[axis] > at) != (last[axis] > at):
				rim.append(last.lerp(p, (at - last[axis]) / (p[axis] - last[axis])))
			last = p
	var n := Vector3.ZERO
	n[axis] = 1.0
	var ring := _ring(rim, n)
	if ring.size() < 3:
		return []
	var area := 0.0
	var mid := Vector2.ZERO
	var low := Vector2.INF
	var high := -Vector2.INF
	for p in ring:
		low = low.min(Vector2(p[u], p[v]))
		high = high.max(Vector2(p[u], p[v]))
	for i in range(1, ring.size() - 1):
		var a := Vector2(ring[0][u], ring[0][v])
		var b := Vector2(ring[i][u], ring[i][v])
		var c := Vector2(ring[i + 1][u], ring[i + 1][v])
		var t := absf((b - a).cross(c - a)) / 2.0
		area += t
		mid += (a + b + c) / 3.0 * t
	if area < 1e-6:
		return []
	# Shards are small and irregular: treat the slice as an equal rectangle.
	var size := high - low
	return [area, mid / area, area * size.x * size.x / 12.0, area * size.y * size.y / 12.0, size.x / 2.0, size.y / 2.0]


func corners() -> PackedVector3Array:
	var out := PackedVector3Array()
	for f in faces:
		for p in f:
			if not out.has(p):
				out.append(p)
	return out


## Appends this solid's triangles to mesh arrays.
func add_triangles(points: PackedVector3Array, normals: PackedVector3Array) -> void:
	if _points.is_empty():
		for i in faces.size():
			var f := faces[i]
			var n := planes[i].normal
			var flip := (f[1] - f[0]).cross(f[2] - f[0]).dot(n) > 0.0 # front faces are clockwise
			for k in range(1, f.size() - 1):
				_points.append(f[0])
				_points.append(f[k + 1] if flip else f[k])
				_points.append(f[k] if flip else f[k + 1])
				for r in 3:
					_normals.append(n)
	points.append_array(_points)
	normals.append_array(_normals)


## Collision shape, a hair smaller than the solid so cut pieces do not stick together.
func shape() -> Shape3D:
	if _shape == null:
		if is_box and center.is_zero_approx():
			var box := BoxShape3D.new()
			box.size = bounds.size - Vector3.ONE * 0.01
			box.margin = 0.005
			_shape = box
		else:
			var points := corners()
			for i in points.size():
				points[i] = points[i].move_toward(center, 0.006)
			var hull := ConvexPolygonShape3D.new()
			hull.points = points
			hull.margin = 0.004
			_shape = hull
	return _shape


## Breaks a set of solids around random centres. Returns one group per centre.
static func voronoi(source: Array[Convex], seeds: PackedVector3Array) -> Array:
	var out := []
	for i in seeds.size():
		var group: Array[Convex] = []
		for solid in source:
			var piece := solid
			for j in seeds.size():
				if j == i or piece == null:
					continue
				var n := (seeds[j] - seeds[i]).normalized()
				if n == Vector3.ZERO:
					continue
				piece = piece.clip(Plane(n, n.dot((seeds[i] + seeds[j]) / 2.0)))
			if piece:
				group.append(piece)
		if not group.is_empty():
			out.append(group)
	return out
