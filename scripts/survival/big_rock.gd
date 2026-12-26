class_name BigRock
extends Fixed
## A big asteroid: Ceres, or one of the larger ones in its belt, see SHAPES. Its ground is a
## net of triangles over a sphere, in cells: 8000 of them for Ceres. Caves run under it.
## Most of it is only looked at and bumped into. A cell becomes a real piece of rock,
## a Part like any other, when somebody comes near or a beam touches it, and from the
## first cut on it is drawn and mined on its own. Below DEPTH it is too hard to dig.

## Made by survival/make_asteroid.py. `across`: cells along an edge of the icosahedron, a multiple of
## `patch`, which is how many of them are drawn together. `plateau`: the height at the top that the
## legs of a station are made for, `flat`: half the width and depth of what is under it.
const SHAPES := {
	"ceres": {"face": 720, "across": 20, "patch": 4, "plateau": 726.0, "flat": Vector2(68, 26), "low": 634.0, "span": 119.0, "ores": 0, "caves": 0, "dust": 1.0},
	"giant_1": {"face": 320, "across": 8, "patch": 4, "plateau": 187.0, "flat": Vector2(68, 26), "low": 141.0, "span": 135.0, "ores": 300, "caves": 4, "dust": 0.9},
	"giant_2": {"face": 320, "across": 8, "patch": 4, "plateau": 203.0, "flat": Vector2(68, 26), "low": 146.0, "span": 124.0, "ores": 300, "caves": 4, "dust": 0.6},
	"giant_3": {"face": 320, "across": 8, "patch": 4, "plateau": 210.0, "flat": Vector2(68, 26), "low": 138.0, "span": 156.0, "ores": 300, "caves": 4, "dust": 0.75},
	"rock": {"face": 256, "across": 4, "patch": 2, "plateau": 84.0, "flat": Vector2.ZERO, "low": 67.0, "span": 58.0, "ores": 75, "caves": 1, "dust": 0.8},
}
const FINE := 6 # triangles along an edge of a cell
const DEPTH := 22.0
const CORE := 6.0 # metres of hard rock that are solid below that
const KEEP := 160 # cells that nobody has cut and that are kept ready
const SPAN := 1664.0 # the box the voxel grid is laid out in
const GROUND_LAYER := RAY_LAYER << 1
## How common each of Ore.KINDS is: on Ceres, where all of it is in Deposits, and see Belt for the others.
const CERES_SHARE := [0.34, 0.14, 0.22, 0.0, 0.20, 0.10, 0.0, 0.0, 0.0, 0.0]
const DEEP := 30.0 # metres down to where the shafts of Ceres open into DeepCaves
const CAVE_STEP := 2.5 # metres between the places along a cave

static var _maps := {} # name -> [heights, cubemap of the ground, cubemap of its brightness]
static var _made := 0

var plateau := 0.0
var share: Array # of the ores
var _look: Dictionary # out of SHAPES
var _across := 0
var _face := 0 # pixels along each side of the height map
var _heights: PackedFloat32Array
var _low := 0.0

var _tips: Array[Vector3] = []
var _faces := [] # three corners of each side of the icosahedron, going round to the left seen from outside
var _to_side: Array[Basis] = [] # gives a direction as shares of those corners
var _points := PackedVector3Array() # the corners of the net on the ground, by _point_key
## Caves have a net twice as fine. Its corners are known by _fine_key.
var _hollow := {} # corner -> depth of the roof and of the floor of the cave there; the same twice at its edge
var _bends := [{}, {}] # corner -> which way the roof faces there, and the floor
var _holed := {} # cells with a cave under them
var caves := [] # each a list of [place on the ground, depth of the middle, half the height, half the width], from the way in
var deep: DeepCaves # the great caves of Ceres, or null
var _shafts := {} # cells that a way into those goes through
var _cells := {} # cell -> Array[Part]: what is there of it now
var _core := {} # cell -> Part, the hard rock below
var _cell_of := {} # Part -> cell
var _cut := {} # cell -> true once it was changed
var _order := [] # untouched cells that are ready, oldest first
var _near := {} # grid cell -> Array[Part], forgotten when anything changes
var _groups := [] # {"cells", "mesh", "shape", "ore"}
var _stale_groups := {}
var _checked := {} # Part -> whether it still hangs on to the ground


static func _load(shape_name: String) -> Array:
	if _maps.has(shape_name):
		return _maps[shape_name]
	var face: int = SHAPES[shape_name].face
	var raw := FileAccess.get_file_as_bytes("res://survival/%s.bin" % shape_name)
	var image := Image.create_from_data(face, face * 6, false, Image.FORMAT_RH, raw)
	image.convert(Image.FORMAT_RF)
	var images: Array[Image] = []
	for i in 6:
		var side: Image = (load("res://survival/%s_n_%d.png" % [shape_name, i]) as Texture2D).get_image()
		if side.is_compressed():
			side.decompress()
		side.clear_mipmaps()
		side.convert(Image.FORMAT_RGBA8)
		images.append(side)
	var ground := Cubemap.new()
	ground.create_from_images(images)
	var tones: Array[Image] = []
	var file := "res://survival/%s_tone.bin" % shape_name
	var bytes := FileAccess.get_file_as_bytes(file) if FileAccess.file_exists(file) else PackedByteArray()
	for i in 6:
		if bytes.is_empty():
			var plain := Image.create(4, 4, false, Image.FORMAT_L8)
			plain.fill(Color(0.42, 0.42, 0.42))
			tones.append(plain)
		else:
			tones.append(Image.create_from_data(face, face, false, Image.FORMAT_L8, bytes.slice(i * face * face, (i + 1) * face * face)))
	var tone := Cubemap.new()
	tone.create_from_images(tones)
	_maps[shape_name] = [image.get_data().to_float32_array(), ground, tone]
	return _maps[shape_name]


