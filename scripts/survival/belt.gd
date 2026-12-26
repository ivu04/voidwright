class_name Belt
extends Node3D
## The belt of asteroids around Ceres, in four regions with empty space between them, see REGIONS. The
## further out, the rarer the ore. Its middle is the middle of Ceres, and all of it goes round that.
##
## It is made of rings: everything in a ring goes round at the same pace and nothing in it reaches into the
## next, so rocks that are left alone never meet. A larger asteroid has a wide ring to itself and the rocks
## around it, and the ones with a station have a ring of small moons, that goes round them.
## Rocks lie in loose groups, each within one ring, so a group stays together.
## The rocks of a ring are drawn as copies of a simple one. Closer by, each is drawn as it is, and it becomes a real
## asteroid, that can be hit and mined, when somebody comes near. A real one that was pushed out of
## its orbit is drawn back to it.

const NORMAL := Vector3(0.30, 0.42, -0.86) # seen from the station: the belt stands up behind the hangar
const NEAR := 400.0 # rocks closer than this are real
const FAR := 490.0 # and go back to being copies here
const LOOK := 1400.0 # and closer than this they are drawn as they are
const FORGET := 2000.0 # what was dug at is given up here
const CLEAR := 150.0 # between the larger asteroids and the others
const SIZES := [3.0, 4.5, 6.0, 8.0, 10.5, 13.5, 17.0, 22.5]
const BULGE := 1.75 # no rock reaches further than its size times this
const SHAPES := 3 # how many different rocks there are of each size
const WIDE := 1400.0 # metres across a ring, about
const SECTOR := 1500.0 # metres along a ring, to find the rocks near a place
const GROUP := Vector2i(8, 20) # rocks in a group
const ALONE := 0.3 # how many of the places for a group have a single rock
const APART := 210.0 # metres between the rocks of a group, about
const LEAST := 60.0 # and at least
## From the inside out: where each begins and ends in metres from the middle of Ceres, half its
## height, how many clouds of dust, how many rocks, and how large they are (less is larger).
const REGIONS := [
	{"name": "The Shallows", "from": 6000.0, "to": 15000.0, "thick": 800.0, "puffs": 300, "count": 1800, "small": 1.3, "says": "iron, copper and nickel"},
	{"name": "The Shoals", "from": 22000.0, "to": 34000.0, "thick": 1400.0, "puffs": 340, "count": 3200, "small": 1.2, "says": "more titanium, and the first traces of gold and uranium"},
	{"name": "The Narrows", "from": 46000.0, "to": 62000.0, "thick": 2200.0, "puffs": 460, "count": 6000, "small": 0.75, "says": "the most rocks and the biggest. Much titanium, a little gold"},
	{"name": "The Deep", "from": 84000.0, "to": 100000.0, "thick": 3000.0, "puffs": 440, "count": 4000, "small": 1.0, "says": "the best chance of gold, uranium and platinum, and nobody who comes to help"},
]
const INNER: float = REGIONS[0].from
const OUTER: float = REGIONS[-1].to
const SAFE := (BigRock.SHAPES.ceres.plateau + INNER) / 2.0 # metres from the middle of Ceres, halfway from its ground to the belt. Nobody picks a fight within that, see Encounters
## For each region where its ore ends, and how common each of Ore.KINDS is in it: iron, copper, ice,
## uranium, silicon, salt, nickel, titanium, gold, platinum. The last ones are rare everywhere.
const ZONES := [
	[18500.0, [0.25, 0.20, 0.15, 0.0, 0.10, 0.0, 0.20, 0.10, 0.0, 0.0]],
	[40000.0, [0.22, 0.18, 0.12, 0.005, 0.10, 0.025, 0.18, 0.15, 0.02, 0.0]],
	[73000.0, [0.20, 0.15, 0.10, 0.015, 0.10, 0.025, 0.16, 0.20, 0.04, 0.01]],
	[OUTER, [0.17, 0.13, 0.10, 0.03, 0.08, 0.02, 0.14, 0.25, 0.06, 0.02]],
]
## The larger asteroids: shape, distance from Ceres, way around in degrees where they begin, height over
## the plane, and the number and the name of the station on it, for the 450 m ones.
const LARGE := [
	["giant_1", 9500.0, 298.0, -200.0, "npc_1", "Halden Post"],
	["giant_2", 28000.0, 234.0, 400.0, "npc_2", "Meridian Yard"],
	["giant_3", 54000.0, 328.0, -300.0, "npc_3", "Farrow Station"],
	["rock", 6600.0, 268.0, 100.0], ["rock", 14200.0, 262.0, -250.0], ["rock", 23200.0, 75.0, 400.0], ["rock", 33000.0, 284.0, -500.0],
	["rock", 47000.0, 250.0, 700.0], ["rock", 60800.0, 310.0, -600.0], ["rock", 85500.0, 290.0, 900.0], ["rock", 98800.0, 120.0, -400.0],
]
const MOONS := 12 # of each 450 m asteroid
const MOONS_AT := Vector2(60.0, 125.0) # metres above its highest ground
const MOONS_PACE := 2.2 # m/s
## The larger asteroids hold what is around them level with themselves up to HOLD metres above their
## ground, and less and less up to LET_GO.
const HOLD := 130.0
const LET_GO := 300.0
## A real rock that is off its orbit: how fast it comes back at most, in m/s, and how hard it is drawn, in m/s².
const BACK := 3.0
const DRAWN := 0.35

