class_name Overlap
extends RefCounted
## Whether pieces of material share space, and how to get them apart. Nothing may be placed
## or carried into something else. Ships that were saved like that stay as they are.

const ALLOWED := 0.025 # metres: what is placed goes a hair into what it stands on
const MOUNTED := 0.06 # and a device that is locked on goes a little farther into its hard point
const SQUARE := 0.99 # cosine of how straight a hard point has to stand in the hull

static var _shapes := {} # solids that are not boxes -> [corners, directions of the edges]


## What is in the way of these parts on a ship: [[part, the part in its way]], one for each
## that does not fit. They are placed in the ship's space. Parts of the ship in `but` do not
## count, and the parts are not compared with each other.
static func clashes(parts: Array, ship: Ship, but := []) -> Array:
	var out := []
	for part: Part in parts:
		var other := first(part, part.xform, ship, but)
		if other:
			out.append([part, other])
	return out


## The first part of a ship that would be in the way of a part at a place in its space, or null.
static func first(part: Part, at: Transform3D, ship: Ship, but := []) -> Part:
	var middle := at * part.bounds.get_center()
	var reach := part.bounds.size.length() / 2.0
	for other in ship.parts:
		if other == part or (other.xform * other.bounds.get_center()).distance_to(middle) > reach + other.bounds.size.length() / 2.0:
			continue
		if not but.has(other) and share(part, at, other, other.xform):
			return other
	return null


## For messages: what is in the way.
static func names(other: Part) -> String:
	return "the %s is in the way" % ("angled beam" if other.type == "corner" else (Parts.DEFS[other.type].name as String).to_lower())


## Whether two parts are deeper in each other than parts may be.
static func share(a: Part, at: Transform3D, b: Part, b_at: Transform3D) -> bool:
	var most := allowed(a, at, b, b_at)
	return most < INF and between_parts(a, at, b, b_at)[0] > most


## How deep two parts may be in each other: a hard point is sunk into the hull up to its rim,
## and what locks onto one covers it.
static func allowed(a: Part, at: Transform3D, b: Part, b_at: Transform3D) -> float:
	if Parts.locks_on(a.type, b.type) or Parts.locks_on(b.type, a.type):
		return MOUNTED
	if (a.type == "hardpoint" and _sunk(at, b, b_at)) or (b.type == "hardpoint" and _sunk(b_at, a, at)):
		return INF
	return ALLOWED


## Whether a face of the hull is level with the rim of a hard point.
static func _sunk(point: Transform3D, hull: Part, at: Transform3D) -> bool:
	if not hull.type in Parts.HULL:
		return false
	var there := point.affine_inverse() * at
	for solid in hull.solids:
		for plane in solid.planes:
			if (there.basis * plane.normal).z < -SQUARE and absf((there * (plane.normal * plane.d)).z + Parts.RIM) < ALLOWED:
				return true
	return false


## [how deep, the shortest way out for `a`] for the two solids of these parts that are the
## deepest in each other. Both parts are placed in the same space.
static func between_parts(a: Part, at: Transform3D, b: Part, b_at: Transform3D) -> Array:
	var best := [0.0, Vector3.ZERO]
	var to_b := b_at.affine_inverse() * at
	if not (to_b * a.bounds).intersects(b.bounds):
		return best
	for mine in a.pieces():
		var box := to_b * mine.bounds
		if not box.intersects(b.bounds):
			continue
		for other in b.pieces():
			if box.intersects(other.bounds):
				var found := between(mine, other, to_b)
				if found[0] > best[0]:
					best = found
	best[1] = (b_at.basis * (best[1] as Vector3)).normalized()
	return best


## The same for two solids, in the space of `b`. `to_b` takes `a` there. The depth is 0 or
## less if they are apart.
static func between(a: Convex, b: Convex, to_b: Transform3D) -> Array:
	var best := INF
	var out := Vector3.ZERO
	var ours := PackedVector3Array() if a.is_box else to_b * (_shape(a)[0] as PackedVector3Array)
	var theirs := PackedVector3Array() if b.is_box else _shape(b)[0] as PackedVector3Array
	var a_at := to_b * a.center
	var a_half := a.bounds.size / 2.0
	var b_half := b.bounds.size / 2.0
	for axis in _axes(a, b, to_b.basis):
		var from := Vector2.ZERO
		if a.is_box:
			var own := axis * to_b.basis # in the space of `a`
			var r := own.abs().dot(a_half)
			from = Vector2(axis.dot(a_at) - r, axis.dot(a_at) + r)
		else:
			from = _span(ours, axis)
		var to := Vector2.ZERO
		if b.is_box:
			var r := axis.abs().dot(b_half)
			to = Vector2(axis.dot(b.center) - r, axis.dot(b.center) + r)
		else:
			to = _span(theirs, axis)
		if to.y - from.x < best:
			best = to.y - from.x
			out = axis
		if from.y - to.x < best:
			best = from.y - to.x
			out = -axis
		if best <= 0.0:
			break
	return [best, out]


static func _span(points: PackedVector3Array, axis: Vector3) -> Vector2:
	var low := INF
	var high := -INF
	for p in points:
		var d := axis.dot(p)
		low = minf(low, d)
		high = maxf(high, d)
	return Vector2(low, high)


## The directions in which two solids can lie side by side.
static func _axes(a: Convex, b: Convex, turn: Basis) -> PackedVector3Array:
	var out := PackedVector3Array()
	if b.is_box:
		out.append_array([Vector3.RIGHT, Vector3.UP, Vector3.BACK])
	else:
		for plane in b.planes:
			_add_axis(out, plane.normal)
	for plane in a.planes:
		_add_axis(out, turn * plane.normal)
	var own := _edges(a)
	for v in _edges(b):
		for u in own:
			var n := (turn * u).cross(v)
			if n.length_squared() > 1e-4:
				_add_axis(out, n.normalized())
	return out


static func _add_axis(to: PackedVector3Array, n: Vector3) -> void:
	for other in to:
		if absf(n.dot(other)) > 0.99999:
			return
	to.append(n)


static func _edges(c: Convex) -> PackedVector3Array:
	return PackedVector3Array([Vector3.RIGHT, Vector3.UP, Vector3.BACK]) if c.is_box else _shape(c)[1] as PackedVector3Array


static func _shape(c: Convex) -> Array:
	var key := c.get_instance_id()
	if not _shapes.has(key):
		if _shapes.size() > 2000:
			_shapes.clear()
		var ways := PackedVector3Array()
		for f in c.faces:
			for i in f.size():
				_add_axis(ways, (f[i] - f[i - 1]).normalized())
		_shapes[key] = [c.corners(), ways]
	return _shapes[key]