## Nothing of a shape is further from its centre than this.
static func top_of(shape_name: String) -> float:
	return SHAPES[shape_name].low + SHAPES[shape_name].span


## Metres from the centre to the ground, in a direction.
func height(way: Vector3) -> float:
	var a := way.abs()
	var face := 0
	var s := 0.0
	var t := 0.0
	if a.x >= a.y and a.x >= a.z:
		face = 0 if way.x > 0.0 else 1
		s = (-way.z if way.x > 0.0 else way.z) / a.x
		t = -way.y / a.x
	elif a.y >= a.z:
		face = 2 if way.y > 0.0 else 3
		s = way.x / a.y
		t = (way.z if way.y > 0.0 else -way.z) / a.y
	else:
		face = 4 if way.z > 0.0 else 5
		s = (way.x if way.z > 0.0 else -way.x) / a.z
		t = -way.y / a.z
	var x := clampf((s + 1.0) * 0.5 * _face - 0.5, 0.0, _face - 1.001)
	var y := clampf((t + 1.0) * 0.5 * _face - 0.5, 0.0, _face - 1.001)
	var i := (face * _face + int(y)) * _face + int(x)
	var fx := x - floorf(x)
	return _low + lerpf(lerpf(_heights[i], _heights[i + 1], fx), lerpf(_heights[i + _face], _heights[i + _face + 1], fx), y - floorf(y))


## Height of the ground above the middle of the asteroid, at this place on its level plane.
func ground_below(x: float, z: float) -> float:
	var y := plateau
	for i in 8:
		var h := height(Vector3(x, y, z).normalized())
		y = sqrt(maxf(h * h - x * x - z * z, 1.0))
	return y


func _init(shape_name := "ceres", seed_value := 5, ore_share := CERES_SHARE) -> void:
	super()
	_look = SHAPES[shape_name]
	_across = _look.across
	_face = _look.face
	plateau = _look.plateau
	share = ore_share
	_heights = _load(shape_name)[0]
	_low = _look.low
	mass = HEAVY * 100.0
	collision_layer = 1 # rays look for GROUND_LAYER
	var g := (1.0 + sqrt(5.0)) / 2.0
	for p: Vector3 in [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
			Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]:
		_tips.append(p.normalized())
	for i in 12:
		for j in range(i + 1, 12):
			for k in range(j + 1, 12):
				if maxf(_tips[i].distance_to(_tips[j]), maxf(_tips[j].distance_to(_tips[k]), _tips[i].distance_to(_tips[k]))) > 1.1:
					continue
				var out := (_tips[j] - _tips[i]).cross(_tips[k] - _tips[i]).dot(_tips[i]) > 0.0
				var side := [_tips[i], _tips[j], _tips[k]] if out else [_tips[i], _tips[k], _tips[j]]
				_faces.append(side)
				_to_side.append(Basis(side[0], side[1], side[2]).inverse())
	var sides := []
	sides.resize(20)
	_together(func(side: int) -> void: sides[side] = _ground(side), 20)
	for some: PackedVector3Array in sides:
		_points.append_array(some)
	var many := _across / (_look.patch as int)
	for i in 20 * many * many:
		_groups.append({"cells": PackedInt32Array(), "ore": Ore.new()})
	for side in 20:
		for u in _across:
			for v in _across - u:
				for tip in 2 if u + v < _across - 1 else 1:
					var cell := _cell(side, u, v, tip)
					_groups[_group_of(cell)].cells.append(cell)
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	if shape_name == "ceres":
		deep = DeepCaves.new()
		_dig_shafts()
	_dig_caves(dice)
	_plant_ore(dice, shape_name)
	_ready_cell(cell_at(Vector3.UP)) # a body without parts counts as gone


func _ready() -> void:
	if deep:
		add_child(deep)
		deep.show_with(_paint(Ore.nothing(), "ceres"))
	for group: Dictionary in _groups:
		var body: StaticBody3D = AnimatableBody3D.new() if freeze_mode == RigidBody3D.FREEZE_MODE_KINEMATIC else StaticBody3D.new()
		if body is AnimatableBody3D:
			body.sync_to_physics = false
		body.collision_layer = 1 | GROUND_LAYER
		var shape := CollisionShape3D.new()
		shape.shape = ConcavePolygonShape3D.new()
		body.add_child(shape)
		var mesh := MeshInstance3D.new()
		add_child(body)
		add_child(mesh)
		group["body"] = body
		group["mesh"] = mesh
		group["shape"] = shape
	_draw_groups(range(_groups.size()))


func bodies() -> Array[RID]:
	var out := super()
	if deep:
		out.append(deep.body.get_rid())
	for group: Dictionary in _groups:
		if group.has("body"):
			out.append(group.body.get_rid())
	return out


## Runs work(0) to work(count - 1) on all cores, and waits for them.
static func _together(work: Callable, count: int) -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, count, -1, true))


# --- The net ------------------------------------------------------------------------

func _point_key(side: int, i: int, j: int) -> int:
	var n := _across * FINE + 1
	return (side * n + i) * n + j


## All corners of the net on one side. i counts towards the second corner of the side, j towards the third.
func _ground(side: int) -> PackedVector3Array:
	var n := _across * FINE
	var out := PackedVector3Array()
	out.resize((n + 1) * (n + 1))
	var a: Vector3 = _faces[side][0]
	var b: Vector3 = _faces[side][1]
	var c: Vector3 = _faces[side][2]
	for i in n + 1:
		for j in n + 1 - i:
			var way := (a * float(n - i - j) + b * float(i) + c * float(j)).normalized()
			out[i * (n + 1) + j] = way * height(way)
	return out


