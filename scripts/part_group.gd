class_name PartGroup
extends RefCounted
## Several parts of a ship at once: copying them out of it, mirroring them and moving them,
## with the welds, cables and pipes among them. Selector is the tool that uses this.
##
## A group that is copied is a blueprint like that of a ship, see Ship.to_blueprint().
## Everything that is done to the ends of a cable or a pipe in one is in flip_line().

const SAME := 0.02 # metres between two places that count as one
const NEAR_PORT := 0.3 # the ports of a seat do not lie opposite each other


# --- Mirroring ------------------------------------------------------------------------------

## The mirror image of a turn or a direction, for a plane with this normal.
static func reflection(normal: Vector3) -> Basis:
	var n := normal.normalized()
	return Basis(Vector3.RIGHT - n * 2.0 * n.x, Vector3.UP - n * 2.0 * n.y, Vector3.BACK - n * 2.0 * n.z)


static func over(plane: Plane, point: Vector3) -> Vector3:
	return point - plane.normal * 2.0 * plane.distance_to(point)


## Where the mirror image of a part goes. Every part is the same on its left and its right,
## so a true mirror image is the same part, turned. Parts.mirrored() does this for one plane.
static func mirrored(type: String, t: Transform3D, plane: Plane) -> Transform3D:
	var basis := reflection(plane.normal) * t.basis * Basis.from_scale(Vector3(-1, 1, 1))
	if type == "triangle":
		basis = basis * Basis(Vector3.BACK, PI) # its two sides differ: turn it over
	return Transform3D(basis, over(plane, t.origin))


## Paint for the mirror image: a triangle is turned over, so what was below is on top.
static func mirrored_coat(type: String, coat: Array) -> Array:
	var out := coat.duplicate(true)
	if type == "triangle":
		out.reverse()
	return out


## Which port of the mirror image does what this one does.
static func mirrored_port(type: String, index: int, kind: String) -> int:
	var ports: Array = Parts.PORTS.get(type, [])
	if index < 0 or index >= ports.size():
		return index
	var wanted: Vector3 = ports[index][0] * Vector3(-1, 1, 1)
	var best := index
	var least := INF
	for i in ports.size():
		var d := wanted.distance_to(ports[i][0])
		if d < least and Parts.takes(type, i, kind):
			least = d
			best = i
	return best


## The mirror image of a whole group.
static func reflected(data: Array, plane: Plane) -> Array:
	var types: Array[String] = []
	var out := data.duplicate(true)
	for d: Dictionary in out:
		if d.has("t"):
			types.append(d.t)
			var q := Quaternion(d.q[0], d.q[1], d.q[2], d.q[3]).normalized()
			var t := mirrored(d.t, Transform3D(Basis(q), Vector3(d.p[0], d.p[1], d.p[2])), plane)
			q = t.basis.get_rotation_quaternion()
			d.q = [q.x, q.y, q.z, q.w]
			d.p = [t.origin.x, t.origin.y, t.origin.z]
			if d.has("k"):
				d.k = mirrored_coat(d.t, d.k)
		elif d.has("weld"):
			d.p = _over_all(plane, d.p)
		elif d.has("line"):
			flip_line(d, types, plane)
	return out


## A cable or a pipe of a mirrored group. `types` are those of its parts.
static func flip_line(d: Dictionary, types: Array[String], plane: Plane) -> void:
	for end: int in [0, 2]:
		if d.line[end + 1] >= 0: # or it ends on another line, or is loose there
			d.line[end + 1] = mirrored_port(types[d.line[end]], d.line[end + 1], d.kind)
	d.path = _over_all(plane, d.path)
	for key: String in ["at", "to"]:
		if d.has(key):
			d[key] = _over_all(plane, d[key])


static func _over_all(plane: Plane, numbers: Array) -> Array:
	var out := []
	for i in numbers.size() / 3:
		var p := over(plane, Vector3(numbers[i * 3], numbers[i * 3 + 1], numbers[i * 3 + 2]))
		out.append_array([p.x, p.y, p.z])
	return out


