class_name FarShip
extends RefCounted
## What a ship looks like from far away: one simple mesh in place of a thousand parts. The
## parts are still there and only drawn when the camera is close, see Node3D.visibility_parent.
## Plates keep their exact outline and their paint, and holes show too. Devices are a few plain
## solids in their own average color. Lights stay as they are.
##
## Only so many parts are drawn in full, see Detail. The closest ships come first, and the
## ones past the limit look like this from any distance.

const LEAST := 20 # parts; a smaller ship is cheap enough
const NEAREST := 260.0 # metres; a pixel is about 20 cm there
const RADII := 6.5 # or this many times the size of the ship, if that is more
const SETTLE := 1.5 # seconds without a change before it is made again
const LOOK := 0.4 # seconds between looks at the distance
const NEVER := 1e7 # metres
const COUNT_EVERY := 0.4 # seconds between counting them
const KEEP := 0.8 # a ship that is drawn in full counts as this much closer, or two of them would take turns
const ALWAYS := 0.01 # metres; 0 would mean no limit at all
const SEAMS := Color(0.5, 0.48, 0.48) # what the seams and the shine of painted plates come to
const GAPS := 0.6 # devices have dark gaps that their solids do not

static var _paint: StandardMaterial3D
static var _colors := {} # type of device -> Color
static var _all: Array[WeakRef] = [] # of FarShip
static var _counted := 0 # milliseconds

var ship: Ship
var node := MeshInstance3D.new()
var _mesh := ArrayMesh.new()
var _revision := -1
var _seen := -1
var _wait := 0.0
var _quiet := 0.0
var _task := -1
var _job := {}
var _over := false # past the limit


func _init(of: Ship) -> void:
	ship = of
	_all.append(weakref(self))
	node.name = "Far"
	node.mesh = _mesh # always this one: a new mesh would make the renderer go through all parts
	node.visibility_range_begin = NEVER
	ship.add_child(node)
	for part in ship.parts:
		if part.node and takes(part):
			hide_behind(part.node)
	if ship._tubes:
		hide_behind(ship._tubes)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


## Metres from the camera where it takes over.
func reach() -> float:
	return maxf(NEAREST, ship.radius() * RADII)


## Makes a part, or anything else on the ship, give way to the far model.
static func hide_behind(thing: Node3D) -> void:
	thing.visibility_parent = NodePath("../Far")


static func takes(part: Part) -> bool:
	return not ShipLight.is_light(part.type) and part.type != "antenna"


## Whether it is drawn as one simple mesh even close up.
func is_over() -> bool:
	return _over and _revision >= 0


## Shares out the parts that may be drawn in full. The ship the player is in or on always gets its own.
static func share(camera: Camera3D, own: Ship) -> void:
	var near := []
	_all = _all.filter(func(r: WeakRef) -> bool: return r.get_ref() != null)
	for r in _all:
		var far: FarShip = r.get_ref()
		var s := far.ship
		if not s.is_inside_tree() or s.parts.size() < LEAST:
			continue
		var gap := camera.global_position.distance_to(s.world_center()) - s.radius()
		if gap > far.reach():
			far._put_over(false) # simple anyway, because of the distance
			continue
		near.append([-INF if s == own else gap * (1.0 if far._over else KEEP) if gap > 0.0 else gap, far])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var sum := 0
	var short := false
	for i in near.size():
		var far: FarShip = near[i][1]
		sum += far.ship.parts.size()
		far._put_over(i > 0 and sum > Detail.parts)
		short = short or far._over
	Detail.watch(camera.get_viewport(), sum, short)


func _put_over(on: bool) -> void:
	if _over == on:
		return
	_over = on
	_wait = 0.0
	_set_begin()


func _set_begin() -> void:
	var begin := NEVER if _revision < 0 else ALWAYS if _over else reach()
	if not is_equal_approx(node.visibility_range_begin, begin):
		node.visibility_range_begin = begin