var _last_side := 0 # where the last one was: most often the next is there too


## The cell in a direction, as [side, column, row, 0 or 1 for the ones that stand on their tip] in one number.
func cell_at(way: Vector3) -> int:
	var side := 0
	var best := -INF
	for k in 20:
		var i := (_last_side + k) % 20
		var share := _to_side[i] * way
		var least := minf(share.x, minf(share.y, share.z))
		if least > best:
			best = least
			side = i
			if least >= 0.0:
				break
	_last_side = side
	var s := _to_side[side] * way
	s = s.max(Vector3.ZERO)
	s /= s.x + s.y + s.z
	var x := s.y * _across
	var y := s.z * _across
	var u := clampi(int(x), 0, _across - 1)
	var v := clampi(int(y), 0, _across - 1 - u)
	var tip := 1 if (x - u) + (y - v) > 1.0 and u + v < _across - 1 else 0
	return _cell(side, u, v, tip)


func _cell(side: int, u: int, v: int, tip: int) -> int:
	return ((side * _across + u) * _across + v) * 2 + tip


## Each side of the icosahedron is drawn in smaller triangles of cells.
func _group_of(cell: int) -> int:
	var patch: int = _look.patch
	var many := _across / patch
	var v := (cell >> 1) % _across
	var u := (cell >> 1) / _across % _across
	var tip := 1 if u % patch + v % patch + (cell & 1) >= patch else 0
	u /= patch
	return (cell >> 1) / (_across * _across) * many * many + u * (2 * many - u) + v / patch * 2 + tip


## The triangles of ground in a cell, three corners of the net each.
func _triangles(cell: int) -> PackedInt32Array:
	var n := _across * FINE + 1 # one step of i
	var start := _point_key((cell >> 1) / (_across * _across), (cell >> 1) / _across % _across * FINE, (cell >> 1) % _across * FINE)
	var out := PackedInt32Array()
	for a in FINE:
		for b in FINE - a:
			if cell & 1 == 0:
				var k := start + a * n + b
				out.append_array([k, k + n, k + 1])
				if a + b < FINE - 1:
					out.append_array([k + n, k + n + 1, k + 1])
			else:
				var k := start + (FINE - a) * n + FINE - b
				out.append_array([k, k - n, k - 1])
				if a + b < FINE - 1:
					out.append_array([k - n, k - n - 1, k - 1])
	return out


## The three corners of a cell, on the ground.
func _corners(cell: int) -> Array[Vector3]:
	var side := (cell >> 1) / (_across * _across)
	var u := (cell >> 1) / _across % _across * FINE
	var v := (cell >> 1) % _across * FINE
	if cell & 1 == 0:
		return [_points[_point_key(side, u, v)], _points[_point_key(side, u + FINE, v)], _points[_point_key(side, u, v + FINE)]]
	return [_points[_point_key(side, u + FINE, v + FINE)], _points[_point_key(side, u, v + FINE)], _points[_point_key(side, u + FINE, v)]]


static func _below(p: Vector3, depth: float) -> Vector3:
	return p.normalized() * (p.length() - depth)


## A piece of rock under a triangle of ground, between two depths for each of its corners.
static func _block(ground: Array[Vector3], from: Vector3, to: Vector3) -> Convex:
	var top: Array[Vector3] = []
	var low: Array[Vector3] = []
	for i in 3:
		top.append(_below(ground[i], from[i]))
		low.append(_below(ground[i], to[i]))
	var out := Convex.new()
	var add := func(face: PackedVector3Array) -> void:
		var clean := PackedVector3Array()
		for i in face.size(): # it can be a wedge, or come to a point
			if not face[i].is_equal_approx(face[i - 1]):
				clean.append(face[i])
		if clean.size() < 3:
			return
		var n := (clean[1] - clean[0]).cross(clean[2] - clean[0]).normalized()
		out.faces.append(clean)
		out.planes.append(Plane(n, n.dot(clean[0])))
	add.call(PackedVector3Array(top))
	add.call(PackedVector3Array([low[0], low[2], low[1]]))
	for i in 3:
		var k := (i + 1) % 3
		# These lie in a plane through the centre, so blocks side by side leave no gap.
		add.call(PackedVector3Array([top[k], top[i], low[i], low[k]]))
	out._measure()
	return out


## The number of a corner of the net in the finer net. Halfway between two corners lies the mean of their numbers.
func _fine_key(key: int) -> int:
	var n := _across * FINE + 1
	var m := n * 2
	return (key / (n * n) * m + key / n % n * 2) * m + key % n * 2


## The place on the ground of a corner of the finer net.
func _fine_point(key: int) -> Vector3:
	var m := (_across * FINE + 1) * 2
	var side := key / (m * m)
	var i := key / m % m
	var j := key % m
	var a := _points[_point_key(side, (i + 1) / 2, j / 2)]
	var b := _points[_point_key(side, i / 2, (j + 1) / 2)]
	return (a + b) / 2.0


## The finer triangles that a triangle is made of, three corners each.
func _finer(a: int, b: int, c: int) -> PackedInt32Array:
	a = _fine_key(a)
	b = _fine_key(b)
	c = _fine_key(c)
	var ab := (a + b) / 2
	var bc := (b + c) / 2
	var ca := (c + a) / 2
	return PackedInt32Array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])


func _is_open(key: int) -> bool:
	var gap: Vector2 = _hollow.get(key, Vector2.ZERO)
	return gap.x != gap.y