# --- Copying ----------------------------------------------------------------------------------

## Some parts of a ship as a blueprint, in the order they have in the ship, with the welds,
## cables and pipes that begin and end among them, or are loose at one end. `inside` is filled with those lines.
static func blueprint(ship: Ship, chosen: Dictionary, inside: Array = []) -> Array:
	var out := []
	var place := {} # of a part in the ship -> in the group
	var line_place := {} # and the same for the lines
	var part := 0
	var line := 0
	for d: Dictionary in ship.to_blueprint():
		if d.has("t"):
			if chosen.has(ship.parts[part]):
				place[part] = place.size()
				out.append(d)
			part += 1
		elif d.has("weld"):
			if place.has(d.weld[0]) and place.has(d.weld[1]):
				d.weld = [place[d.weld[0]], place[d.weld[1]]]
				out.append(d)
		elif d.has("line"):
			var comes: bool = d.line[1] != Lines.LOOSE or d.line[3] != Lines.LOOSE
			for end: Array in [[0, "from"], [2, "on"]]:
				if d.line[end[0] + 1] >= 0:
					comes = comes and place.has(d.line[end[0]])
				elif d.has(end[1]):
					comes = comes and line_place.has(d[end[1]])
			if comes:
				d.line = [place.get(d.line[0], -1), d.line[1], place.get(d.line[2], -1), d.line[3]]
				for key: String in ["from", "on"]:
					if d.has(key):
						d[key] = line_place[d[key]]
				line_place[line] = line_place.size()
				inside.append(ship.lines[line])
				out.append(d)
			line += 1
		else:
			out.append(d) # the marks that say how to read it
	return out


## A copy is new: nothing lies in its storage, and nobody sits in it.
static func emptied(data: Array) -> Array:
	var out := data.duplicate(true)
	for d: Dictionary in out:
		if d.has("t"):
			d.erase("c")
			d.erase("o")
	return out


## With the other halves of hinges, in the order of the ship.
static func completed(ship: Ship, some: Array) -> Array[Part]:
	var chosen := {}
	for part: Part in some:
		chosen[part] = true
		var half := ship.hinges.partner(part)
		if half:
			chosen[half] = true
	return ship.parts.filter(func(p: Part) -> bool: return chosen.has(p))


# --- Moving -------------------------------------------------------------------------------------

## Puts `now` in the place of some parts of the ship. It is a ship made from their blueprint,
## standing where they should go. Parts that were welded to something and still touch it are
## welded to it again, and cables and pipes to the rest of the ship find their way anew. Call
## Ship.refresh() afterwards.
static func move(ship: Ship, parts: Array[Part], now: Ship) -> void:
	var to := {} # part as it was -> as it is
	for i in parts.size():
		to[parts[i]] = now.parts[i]
	var held := {} # [moved part, other part] -> thickness of the weld
	for w in ship.welds:
		if to.has(w.a) != to.has(w.b):
			var pair := [to[w.a], w.b] if to.has(w.a) else [to[w.b], w.a]
			held[pair] = maxf(held.get(pair, 0.0), w.r)
	var inside := []
	blueprint(ship, to, inside)
	var stay := Lines.clear_of(ship.lines, to)
	var lost := ship.lines.filter(func(l: Dictionary) -> bool: return not _has(stay, l) and not _has(inside, l))
	var lines := [] # [line as it was, as it is]
	for l in stay:
		lines.append([l, l])
	for i in inside.size():
		lines.append([inside[i], now.lines[i]])
	ship.lines = stay
	for part in parts:
		ship.remove_part(part)
	ship.absorb(now)
	for pair: Array in held:
		if ship.parts.has(pair[1]):
			_weld(ship, pair[0], pair[1], held[pair])
	for l: Dictionary in lost:
		var laid := _lay_again(ship, l, to, lines)
		if not laid.is_empty():
			lines.append([l, laid])


