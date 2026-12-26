class_name RoomLight
extends RefCounted
## How much light from space gets into each corner of a ship. In space everything gets a bit of
## light from all around; without this that also goes for a closed room.
##
## The ship is divided into cells. A cell that is shut in on at least five of its six sides is
## indoors. Light reaches it only through openings and windows, and gets weaker with every
## metre. Lamps light up the cells around them, so that the corners their rays do not reach are
## not black. All of this is worked out on a worker thread and shown in two ways: beams and
## plates read it from a 3D texture, see structure.gdshaderinc, and everything else in the ship
## goes by a few reflection probes that take the place of the light from space.

const CELL := 0.5 # metres
const MOST_CELLS := 160000 # larger ships get larger cells
const FADE := 1.7 # metres over which the light from an opening drops to a third
const DEEPEST := 9.0 # metres from an opening where the last of it is gone
const SHUT := 5 # sides
const FILL := 0.10 # how much of a lamp's light comes back from the walls
const NEAR := 160.0 # metres from the camera
const FAR := 220.0
const WAIT := 0.35 # seconds after a change
const SETTLE := 0.5 # seconds
const PROBES := 20 # for one ship
const LIMIT := 60 # for all ships together
const INDOORS := 1 << 10 # the render layer of beams and plates in a ship with this, which the probes leave alone
const SPACE_LIGHT := Color(0.7, 0.76, 0.88)
const SPACE_ENERGY := 0.16
const GROW := 0.14 # metres that plates reach past their edges, so that joints are tight

var ship: Ship
var ready := false
var grid := {} # what the last job found, see _work()
var _paints := {} # type -> ShaderMaterial of this ship
var _probes: Array[ReflectionProbe] = []
var _known := {} # part -> [its place, how many pieces, the cell walls it closes]
var _task := -1
var _job := {}
var _revision := -1
var _lights_new := false
var _wait := 0.0
var _look := 0.0
var _settle := 0.0 # seconds until new probes are ready
var _close := false

static var _used := 0


func _init(of: Ship) -> void:
	ship = of


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
		_used -= _probes.size()


func lights_changed() -> void:
	_lights_new = true


func step(delta: float) -> void:
	if _settle > 0.0:
		_settle -= delta
		if _settle <= 0.0:
			for probe in _probes:
				probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_look -= delta
	if _look <= 0.0:
		_look = 0.5
		var camera := ship.get_viewport().get_camera_3d() if ship.is_inside_tree() else null
		var gap := camera.global_position.distance_to(ship.global_position) if camera else INF
		_close = gap < (FAR if _close else NEAR)
		if not _close and ready and _task < 0:
			_forget()
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show(_job)
		_job = {}
	if not _close:
		return
	if not ship.hinges.moving.is_empty():
		_revision = -1 # a door
	if ready and _revision == ship._revision and not _lights_new:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = WAIT
	_revision = ship._revision
	_lights_new = false
	_job = prepare()
	if _job.is_empty():
		_forget()
		ready = true
		return
	_task = WorkerThreadPool.add_task(_work.bind(_job), true) # ahead of the long strength checks: a ship that goes away waits for this


## Works everything out at once, for tests and for the code that puts lights into ships.
func find_now() -> Dictionary:
	var job := prepare()
	if not job.is_empty():
		_work(job)
	return job


# --- The job ------------------------------------------------------------------------------------

## Takes down what the worker needs to know. It must not touch the ship itself.
func prepare() -> Dictionary:
	var walls := []
	var area := AABB()
	var hull := 0
	for part in ship.parts:
		if not Parts.is_structure(part.type) or part.type in ["grate", "rock"] or part.empty():
			continue
		hull += 1 if part.type in Parts.HULL else 0
		var box := part.xform * part.bounds
		area = box if walls.is_empty() else area.merge(box)
		walls.append([part, part.type, part.xform, part.size, [] if part.whole and part.type != "corner" and part.type != "angled" else part.pieces().duplicate()])
	if hull < 5:
		return {}
	var lamps := []
	for light in ship.lights.all:
		var c: Color = ShipLight.COLORS[light.setup.color]
		if not ship.lights.is_lit(light) or light.setup.mode != "steady":
			c = Color.BLACK
		var places := ShipLight.spots(light)
		for at in places:
			lamps.append([light.xform * at, Vector3(c.r, c.g, c.b) * ShipLight.strength(light) / places.size(), ShipLight.TYPES[light.type].reach * 0.8, light])
	var cell := CELL
	area = area.grow(0.01)
	while true:
		var n := (area.size / cell).ceil() + Vector3.ONE * 2.0
		if n.x * n.y * n.z <= MOST_CELLS:
			break
		cell *= 1.15
	var count := Vector3i((area.size / cell).ceil()) + Vector3i.ONE * 2
	var middle := area.get_center()
	var things := PackedVector3Array() # seats most of all, because you look out from there
	for part in ship.parts:
		if not Parts.is_structure(part.type):
			things.append(part.xform.origin)
			if part.type == "seat":
				things.append_array([part.xform * Vector3(0, 0.8, 0), part.xform * Vector3(0, 1.0, 0.6)])
	return {"walls": walls, "lamps": lamps, "things": things, "cell": cell, "count": count, "from": middle - Vector3(count) * cell / 2.0, "known": _known}