## As _finer(), but nothing where there is no cave under the triangle.
func _opened(a: int, b: int, c: int) -> PackedInt32Array:
	var out := _finer(a, b, c)
	for k in [0, 1, 2, 4, 5, 8]:
		if _is_open(out[k]):
			return out
	return PackedInt32Array()


## The depths of the roof and the floor of the cave under one of the finer triangles. [] where the rock is whole.
func _gap(a: int, b: int, c: int) -> Array[Vector3]:
	if not (_is_open(a) or _is_open(b) or _is_open(c)):
		return []
	var x: Vector2 = _hollow[a]
	var y: Vector2 = _hollow[b]
	var z: Vector2 = _hollow[c]
	return [Vector3(x.x, y.x, z.x), Vector3(x.y, y.y, z.y)]


# --- Caves ----------------------------------------------------------------------------

## Tunnels that go down from an opening in the ground and widen into halls. Some come up again.
func _dig_caves(dice: RandomNumberGenerator) -> void:
	for i: int in _look.caves:
		var way := Vector3.ZERO
		var ahead := Vector3(dice.randfn(), dice.randfn(), dice.randfn())
		while way == Vector3.ZERO or way.y * plateau > 0.0 and Vector2(way.x, way.z).length() * plateau < minf(plateau * 0.7, 160.0): # not under the station
			way = Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
		_caves_path(dice, way, ahead, dice.randf_range(70.0, 130.0), i % 2 == 0)
	var cells := _cells_by_caves()
	for cell: int in cells:
		var nodes: Array = cells[cell]
		var ground := _triangles(cell)
		for t in range(0, ground.size(), 3):
			for key in _finer(ground[t], ground[t + 1], ground[t + 2]):
				if not _hollow.has(key):
					_hollow[key] = _hollow_at(_fine_point(key).normalized(), nodes)
	_line_caves(cells.keys())


## The holes that lead down through the ground of Ceres, like funnels.
func _dig_shafts() -> void:
	const REACH := 26.0
	for group: Dictionary in _groups:
		for cell: int in group.cells:
			var tips := _corners(cell)
			var middle := (tips[0] + tips[1] + tips[2]) / 3.0
			for shaft in deep.shafts:
				if middle.distance_to(shaft) < REACH + 28.0:
					_shafts[cell] = true
	for cell: int in _shafts:
		var ground := _triangles(cell)
		for t in range(0, ground.size(), 3):
			for key in _finer(ground[t], ground[t + 1], ground[t + 2]):
				var way := _fine_point(key).normalized()
				if not _hollow.has(key):
					_hollow[key] = Vector2.ZERO
				for shaft in deep.shafts:
					var off := (way * shaft.length()).distance_to(shaft)
					if off < REACH:
						off += sin(way.x * 210.0) * cos(way.z * 170.0) * 1.5
						_hollow[key] = Vector2(0.0, _funnel(off))
	_line_caves(_shafts.keys())


## How deep the ground is so far from the middle of a shaft.
static func _funnel(off: float) -> float:
	const SLOPE := [Vector2(12.5, DEEP), Vector2(15.0, 22.0), Vector2(18.5, 7.0), Vector2(23.0, 0.0)]
	if off <= SLOPE[0].x:
		return DEEP
	for i in SLOPE.size() - 1:
		if off < SLOPE[i + 1].x:
			return remap(off, SLOPE[i].x, SLOPE[i + 1].x, SLOPE[i].y, SLOPE[i + 1].y)
	return 0.0


## Works out which cells have a hollow under them, and which way its roof and its floor face.
func _line_caves(cells: Array) -> void:
	for cell: int in cells: # once all corners are known, also those that a cell shares with the next
		var ground := _triangles(cell)
		for t in range(0, ground.size(), 3):
			var finer := _opened(ground[t], ground[t + 1], ground[t + 2])
			for k in range(0, finer.size(), 3):
				_holed[cell] = true
				var gap := _gap(finer[k], finer[k + 1], finer[k + 2])
				if gap.is_empty():
					continue
				for layer in 2:
					var at: Array[Vector3] = []
					for i in 3:
						at.append(_below(_fine_point(finer[k + i]), gap[layer][i]))
					var n := (at[1] - at[0]).cross(at[2] - at[0]) * (1.0 if layer else -1.0)
					for i in 3:
						_bends[layer][finer[k + i]] = _bends[layer].get(finer[k + i], Vector3.ZERO) + n
	for some: Dictionary in _bends:
		for key: int in some:
			some[key] = (some[key] as Vector3).normalized()


## The roof and the floor of the caves in a direction. Twice the same depth where there is no cave.
static func _hollow_at(way: Vector3, nodes: Array) -> Vector2:
	var best := INF
	var deep := 0.0
	var roof := INF
	var ground := -INF
	for node: Array in nodes:
		var place: Vector3 = node[0]
		var off := (way * place.length()).distance_to(place)
		if off < best:
			best = off
			deep = node[1]
		if off < node[3]:
			var high: float = node[2] * sqrt(1.0 - pow(off / node[3], 2.0))
			roof = minf(roof, node[1] - high)
			ground = maxf(ground, node[1] + high)
	if ground < 0.4 or ground - roof < 0.6:
		return Vector2.ONE * maxf(deep, 0.0)
	return Vector2(roof if roof > 1.4 else 0.0, minf(ground, DEPTH - 3.0)) # a thin roof has fallen in