## The Hive: one place in the outermost region where the rocks lie close together and hold wide veins,
## more often of the rarest ores. The others know it too, see Encounters.
const HIVE := ["hive", 92000.0, 262.0, 0.0] # as in LARGE
const HIVE_NAME := "The Hive"
const HIVE_SIZE := 400.0 # from its middle to its edge
const HIVE_COUNT := 130
const HIVE_ORES := [0.15, 0.10, 0.08, 0.08, 0.07, 0.0, 0.16, 0.20, 0.10, 0.06]
const HIVE_RICH := 1.35
const IN_HIVE := 4 # the `zone` of its rocks, after ZONES
const LIKE := 4 # the size of the simple rocks that are seen from afar

static var _kinds := [] # [shape][size] -> the Part that all of that kind are copies of. Each has its own ore, see ore_of()
static var _clouds: ImageTexture # noise for the dust
static var _skins := [] # the same -> its outside, as a mesh
static var _plain := [] # [shape] -> a simple one for afar, of size LIKE

var flight: Flight
var clock := 0.0 # seconds that everything went round
## From the inside out, then the ones of moons: {"from", "to", "rate", "node", "far", "sectors", "moon_of"}. `node` turns, and
## the rocks have their places in it. `moon_of` is the number in LARGE of what it goes round, or -1 for Ceres.
var _rings: Array[Dictionary] = []
var _rocks: Array[Dictionary] = [] # {"at" in its ring, "zone", "shape", "size", "ore", "number", "index" in the copies, "ring", "ship", "node", "gone"}
var _dust := [] # [the thin dust of a region, how fast it goes round]
var _riders := [] # [body, number in LARGE, how far it is from the middle of that]: what goes round with the larger ones
var _where := PackedVector3Array() # the larger ones now, in the space of the belt
var _live: Array[Dictionary] = [] # rocks that are real now
var _close: Array[Dictionary] = [] # rocks that somebody could be near
var _next := 0
var _people: Array = [] # whoever makes the rocks near them real: the player and crewed ships
var _frame := plane()
var _back := _frame.inverse()
var _region := -2 # where the player is
var _specks := Specks.new()


func _init(in_flight: Flight = null, at_clock := 0.0) -> void:
	flight = in_flight
	clock = at_clock
	if _kinds.is_empty():
		for shape in SHAPES:
			var row := []
			var skins := []
			for i in SIZES.size():
				var ship := Shipyard.asteroid(SIZES[i], 500 + shape * 20 + i)
				row.append(ship.parts[0].copy())
				skins.append(_skin(row[-1].mesh()))
				ship.free()
			_kinds.append(row)
			_skins.append(skins)
			_plain.append(_simple(skins[LIKE]))
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	_lay_rings()
	_fill_hive(dice)
	for region: Dictionary in REGIONS:
		_fill(dice, region)
	for i in LARGE.size():
		if LARGE[i].size() > 4:
			_add_moons(dice, i)
	for ring in _rings:
		_draw_ring(ring)
	for region: Dictionary in REGIONS:
		_dust.append([_dust_of(region), Orbits.rate((region.from + region.to) / 2.0)])
	_where.resize(LARGE.size())
	_turn()
	if flight:
		_specks.belt = self
		add_child(_specks)


func _enter_tree() -> void:
	Orbits.belt = self


# --- Laying it out ------------------------------------------------------------------

