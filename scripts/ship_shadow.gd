class_name ShipShadow
extends RefCounted
## What casts the shadows of a ship: a few simple meshes in place of every single part. A ship
## does not bend, so they are only made when it turns up, and again where it was hit or built on.
##
## The ship is divided into blocks, one mesh for each. They are solid shapes without any detail,
## and it is their far side that casts the shadow. So the real parts inside them stay lit.
## Plates look just like their solids, so both sides of them do, or light would get in at the seams.
## Until its block is ready a part casts its own shadow.

const LEAST := 20 # parts; a smaller piece is cheap enough
const BLOCK := 8.0 # metres
const WAIT := 0.8 # seconds after a change, so that one burst does not make them again for each round
const ON := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
const OFF := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
const NEVER := ["glass", "grate", "rock", "antenna"] # they let light through, or are too fine for this

static var _paint: StandardMaterial3D

var ship: Ship
var _blocks := {} # Vector3i -> {"parts": {Part: true}, "node": MeshInstance3D or null}
var _where := {} # Part -> Vector3i
var _loose := {} # parts that move on hinges: they cast their own shadows
var _stale := {} # blocks to make again
var _corners := {} # Part -> its triangles in the ship, while they still hold
var _wait := 0.0
var _task := -1
var _job := []


func _init(of: Ship) -> void:
	ship = of
	for part in ship.parts:
		touch(part)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


## Whether a part is in the simple meshes.
func takes(part: Part) -> bool:
	return not (part.type in NEVER or part.type in Parts.MOUNT_FACE or ShipLight.is_light(part.type)
		or part.type in Swivel.TYPES or part.type in Pdc.TYPES or _loose.has(part))


## A part is new, or looks different.
func touch(part: Part) -> void:
	if not takes(part):
		return
	var key := Vector3i((part.xform.origin / BLOCK).floor())
	if _where.get(part, key) != key:
		drop(part)
	if not _blocks.has(key):
		_blocks[key] = {"parts": {}, "node": null}
	_blocks[key].parts[part] = true
	_where[part] = key
	_corners.erase(part)
	_mark(key)


## A part is gone.
func drop(part: Part) -> void:
	_loose.erase(part)
	if _where.has(part):
		var key: Vector3i = _where[part]
		_where.erase(part)
		_corners.erase(part)
		_blocks[key].parts.erase(part)
		_mark(key)


## A part has begun to move on a hinge.
func loosen(part: Part) -> void:
	if _loose.has(part):
		return
	drop(part)
	_loose[part] = true
	if part.node and not part.type in Parts.MOUNT_FACE and not ShipLight.is_light(part.type):
		part.node.cast_shadow = ON


func _mark(key: Vector3i) -> void:
	if _stale.is_empty():
		_wait = WAIT
	_stale[key] = true


func step(delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show()
	if _stale.is_empty():
		return
	_wait -= delta
	if _wait <= 0.0:
		_take_down()
		_task = WorkerThreadPool.add_task(_work.bind(_job), true) # ahead of the long strength checks: a ship that goes away waits for this


## Makes everything at once.
func make() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_show()
	_take_down()
	_work(_job)
	_show()


## Notes what the worker needs to know. It must not touch the ship itself.
func _take_down() -> void:
	_job = []
	for key: Vector3i in _stale:
		var list := []
		for part: Part in _blocks[key].parts:
			if _corners.has(part):
				list.append([_corners[part]])
			elif not part.empty():
				var beam: bool = part.whole and part.type in Structure.BEAMS
				list.append([null, part.xform, part.bounds if beam else null, part.pieces().duplicate(), part.type in Parts.HULL, part])
				_corners[part] = null # filled in by _show(), unless it changes before that
		_job.append({"key": key, "parts": _blocks[key].parts.keys(), "list": list})
	_stale.clear()


func _show() -> void:
	for made: Dictionary in _job:
		for p: Array in made.list:
			if p.size() > 1 and _corners.has(p[5]):
				_corners[p[5]] = p[0]
		var block: Dictionary = _blocks[made.key]
		if block.node == null:
			block.node = MeshInstance3D.new()
			block.node.name = "Shadow"
			block.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			block.node.material_override = paint()
			ship.add_child(block.node)
			if ship.far:
				FarShip.hide_behind(block.node)
		if made.points.is_empty():
			block.node.mesh = null
		else:
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = made.points
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			block.node.mesh = mesh
		for part: Part in made.parts:
			if part.node and _where.get(part) == made.key:
				part.node.cast_shadow = OFF
	_job = []


static func _work(job: Array) -> void:
	for block: Dictionary in job:
		var points := PackedVector3Array()
		for p: Array in block.list:
			if p[0] == null:
				var own := PackedVector3Array()
				if p[2] != null:
					_add(own, Convex.from_box(p[2]), p[1], false)
				else:
					for solid: Convex in p[3]:
						_add(own, solid, p[1], p[4])
				p[0] = own
			points.append_array(p[0])
		block["points"] = points


## Leaves the solid as it is, since other threads may be reading it.
static func _add(points: PackedVector3Array, solid: Convex, at: Transform3D, both: bool) -> void:
	for i in solid.faces.size():
		var f := at * PackedVector3Array(solid.faces[i])
		var flip := (f[1] - f[0]).cross(f[2] - f[0]).dot(at.basis * solid.planes[i].normal) > 0.0 # front faces are clockwise
		for k in range(1, f.size() - 1):
			points.append(f[0])
			points.append(f[k + 1] if flip else f[k])
			points.append(f[k] if flip else f[k + 1])
			if both:
				points.append(f[0])
				points.append(f[k] if flip else f[k + 1])
				points.append(f[k + 1] if flip else f[k])


static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.cull_mode = BaseMaterial3D.CULL_FRONT
		_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _paint