## Fills in "open" (three bytes for each cell: whether it is open towards +X, +Y and +Z),
## "shut" (sides that are blocked), "level" (light from space, 0..1), "glow" (from lamps) and
## "boxes" for the probes.
static func _work(job: Dictionary) -> void:
	var n: Vector3i = job.count
	var cell: float = job.cell
	var from: Vector3 = job.from
	var total := n.x * n.y * n.z
	var stride: Array[int] = [1, n.x, n.x * n.y]
	var open := PackedByteArray()
	open.resize(total * 3)
	open.fill(1)
	var before: Dictionary = job.known
	var known := {}
	for w: Array in job.walls:
		var key := [w[2], w[3], w[4].size(), cell, from, n]
		var old: Array = before.get(w[0], [])
		var closes: PackedInt32Array
		if not old.is_empty() and old[0] == key and w[4].is_empty():
			closes = old[1]
		else:
			closes = _closed_by(w, n, cell, from)
		known[w[0]] = [key, closes]
		if w[1] != "glass":
			for i in closes:
				open[i] = 0
	job.known = known
	# Along every line of cells, everything between the first and the last wall is blocked.
	var shut := PackedByteArray()
	shut.resize(total)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var along := n[axis]
		var step := stride[axis]
		for i in n[u]:
			for k in n[v]:
				var start := i * stride[u] + k * stride[v]
				var first := -1
				var last := -1
				var c := start * 3 + axis
				for a in along - 1:
					if open[c] == 0:
						if first < 0:
							first = a
						last = a
					c += step * 3
				if first < 0:
					continue
				for a in range(first + 1, along):
					shut[start + a * step] += 1
				for a in last + 1:
					shut[start + a * step] += 1
	# Light from outside, step by step into the ship.
	var level := PackedFloat32Array()
	level.resize(total)
	var way := PackedByteArray() # steps from an opening
	way.resize(total)
	way.fill(255)
	var edge := PackedInt32Array()
	for i in total:
		if shut[i] < SHUT:
			way[i] = 0
			level[i] = 1.0
			edge.append(i)
	var indoors := total - edge.size()
	var most := int(DEEPEST / cell)
	var d := 0
	while d < most and not edge.is_empty():
		d += 1
		var much := maxf(exp(-(d - 0.5) * cell / FADE) - 0.006, 0.0)
		var next := PackedInt32Array()
		for i in edge:
			for a in 3:
				var s := stride[a]
				var j := i + s
				if j < total and open[i * 3 + a] and way[j] == 255:
					way[j] = d
					level[j] = much
					next.append(j)
				j = i - s
				if j >= 0 and open[j * 3 + a] and way[j] == 255:
					way[j] = d
					level[j] = much
					next.append(j)
		edge = next
	# Lamps.
	var glow := PackedVector3Array()
	glow.resize(total)
	var inside := {} # light -> a cell of the room it is in
	for lamp: Array in job.lamps:
		var i := _cell_of(lamp[0], job, shut)
		if i < 0:
			continue
		inside[lamp[3]] = i
		if lamp[1] == Vector3.ZERO:
			continue
		var seen := {i: true}
		var here := PackedInt32Array([i])
		var far := 0
		var reach := int(lamp[2] / cell)
		while far <= reach and not here.is_empty():
			var metres := far * cell
			var part: Vector3 = lamp[1] * FILL * (1.0 - float(far) / (reach + 1)) / (1.0 + metres * metres / 6.0)
			var next := PackedInt32Array()
			for c in here:
				glow[c] += part
				for a in 3:
					var s := stride[a]
					var j := c + s
					if open[c * 3 + a] and not seen.has(j) and shut[j] >= SHUT:
						seen[j] = true
						next.append(j)
					j = c - s
					if j >= 0 and open[j * 3 + a] and not seen.has(j) and shut[j] >= SHUT:
						seen[j] = true
						next.append(j)
			here = next
			far += 1
	job.merge({"open": open, "shut": shut, "level": level, "glow": glow, "indoors": indoors})
	job["rooms"] = _rooms(job)
	for light: Part in inside:
		inside[light] = job.rooms[inside[light]]
	job["inside"] = inside
	job["boxes"] = _boxes(job)
	job["images"] = _images(job)


