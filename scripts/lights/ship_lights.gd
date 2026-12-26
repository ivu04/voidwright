class_name ShipLights
extends RefCounted
## Puts lights on a finished ship, whatever its shape: red on the left, green on the right and
## white at the stern, as on an aircraft, a beacon on top, and lamps in every closed room. They
## go on beams that are bare, or on short masts that stand on those, and nothing is moved for them. Takes a second or so on a large
## ship, so this is for ships that are made ahead, see tests/bake_ships.gd.

const LAMPS := 36 # at most, inside
const SPREAD := 4.5 # metres that a lamp covers, around corners
const LEAST := 3.0 # cubic metres that a lamp has to add
const BAR := 1.2
const LONG_SHIP := 25.0 # metres; those get a second beacon below
const SEAT_ROOM := 4.0 # metres around a seat where lamps are dimmer, so that one can see out
const MAST := 0.4 # metres
const HEADROOM := 1.3 # metres that a lamp should have in front of it
const DOOR_ROOM := 0.4 # metres around a hinge that stay free
const DOOR_STEP := 4.0 # degrees

var ship: Ship
var _areas := []
var _hinges := []
var _doors := {} # the parts of all doors
var _swept := [] # where those are while the doors open: [part, its place, its box]
var _taken := [] # places that already have a light
var _middle := Vector3.ZERO
var _size := Vector3.ZERO


## `tone` is the colour of the lamps inside, see ShipLight.COLORS. Returns how many lights
## there are now: {"sides", "stern", "beacons", "inside", "dark"}, where dark is the number of
## cubic metres of rooms that no lamp reaches.
static func fit(ship: Ship, tone := 0, bright := 0.5) -> Dictionary:
	var f := ShipLights.new()
	f.ship = ship
	return f._run(tone, bright)


func _run(tone: int, bright: float) -> Dictionary:
	var area := AABB()
	for i in ship.parts.size():
		var part := ship.parts[i]
		var box := part.xform * part.bounds
		_areas.append(box.grow(0.02))
		area = box if i == 0 else area.merge(box)
		if part.type in Hinge.HALVES or part.type in Hinge.HALVES.values():
			_hinges.append(part.xform.origin)
	_find_doors()
	_middle = area.get_center()
	_size = area.size
	var out := {"sides": 0, "stern": 0, "beacons": 0, "inside": 0, "dark": 0.0}
	var bare := _bare_spots()
	var sides := _pair(bare)
	for i in 2:
		if not sides[i].is_empty():
			_put("light_round", sides[i], {"color": [ShipLight.RED, ShipLight.GREEN][i], "bright": 0.8})
			out.sides += 1
	var stern := _best(bare, Vector3.BACK)
	if not stern.is_empty():
		_put("light_round", stern, {"color": 1, "bright": 0.6})
		out.stern += 1
	for way: Vector3 in [Vector3.UP, Vector3.DOWN] if _size.z > LONG_SHIP else [Vector3.UP]:
		var spot := _best(bare, way)
		if not spot.is_empty():
			_put("beacon", spot, {})
			out.beacons += 1
	_light_rooms(bare, tone, bright, out)
	ship.refresh()
	return out


# --- Where a light could go ---------------------------------------------------------------------------

## Places on the four long sides of all beams: {"beam", "at" (on the surface), "out", "along",
## "room" (metres of beam around it)}.
func _bare_spots() -> Array:
	var out := []
	for beam in ship.parts:
		if beam.type != "beam" or not beam.whole or _doors.has(beam):
			continue
		var long := beam.size.z
		var count := maxi(roundi((long - 0.4) / 0.6), 1)
		for i in count:
			var z := ((i + 0.5) / count - 0.5) * (long - 0.3)
			for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN]:
				out.append({"beam": beam, "at": beam.xform * (side * 0.1 + Vector3(0, 0, z)), "out": (beam.xform.basis * side).normalized(),
					"along": beam.xform.basis.z.normalized(), "room": (long / 2.0 - absf(z)) * 2.0})
	return out


