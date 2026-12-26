class_name Panels
extends RefCounted
## Control panels: base plates in front of the pilot, for buttons and screens. They are made of
## square cells of CELL. Their edges lock onto each other and onto the bracket of a seat, and
## they also hold on to any beam or plate that they lie on. A panel is no part of the frame:
## the structure check leaves it out, and it never holds two pieces of a ship together.
## Everything that is locked together, seat included, passes cables on.

const TYPES := {"panel": Vector2i(6, 2), "panel_bend": Vector2i(2, 1)} # cells across and up
const DEVICES := {"button": Vector2i(1, 1), "screen": Vector2i(2, 2)} # how many cells they take
const CELL := 0.2
const THICK := 0.03
const BEND := PI / 12.0 # what is on the lower edge of an angled panel stands this far off it
const CLOSE := 0.012 # metres that things locked together may be off
const STRAIGHT := 0.9995 # and the cosine of the angle
const TOUCH := 0.02 # from the back of a panel to what it lies on
## The bracket of a seat: the front of the lowest edge of a panel on it, the way it rises, and
## the way it faces. The same numbers are in models/source/panels.py.
const RAIL := [Vector3(0, -0.041, -0.579), Vector3(0, 0.7071068, -0.7071068), Vector3(0, 0.7071068, 0.7071068)]
const RAIL_CELLS := 6


## Whether a part is left out of the structure of a ship, and is never welded.
static func light(type: String) -> bool:
	return TYPES.has(type) or DEVICES.has(type)


## Whether a type goes to a fixed place on the other: panels on panels and seats, buttons and
## screens on panels that have room for them.
static func takes(type: String, base: String) -> bool:
	if TYPES.has(type):
		return TYPES.has(base) or base == "seat"
	if not (DEVICES.has(type) and TYPES.has(base)):
		return false
	var room: Vector2i = TYPES[base] - DEVICES[type]
	return room.x >= 0 and room.y >= 0


# --- Edges ---------------------------------------------------------------------------------

## The edges that others lock onto, in the space of the part: [[place, cells]]. The place is the
## middle of the edge at the front: X runs along it, Y leads out of the part, Z looks at you.
static func edges(type: String) -> Array:
	if type == "seat":
		return [[Transform3D(_axes(RAIL[1], RAIL[2]), RAIL[0]), RAIL_CELLS]]
	var out := []
	var cells: Vector2i = TYPES[type]
	for way: Vector3 in [Vector3.DOWN, Vector3.RIGHT, Vector3.UP, Vector3.LEFT]:
		var upright := way.x == 0.0
		var far := (cells.y if upright else cells.x) * CELL / 2.0
		var face := Vector3.FORWARD
		var lead := way
		if type == "panel_bend" and way == Vector3.DOWN:
			lead = way * cos(BEND) + face * sin(BEND)
			face = face * cos(BEND) - way * sin(BEND)
		out.append([Transform3D(_axes(lead, face), way * far + Vector3.FORWARD * THICK / 2.0), cells.x if upright else cells.y])
	return out


static func _axes(out: Vector3, face: Vector3) -> Basis:
	return Basis(out.cross(face), out, face)


## Where a panel goes whose edge is laid against another edge, `shift` along it. Both places are
## in the space of the part that is there already and of the new one.
static func _against(there: Transform3D, here: Transform3D, shift: float) -> Transform3D:
	return there * Transform3D(Basis(Vector3.BACK, PI), Vector3(shift, 0, 0)) * here.affine_inverse()


## Whether an edge of one part lies against an edge of the other for most of a cell or more.
static func _joined(a: Part, b: Part) -> bool:
	var between := a.xform.affine_inverse() * b.xform
	if between.origin.length() > 2.0:
		return false
	for one: Array in edges(a.type):
		for two: Array in edges(b.type):
			var off: Transform3D = (one[0] as Transform3D).affine_inverse() * between * (two[0] as Transform3D)
			if absf(off.origin.y) < CLOSE and absf(off.origin.z) < CLOSE and absf(off.origin.x) < (one[1] + two[1]) * CELL / 2.0 - CELL * 0.75 \
					and off.basis.z.z > STRAIGHT and off.basis.y.y < -STRAIGHT:
				return true
	return false


