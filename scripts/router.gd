class_name Router
extends RefCounted
## Finds the way for a cable or a pipe through the beams of a ship. Beams are open
## trusses, so lines run inside them, and each line gets a lane of its own there.
##
## Every straight stretch of beam is a rail, with a node wherever it touches another
## one. The shortest way over the nodes wins, but a metre outside the beams counts as
## several. Made for a ship as it is: once parts change, make a new one.

const OFF := 4.0 # what a metre costs outside the beams
const THROUGH := 2.5 # what it costs to go through a plate or a device
const CHANGE := 0.05 # and to change to another beam
const TOUCH := 0.3 # beams whose middle lines are this close are joined
const LEAP := 1.0 # the widest gap between beams that a line crosses by itself
const DOORS := 14 # beams that are looked at to get on from one spot
const STUB := 0.16 # how far a line goes straight out of a port
const DEEP := {"cable": 0.075, "pipe": 0.1} # from the middle of a beam to a lane
const BESIDE := {"cable": [0.0, 0.036, -0.036], "pipe": [0.0]} # lanes on the same side of a beam
const LAYERS := 3 # and further out when all those are taken


class Rail:
	var part: Part
	var a: Vector3
	var b: Vector3
	var sides: Array[Vector3] = []
	var nodes: Array = [] # [how far along, id], in order
	var near: Array = [] # parts around it
	var looked := false

	func way() -> Vector3:
		return (b - a).normalized()

	func along(p: Vector3) -> float:
		return clampf((p - a).dot(way()), 0.0, a.distance_to(b))

	func nearest(p: Vector3) -> Vector3:
		return a + way() * along(p)


class Net:
	extends AStar3D
	var costs := {}

	func join(a: int, b: int, cost: float) -> void:
		connect_points(a, b)
		costs[Vector2i(mini(a, b), maxi(a, b))] = cost

	func _compute_cost(a: int, b: int) -> float:
		return costs[Vector2i(mini(a, b), maxi(a, b))]

	func _estimate_cost(a: int, b: int) -> float:
		return get_point_position(a).distance_to(get_point_position(b))


var rails: Array[Rail] = []

var _ship: Ship
var _net := Net.new()
var _rail_of := {} # node -> rail
var _solids := {} # part -> its pieces


func _init(ship: Ship) -> void:
	_ship = ship
	for part in ship.parts:
		_add_rails(part)
	var spots: Array = rails.map(func(_r: Rail) -> Array: return [])
	var joints := [] # [rail, how far along, rail, how far along, cost]
	for i in rails.size():
		for k in range(i + 1, rails.size()):
			_meet(i, k, joints)
	for j: Array in joints:
		spots[j[0]].append(j[1])
		spots[j[2]].append(j[3])
	var ids: Array = []
	for i in rails.size():
		var r := rails[i]
		var found := {}
		var stops: Array = spots[i]
		stops.append_array([0.0, r.a.distance_to(r.b)])
		stops.sort()
		for t: float in stops:
			if r.nodes.is_empty() or t - r.nodes[-1][0] > 0.02:
				var id := _node(r.a + r.way() * t, r)
				if not r.nodes.is_empty():
					_net.join(r.nodes[-1][1], id, t - r.nodes[-1][0])
				r.nodes.append([t, id])
			found[t] = r.nodes[-1][1]
		ids.append(found)
	for j: Array in joints:
		_net.join(ids[j[0]][j[1]], ids[j[2]][j[3]], j[4])


func _add_rails(part: Part) -> void:
	var points: Array[Vector3] = []
	var h := part.size / 2.0
	match part.type:
		"beam":
			points = [Vector3(0, 0, -h.z), Vector3(0, 0, h.z)]
		"corner": # see Parts.solids
			var w := h.x
			points = [Vector3(0, h.y - w, h.z), Vector3(0, h.y - w, h.z - Parts.ANGLED_END), Vector3(0, Parts.ANGLED_END - h.y, w - h.z), Vector3(0, -h.y, w - h.z)]
		"angled":
			var rise := h.y - h.x
			points = [Vector3(0, -rise, h.z), Vector3(0, -rise, rise), Vector3(0, rise, -rise), Vector3(0, rise, -h.z)]
	for n in points.size() - 1:
		var r := Rail.new()
		r.part = part
		r.a = part.xform * points[n]
		r.b = part.xform * points[n + 1]
		var x := part.xform.basis.x.normalized()
		var y := r.way().cross(x)
		r.sides = [x, -x, y, -y]
		rails.append(r)