## The larger asteroids and the Hive get rings as wide as they are, and the rest of each region is shared out.
func _lay_rings() -> void:
	for region: Dictionary in REGIONS:
		var wide := [] # [from, to] of the larger ones here
		for large: Array in LARGE + [HIVE]:
			if large[1] > region.from and large[1] < region.to:
				var half := HIVE_SIZE + 20.0 if large[0] == "hive" else BigRock.top_of(large[0]) + (MOONS_AT.y + 20.0 if large.size() > 4 else 12.0)
				wide.append([large[1] - half, large[1] + half, large[1]])
		wide.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var r: float = region.from
		for one: Array in wide + [[region.to, region.to, 0.0]]:
			var many := roundi((one[0] - r) / WIDE)
			if many == 0 and one[0] - r > 300.0:
				many = 1
			for i in many:
				var step: float = (one[0] - r) / many
				_add_ring(r + i * step, r + (i + 1) * step, Orbits.rate(r + (i + 0.5) * step))
			if one[2] > 0.0:
				_add_ring(one[0], one[1], Orbits.rate(one[2]))
			r = one[1]


func _add_ring(from: float, to: float, rate: float, moon_of := -1) -> Dictionary:
	var ring := {"from": from, "to": to, "rate": rate, "node": Node3D.new(), "far": null, "sectors": [], "moon_of": moon_of}
	for i in maxi(1, int(TAU * to / SECTOR)):
		ring.sectors.append([] as Array[Dictionary])
	add_child(ring.node)
	_rings.append(ring)
	return ring


## The number of the ring around Ceres that a distance from it falls in, or -1.
func _ring_at(r: float) -> int:
	var low := 0
	var high := _rings.size() - 1
	while high >= 0 and _rings[high].moon_of >= 0:
		high -= 1
	while low <= high:
		var i := (low + high) / 2
		if r < _rings[i].from:
			high = i - 1
		elif r >= _rings[i].to:
			low = i + 1
		else:
			return i
	return -1


func _fill_hive(dice: RandomNumberGenerator) -> void:
	var ring := _rings[_ring_at(HIVE[1])]
	var middle := _start_of(HIVE)
	var left := HIVE_COUNT
	while left > 0:
		var way := Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized()
		var at := middle + way * pow(dice.randf(), 0.45) * HIVE_SIZE # a little closer together in the middle
		var size := mini(int(dice.randf() * SIZES.size()), SIZES.size() - 1)
		if _fits(ring, at, size) and _room(ring, at, size, 2.4, 0.0):
			_place(dice, ring, at, IN_HIVE, size)
			left -= 1


func _fill(dice: RandomNumberGenerator, region: Dictionary) -> void:
	var all := 0.0
	var rings := _rings.filter(func(ring: Dictionary) -> bool: return ring.from > region.from - 5.0 and ring.to < region.to + 5.0)
	for ring: Dictionary in rings:
		all += ring.to * ring.to - ring.from * ring.from
	for ring: Dictionary in rings:
		var keep := [] # [place, how close rocks may come]
		for large: Array in LARGE + [HIVE]:
			if large[1] > ring.from and large[1] < ring.to:
				var top: float = HIVE_SIZE if large[0] == "hive" else BigRock.top_of(large[0]) + (MOONS_AT.y if large.size() > 4 else 0.0)
				keep.append([_start_of(large), top + CLEAR])
		var left := roundi(region.count * (ring.to * ring.to - ring.from * ring.from) / all)
		while left > 0:
			var many := mini(1 if dice.randf() < ALONE else dice.randi_range(GROUP.x, GROUP.y), left)
			left -= many
			_add_group(dice, region, ring, many, keep)


## Puts some rocks close together, longer along the orbit than across it.
func _add_group(dice: RandomNumberGenerator, region: Dictionary, ring: Dictionary, many: int, keep: Array) -> void:
	var half: float = (ring.to - ring.from) / 2.0
	var wide := minf(APART * pow(many, 0.4), half - 40.0) if many > 1 else 0.0
	var middle := Vector3.ZERO
	while middle == Vector3.ZERO or keep.any(func(k: Array) -> bool: return middle.distance_to(k[0]) < k[1] + wide * 1.6):
		var r: float = (ring.from + ring.to) / 2.0 + dice.randf_range(-1.0, 1.0) * maxf(half - wide - 40.0, 0.0)
		var angle := dice.randf() * TAU
		middle = Vector3(cos(angle) * r, clampf(dice.randfn() * 0.45, -1.0, 1.0) * region.thick, sin(angle) * r)
	var ahead := Vector3(-middle.z, 0, middle.x).normalized()
	var zone := zone_at((ring.from + ring.to) / 2.0)
	for i in many * 30:
		if many == 0:
			break
		var way := Vector3(dice.randfn(), dice.randfn() * 0.8, dice.randfn()).normalized() * pow(dice.randf(), 0.4) * wide
		var at := middle + way + ahead * way.dot(ahead) * 0.6
		var size := mini(int(pow(dice.randf(), region.small) * SIZES.size()), SIZES.size() - 1)
		if _fits(ring, at, size) and _room(ring, at, size, 1.8, LEAST):
			_place(dice, ring, at, zone, size)
			many -= 1