## Which room each cell is in: 0 for outside, and the same number for all cells that one can
## get to without a wall or a window in the way.
static func _rooms(job: Dictionary) -> PackedInt32Array:
	var n: Vector3i = job.count
	var stride: Array[int] = [1, n.x, n.x * n.y]
	var open: PackedByteArray = job.open
	var shut: PackedByteArray = job.shut
	var out := PackedInt32Array()
	out.resize(shut.size())
	var count := 0
	for start in out.size():
		if shut[start] < SHUT or out[start] > 0:
			continue
		count += 1
		out[start] = count
		var edge := PackedInt32Array([start])
		while not edge.is_empty():
			var next := PackedInt32Array()
			for i in edge:
				for a in 3:
					var j := i + stride[a]
					if open[i * 3 + a] and shut[j] >= SHUT and out[j] == 0:
						out[j] = count
						next.append(j)
					j = i - stride[a]
					if j >= 0 and open[j * 3 + a] and shut[j] >= SHUT and out[j] == 0:
						out[j] = count
						next.append(j)
			edge = next
	return out


## The number of the room that a light is in, 0 if that is outside.
func room_with(light: Part) -> int:
	return grid.inside.get(light, 0) if not grid.is_empty() else 0


## The number of the room at a place in the ship, 0 if that is outside.
func room_of(at: Vector3) -> int:
	if grid.is_empty():
		return 0
	var n: Vector3i = grid.count
	var c := Vector3i(((at - grid.from) / grid.cell).floor())
	return grid.rooms[c.x + c.y * n.x + c.z * n.x * n.y] if c.clamp(Vector3i.ZERO, n - Vector3i.ONE) == c else 0


## The indoor cell that a lamp shines into, or -1. A lamp on a wall may be in a cell whose
## middle is behind that wall, so this takes the nearest one that it can see.
static func _cell_of(at: Vector3, job: Dictionary, shut: PackedByteArray) -> int:
	var n: Vector3i = job.count
	var here := Vector3i(((at - job.from) / job.cell).floor())
	var found := []
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var c := here + Vector3i(x, y, z)
				if c.clamp(Vector3i.ZERO, n - Vector3i.ONE) != c:
					continue
				var i := c.x + c.y * n.x + c.z * n.x * n.y
				if shut[i] >= SHUT:
					var middle: Vector3 = job.from + (Vector3(c) + Vector3.ONE * 0.5) * job.cell
					found.append([middle.distance_to(at), i, middle])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for f: Array in found:
		if not job.walls.any(func(w: Array) -> bool:
				if w[1] in Structure.BEAMS or w[2].origin.distance_to(at) > w[3].length():
					return false
				var back: Transform3D = w[2].affine_inverse()
				return AABB(-w[3] / 2.0, w[3]).intersects_segment(back * at, back * (f[2] as Vector3)) != null):
			return f[1]
	return -1