## Places on short masts, for a light that is to face a way that no bare beam does. A mast is a
## beam that stands on another; nothing holds on the plates of the hull.
func _mast_spots(spots: Array, way: Vector3) -> Array:
	var out := []
	for spot: Dictionary in spots:
		var facing: Vector3 = way - spot.out * way.dot(spot.out)
		if facing.length() < 0.9 or spot.room < 0.3:
			continue
		facing = facing.normalized()
		var mast := Transform3D(Basis(facing.cross(spot.out), facing, spot.out).orthonormalized(), spot.at + spot.out * MAST / 2.0)
		out.append({"beam": spot.beam, "mast": mast, "at": mast * Vector3(0, 0.1, MAST / 2.0 - 0.12), "out": facing, "along": spot.out, "room": 0.3})
	return out


## The turn of a hard point there: it looks out, and its X runs along the beam.
static func _frame(spot: Dictionary) -> Transform3D:
	var z: Vector3 = -spot.out
	var x: Vector3 = spot.along
	return Transform3D(Basis(x, z.cross(x), z).orthonormalized(), spot.at + spot.out * 0.015)


## Whether nothing is in the way of a light of this size.
func _free(spot: Dictionary, long: float, wide: float, high: float) -> bool:
	if spot.room < long + 0.05:
		return false
	for other: Vector3 in _taken:
		if other.distance_to(spot.at) < long / 2.0 + 0.8:
			return false
	for hinge: Vector3 in _hinges:
		if hinge.distance_to(spot.at) < DOOR_ROOM:
			return false
	var frame := _frame(spot)
	var box := frame * AABB(Vector3(-long / 2.0, -wide / 2.0, -high), Vector3(long, wide, high))
	var near: Array[Part] = []
	for i in ship.parts.size():
		if ship.parts[i] != spot.beam and _areas[i].intersects(box):
			near.append(ship.parts[i])
	var across := maxi(ceili(long / 0.1), 2)
	for i in across + 1:
		for y: float in [-0.5, 0.0, 0.5]:
			for z: float in [0.1, 0.5, 1.0]:
				var p := frame * Vector3((float(i) / across - 0.5) * long, y * wide, 0.015 - z * high)
				for part in near:
					if part.distance_to(p) < 0.004:
						return false
	for l in ship.lines:
		for i in l.path.size() - 1:
			var ends := Geometry3D.get_closest_points_between_segments(frame * Vector3(-long / 2.0, 0, -high / 2.0), frame * Vector3(long / 2.0, 0, -high / 2.0), l.path[i], l.path[i + 1])
			if ends[0].distance_to(ends[1]) < wide / 2.0 + 0.04:
				return false
	return true


## Metres to what a light there would shine on, floors included.
func _ahead(spot: Dictionary) -> float:
	var out := INF
	for i in ship.parts.size():
		var part := ship.parts[i]
		if part != spot.beam and _areas[i].intersects_segment(spot.at, spot.at + spot.out * HEADROOM):
			var hit := part.raycast(spot.at + spot.out * 0.05, spot.out)
			if not hit.is_empty():
				out = minf(out, hit.t)
	return out


## Whether there are walls or windows almost all around, and not only a few beams and engines.
func _enclosed(at: Vector3) -> bool:
	var gaps := 0
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				if (x != 0 or y != 0 or z != 0) and _open_to(at, (Vector3(x, y, z) + Vector3(0.05, 0.03, 0.04)).normalized(), Parts.HULL):
					gaps += 1
	return gaps <= 5


## Whether nothing of the ship is in that direction, or nothing of these types.
func _open_to(at: Vector3, way: Vector3, types := []) -> bool:
	for part in ship.parts:
		if (types.is_empty() or part.type in types) and not part.raycast(at, way).is_empty():
			return false
	return true


## All places for a light that is to be seen from one side, the best first: [score, place].
func _rated(spots: Array, way: Vector3) -> Array:
	var out := []
	for spot: Dictionary in spots + _mast_spots(spots, way):
		var facing: float = spot.out.dot(way)
		if facing < (0.35 if way.x != 0.0 else -0.1):
			continue
		var from: Vector3 = spot.at - _middle
		var score := from.dot(way) + facing * 2.0 - (1.2 if spot.has("mast") else 0.0)
		if way.y != 0.0: # close to the middle
			score -= (absf(from.x) + absf(from.z) * 0.3) * 0.35
		elif way.z != 0.0:
			score -= absf(from.x) * 0.5
		else: # not at the very bottom or the ends
			score -= absf(from.y) * 0.1 + absf(from.z) * 0.03
		out.append([score, spot])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	return out