## Notes down where two rails touch or come close.
func _meet(i: int, k: int, joints: Array) -> void:
	var r := rails[i]
	var q := rails[k]
	var two := Geometry3D.get_closest_points_between_segments(r.a, r.b, q.a, q.b)
	var d := two[0].distance_to(two[1])
	if d > LEAP:
		return
	if d > TOUCH:
		joints.append([i, r.along(two[0]), k, q.along(two[1]), d * OFF + _in_the_way(two[0], two[1], [r.part, q.part])])
		return
	joints.append([i, r.along(two[0]), k, q.along(two[1]), d + CHANGE])
	if absf(r.way().dot(q.way())) > 0.95: # side by side, so they touch for a while
		for p: Vector3 in [r.a, r.b, q.a, q.b]:
			var on_r := r.nearest(p)
			var on_q := q.nearest(p)
			if on_r.distance_to(on_q) < TOUCH:
				joints.append([i, r.along(on_r), k, q.along(on_q), on_r.distance_to(on_q) + CHANGE])


func _node(at: Vector3, r: Rail) -> int:
	var id := _net.get_available_point_id()
	_net.add_point(id, at)
	_rail_of[id] = r
	return id


## What it costs to go straight through whatever is between two places.
func _in_the_way(from: Vector3, to: Vector3, but: Array) -> float:
	var middle := (from + to) / 2.0
	var reach := from.distance_to(to) / 2.0
	var cost := 0.0
	for part in _ship.parts:
		if part.type in Structure.BEAMS or part in but or part.xform.origin.distance_to(middle) > reach + part.size.length() / 2.0:
			continue
		var back := part.xform.affine_inverse()
		if AABB(-part.size / 2.0, part.size).grow(-0.01).intersects_segment(back * from, back * to) != null:
			cost += THROUGH
	return cost


# --- Finding a way ------------------------------------------------------------------

## The corners between two ports, both ends left out, by way of `over`.
func between(kind: String, a: Part, i: int, b: Part, k: int, over: Array[Vector3] = []) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var from := Lines.port(a, i)
	for spot in over:
		out.append_array(leg(kind, from, [spot, Vector3.ZERO], [a], out))
		from = [out[-1], Vector3.ZERO]
	out.append_array(leg(kind, from, Lines.port(b, k), [a, b], out))
	return out


## One stretch, from one [place, direction] to another. Ports have a direction, other
## places have none and are part of the answer. `before` is what the line did so far.
func leg(kind: String, from: Array, to: Array, but: Array, before: Array[Vector3] = []) -> Array[Vector3]:
	var p: Vector3 = from[0] + from[1] * STUB
	var q: Vector3 = to[0] + to[1] * STUB
	var first := _node(p, null)
	var last := _node(q, null)
	_net.join(first, last, p.distance_to(q) * OFF + _in_the_way(p, q, but))
	var doors := {} # rail -> [how far along, node] for the first end
	for end: Array in [[p, first], [q, last]]:
		var close: Array = rails.map(func(r: Rail) -> Array: return [r.nearest(end[0]).distance_to(end[0]), r])
		close.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
		for c: Array in close.slice(0, DOORS):
			var r: Rail = c[1]
			var on := r.nearest(end[0])
			var id := _node(on, r)
			var t := r.along(on)
			_net.join(end[1], id, c[0] * OFF + _in_the_way(end[0], on, but))
			for n: Array in _around(r, t):
				_net.join(id, n[1], absf(t - n[0]))
			if end[1] == first:
				doors[r] = [t, id]
			elif doors.has(r):
				_net.join(id, doors[r][1], absf(t - doors[r][0]))
	var way := _net.get_id_path(first, last)
	var runs := [] # [rail, from, to]
	for id in way:
		var r: Rail = _rail_of[id]
		var at := _net.get_point_position(id)
		if r == null:
			continue
		if runs.is_empty() or runs[-1][0] != r:
			runs.append([r, at, at])
		else:
			runs[-1][2] = at
	# Only what was here before stays.
	for id in _net.get_point_ids():
		if id >= first:
			_net.remove_point(id)
			_rail_of.erase(id)
	for pair: Vector2i in _net.costs.keys():
		if pair.y >= first:
			_net.costs.erase(pair)
	runs = runs.filter(func(run: Array) -> bool: return run[1].distance_to(run[2]) > 0.05)
	return _corners(kind, from, to, p, q, runs, before)


## The nodes of a rail to either side of a place on it.
static func _around(r: Rail, t: float) -> Array:
	for n in range(1, r.nodes.size()):
		if t <= r.nodes[n][0]:
			return [r.nodes[n - 1], r.nodes[n]]
	return [r.nodes[-1]]