func _add_moons(dice: RandomNumberGenerator, large: int) -> void:
	var top := BigRock.top_of(LARGE[large][0])
	var middle := top + (MOONS_AT.x + MOONS_AT.y) / 2.0
	var ring := _add_ring(top + MOONS_AT.x, top + MOONS_AT.y, MOONS_PACE / middle, large)
	for i in MOONS:
		var angle := (i + dice.randf_range(0.0, 0.6)) * TAU / MOONS
		var r := dice.randf_range(ring.from + 20.0, ring.to - 20.0)
		_place(dice, ring, Vector3(cos(angle) * r, dice.randf_range(-20.0, 20.0), sin(angle) * r), zone_at(LARGE[large][1]), dice.randi_range(0, 4))


func _place(dice: RandomNumberGenerator, ring: Dictionary, at: Vector3, zone: int, size: int) -> void:
	var turn := Basis(Quaternion(dice.randfn(), dice.randfn(), dice.randfn(), dice.randfn()).normalized())
	var o := {"at": Transform3D(turn, at), "zone": zone, "shape": dice.randi() % SHAPES, "size": size, "ore": null, "number": _rocks.size(), "index": 0, "ring": ring, "ship": null, "node": null, "gone": false}
	_rocks.append(o)
	ring.sectors[_sector(ring, at)].append(o)


static func _sector(ring: Dictionary, at: Vector3) -> int:
	var many: int = ring.sectors.size()
	return int(fposmod(atan2(at.z, at.x), TAU) / TAU * many) % many


## Whether a rock stays within its ring.
static func _fits(ring: Dictionary, at: Vector3, size: int) -> bool:
	var r := Vector2(at.x, at.z).length()
	return r - SIZES[size] * BULGE > ring.from and r + SIZES[size] * BULGE < ring.to


## Whether no other rock is too close to a new one, for its size.
func _room(ring: Dictionary, at: Vector3, size: int, wide: float, more: float) -> bool:
	for o in _around(ring, at, 170.0):
		if o.at.origin.distance_squared_to(at) <= pow((SIZES[o.size] + SIZES[size]) * wide + more, 2.0):
			return false
	return true