func _seen_from(spot: Dictionary, way: Vector3) -> bool:
	var eye: Vector3 = spot.at + spot.out * 0.15
	return _free(spot, 0.2, 0.2, 0.26) and _open_to(eye, spot.out) and _open_to(eye, way) \
		and _open_to(eye, (way + spot.out * 0.6 + Vector3(0.03, 0.05, 0.04)).normalized()) and _clear("beacon" if way.y != 0.0 else "light_round", spot)


func _best(spots: Array, way: Vector3) -> Dictionary:
	for r: Array in _rated(spots, way):
		if _seen_from(r[1], way):
			return r[1]
	return {}


## The places for red and green: opposite each other if there are such places.
func _pair(spots: Array) -> Array:
	var right := _rated(spots, Vector3.RIGHT)
	for l: Array in _rated(spots, Vector3.LEFT):
		var there: Vector3 = l[1].at * Vector3(-1, 1, 1)
		var facing: Vector3 = l[1].out * Vector3(-1, 1, 1)
		for r: Array in right:
			if there.distance_to(r[1].at) < 0.1 and facing.dot(r[1].out) > 0.95:
				if _seen_from(l[1], Vector3.LEFT) and _seen_from(r[1], Vector3.RIGHT):
					return [l[1], r[1]]
				break
	return [_best(spots, Vector3.LEFT), _best(spots, Vector3.RIGHT)]


## The hard point and the light that would go there, and the mast if there is one.
func _parts_for(type: String, spot: Dictionary) -> Array[Part]:
	var point := Part.create("point", _frame(spot))
	var out: Array[Part] = [point, Part.create(type, Parts.mounted(type, point.xform), Vector3(BAR, 0, 0) if type == "light_bar" else Vector3.ZERO)]
	if spot.has("mast"):
		out.append(Part.create("beam", spot.mast, Vector3(0.2, 0.2, MAST)))
	return out


func _clear(type: String, spot: Dictionary) -> bool:
	var made := _parts_for(type, spot)
	if not Overlap.clashes(made, ship).is_empty():
		return false
	for part in made:
		var box := part.xform * part.bounds
		if part.type in ["point", "beam"]: # touches no other beam, that would be a seam nobody welded
			for i in ship.parts.size():
				if ship.parts[i] != spot.beam and Weld.is_beam(ship.parts[i]) and _areas[i].intersects(box) and not Weld.main_seams(ship.parts[i], part).is_empty():
					return false
		for door: Array in _swept:
			if box.intersects(door[2]) and Overlap.between_parts(part, part.xform, door[0], door[1])[0] > 0.0:
				return false
	return true


func _find_doors() -> void:
	for h in ship.hinges.all:
		if h.leader != h:
			continue
		h._look_around()
		if h.locked:
			continue
		for part in h.side:
			_doors[part] = true
		var to := minf(h.a.setup.open, Parts.stat(h.a.type, "most"))
		for i in int(to / DOOR_STEP) + 1:
			var by := h.turn(minf((i + 1) * DOOR_STEP, to) - h.angle)
			for part in h.side:
				var at := by * part.xform
				_swept.append([part, at, (at * part.bounds).grow(0.02)])


func _put(type: String, spot: Dictionary, settings: Dictionary) -> Part:
	var made := _parts_for(type, spot)
	var point := made[0]
	var light := made[1]
	var foot: Part = spot.beam
	if spot.has("mast"):
		var mast := made[2]
		mast.coat = foot.coat.duplicate(true)
		ship.add_part(mast, false)
		_weld(foot, mast)
		foot = mast
	ship.add_part(point, false)
	_weld(foot, point)
	light.setup.merge(settings, true)
	ship.add_part(light, false)
	for part in made:
		_areas.append((part.xform * part.bounds).grow(0.02))
	_taken.append(spot.at)
	return light


func _weld(beam: Part, held: Part) -> void:
	for seam: Array in Weld.main_seams(beam, held):
		ship.welds.append(Weld.make(beam, held, seam[0], seam[1]))


# --- Rooms --------------------------------------------------------------------------------------------------