static func _has(lines: Array, line: Dictionary) -> bool:
	return lines.any(func(l: Dictionary) -> bool: return is_same(l, line))


static func _weld(ship: Ship, a: Part, b: Part, r: float) -> void:
	var beam := Ship._beam_of(a, b)
	if beam == null or not (a.xform * a.bounds).grow(Weld.TOUCH).intersects(b.xform * b.bounds):
		return
	var part := b if beam == a else a
	for seam: Array in Weld.main_seams(beam, part):
		ship.welds.append(Weld.make(beam, part, seam[0], seam[1], r))


## A cable or a pipe whose ends are not where they were. Returns it, or {} if it can't be laid.
static func _lay_again(ship: Ship, l: Dictionary, to: Dictionary, lines: Array) -> Dictionary:
	var a := _moved_end(l, true, to, lines)
	var b := _moved_end(l, false, to, lines)
	if a.is_empty() or b.is_empty() or not ship.end_free(a) or not ship.end_free(b) or (a[1] >= 0 and b[1] >= 0 and a[0] == b[0]):
		return {}
	var but := [a, b].filter(func(e: Array) -> bool: return e[1] >= 0).map(func(e: Array) -> Part: return e[0])
	var line := Lines.between(l.kind, a, b, Router.new(ship).leg(l.kind, Lines.place(a), Lines.place(b), but))
	ship.add_line(line)
	return line


## Where one end of a line belongs now, or [] if what it was joined to is gone.
static func _moved_end(l: Dictionary, first: bool, to: Dictionary, lines: Array) -> Array:
	var port: int = l.i if first else l.k
	var at: Vector3 = l.path[0 if first else -1]
	if port >= 0:
		var part: Part = l.a if first else l.b
		return [to.get(part, part), port]
	if port == Lines.LOOSE:
		return Lines.loose_at(at)
	var was: Dictionary = l.from if first else l.on
	var host := _now(lines, was)
	if host.is_empty():
		return []
	var spot := _spot(host, _share(was, at))
	return Lines.branch(host, spot, spot + Vector3.UP * 0.001)


static func _now(lines: Array, was: Dictionary) -> Dictionary:
	for pair: Array in lines:
		if is_same(pair[0], was):
			return pair[1]
	return {}


## How far along a line a place on it is, 0..1.
static func _share(line: Dictionary, at: Vector3) -> float:
	var best := INF
	var share := 0.0
	var before := 0.0
	for n in line.path.size() - 1:
		var on := Geometry3D.get_closest_point_to_segment(at, line.path[n], line.path[n + 1])
		if on.distance_to(at) < best:
			best = on.distance_to(at)
			share = before + on.distance_to(line.path[n])
		before += line.path[n].distance_to(line.path[n + 1])
	return share / maxf(before, 0.001)


static func _spot(line: Dictionary, share: float) -> Vector3:
	var left := share * Lines.length(line)
	for n in line.path.size() - 1:
		var piece: float = line.path[n].distance_to(line.path[n + 1])
		if left <= piece and piece > 0.0:
			return line.path[n].lerp(line.path[n + 1], left / piece)
		left -= piece
	return line.path[-1]


# --- The other side of the ship -------------------------------------------------------------------

const MIDDLE := Plane(Vector3.RIGHT, 0.0) # the centre line


## The part that mirrors this one across the centre line. One that lies on the line and is the
## same on both sides mirrors itself. Null if there is none.
static func counterpart(ship: Ship, part: Part) -> Part:
	var twin := Builder.twin_in(ship, part)
	if twin:
		return twin
	if absf(part.xform.origin.x) > 0.05:
		return null
	var corners := PackedVector3Array()
	for solid in Parts.solids(part.type, part.size):
		for p in solid.corners():
			corners.append(part.xform * p)
	for p in corners:
		var there := over(MIDDLE, p)
		var found := false
		for q in corners:
			if q.distance_to(there) < SAME * 2.0:
				found = true
				break
		if not found:
			return null
	return part