## The walls between cells that a plate or a beam closes, as index * 3 + axis.
static func _closed_by(w: Array, n: Vector3i, cell: float, from: Vector3) -> PackedInt32Array:
	var out := PackedInt32Array()
	var type: String = w[1]
	var xform: Transform3D = w[2]
	var size: Vector3 = w[3]
	var pieces: Array = w[4]
	var back := xform.affine_inverse()
	var thin := size.min_axis_index()
	var half := size / 2.0
	if type in Structure.BEAMS:
		half += Vector3.ONE * 0.02
	else:
		for a in 3:
			half[a] += 0.005 if a == thin else GROW
	var box := xform * AABB(-half, half * 2.0)
	var low := Vector3i(((box.position - from) / cell - Vector3.ONE * 0.5).floor()).clamp(Vector3i.ZERO, n - Vector3i.ONE)
	var high := Vector3i(((box.end - from) / cell - Vector3.ONE * 0.5).floor()).clamp(Vector3i.ZERO, n - Vector3i.ONE)
	var slant := Vector3(size.z, 0, -size.x).normalized()
	var stride: Array[int] = [1, n.x, n.x * n.y]
	for axis in 3:
		var run := Vector3.ZERO
		run[axis] = cell
		run = back.basis * run
		if not type in Structure.BEAMS and pieces.is_empty() and absf(run[thin]) < cell * 0.03:
			continue # it lies along the plate
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					if Vector3i(x, y, z)[axis] >= n[axis] - 1:
						continue
					var p := back * (from + (Vector3(x, y, z) + Vector3.ONE * 0.5) * cell)
					var hit := false
					if pieces.is_empty():
						var t0 := 0.0
						var t1 := 1.0
						for a in 3:
							var r := run[a]
							if absf(r) < 0.00001:
								if absf(p[a]) > half[a]:
									t1 = -1.0
									break
								continue
							var a0 := (-half[a] - p[a]) / r
							var a1 := (half[a] - p[a]) / r
							t0 = maxf(t0, minf(a0, a1))
							t1 = minf(t1, maxf(a0, a1))
						hit = t0 <= t1
						if hit and type == "triangle":
							hit = slant.dot(p + run * (t0 + t1) / 2.0) < GROW
					else:
						for s: Convex in pieces:
							var h := s.raycast(p, run.normalized())
							if not h.is_empty() and h.t <= cell or s.distance_to(p) <= 0.0:
								hit = true
								break
					if hit:
						out.append((x + y * stride[1] + z * stride[2]) * 3 + axis)
	return out


## Boxes that fill the rooms, those that matter most first: [AABB in the ship, light from
## space, glow]. They may overlap. What matters is what stands in a box, then its size.
static func _boxes(job: Dictionary) -> Array:
	var n: Vector3i = job.count
	var cell: float = job.cell
	var level: PackedFloat32Array = job.level
	var glow: PackedVector3Array = job.glow
	var shut: PackedByteArray = job.shut
	var open: PackedByteArray = job.open
	var stride := Vector3i(1, n.x, n.x * n.y)
	var longest := maxi(int(5.0 / cell), 2)
	var kind := PackedByteArray() # 0 for outside, the others by how dark it is
	kind.resize(n.x * n.y * n.z)
	for i in kind.size():
		if shut[i] >= SHUT and level[i] < 0.8:
			kind[i] = 1 if level[i] < 0.08 else 2 if level[i] < 0.35 else 3
	var devices := {} # cell -> how many
	for at: Vector3 in job.things:
		var c := Vector3i(((at - job.from) / cell).floor())
		if c.clamp(Vector3i.ZERO, n - Vector3i.ONE) == c:
			var i := c.x + c.y * stride.y + c.z * stride.z
			devices[i] = devices.get(i, 0) + 1
	# Whether the layer of cells on one side of a box belongs to the same room.
	var fits := func(low: Vector3i, high: Vector3i, k: int, axis: int, up: bool) -> bool:
		if up:
			low[axis] = high[axis] + 1
		else:
			low[axis] -= 1
		high[axis] = low[axis]
		if low[axis] < 0 or low[axis] >= n[axis]:
			return false
		var towards := stride[axis] if up else 0 # the wall is kept with the lower of two cells
		for z in range(low.z, high.z + 1):
			for y in range(low.y, high.y + 1):
				var i := low.x + y * stride.y + z * stride.z
				for x in high.x - low.x + 1:
					if kind[i] != k or open[(i - towards) * 3 + axis] == 0:
						return false
					i += 1
		return true
	var done := PackedByteArray()
	done.resize(kind.size())
	var found := []
	var seeds := devices.keys() + Array(range(kind.size()))
	for seed: int in seeds:
		var k := kind[seed]
		if k == 0 or done[seed]:
			continue
		var low := Vector3i(seed % n.x, (seed / stride.y) % n.y, seed / stride.z)
		var high := low
		var grows := true
		while grows: # one layer at a time on every side, so that it stays compact
			grows = false
			for axis in 3:
				for up: bool in [true, false]:
					if high[axis] - low[axis] + 1 < longest and fits.call(low, high, k, axis, up):
						if up:
							high[axis] += 1
						else:
							low[axis] -= 1
						grows = true
		var light := 0.0
		var lamp := Vector3.ZERO
		var fresh := 0
		var held := 0
		for z in range(low.z, high.z + 1):
			for y in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					var i := x + y * stride.y + z * stride.z
					light += level[i]
					lamp += glow[i]
					if not done[i]:
						done[i] = 1
						fresh += 1
						held += devices.get(i, 0)
		var size := high - low + Vector3i.ONE
		var count := size.x * size.y * size.z
		if count >= 4 or held > 0:
			found.append([AABB(job.from + Vector3(low) * cell, Vector3(size) * cell), light / count, lamp / count, fresh + held * 60])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[3] > b[3])
	return found.slice(0, PROBES)