func _corners(kind: String, from: Array, to: Array, p: Vector3, q: Vector3, runs: Array, before: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if from[1] != Vector3.ZERO:
		out.append(p)
	# Each run moves over to its own lane.
	var last := Vector3.ZERO
	if not before.is_empty() and not runs.is_empty(): # go on in the same lane
		var r: Rail = runs[0][0]
		last = p - r.nearest(p)
	var lanes := []
	for run: Array in runs:
		last = _lane(kind, run, last)
		lanes.append([run[1] + last, run[2] + last])
	# Two lanes that meet at a corner do so in one point.
	for n in range(1, lanes.size()):
		var x: Array = lanes[n - 1]
		var y: Array = lanes[n]
		var u: Vector3 = (x[1] - x[0]).normalized()
		var v: Vector3 = (y[1] - y[0]).normalized()
		if absf(u.dot(v)) > 0.97:
			continue
		var two := Geometry3D.get_closest_points_between_segments(x[0], x[1] + u * TOUCH, y[0] - v * TOUCH, y[1])
		if two[0].distance_to(x[1]) < TOUCH * 1.2 and two[1].distance_to(y[0]) < TOUCH * 1.2:
			x[1] = two[0]
			y[0] = two[1]
	if not lanes.is_empty():
		_elbow(out, p, from[1], lanes[0][0])
		for lane: Array in lanes:
			out.append_array([lane[0], lane[1]])
		if to[1] != Vector3.ZERO:
			var tail: Array[Vector3] = []
			_elbow(tail, q, to[1], lanes[-1][1])
			out.append_array(tail)
	else:
		_elbow(out, p, from[1], q)
	if to[1] != Vector3.ZERO:
		out.append(q)
	elif lanes.is_empty() or q.distance_to(lanes[-1][1]) > TOUCH: # a spot on a beam becomes one in its lane
		out.append(q)
	return _plain(out)


## A line leaves a port straight before it turns.
static func _elbow(out: Array[Vector3], p: Vector3, dir: Vector3, to: Vector3) -> void:
	var ahead := dir.dot(to - p)
	if ahead > 0.1 and (p + dir * ahead).distance_to(to) > 0.1:
		out.append(p + dir * ahead)


## Without points that repeat or lie on the way anyway.
static func _plain(path: Array[Vector3]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for p in path:
		if not out.is_empty() and out[-1].distance_to(p) < 0.02:
			continue
		if out.size() > 1 and (out[-1] - out[-2]).normalized().dot((p - out[-1]).normalized()) > 0.9995:
			out[-1] = p
		else:
			out.append(p)
	return out


# --- Lanes --------------------------------------------------------------------------

## How far from the middle line of a beam this line runs: in the best free lane there is.
func _lane(kind: String, run: Array, last: Vector3) -> Vector3:
	var r: Rail = run[0]
	var others := _others(run)
	var radius: float = Lines.RADIUS[kind]
	var best := Vector3.ZERO
	var least := INF
	for layer in LAYERS:
		for side in 4:
			var out := r.sides[side]
			for beside: float in BESIDE[kind]:
				var lane: Vector3 = out * (DEEP[kind] + layer * radius * 2.4) + r.sides[(side + 2) % 4] * beside
				var cost := layer * 1.5 + absf(beside) - last.dot(lane) * 8.0
				cost += 3.0 * _taken(run[1] + lane, run[2] + lane, radius, others)
				cost += 4.0 * _blocked(r, run[1], run[2], lane + out * (radius - 0.01))
				if cost < least:
					least = cost
					best = lane
	return best


## Stretches of other lines that run along here: [from, to, radius].
func _others(run: Array) -> Array:
	var out := []
	var way: Vector3 = (run[2] - run[1]).normalized()
	for l in _ship.lines:
		for n in l.path.size() - 1:
			var a: Vector3 = l.path[n]
			var b: Vector3 = l.path[n + 1]
			if absf((b - a).normalized().dot(way)) < 0.9:
				continue
			var two := Geometry3D.get_closest_points_between_segments(a, b, run[1], run[2])
			if two[0].distance_to(two[1]) < 0.4:
				out.append([a, b, Lines.RADIUS[l.kind]])
	return out


static func _taken(a: Vector3, b: Vector3, radius: float, others: Array) -> int:
	var count := 0
	for o: Array in others:
		var two := Geometry3D.get_closest_points_between_segments(a, b, o[0], o[1])
		if two[0].distance_to(two[1]) < (radius + o[2]) * 0.8:
			count += 1
	return count


## How much of a lane is inside something else, from 0 to 1.
func _blocked(r: Rail, a: Vector3, b: Vector3, lane: Vector3) -> float:
	if not r.looked:
		r.looked = true
		var middle := (r.a + r.b) / 2.0
		for part in _ship.parts:
			if part != r.part and part.xform.origin.distance_to(middle) < (r.a.distance_to(r.b) + part.size.length()) / 2.0 + 0.3:
				if not _solids.has(part):
					_solids[part] = [part.xform.affine_inverse(), Parts.solids(part.type, part.size)]
				r.near.append(_solids[part])
	var steps := maxi(1, int(a.distance_to(b) / 0.3))
	var hits := 0
	for n in steps:
		var p := a.lerp(b, (n + 0.5) / steps) + lane
		if r.near.any(func(s: Array) -> bool:
			var here: Vector3 = s[0] * p
			return s[1].any(func(c: Convex) -> bool: return c.bounds.has_point(here) and c.planes.all(func(f: Plane) -> bool: return f.distance_to(here) < 0.0))):
			hits += 1
	return hits / float(steps)