func _caves_path(dice: RandomNumberGenerator, way: Vector3, ahead: Vector3, long: float, out_again: bool) -> void:
	const HIGH := 3.4 # half of it, in a tunnel
	var path := []
	var deep := -HIGH
	var lowest := dice.randf_range(10.0, 12.5)
	var width := dice.randf_range(6.5, 8.0)
	var hall := dice.randf_range(28.0, 42.0) # how far in the next one is
	var gone := 0.0
	while gone < long:
		ahead = (ahead - way * ahead.dot(way)).normalized()
		var wide := width + dice.randf_range(-0.7, 0.7)
		var high := HIGH + dice.randf_range(-0.4, 0.4)
		if absf(gone - hall) < 7.0 and deep > 9.0:
			var share := sqrt(1.0 - pow((gone - hall) / 7.0, 2.0) * 0.8)
			wide += 6.5 * share
			high += 2.0 * share
		if gone > hall + 7.0:
			hall += dice.randf_range(30.0, 45.0)
		path.append([way * height(way), deep, high, wide])
		var left := long - gone
		if out_again and left < (deep + HIGH) / 0.36:
			deep -= CAVE_STEP * 0.36
		else:
			deep = minf(deep + CAVE_STEP * 0.36, lowest)
		if gone > 15.0:
			ahead = ahead.rotated(way, dice.randfn() * 0.14)
		way = (way + ahead * CAVE_STEP / plateau).normalized()
		gone += CAVE_STEP
	caves.append(path)


## The cells that a cave could reach -> the places of the caves near them.
func _cells_by_caves() -> Dictionary:
	const MORE := 26.0 # the size of a cell, and one step of the net beyond the walls
	var out := {}
	var balls := []
	for path: Array in caves:
		var ball := AABB(path[0][0], Vector3.ZERO)
		for node: Array in path:
			ball = ball.expand(node[0])
		balls.append(ball.grow(MORE + 16.0))
	for group: Dictionary in _groups:
		for cell: int in group.cells:
			var tips := _corners(cell)
			var middle := (tips[0] + tips[1] + tips[2]) / 3.0
			for i in caves.size():
				if not balls[i].has_point(middle):
					continue
				for node: Array in caves[i]:
					if middle.distance_to(node[0]) < node[3] + MORE:
						if not out.has(cell):
							out[cell] = []
						out[cell].append(node)
	return out


# --- Ore ------------------------------------------------------------------------------

## Veins at and below the ground and in the walls of the caves, never more in one group than the shader has room for.
func _plant_ore(dice: RandomNumberGenerator, shape_name: String) -> void:
	for i in _groups.size():
		_groups[i].ore._name = -1000 * (_made + 1) - i
	_made = (_made + 1) % 32 # a new world uses the names of an old one again
	for path: Array in caves:
		for i in range(6, path.size(), 5):
			var node: Array = path[i]
			var along: Vector3 = (path[i][0] - path[i - 1][0]).normalized()
			var aside: Vector3 = along.cross((node[0] as Vector3).normalized()) * (node[3] * 0.8 * (1.0 if dice.randf() < 0.5 else -1.0))
			_add_vein(_below(node[0] + aside, node[1] + dice.randf_range(-1.5, 2.5)), dice.randf_range(2.6, 4.6), dice.rand_weighted(share))
	for i: int in _look.ores:
		var way := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
		var size := dice.randf_range(2.6, 6.5)
		var kind := dice.rand_weighted(share)
		var deep := dice.randf_range(0.0, size * 1.1)
		if not _under_station(way):
			_add_vein(way * (height(way) - deep), size, kind)
	for g: Dictionary in _groups:
		g.ore.veins.resize(Ore.VEINS)
		g.ore.kinds.resize(Ore.VEINS)
		for i in Ore.VEINS: # an empty place in the list
			if g.ore.veins[i].w == 0.0:
				g.ore.veins[i] = Vector4(0, 0, 0, 0.001)
		g.ore._paint = _paint(g.ore, shape_name)


func _add_vein(at: Vector3, size: float, kind: int) -> void:
	var where := {}
	for reach: float in [size * 0.8, size * 1.6]:
		for cell in _cells_around(at, reach):
			where[_group_of(cell)] = true
	for k: int in where:
		if _groups[k].ore.veins.size() >= Ore.VEINS:
			return
	for k: int in where:
		_groups[k].ore.veins.append(Vector4(at.x, at.y, at.z, size))
		_groups[k].ore.kinds.append(kind)


## Which way is up at a place: straight away from the middle, but on the level ground
## and in the station on it, straight up.
func level_up(p: Vector3) -> Vector3:
	var way := p.normalized()
	if way.y < 0.6:
		return way
	var off := Vector2(maxf(absf(p.x) - _look.flat.x, 0.0), maxf(absf(p.z) - _look.flat.y - 6.0, 0.0)).length()
	return way.slerp(Vector3.UP, 1.0 - smoothstep(0.0, 40.0, off)).normalized() if way.y < 0.9999 else Vector3.UP


func _under_station(way: Vector3) -> bool:
	if way.y < 0.7:
		return false
	var p := way * (plateau / way.y)
	return absf(p.x) < _look.flat.x and absf(p.z) < _look.flat.y