## Mirror images of some parts, for the other side. Nothing is added to the ship yet.
## Returns {part: its image}. `skipped` gets the parts that already have one there.
static func images(ship: Ship, some: Array[Part], skipped: Array[Part] = []) -> Dictionary:
	var out := {}
	for part in some:
		if counterpart(ship, part):
			skipped.append(part)
			continue
		var image := Part.create(part.type, mirrored(part.type, part.xform, MIDDLE), part.size)
		image.setup = part.setup.duplicate(true)
		image.coat = mirrored_coat(part.type, part.coat)
		image.plating = part.plating
		image.foot = part.foot
		out[part] = image
	return out


## Adds mirror images to the ship, joined to each other and to what is there the way the
## originals are: by welds, cables and pipes. Call Ship.refresh() afterwards.
static func add_images(ship: Ship, made: Dictionary) -> void:
	var known := made.duplicate()
	var other := func(part: Part) -> Part:
		if not known.has(part):
			known[part] = counterpart(ship, part)
		return known[part]
	var new_welds: Array[Dictionary] = []
	for w in ship.welds:
		if not made.has(w.a) and not made.has(w.b):
			continue
		var a: Part = other.call(w.a)
		var b: Part = other.call(w.b)
		if a and b and (a != b or w.a == w.b):
			new_welds.append(Weld.make(a, b, over(MIDDLE, w.from), over(MIDDLE, w.to), w.r))
	var before := ship.lines.duplicate()
	for part: Part in made:
		ship.add_part(made[part], false)
	ship.welds.append_array(new_welds)
	var laid := [] # [line, its image]
	for l: Dictionary in before:
		var hosts: Array = ["from", "on"].map(func(key: String) -> Dictionary: return _now(laid, l[key]) if l.has(key) else {})
		if not (l.i >= 0 and made.has(l.a)) and not (l.k >= 0 and made.has(l.b)) and hosts.all(func(h: Dictionary) -> bool: return h.is_empty()):
			continue
		var ends := []
		for end: Array in [[l.a, l.i, l.path[0], hosts[0]], [l.b, l.k, l.path[-1], hosts[1]]]:
			if end[1] >= 0:
				ends.append(_other_end(ship, other.call(end[0]), l.kind, end[2]))
			elif end[1] == Lines.LOOSE:
				ends.append(Lines.loose_at(over(MIDDLE, end[2])))
			else:
				ends.append(_other_spot(ship, end[3], l.kind, over(MIDDLE, end[2])))
		var a: Array = ends[0]
		var b: Array = ends[1]
		if a.is_empty() or b.is_empty() or (a[1] >= 0 and b[1] >= 0 and a[0] == b[0]):
			continue
		var corners: Array[Vector3] = []
		for p: Vector3 in l.path.slice(1, -1):
			corners.append(over(MIDDLE, p))
		var image := Lines.between(l.kind, a, b, corners)
		ship.add_line(image)
		if not image.is_empty():
			laid.append([l, image])


## The free port across from a place, as the end of a line, or [].
static func _other_end(ship: Ship, part: Part, kind: String, at: Vector3) -> Array:
	if part == null:
		return []
	var there := over(MIDDLE, at)
	var best := []
	var least := NEAR_PORT
	for i in Parts.PORTS.get(part.type, []).size():
		var d := there.distance_to(Lines.port(part, i)[0])
		if d < least and Parts.takes(part.type, i, kind):
			least = d
			best = [part, i]
	return best if not best.is_empty() and ship.port_free(part, best[1]) else []


## A place on a line across from another, as the end of a branch, or [].
static func _other_spot(ship: Ship, host: Dictionary, kind: String, there: Vector3) -> Array:
	if host.is_empty():
		for l in ship.lines:
			if l.kind == kind and Lines.gap(l, there) < Lines.RADIUS[kind]:
				host = l
				break
	return [] if host.is_empty() else Lines.branch(host, there, there + Vector3.UP * 0.001)