## The rocks of a ring in the sectors within `reach` of a place in it.
func _around(ring: Dictionary, at: Vector3, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var many: int = ring.sectors.size()
	var middle := _sector(ring, at)
	var more := ceili(reach / (TAU * ring.from / many))
	if more * 2 + 1 >= many:
		for some: Array in ring.sectors:
			out.append_array(some)
		return out
	for i in range(middle - more, middle + more + 1):
		out.append_array(ring.sectors[posmod(i, many)])
	return out


## Whether a place is in the safe zone around Ceres.
func safe(place: Vector3) -> bool:
	return place.distance_to(global_position) < SAFE


## From afar all rocks of a ring look like one, smaller or larger.
func _draw_ring(ring: Dictionary) -> void:
	var some := []
	for sector: Array in ring.sectors:
		some.append_array(sector)
	if some.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _plain[_rings.find(ring) % SHAPES]
	many.instance_count = some.size()
	ring.far = many
	for i in some.size():
		some[i].index = i
		_show_far(some[i], true)
	ring.node.add_child(_looks(many, LIKE, Parts.structure_material("rock")))


static func _looks(what: Variant, size: int, paint: Material) -> GeometryInstance3D:
	var node: GeometryInstance3D
	if what is MultiMesh:
		node = MultiMeshInstance3D.new()
		node.multimesh = what
	else:
		node = MeshInstance3D.new()
		node.mesh = what
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # they are too far away for that
	node.set_instance_shader_parameter("part_size", _kinds[0][size].size)
	return node


func _show_far(o: Dictionary, on: bool) -> void:
	var like: float = SIZES[o.size] / SIZES[LIKE] if on else 0.0001
	o.ring.far.set_instance_transform(o.index, Transform3D((o.at as Transform3D).basis.scaled(Vector3.ONE * like), o.at.origin))


## A flat ring of fine dust, so that the belt can be seen from far away.
func _dust_of(region: Dictionary) -> MeshInstance3D:
	const AROUND := 160
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in AROUND + 1:
		var way := Vector3(cos(TAU * i / AROUND), 0, sin(TAU * i / AROUND))
		tool.add_vertex(way * region.from)
		tool.add_vertex(way * region.to / cos(PI / AROUND))
	for i in AROUND:
		for k: int in [0, 1, 2, 2, 1, 3]:
			tool.add_index(i * 2 + k)
	if _clouds == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.03
		noise.fractal_octaves = 5
		_clouds = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://survival/dust.gdshader")
	paint.set_shader_parameter("from", region.from)
	paint.set_shader_parameter("to", region.to)
	paint.set_shader_parameter("thick", region.thick)
	paint.set_shader_parameter("noise", _clouds)
	var node := MeshInstance3D.new()
	node.mesh = tool.commit()
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.add_child(_puffs_of(region))
	return node


## The same dust from the side: flat clouds that turn to the eye, all through the height of the region.
func _puffs_of(region: Dictionary) -> MultiMeshInstance3D:
	var dice := RandomNumberGenerator.new()
	dice.seed = int(region.from)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = quad
	many.instance_count = region.puffs
	for i in many.instance_count:
		var wide := dice.randf_range(1.4, 2.6) * float(region.thick) + 90.0
		var r := sqrt(dice.randf_range(pow(region.from + wide * 0.5, 2.0), pow(region.to - wide * 0.5, 2.0)))
		var angle := dice.randf() * TAU
		var high := clampf(dice.randfn(0.0, 0.4), -1.0, 1.0) * float(region.thick)
		many.set_instance_transform(i, Transform3D(Basis(), Vector3(cos(angle) * r, high, sin(angle) * r)))
		many.set_instance_custom_data(i, Color(wide, region.thick * dice.randf_range(0.7, 1.2) / wide, dice.randf(), dice.randf_range(0.03, 0.08)))
	many.custom_aabb = AABB(Vector3(-region.to, -region.thick * 3.0, -region.to), Vector3(region.to * 2.0, region.thick * 6.0, region.to * 2.0)).grow(400.0)
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://survival/puffs.gdshader")
	paint.set_shader_parameter("noise", _clouds)
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Only the outside of a rock: it is made of wedges that meet in the middle, see Shipyard.asteroid().
static func _skin(whole: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in whole.get_surface_count():
		var from := MeshDataTool.new()
		from.create_from_surface(whole, i)
		var to := SurfaceTool.new()
		to.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f in from.get_face_count():
			var a := from.get_vertex(from.get_face_vertex(f, 0))
			var b := from.get_vertex(from.get_face_vertex(f, 1))
			var c := from.get_vertex(from.get_face_vertex(f, 2))
			if absf((b - a).cross(c - a).normalized().dot(a)) < 0.01:
				continue
			for k in 3:
				var v := from.get_face_vertex(f, k)
				to.set_normal(from.get_vertex_normal(v))
				to.set_uv(from.get_vertex_uv(v))
				to.add_vertex(from.get_vertex(v))
		to.commit(out)
		out.surface_set_material(i, whole.surface_get_material(i))
	return out


## A rock with far fewer sides, about the shape of one of the others.
static func _simple(like: Mesh) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radial_segments = 6
	ball.rings = 3
	ball.radius = 1.0
	ball.height = 2.0
	var points := like.get_faces()
	var faces := ball.get_faces()
	var known := {}
	for i in faces.size():
		var way := faces[i].normalized()
		var key := way.snappedf(0.001)
		if not known.has(key):
			var best := -1.0
			for p in points:
				if p.normalized().dot(way) > best:
					best = p.normalized().dot(way)
					known[key] = way * p.length()
		faces[i] = known[key]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, faces.size(), 3):
		if faces[i].is_equal_approx(faces[i + 1]) or faces[i + 1].is_equal_approx(faces[i + 2]) or faces[i + 2].is_equal_approx(faces[i]):
			continue # at the poles
		for k in 3:
			tool.add_vertex(faces[i + k])
	tool.generate_normals()
	return tool.commit()


# --- What is where ------------------------------------------------------------------

static func zone_at(r: float) -> int:
	for i in ZONES.size():
		if r < ZONES[i][0]:
			return i
	return ZONES.size() - 1


## What is in a rock.
static func ore_of(o: Dictionary) -> Ore:
	if o.ore == null:
		var hive: bool = o.zone == IN_HIVE
		o.ore = Ore.make(SIZES[o.size], 100000 + o.number, HIVE_ORES if hive else ZONES[o.zone][1], HIVE_RICH if hive else 1.0)
	return o.ore


## The number in REGIONS of the one that a place in the world is in, or -1.
func region_at(place: Vector3) -> int:
	var p := _back * to_local(place)
	var r := Vector2(p.x, p.z).length()
	for i in REGIONS.size():
		if r > REGIONS[i].from - 200.0 and r < REGIONS[i].to + 200.0 and absf(p.y) < REGIONS[i].thick + 600.0:
			return i
	return -1


## How much dust there is at a place in the world: 0 outside of the regions, about 1 inside, more in the Narrows and the Hive.
func dust_at(place: Vector3) -> float:
	var p := _back * to_local(place)
	var r := Vector2(p.x, p.z).length()
	for i in REGIONS.size():
		var from: float = REGIONS[i].from
		var to: float = REGIONS[i].to
		if r > from and r < to:
			var edge := minf(r - from, to - r) / (to - from)
			var much := smoothstep(0.0, 0.12, edge) * exp(-pow(p.y / (REGIONS[i].thick * 0.9), 2.0)) * (1.0 if i == 2 else 0.7)
			return maxf(much, 1.4 * smoothstep(HIVE_SIZE * 3.0, HIVE_SIZE, hive().distance_to(place)))
	return 0.0


## The plane of the belt: y is across it.
static func plane() -> Basis:
	var y := NORMAL.normalized()
	var x := Vector3.UP.cross(y).normalized()
	return Basis(x, y, x.cross(y))


## Where one of the larger asteroids begins, in the plane.
static func _start_of(large: Array) -> Vector3:
	var angle := deg_to_rad(large[2])
	return Vector3(cos(angle) * large[1], large[3], sin(angle) * large[1])


## Where one of the larger asteroids is after some seconds, around the middle of Ceres. It goes round but does not
## turn, so its top is always up for the home station too.
static func place_of(large: Array, seconds := 0.0) -> Transform3D:
	return Transform3D(Basis(), plane() * _start_of(large).rotated(Vector3.UP, -Orbits.rate(large[1]) * seconds))


## The middle of the Hive, in the world.
func hive() -> Vector3:
	return to_global(place_of(HIVE, clock).origin)


## Places worth marking for the player: [name, place in the world] each.
func hotspots() -> Array:
	return [[HIVE_NAME, hive()]]


## Where the orbit of a rock has it now, in the world.
func home_of(o: Dictionary) -> Transform3D:
	return global_transform * o.ring.node.transform * o.at


## Whether a place in the world is at least this far from every rock, real or not.
func free_at(place: Vector3, room: float) -> bool:
	var more := room + SIZES[-1] * 1.5
	for o in _rocks_near(to_local(place), more):
		if not o.gone and home_of(o).origin.distance_squared_to(place) < pow(SIZES[o.size] * 1.5 + room, 2.0):
			return false
	return true


## The rocks that could be within `reach` of a place in the belt, and some more.
func _rocks_near(p: Vector3, reach: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var flat := _back * p
	if absf(flat.y) > REGIONS[-1].thick + reach + 100.0:
		return out
	var r := Vector2(flat.x, flat.z).length()
	for ring in _rings:
		if ring.moon_of < 0:
			if r > ring.from - reach and r < ring.to + reach:
				out.append_array(_around(ring, ring.node.transform.affine_inverse() * p, reach))
		elif p.distance_to(_where[ring.moon_of]) < ring.to + reach:
			for some: Array in ring.sectors:
				out.append_array(some)
	return out


# --- Going round --------------------------------------------------------------------

## [velocity that counts as standing still at a place in the world, what keeps it on its circle], see Orbits.
func orbit_at(place: Vector3) -> Array:
	var p := to_local(place)
	var flat := _back * p
	var r := Vector2(flat.x, flat.z).length()
	const HIGH: float = REGIONS[-1].thick
	var there := smoothstep(1500.0, 3500.0, r) * (1.0 - smoothstep(OUTER + 500.0, OUTER + 3000.0, r)) * (1.0 - smoothstep(HIGH + 400.0, HIGH + 2000.0, absf(flat.y)))
	if there == 0.0:
		return [Vector3.ZERO, Vector3.ZERO]
	var v := _along(flat, _rate_at(r))
	var a := _inward(flat, _rate_at(r))
	for i in LARGE.size():
		var over := p.distance_to(_where[i]) - BigRock.top_of(LARGE[i][0])
		if over < LET_GO:
			var held := 1.0 - smoothstep(HOLD, LET_GO, over)
			var middle := _back * _where[i]
			var rate := Orbits.rate(LARGE[i][1])
			v = v.lerp(_along(middle, rate), held)
			a = a.lerp(_inward(middle, rate), held)
			break
	var out := global_basis * _frame
	return [out * v * there, out * a * there]


static func _along(p: Vector3, rate: float) -> Vector3:
	return Vector3(-p.z, 0, p.x) * rate


static func _inward(p: Vector3, rate: float) -> Vector3:
	return Vector3(-p.x, 0, -p.z) * rate * rate


func _rate_at(r: float) -> float:
	const EDGE := 60.0 # half of one goes over into the next
	var sum := 0.0
	for at: float in [r - EDGE, r, r + EDGE]:
		var i := _ring_at(at)
		sum += _rings[i].rate if i >= 0 else Orbits.rate(at)
	return sum / 3.0


## Lets a body that never moves by itself go round with one of the larger asteroids, by its number in LARGE.
func carry(body: Fixed, large: int) -> void:
	body.moves()
	_riders.append([body, large, body.position - transform * _where[large]])


## Puts the rings and the larger asteroids where they are now.
func _turn() -> void:
	for i in LARGE.size():
		_where[i] = place_of(LARGE[i], clock).origin
	for ring in _rings:
		var round_and := Basis(Vector3.UP, -fmod(ring.rate * clock, TAU))
		ring.node.transform = Transform3D(_frame * round_and, Vector3.ZERO) if ring.moon_of < 0 else Transform3D(round_and, _where[ring.moon_of])
	for d: Array in _dust:
		d[0].transform = Transform3D(_frame * Basis(Vector3.UP, -fmod(d[1] * clock, TAU)), Vector3.ZERO)


func step(delta: float) -> void:
	clock += delta
	_turn()
	for r: Array in _riders:
		if is_instance_valid(r[0]):
			var flat := _back * _where[r[1]]
			var pace := basis * _frame * _along(flat, Orbits.rate(LARGE[r[1]][1]))
			# Places so far from Ceres are only known to a centimetre. From one step to the next that would shake whoever stands on it.
			var place: Vector3 = transform * _where[r[1]] + r[2]
			var smooth: Vector3 = r[0].position + pace * delta
			r[0].go_to(smooth.lerp(place, 0.02) if smooth.distance_to(place) < 0.3 else place, pace)
	const TURNS := 4 # each rock has its turn once in so many steps
	for i in range(Engine.get_physics_frames() % TURNS, _live.size(), TURNS):
		_hold(_live[i], delta * TURNS, delta)
	_look_around()


## Keeps a real rock on its orbit, or draws it back there. A knock can still throw it out for a while.
## The push for `delta` seconds is given in one step of `step_time`.
func _hold(o: Dictionary, delta: float, step_time: float) -> void:
	var ship: Variant = o.ship
	if not is_instance_valid(ship) or ship.freeze or ship == flight.astronaut.tools.hand.held:
		return
	var goal := home_of(o)
	var off: Vector3 = goal * ship.center_of_mass - ship.world_center()
	var far := off.length()
	var wanted := _pace_of(o, goal * ship.center_of_mass) + off.normalized() * minf(minf(BACK, far * 0.4), sqrt(DRAWN * far))
	ship.apply_central_force((wanted - ship.linear_velocity).limit_length(DRAWN * delta) * ship.mass / step_time)


## How fast the orbit of a rock goes, at its place in the world.
func _pace_of(o: Dictionary, place: Vector3) -> Vector3:
	var ring: Dictionary = o.ring
	if ring.moon_of < 0:
		return basis * _frame * _along(_back * (transform.affine_inverse() * place), ring.rate)
	var rate := Orbits.rate(LARGE[ring.moon_of][1])
	return basis * (_frame * _along(_back * _where[ring.moon_of], rate) + _along(transform.affine_inverse() * place - _where[ring.moon_of], ring.rate))


func _spin_of(o: Dictionary) -> Vector3:
	return basis * ((_frame.y if o.ring.moon_of < 0 else Vector3.UP) * -o.ring.rate)


# --- Near people --------------------------------------------------------------------

## Where everybody is who makes things near them real, the player first.
func people() -> PackedVector3Array:
	var out := PackedVector3Array()
	for one: Variant in _people:
		if is_instance_valid(one) and (one is Astronaut or not one.parts.is_empty()):
			out.append(one.world_center() if one is Ship else one.global_position)
	return out


## Puts one rock at a time in the hands of the physics engine, or takes it back.
func _look_around() -> void:
	if flight == null or not flight.active:
		return
	var step_now := Engine.get_physics_frames()
	if step_now % 6 == 0 or _people.is_empty():
		_people = [flight.astronaut]
		_people.append_array(flight.ships().filter(func(s: Ship) -> bool: return s.has_type("core")))
	var here_are := people()
	if step_now % 20 == 0 or _close.is_empty():
		_find_close(here_are)
	if step_now % 30 == 0:
		_tell_region()
	for i in mini(80 if here_are.size() < 5 else 40, _close.size()): # rocks looked at in a step
		_next = (_next + 1) % _close.size()
		var o := _close[_next]
		if o.gone:
			continue
		var real: bool = o.ship != null
		if real and not is_instance_valid(o.ship): # nothing is left of it
			o.ship = null
			o.gone = true
			_live.erase(o)
			continue
		var here: Vector3 = o.ship.world_center() if real else home_of(o).origin
		var gap := INF
		for p in here_are:
			gap = minf(gap, p.distance_to(here))
		if real:
			if gap > FAR and (gap > FORGET or untouched(o)):
				_put_back(o)
				return
		elif gap < NEAR:
			_wake(o)
			return
		else:
			var near := here_are[0].distance_to(here)
			if o.node == null and near < LOOK:
				o.node = _looks(_skins[o.shape][o.size], o.size, ore_of(o).material())
				o.node.transform = o.at
				o.ring.node.add_child(o.node)
				_show_far(o, false)
			elif o.node != null and near > LOOK + 60.0:
				_drop_node(o)
				_show_far(o, true)


## Notes the rocks that have to be looked at soon: around people, and what was drawn or real up to now.
func _find_close(people: PackedVector3Array) -> void:
	var seen := {}
	for o in _close:
		if o.node != null:
			seen[o.number] = o
	for o in _live:
		seen[o.number] = o
	for i in people.size():
		for o in _rocks_near(to_local(people[i]), LOOK if i == 0 else NEAR):
			seen[o.number] = o
	_close.assign(seen.values())


func _wake(o: Dictionary) -> void:
	var part: Part = _kinds[o.shape][o.size].copy()
	part.ore = ore_of(o)
	var ship := Ship.new()
	ship.add_part(part)
	ship.refresh()
	o.ship = ship
	ship.in_orbit = true
	var at := home_of(o)
	flight.take_in(ship, at)
	ship.linear_velocity = _pace_of(o, at * ship.center_of_mass)
	ship.angular_velocity = _spin_of(o)
	_live.append(o)
	if o.node:
		_drop_node(o)
	else:
		_show_far(o, false)


func _drop_node(o: Dictionary) -> void:
	o.node.queue_free()
	o.node = null


func _put_back(o: Dictionary) -> void:
	o.gone = not whole(o)
	if not o.gone:
		o.at.basis = (o.ring.node.transform.affine_inverse() * transform.affine_inverse() * o.ship.transform).basis.orthonormalized()
		_show_far(o, true)
	o.ship.queue_free()
	o.ship = null
	_live.erase(o)


## Whether nobody dug at a real one.
func whole(o: Dictionary) -> bool:
	var ship: Ship = o.ship
	return ship.parts.size() == 1 and ship.parts[0].chunks.is_empty() and ship.parts[0].solids.size() == _kinds[o.shape][o.size].solids.size()


## Whether a real one is still just like its copy, on its orbit.
func untouched(o: Dictionary) -> bool:
	return whole(o) and o.ship.global_position.distance_to(home_of(o).origin) < 2.0


## Says where you are when you come into another region.
func _tell_region() -> void:
	var now := region_at(flight.astronaut.global_position)
	if now == _region:
		return
	if now >= 0 and _region > -2:
		flight.message.emit("%s: %s" % [REGIONS[now].name, REGIONS[now].says])
	_region = now