## The places along an edge of `long` cells for one of `new` cells, so that the cells line up.
static func _shifts(long: int, new: int) -> Array[float]:
	var out: Array[float] = []
	var room := absi(long - new)
	for i in room + 1:
		out.append((i - room / 2.0) * CELL)
	return out


## The edges of a new panel in the order that turning it goes through them: first the one
## that is as long as the edge it is laid against.
static func _order(type: String, long: int) -> Array:
	var all := edges(type)
	var first := 0
	while first < 2 and all[first][1] != long:
		first += 1
	first = first % 2
	return all.slice(first) + all.slice(0, first)


## Where a ray goes through the open bracket of a seat, as Part.raycast().
static func bracket(seat: Part, from: Vector3, dir: Vector3) -> Dictionary:
	var frame := (seat.xform * (edges("seat")[0][0] as Transform3D)).translated_local(Vector3(0, 0, -THICK)) # behind a panel that is there already
	var o := frame.affine_inverse() * from
	var d := frame.basis.inverse() * dir
	if absf(d.z) < 0.001:
		return {}
	var t := -o.z / d.z
	var at := o + d * t
	if t < 0.0 or absf(at.x) > RAIL_CELLS * CELL / 2.0 or at.y < -0.05 or at.y > CELL * 2.0:
		return {}
	return {"t": t, "point": from + dir * t, "normal": frame.basis.z}


# --- Cells ---------------------------------------------------------------------------------------

## The middle of a device on the cells of a panel, counted from its lower left in part space.
static func _cell(base: String, type: String, at: Vector2i) -> Vector3:
	var free: Vector2i = TYPES[base] - DEVICES[type]
	return Vector3((at.x - free.x / 2.0) * CELL, (at.y - free.y / 2.0) * CELL, 0)


## Whether a button or a screen sits straight on the cells of a panel.
static func _sits(device: Part, panel: Part) -> bool:
	if not (DEVICES.has(device.type) and takes(device.type, panel.type)):
		return false
	var here := panel.xform.affine_inverse() * device.xform
	if absf(here.origin.z + THICK / 2.0 + device.size.z / 2.0) > 0.03 or here.basis.z.z < 0.99:
		return false
	var free: Vector2i = TYPES[panel.type] - DEVICES[device.type]
	for axis in 2:
		var n: float = here.origin[axis] / CELL + free[axis] / 2.0
		if absf(n - roundf(n)) > 0.15 or n < -0.2 or n > free[axis] + 0.2:
			return false
	return true


# --- Placing ----------------------------------------------------------------------------------------

## Where a part goes that is put on a panel or a seat, or null if it has no fixed place there.
## `point` is what you point at, in the space of that part.
static func place(type: String, base: Part, point: Vector3, quarter := 0) -> Variant:
	if not takes(type, base.type):
		return null
	if DEVICES.has(type):
		var free: Vector2i = TYPES[base.type] - DEVICES[type]
		var at := Vector2i(clampi(roundi(point.x / CELL + free.x / 2.0), 0, free.x), clampi(roundi(point.y / CELL + free.y / 2.0), 0, free.y))
		return Parts.mounted(type, base.xform * Transform3D(Basis(), _cell(base.type, type, at)), quarter + _upright(base))
	var best := INF
	var edge := []
	for e: Array in edges(base.type):
		var half := Vector3((e[1] as int) * CELL / 2.0, 0, 0)
		var gap := point.distance_to(Geometry3D.get_closest_point_to_segment(point, e[0] * half, e[0] * -half))
		if gap < best:
			best = gap
			edge = e
	var new: Array = _order(type, edge[1])[posmod(quarter, 4)]
	var along := ((edge[0] as Transform3D).affine_inverse() * point).x
	var shift := 0.0
	var off := INF
	for s in _shifts(edge[1], new[1]):
		if absf(s - along) < off - 0.001:
			off = absf(s - along)
			shift = s
	return (base.xform * _against(edge[0], new[0], shift)).orthonormalized()


