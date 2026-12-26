class_name Beads
extends Node3D
## The weld beads of a ship, as they look. They are drawn in blocks of a few metres, so that
## only the ones close to the camera show every ripple: a big ship has thousands of them, and
## a bead is thinner than a pixel from across a hangar. A block is only made again when a
## bead in it changed.

const BLOCK := 6.0 # metres
const GONE := 90.0 # metres; a bead is a third of a pixel wide there

var _blocks := {} # Vector3i -> MultiMeshInstance3D
var _known := {} # Vector3i -> what the beads in it add up to
var _task := -1
var _job := {}
var _next: Variant = null # welds to show once the job is done


func _exit_tree() -> void:
	_wait()
	_next = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait()


func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		_wait()
		_show()
	if _next == null:
		set_process(false)
		return
	_job = {"welds": _next, "known": _known.duplicate()}
	_next = null
	_task = WorkerThreadPool.add_task(_work.bind(_job), true)


## Shows these welds at once.
func draw(welds: Array[Dictionary]) -> void:
	_wait()
	_next = null
	_job = {"welds": welds, "known": _known}
	_work(_job)
	_show()


## Shows them a few frames later, worked out on a worker thread: for a ship under fire.
## Nobody may change these welds in the meantime, only replace them.
func draw_soon(welds: Array[Dictionary]) -> void:
	if not is_inside_tree():
		draw(welds)
		return
	_next = welds.duplicate()
	set_process(true)


## Everything there is to see, for those who paint it in another way.
func blocks() -> Array:
	return _blocks.values()


func _wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _work(job: Dictionary) -> void:
	var lists := {}
	var sums := {}
	for w: Dictionary in job.welds:
		var from: Vector3 = w.from
		var to: Vector3 = w.to
		var at := Vector3i(((from + to) / (2.0 * BLOCK)).floor())
		var sum := hash([from, to, w.r, w.born, w.done])
		if lists.has(at):
			lists[at].append(w)
			sums[at] = (sums[at] * 31 + sum) & 0xFFFFFFFFFFFF
		else:
			lists[at] = [w]
			sums[at] = sum
	var made := {}
	for at: Vector3i in lists:
		if job.known.get(at) != sums[at]:
			made[at] = Weld.buffer(lists[at])
	job["sums"] = sums
	job["made"] = made


func _show() -> void:
	var made: Dictionary = _job.made
	for at: Vector3i in _blocks.keys():
		if not _job.sums.has(at):
			_blocks[at].queue_free()
			_blocks.erase(at)
	for at: Vector3i in made:
		var node: MultiMeshInstance3D = _blocks.get(at)
		if node == null:
			node = MultiMeshInstance3D.new()
			node.multimesh = MultiMesh.new()
			node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			node.multimesh.use_custom_data = true
			node.multimesh.use_colors = true
			node.multimesh.mesh = Weld.mesh()
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = GONE
			add_child(node)
			_blocks[at] = node
		var many := node.multimesh
		many.instance_count = made[at][0].size() / Weld.FLOATS
		many.buffer = made[at][0]
		many.custom_aabb = made[at][1]
	_known = _job.sums
	_job = {}