func _light_rooms(spots: Array, tone: int, bright: float, out: Dictionary) -> void:
	var job := RoomLight.new(ship).find_now()
	if job.is_empty() or job.indoors == 0:
		return
	var n: Vector3i = job.count
	var cell: float = job.cell
	var volume := cell * cell * cell
	var stride: Array[int] = [1, n.x, n.x * n.y]
	var dark := {} # cells that still need light
	for i in job.level.size():
		if job.shut[i] >= RoomLight.SHUT:
			dark[i] = true
	# Gaps that nobody fits into do not count.
	var seen := {}
	for start: int in dark.keys():
		if seen.has(start):
			continue
		var group := _flood(start, 100000, job, stride, dark, seen)
		if group.size() * volume < LEAST:
			for i in group:
				dark.erase(i)
	_hang_lamps(spots, dark, job, tone, bright, out)
	out.dark = dark.size() * volume


func _hang_lamps(spots: Array, dark: Dictionary, job: Dictionary, tone: int, bright: float, out: Dictionary) -> void:
	var n: Vector3i = job.count
	var cell: float = job.cell
	var volume := cell * cell * cell
	var stride: Array[int] = [1, n.x, n.x * n.y]
	var reaches := []
	for spot: Dictionary in spots:
		var down: float = -spot.out.y
		if down < -0.2:
			continue # nobody wants a lamp in the floor
		var c := Vector3i(((spot.at + spot.out * 0.3 - job.from) / cell).floor())
		if c.clamp(Vector3i.ZERO, n - Vector3i.ONE) != c or not dark.has(c.x + c.y * stride[1] + c.z * stride[2]):
			continue
		reaches.append([spot, _flood(c.x + c.y * stride[1] + c.z * stride[2], int(SPREAD / cell), job, stride, dark, {}), (1.0 if down > 0.6 else 0.55) * (1.0 if _ahead(spot) > HEADROOM else 0.1), 0])
	var rate := func(r: Array) -> float:
		var fresh := 0
		for i: int in r[1]:
			if dark.has(i):
				fresh += 1
		r[3] = fresh
		var side := absf(r[0].at.x - _middle.x) * 0.02 # over the middle of the room if it can be
		return fresh * r[2] * (1.0 - side)
	for r: Array in reaches:
		r.append(rate.call(r))
	while out.inside < LAMPS:
		# What a lamp adds only ever gets less, so most of them need not be counted again.
		var best: Array = []
		reaches.sort_custom(func(a: Array, b: Array) -> bool: return a[4] > b[4])
		for r: Array in reaches:
			if not best.is_empty() and r[4] <= best[4]:
				break
			r[4] = rate.call(r)
			if r[3] * volume >= LEAST and (best.is_empty() or r[4] > best[4]):
				best = r
		if best.is_empty():
			break
		reaches.erase(best)
		var spot: Dictionary = best[0]
		if not _enclosed(spot.at + spot.out * 0.3):
			continue
		var ceiling: bool = -spot.out.y > 0.6
		var type := ""
		if ceiling and _free(spot, BAR, 0.16, 0.12) and _clear("light_bar", spot):
			type = "light_bar"
		elif _free(spot, 0.2, 0.2, 0.16) and _clear("light_round" if ceiling else "light_square", spot):
			type = "light_round" if ceiling else "light_square"
		if type.is_empty():
			continue
		var by_seat := ship.parts.any(func(p: Part) -> bool: return p.type == "seat" and p.xform.origin.distance_to(spot.at) < SEAT_ROOM)
		_put(type, spot, {"color": tone, "bright": bright * (0.6 if by_seat else 1.0)})
		out.inside += 1
		for i: int in best[1]:
			dark.erase(i)


## The cells within so many steps of one, without going through walls.
static func _flood(start: int, steps: int, job: Dictionary, stride: Array[int], within: Dictionary, seen: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array([start])
	var open: PackedByteArray = job.open
	var edge := PackedInt32Array([start])
	seen[start] = true
	while steps > 0 and not edge.is_empty():
		steps -= 1
		var next := PackedInt32Array()
		for i in edge:
			for a in 3:
				var j := i + stride[a]
				if open[i * 3 + a] and within.has(j) and not seen.has(j):
					seen[j] = true
					next.append(j)
				j = i - stride[a]
				if j >= 0 and open[j * 3 + a] and within.has(j) and not seen.has(j):
					seen[j] = true
					next.append(j)
		out.append_array(next)
		edge = next
	return out