## The quarter turn that sets what is on a panel upright for someone in the ship, however the
## panel itself is turned. On one that lies flat, up is ahead.
static func _upright(panel: Part) -> int:
	var up := panel.xform.basis.inverse() * Vector3(0, 1, -0.6)
	return posmod(roundi(atan2(-up.x, up.y) / (PI / 2.0)), 4)


## Every place on a part that a new one can go to, for the bare hand.
static func spots(type: String, base: Part) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if not takes(type, base.type):
		return out
	if DEVICES.has(type):
		var free: Vector2i = TYPES[base.type] - DEVICES[type]
		for x in free.x + 1:
			for y in free.y + 1:
				for quarter in 4:
					out.append(Parts.mounted(type, base.xform * Transform3D(Basis(), _cell(base.type, type, Vector2i(x, y))), quarter))
		return out
	for edge: Array in edges(base.type):
		for new: Array in edges(type):
			for shift in _shifts(edge[1], new[1]):
				out.append((base.xform * _against(edge[0], new[0], shift)).orthonormalized())
	return out


# --- Holding on ----------------------------------------------------------------------------------------

## Whether two parts would hold on to each other, one of them being a panel or what sits on it.
static func hold(a: Part, b: Part) -> bool:
	for pair: Array in [[a, b], [b, a]]:
		var one: Part = pair[0]
		var other: Part = pair[1]
		if not TYPES.has(other.type):
			continue
		if DEVICES.has(one.type):
			return _sits(one, other)
		if TYPES.has(one.type) or one.type == "seat":
			return _joined(one, other)
		if Parts.is_structure(one.type):
			return _lies_on(other, one)
	return false


static func _lies_on(panel: Part, base: Part) -> bool:
	if base._bounds_gap(base.xform.affine_inverse() * panel.xform.origin) > 0.7:
		return false
	var cells: Vector2i = TYPES[panel.type]
	for x in cells.x:
		for y in cells.y:
			var at := panel.xform * Vector3((x - (cells.x - 1) / 2.0) * CELL, (y - (cells.y - 1) / 2.0) * CELL, THICK / 2.0)
			if base.distance_to(at) < TOUCH:
				return true
	return false


## What holds the panels of a ship, as [holder, held]. Panels that are locked together hang on
## one thing only, a seat if there is one. If they held on to more, they would carry load.
static func find(parts: Array[Part], torn: Dictionary) -> Array:
	var out := []
	var panels := parts.filter(func(p: Part) -> bool: return TYPES.has(p.type))
	if panels.is_empty():
		return out
	var seats := parts.filter(func(p: Part) -> bool: return p.type == "seat")
	var left := {}
	for p: Part in panels:
		left[p] = true
	while not left.is_empty():
		var start: Part = left.keys()[0]
		left.erase(start)
		var cluster: Array[Part] = [start]
		var i := 0
		while i < cluster.size():
			for other: Part in left.keys():
				if not torn.has([cluster[i], other]) and _joined(cluster[i], other):
					out.append([cluster[i], other])
					cluster.append(other)
					left.erase(other)
			i += 1
		var holder := _holder(cluster, seats, parts, torn)
		if not holder.is_empty():
			out.append(holder)
	return out


static func _holder(cluster: Array[Part], seats: Array, parts: Array[Part], torn: Dictionary) -> Array:
	for seat: Part in seats:
		for panel in cluster:
			if not torn.has([seat, panel]) and _joined(seat, panel):
				return [seat, panel]
	for part in parts:
		if Parts.is_structure(part.type) and part.type != "rock":
			for panel in cluster:
				if not torn.has([part, panel]) and _lies_on(panel, part):
					return [part, panel]
	return []


## Whether orders go from one part to another that it holds.
static func passes(holder: Part, held: Part) -> bool:
	return (TYPES.has(holder.type) or holder.type == "seat") and light(held.type)
