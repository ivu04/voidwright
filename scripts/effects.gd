class_name Effects
extends Node3D
## Explosions, sparks and debris.

const MAX_BURSTS := 24
const MAX_DEBRIS := 160
const DEBRIS_LIFE := 14.0

var _bursts := 0
var _pieces: Array[Dictionary] = []
var _breaking: Array[Dictionary] = [] # devices that a worker cuts into shards, see wreck()
var _sparks := {} # colour -> material, so a barrage does not make hundreds of them


func burst(at: Vector3, scale_factor: float, color := Color(1.0, 0.55, 0.2)) -> void:
	if _bursts >= MAX_BURSTS:
		return
	_bursts += 1
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = int(clampf(14.0 * scale_factor, 8.0, 60.0))
	p.lifetime = 0.7 + 0.3 * scale_factor
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 2.0 * scale_factor
	p.initial_velocity_max = 9.0 * scale_factor
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.2
	var fade := Curve.new()
	fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	p.scale_amount_curve = fade
	var chunk := BoxMesh.new()
	chunk.size = Vector3.ONE * 0.09 * sqrt(scale_factor)
	chunk.material = _spark(color)
	p.mesh = chunk
	add_child(p)
	p.global_position = at
	p.emitting = true
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 5.0 * scale_factor
	light.omni_range = 7.0 * scale_factor
	p.add_child(light)
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.3)
	tween.tween_interval(p.lifetime + 0.3)
	tween.tween_callback(func() -> void:
		_bursts -= 1
		p.queue_free())


func _spark(color: Color) -> Material:
	if not _sparks.has(color):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 3.0
		_sparks[color] = mat
	return _sparks[color]


## The short flash at the muzzle of a hand weapon.
func flash(at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.4)
	light.light_energy = 2.5
	light.omni_range = 5.0
	add_child(light)
	light.global_position = at
	var tween := create_tween()
	tween.tween_property(light, "light_energy", 0.0, 0.07)
	tween.tween_callback(light.queue_free)


## A small tumbling shard. It is only for show and does not collide.
func debris(mesh: Mesh, at: Transform3D, velocity: Vector3, life := DEBRIS_LIFE) -> void:
	if _pieces.size() >= MAX_DEBRIS:
		_pieces.pop_front().node.queue_free()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.set_instance_shader_parameter("part_size", mesh.get_meta("size", Vector3.ONE))
	node.set_instance_shader_parameter("part_shift", mesh.get_meta("shift", Vector3.ZERO))
	Coat.show(node, mesh.get_meta("coat", []), mesh.get_meta("plating", 0))
	add_child(node)
	node.global_transform = at
	node.reset_physics_interpolation()
	_pieces.append({"node": node, "v": velocity, "age": DEBRIS_LIFE - life,
		"axis": Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1) + 0.01).normalized(), "spin": randf_range(0.5, 6.0)})


## Breaks up what is left of a device. Until the shards are ready, a moment later, its mesh stays in sight.
func wreck(part: Part, at: Transform3D, velocity: Vector3, from: Vector3) -> void:
	if part.node == null:
		return
	var skins := Wreck.skins_of(part)
	var still := Node3D.new()
	for path: String in skins:
		var node := MeshInstance3D.new()
		node.mesh = part.worn[path].mesh if part.worn.has(path) else (part.node if path.is_empty() else part.node.get_node(path) as MeshInstance3D).mesh
		node.transform = skins[path][1]
		still.add_child(node)
	add_child(still)
	still.global_transform = at
	still.reset_physics_interpolation()
	var job := {"skins": skins, "count": clampi(roundi(8.0 + part.size.length() * 3.0), 6, 22), "now": Part.clock}
	_breaking.append({"job": job, "node": still, "v": velocity, "from": from, "task": WorkerThreadPool.add_task(Wreck.burst.bind(job))})


func _end_wreck(b: Dictionary) -> void:
	var at: Transform3D = b.node.global_transform
	b.node.queue_free()
	for shard: Array in b.job.shards:
		var out: Vector3 = (shard[1] as Vector3).normalized() + (shard[1] - b.from).normalized() * 0.5 + Vector3(randfn(0, 0.3), randfn(0, 0.3), randfn(0, 0.3))
		debris(shard[0], at * Transform3D(Basis(), shard[1]), b.v + at.basis * out * randf_range(1.2, 4.0))


func _exit_tree() -> void:
	for b in _breaking:
		WorkerThreadPool.wait_for_task_completion(b.task)
	_breaking.clear()


func clear() -> void:
	for b in _breaking:
		WorkerThreadPool.wait_for_task_completion(b.task)
		b.node.queue_free()
	_breaking.clear()
	for p in _pieces:
		p.node.queue_free()
	_pieces.clear()


func _physics_process(delta: float) -> void:
	for b: Dictionary in _breaking.duplicate():
		b.node.global_position += b.v * delta
		if WorkerThreadPool.is_task_completed(b.task):
			WorkerThreadPool.wait_for_task_completion(b.task)
			_breaking.erase(b)
			_end_wreck(b)
	var alive: Array[Dictionary] = []
	for p in _pieces:
		p.age += delta
		if p.age > DEBRIS_LIFE:
			p.node.queue_free()
			continue
		p.node.global_position += p.v * delta
		p.node.rotate(p.axis, p.spin * delta)
		if p.age > DEBRIS_LIFE - 1.0:
			p.node.scale = Vector3.ONE * maxf(DEBRIS_LIFE - p.age, 0.01)
		alive.append(p)
	_pieces = alive