func _paint(ore: Ore, shape_name: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://survival/big_rock.gdshader")
	m.set_shader_parameter("veins", ore.veins)
	m.set_shader_parameter("vein_kinds", ore.kinds)
	m.set_shader_parameter("rock_map", preload("res://survival/textures/rock.png"))
	m.set_shader_parameter("rock_bend", preload("res://survival/textures/rock_n.png"))
	m.set_shader_parameter("grain", Looks.GRAIN)
	m.set_shader_parameter("shape", _maps[shape_name][1])
	m.set_shader_parameter("tone", _maps[shape_name][2])
	m.set_shader_parameter("low", _look.low)
	m.set_shader_parameter("span", _look.span)
	m.set_shader_parameter("dusty", _look.dust)
	return m


# --- Cells ----------------------------------------------------------------------------

## Makes sure that a cell is there as real rock. Returns what there is of it.
func _ready_cell(cell: int) -> Array:
	if _cells.has(cell):
		return _cells[cell]
	var part := Part.new()
	part.type = "rock"
	part.size = Vector3.ONE * SPAN
	part.whole = false
	part.ore = _groups[_group_of(cell)].ore
	var hard := Part.new()
	hard.type = "station"
	hard.size = part.size
	var ground := _triangles(cell)
	var bottom := Vector3.ONE * DEPTH
	for i in range(0, ground.size(), 3):
		var three: Array[Vector3] = [_points[ground[i]], _points[ground[i + 1]], _points[ground[i + 2]]]
		var finer := _opened(ground[i], ground[i + 1], ground[i + 2]) if _holed.has(cell) else PackedInt32Array()
		if finer.is_empty():
			part.solids.append(_block(three, Vector3.ZERO, bottom))
		for k in range(0, finer.size(), 3):
			var small: Array[Vector3] = [_fine_point(finer[k]), _fine_point(finer[k + 1]), _fine_point(finer[k + 2])]
			var gap := _gap(finer[k], finer[k + 1], finer[k + 2])
			if gap.is_empty():
				part.solids.append(_block(small, Vector3.ZERO, bottom))
				if _shafts.has(cell):
					hard.solids.append(_block(small, bottom, bottom + Vector3.ONE * CORE))
				continue
			if gap[0] != Vector3.ZERO:
				part.solids.append(_block(small, Vector3.ZERO, gap[0]))
			if gap[1].x < DEPTH or gap[1].y < DEPTH or gap[1].z < DEPTH:
				part.solids.append(_block(small, gap[1].min(bottom), bottom))
			if gap[1].x < DEPTH + CORE or gap[1].y < DEPTH + CORE or gap[1].z < DEPTH + CORE:
				hard.solids.append(_block(small, gap[1].clamp(bottom, bottom + Vector3.ONE * CORE), bottom + Vector3.ONE * CORE))
		if finer.is_empty() or not _shafts.has(cell):
			hard.solids.append(_block(three, bottom, bottom + Vector3.ONE * CORE))
	var tips := _corners(cell)
	for i in 3: # the rock goes on in the cells next to it
		var out := tips[(i + 1) % 3].cross(tips[i]).normalized()
		part.sides.append(Plane(out, 0.0))
	part.measure()
	hard.measure()
	_cells[cell] = [part]
	_cell_of[part] = cell
	_checked[part] = true
	_core[cell] = hard
	parts.append(part)
	_order.append(cell)
	if _order.size() > KEEP and not _working():
		_forget(_order.pop_front())
	return _cells[cell]


func _forget(cell: int) -> void:
	if _cut.has(cell):
		return
	for part: Part in _cells[cell]:
		parts.erase(part)
		_cell_of.erase(part)
		_checked.erase(part)
	_cells.erase(cell)
	_core.erase(cell)
	_near.clear()


## The cells within reach of a place.
func _cells_around(point: Vector3, reach: float) -> Array[int]:
	var out: Array[int] = [cell_at(point)]
	var way := point.normalized()
	var a := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var b := way.cross(a)
	for i in 8:
		var c := cell_at(point + (a * cos(i * TAU / 8.0) + b * sin(i * TAU / 8.0)) * reach)
		if not out.has(c):
			out.append(c)
	return out


func near(point: Vector3) -> Array[Part]:
	var over := point.length() - height(point.normalized())
	if over > 6.0:
		return _none
	var key := Vector3i((point / CELL).floor())
	if not _near.has(key):
		if _near.size() > 300:
			_near.clear()
		var found: Array[Part] = []
		if deep and over < -DEPTH:
			found.append_array(deep.near(key))
			if _far_down(point, 0.0):
				_near[key] = found
				return found
		for cell in _cells_around((Vector3(key) + Vector3.ONE * 0.5) * CELL, CELL * 0.87 + CLOSE):
			for part: Part in _ready_cell(cell):
				found.append(part)
			if over < 5.0 - DEPTH:
				found.append(_core[cell])
		_near[key] = found
	return _near[key]


func gap_to(point: Vector3) -> float:
	var over := point.length() - height(point.normalized())
	if over > 5.0:
		return over * 0.9
	var gap := INF
	for part in near(point):
		gap = minf(gap, part.distance_to(point))
	return gap if gap < INF else 5.0 if deep and deep.open_at(point) else maxf(over, 0.0)


## Whether a place is below all that can be dug, where only DeepCaves are.
func _far_down(point: Vector3, reach: float) -> bool:
	return deep != null and height(point.normalized()) - point.length() > DEPTH + CORE + 6.0 + reach


func radius() -> float: # not the one that Ship works out again after every cut
	return _low + float(_look.span)


func pick(world_from: Vector3, world_dir: Vector3, _skip := [], _holding := "") -> Dictionary:
	var inv := global_transform.affine_inverse()
	var from := inv * world_from
	var dir := inv.basis * world_dir
	var best := {}
	for cell: int in _cut:
		for part: Part in _cells[cell]:
			var h := part.raycast(from, dir)
			if not h.is_empty() and h.t < best.get("t", INF):
				best = h
				best["part"] = part
	var hit := _ray(world_from, world_dir, GROUND_LAYER)
	if hit.is_empty():
		return best
	var t: float = world_from.distance_to(hit.position)
	if t >= best.get("t", INF):
		return best
	var point: Vector3 = inv * (hit.position as Vector3)
	var normal: Vector3 = inv.basis * (hit.normal as Vector3)
	if _far_down(point, 0.0):
		return {"t": t, "point": point, "normal": normal, "part": deep.part_at(point)}
	# A little further in, so that a wall between two cells counts as the one behind it.
	var cell := cell_at(point + dir * 0.02 - normal * 0.02)
	var there: Array = _ready_cell(cell)
	var low_down := point.length() < height(point.normalized()) - DEPTH + 0.3
	return {"t": t, "point": point, "normal": normal, "part": _core[cell] if low_down or there.is_empty() else there[0]}


# --- Mining ---------------------------------------------------------------------------

func _wake(points: Array, reach: float) -> void:
	for p: Vector3 in points:
		if p.length() < height(p.normalized()) + reach:
			for cell in _cells_around(p, reach):
				_ready_cell(cell)


func hit_soon(local_position: Vector3, damage: float, spread: float) -> void:
	if _far_down(local_position, spread * 3.0):
		return
	_wake([local_position], spread * 3.0)
	_burns.append({"points": PackedVector3Array([local_position]), "damage": damage, "device": damage, "spread": spread, "melt": false})


func pierce_soon(points: PackedVector3Array, damage: float, device_damage: float, spread: float) -> void:
	if Array(points).all(func(p: Vector3) -> bool: return _far_down(p, spread * 3.0)):
		return
	_wake(points, spread * 3.0)
	_burns.append({"points": points, "damage": damage, "device": device_damage, "spread": spread, "melt": false})


func cut_soon(points: PackedVector3Array, damage: float, device_damage: float, spread: float) -> void:
	if Array(points).all(func(p: Vector3) -> bool: return _far_down(p, spread * 3.0)):
		return
	_wake(points, spread * 3.0)
	_burns.append({"points": points, "damage": damage, "device": device_damage, "spread": spread, "melt": true})


## As for ships, but with only the cells around the blow.
func shatter(world_position: Vector3, how_far: float, force: float, count := 0, kick := Vector3.ZERO) -> void:
	_finish_job()
	var at := to_local(world_position)
	if _far_down(at, how_far):
		return
	_kick = kick
	_wake([at], how_far)
	var close := _parts_within(at, how_far)
	var lost := false
	for part in close:
		lost = _crack(part, at, how_far, force, close.size(), count) or lost
	if lost:
		_after_loss()
	_kick = Vector3.ZERO


func _physics_process(_delta: float) -> void:
	if _stale.is_empty() or _working():
		_step_work()
	else:
		_catch_up()
	if not _stale_groups.is_empty():
		_draw_groups(_stale_groups.keys())
		_stale_groups.clear()


## From now on this cell is drawn by itself, and its neighbours show their sides.
func _open(cell: int) -> void:
	if _cut.has(cell):
		return
	_cut[cell] = true
	_order.erase(cell)
	_stale_groups[_group_of(cell)] = true
	var ore: Ore = _groups[_group_of(cell)].ore
	Parts._materials[["structure", "big rock", ore._name]] = ore.material() # so that its cuts cool down like all others
	for wall: Array in _walls(cell):
		_ready_cell(wall[0])
		_stale_groups[_group_of(wall[0])] = true


func _sync(part: Part) -> void:
	if _cell_of.has(part):
		_open(_cell_of[part])
	super(part)
	_near.clear()


func _drop(part: Part) -> void:
	if _cell_of.has(part):
		_open(_cell_of[part])
		(_cells[_cell_of[part]] as Array).erase(part)
		_cell_of.erase(part)
	_checked.erase(part)
	_near.clear()
	super(part)


func _replace(part: Part, remains: Array[Part]) -> void:
	var cell: int = _cell_of.get(part, -1)
	remains = remains.filter(func(piece: Part) -> bool: return piece.visible())
	_drop(part)
	for piece in remains:
		piece.shape_owner = -1
		piece.node = null
		parts.append(piece)
		if cell >= 0:
			_cells[cell].append(piece)
			_cell_of[piece] = cell
		_sync(piece)


## Pieces that no longer reach down to the hard rock float away.
func _begin_sort() -> void: # only the few cells that changed, so no worker is needed
	_loose = false
	_refresh_due = false
	_after_loss()


func _after_loss() -> void:
	for part: Part in parts.duplicate():
		if _checked.has(part):
			continue
		_checked[part] = _rooted(part)
		if not _checked[part]:
			_let_go(part)


func _rooted(part: Part) -> bool:
	var hangs := _holed.has(_cell_of.get(part, -1)) # the roof of a cave is held by the cells around it
	for s in part.solids:
		var low := s.bounds.get_center().normalized()
		var ground := height(low) - DEPTH
		for face in s.faces:
			for p in face:
				if p.length() < ground + 1.2 or hangs and part.sides.any(func(side: Plane) -> bool: return absf(side.distance_to(p)) < 0.02):
					return true
	return false


func _let_go(part: Part) -> void:
	_drop(part)
	parts.erase(part)
	part.sides = []
	var piece := Ship.new()
	piece.add_part(part, false)
	piece.refresh()
	piece.transform = global_transform
	var up := (global_basis * piece.center_of_mass).normalized()
	piece.linear_velocity = up * 0.7 + _kick * minf(1.0, 6.0 / piece.mass)
	piece.angular_velocity = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.15
	split_off.emit(piece)


# --- Looks ------------------------------------------------------------------------------

## The three walls of a cell, as [the cell next to it, corners of the net along the edge].
func _walls(cell: int) -> Array:
	var tips := _corners(cell)
	var middle := (tips[0] + tips[1] + tips[2]) / 3.0
	var out := []
	for i in 3:
		var a := tips[i].normalized()
		var b := tips[(i + 1) % 3].normalized()
		var edge := (a + b) / 2.0
		var line := PackedInt32Array()
		out.append([cell_at(edge + (edge - middle.normalized()) * 0.05), line])
	# The edges in steps of the net, so that they fit the ground.
	var side := (cell >> 1) / (_across * _across)
	var u := (cell >> 1) / _across % _across * FINE
	var v := (cell >> 1) % _across * FINE
	for k in FINE + 1:
		if cell & 1 == 0:
			out[0][1].append(_point_key(side, u + k, v))
			out[1][1].append(_point_key(side, u + FINE - k, v + k))
			out[2][1].append(_point_key(side, u, v + FINE - k))
		else:
			out[0][1].append(_point_key(side, u + FINE - k, v + FINE))
			out[1][1].append(_point_key(side, u + k, v + FINE - k))
			out[2][1].append(_point_key(side, u + FINE, v + k))
	return out


## Draws some of the groups, and gives them to the physics engine.
func _draw_groups(which: Array) -> void:
	var done := []
	done.resize(which.size())
	if which.size() < 4:
		for i in which.size():
			done[i] = _build(which[i])
	else:
		_together(func(i: int) -> void: done[i] = _build(which[i]), which.size())
	for i in which.size():
		var group: Dictionary = _groups[which[i]]
		var points: PackedVector3Array = done[i][0]
		var mesh := ArrayMesh.new()
		if not points.is_empty():
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = points
			arrays[Mesh.ARRAY_NORMAL] = done[i][1]
			var uvs := PackedVector2Array()
			uvs.resize(points.size())
			uvs.fill(Vector2(Chunk.COLD, 0.0))
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, group.ore.material())
		group.mesh.mesh = mesh
		(group.shape.shape as ConcavePolygonShape3D).set_faces(points)