func _share_soon() -> void:
	var now := Time.get_ticks_msec()
	if now - _counted < COUNT_EVERY * 1000.0 or not ship.is_inside_tree():
		return
	_counted = now
	var camera := ship.get_viewport().get_camera_3d()
	if camera == null:
		return
	var astronaut := camera.get_parent() as Astronaut
	var own: Ship = null
	if astronaut:
		own = astronaut.seat_ship if astronaut.seated() else astronaut.ship
	share(camera, own if is_instance_valid(own) else null)


func step(delta: float) -> void:
	_share_soon()
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show()
	if ship._revision != _seen:
		_seen = ship._revision
		_quiet = 0.0
	_quiet += delta
	_wait -= delta
	if _wait > 0.0 or _revision == ship._revision or _quiet < SETTLE:
		return
	_wait = LOOK
	if ship.parts.size() < LEAST or not ship.is_inside_tree():
		return
	var camera := ship.get_viewport().get_camera_3d()
	if not _over and camera and camera.global_position.distance_to(ship.global_position) < reach() * 0.6:
		return
	make()


func make(at_once := false) -> void:
	var list := []
	for part in ship.parts:
		if takes(part) and not part.empty():
			var beam: bool = part.whole and part.type in Structure.BEAMS
			list.append([part.xform, part.bounds if beam else null, part.pieces() if part.type != "rock" else part.solids.duplicate(), colors(part)])
	_job = {"parts": list, "revision": ship._revision}
	if at_once:
		_work(_job)
		_show()
	else:
		_task = WorkerThreadPool.add_task(_work.bind(_job), true) # ahead of the long strength checks: a ship that goes away waits for this


func _show() -> void:
	if _job.has("arrays"):
		_mesh.clear_surfaces()
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _job.arrays)
		_mesh.surface_set_material(0, paint())
		_revision = _job.revision
		_set_begin()
	_job = {}


## The colors of its upper side and edges, and of the side below.
static func colors(part: Part) -> Array:
	var plain := Color("8f9296")
	match part.type:
		"glass": plain = Color("4d5f66")
		"armor": plain = Color("c9b27a")
		"rock": plain = Color("6b6257")
	if not Parts.is_structure(part.type):
		plain = _color_of(part)
	if part.plating > 0:
		plain = Coat.FAR[part.plating]
	var out := [plain, plain]
	if Parts.is_structure(part.type) and not part.coat.is_empty():
		for i in 2:
			if part.coat[i] != null:
				out[i] = (part.coat[i][0] as Color).lerp(SEAMS, 0.4)
	return out


## The average color of a device, by how much there is to see of each.
static func _color_of(part: Part) -> Color:
	if not _colors.has(part.type):
		var sum := Vector3.ZERO
		var all := 0.0
		var mesh := part.mesh()
		for i in mesh.get_surface_count():
			var paint := mesh.surface_get_material(i) as BaseMaterial3D
			var c := paint.albedo_color.srgb_to_linear() if paint and not paint.albedo_texture else Color(0.12, 0.1, 0.1)
			var arrays := mesh.surface_get_arrays(i)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array(range(points.size()))
			var area := 0.0
			for k in range(0, index.size() - 2, 3):
				area += (points[index[k + 1]] - points[index[k]]).cross(points[index[k + 2]] - points[index[k]]).length()
			sum += Vector3(c.r, c.g, c.b) * area
			all += area
		sum /= maxf(all, 1e-6)
		_colors[part.type] = (Color(sum.x, sum.y, sum.z) * GAPS).linear_to_srgb()
	return _colors[part.type]


static func _work(job: Dictionary) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	for p: Array in job.parts:
		var some := PackedVector3Array()
		var ways := PackedVector3Array()
		if p[1] != null:
			Convex.from_box(p[1]).add_triangles(some, ways)
		else:
			for solid: Convex in p[2]:
				solid.add_triangles(some, ways)
		var up: Color = p[3][0]
		var down: Color = p[3][1]
		for way in ways:
			tints.append(down if way.y < -0.5 else up)
		points.append_array((p[0] as Transform3D) * some)
		normals.append_array(Transform3D((p[0] as Transform3D).basis) * ways)
	if points.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	job["arrays"] = arrays


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.metallic = 0.4
		_paint.roughness = 0.45
	return _paint
