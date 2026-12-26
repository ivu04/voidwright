class_name PartBlocks
extends RefCounted
## Finds the parts of a ship that a shot meets, or that are close to a place, without going
## through all of them. The parts are sorted into blocks by where their middle is, and every
## block knows the box around its parts. Ship keeps this up to date, see touch() and drop().

const LEAST := 60 # parts; going through fewer is just as quick
const SIZE := 3.0 # metres

var ship: Ship
var _blocks := {} # Vector3i -> {Part: true}
var _boxes := {} # Vector3i -> AABB
var _where := {} # Part -> Vector3i
var _stale := {} # blocks whose box is out of date


func _init(of: Ship) -> void:
	ship = of
	for part in ship.parts:
		touch(part)


## A part is new, has moved or has changed.
func touch(part: Part) -> void:
	var key := Vector3i((part.xform.origin / SIZE).floor())
	var before: Variant = _where.get(part)
	if before != key:
		if before != null:
			drop(part)
		if not _blocks.has(key):
			_blocks[key] = {}
		_blocks[key][part] = true
		_where[part] = key
	_stale[key] = true


## A part is gone.
func drop(part: Part) -> void:
	if not _where.has(part):
		return
	var key: Vector3i = _where[part]
	_where.erase(part)
	_blocks[key].erase(part)
	_stale[key] = true


## The parts whose block a ray goes through, in ship space.
func on_ray(from: Vector3, dir: Vector3) -> Array:
	_freshen()
	var out := []
	for key: Vector3i in _boxes:
		if (_boxes[key] as AABB).intersects_ray(from, dir) != null:
			out.append_array(_blocks[key].keys())
	return out


## The parts whose block comes this close to one of these places in the ship.
func close_to(places: Array, reach: float) -> Array:
	_freshen()
	var out := []
	for key: Vector3i in _boxes:
		var box: AABB = _boxes[key]
		for at: Vector3 in places:
			if at.distance_squared_to(at.clamp(box.position, box.end)) <= reach * reach:
				out.append_array(_blocks[key].keys())
				break
	return out


func _freshen() -> void:
	if _where.size() != ship.parts.size():
		_blocks.clear()
		_where.clear()
		_boxes.clear()
		_stale.clear()
		for part in ship.parts:
			touch(part)
	for key: Vector3i in _stale:
		var here: Dictionary = _blocks[key]
		if here.is_empty():
			_blocks.erase(key)
			_boxes.erase(key)
			continue
		var box := AABB()
		var first := true
		for part: Part in here:
			var own := part.xform * part.bounds
			box = own if first else box.merge(own)
			first = false
		_boxes[key] = box.grow(0.02)
	_stale.clear()