## The points and normals of all cells in a group that are still whole, with their caves, and
## with the walls and floors that show where their neighbours were cut. Runs on any thread.
func _build(index: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var add := func(a: Vector3, b: Vector3, c: Vector3) -> void: # given to the left, wanted to the right
		var n := (b - a).cross(c - a)
		if n.length_squared() > 1e-6:
			n = n.normalized()
			points.append_array([a, c, b])
			normals.append_array([n, n, n])
	for cell: int in _groups[index].cells:
		var ground := _triangles(cell)
		var open := _cut.has(cell)
		var holed := _holed.has(cell)
		for i in range(0, ground.size(), 3):
			var a := _points[ground[i]]
			var b := _points[ground[i + 1]]
			var c := _points[ground[i + 2]]
			if open:
				var under := _opened(ground[i], ground[i + 1], ground[i + 2]) if _shafts.has(cell) else PackedInt32Array()
				if under.is_empty():
					add.call(_below(a, DEPTH), _below(b, DEPTH), _below(c, DEPTH))
				for k in range(0, under.size(), 3):
					var gap := _gap(under[k], under[k + 1], under[k + 2])
					var floors := Vector3.ONE * DEPTH if gap.is_empty() else gap[1].max(Vector3.ONE * DEPTH)
					if floors != Vector3.ONE * DEEP:
						add.call(_below(_fine_point(under[k]), floors.x), _below(_fine_point(under[k + 1]), floors.y), _below(_fine_point(under[k + 2]), floors.z))
				continue
			if holed:
				var finer := _opened(ground[i], ground[i + 1], ground[i + 2])
				for k in range(0, finer.size(), 3):
					var gap := _gap(finer[k], finer[k + 1], finer[k + 2])
					var x := _fine_point(finer[k])
					var y := _fine_point(finer[k + 1])
					var z := _fine_point(finer[k + 2])
					if gap.is_empty() or gap[0] != Vector3.ZERO: # else it is open to the sky
						add.call(x, y, z)
					if gap.is_empty() or gap[1] == Vector3.ONE * DEEP:
						continue
					points.append_array([_below(x, gap[1].x), _below(z, gap[1].z), _below(y, gap[1].y)])
					normals.append_array([_bends[1][finer[k]], _bends[1][finer[k + 2]], _bends[1][finer[k + 1]]])
					if gap[0] != Vector3.ZERO:
						points.append_array([_below(x, gap[0].x), _below(y, gap[0].y), _below(z, gap[0].z)])
						normals.append_array([_bends[0][finer[k]], _bends[0][finer[k + 1]], _bends[0][finer[k + 2]]])
				if not finer.is_empty():
					continue
			var n := (b - a).cross(c - a).normalized()
			points.append_array([a, c, b])
			normals.append_array([n, n, n])
		if open or _cut.is_empty():
			continue
		for wall: Array in _walls(cell):
			if not _cut.has(wall[0]):
				continue
			var line: PackedInt32Array = wall[1]
			for i in line.size() - 1:
				var a := _points[line[i]]
				var b := _points[line[i + 1]]
				if not holed:
					add.call(b, a, _below(a, DEPTH))
					add.call(b, _below(a, DEPTH), _below(b, DEPTH))
					continue
				var from := _fine_key(line[i])
				var to := _fine_key(line[i + 1])
				for half: Array in [[from, (from + to) / 2], [(from + to) / 2, to]]:
					a = _fine_point(half[0])
					b = _fine_point(half[1])
					var x: Vector2 = _hollow.get(half[0], Vector2.ZERO)
					var y: Vector2 = _hollow.get(half[1], Vector2.ZERO)
					for layer: Array in [[Vector2.ZERO, Vector2(x.x, y.x)], [Vector2(x.y, y.y).min(Vector2.ONE * DEPTH), Vector2.ONE * DEPTH]]: # from here to there, at both ends
						add.call(_below(b, layer[0].y), _below(a, layer[0].x), _below(a, layer[1].x))
						add.call(_below(b, layer[0].y), _below(a, layer[1].x), _below(b, layer[1].y))
	return [points, normals]