static func _images(job: Dictionary) -> Array[Image]:
	var n: Vector3i = job.count
	var out: Array[Image] = []
	var i := 0
	for z in n.z:
		var data := PackedFloat32Array()
		data.resize(n.x * n.y * 4)
		var k := 0
		for c in n.x * n.y:
			var g: Vector3 = job.glow[i]
			data[k] = g.x
			data[k + 1] = g.y
			data[k + 2] = g.z
			data[k + 3] = job.level[i]
			k += 4
			i += 1
		var image := Image.create_from_data(n.x, n.y, false, Image.FORMAT_RGBAF, data.to_byte_array())
		image.convert(Image.FORMAT_RGBAH)
		out.append(image)
	return out


# --- Showing it -----------------------------------------------------------------------------------

func _show(job: Dictionary) -> void:
	_known = job.known
	ready = true
	if job.indoors == 0:
		_forget()
		ready = true
		return
	var n: Vector3i = job.count
	var map := ImageTexture3D.new()
	map.create(Image.FORMAT_RGBAH, n.x, n.y, n.z, false, job.images)
	grid = {"map": map, "from": job.from, "span": Vector3(n) * job.cell, "cell": job.cell, "count": n, "rooms": job.rooms, "inside": job.inside}
	for type: String in _paints:
		_set_map(_paints[type])
	for part in ship.parts:
		if part.node and not (part.node.has_meta("indoors") and part.node.get_meta("indoors") == part.xform): # most of them know all this already
			dress(part)
	_place_probes(job.boxes)


func _forget() -> void:
	ready = false
	grid = {}
	_revision = -1
	_place_probes([])
	for part in ship.parts:
		if part.node and Parts.is_structure(part.type) and part.node.has_meta("indoors"):
			part.node.remove_meta("indoors")
			part.node.material_override = null
			part.node.layers = 1


func _set_map(paint: ShaderMaterial) -> void:
	paint.set_shader_parameter("room_map", grid.map)
	paint.set_shader_parameter("room_from", grid.from)
	paint.set_shader_parameter("room_span", grid.span)
	paint.set_shader_parameter("room_step", grid.cell)


## Gives a beam or a plate the paint that knows about the rooms of this ship.
func dress(part: Part) -> void:
	if grid.is_empty() or part.node == null or part.ore or not Parts.is_structure(part.type):
		return
	if not _paints.has(part.type):
		_paints[part.type] = Parts.own_material(part.type)
		_set_map(_paints[part.type])
	var turn := part.xform.basis.get_rotation_quaternion()
	part.node.material_override = _paints[part.type]
	part.node.layers = INDOORS
	part.node.set_meta("indoors", part.xform)
	part.node.set_instance_shader_parameter("room_at", part.xform.origin)
	part.node.set_instance_shader_parameter("room_turn", Vector4(turn.x, turn.y, turn.z, turn.w))


## Everything that is not a beam or a plate: devices, people, tools, cables.
func _place_probes(boxes: Array) -> void:
	var want := mini(boxes.size(), maxi(LIMIT - (_used - _probes.size()), 0))
	while _probes.size() > want:
		_probes.pop_back().queue_free()
		_used -= 1
	while _probes.size() < want:
		var probe := ReflectionProbe.new()
		probe.interior = true
		probe.box_projection = false
		probe.enable_shadows = false
		probe.cull_mask = 0 # it shows nothing, all that counts is that space is gone
		probe.reflection_mask = 0xFFFFF & ~INDOORS
		probe.update_mode = ReflectionProbe.UPDATE_ALWAYS # until it is ready; once would take seconds for all
		_settle = SETTLE
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.blend_distance = 0.02
		ship.add_child(probe)
		_probes.append(probe)
		_used += 1
	for i in want:
		var area: AABB = boxes[i][0]
		var probe := _probes[i]
		probe.position = area.get_center()
		probe.size = area.size + Vector3.ONE * 0.6 # with the welds along the walls
		var light: Vector3 = Vector3(SPACE_LIGHT.r, SPACE_LIGHT.g, SPACE_LIGHT.b) * SPACE_ENERGY * (boxes[i][1] as float) + boxes[i][2]
		var most := maxf(light[light.max_axis_index()], 0.0001)
		probe.ambient_color = Color(light.x / most, light.y / most, light.z / most)
		probe.ambient_color_energy = most
		probe.intensity = 1.0
