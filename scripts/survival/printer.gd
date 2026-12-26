class_name Printer
extends Node3D
## The four robots in the hangar, and the way they print a ship: first it stands there as a
## hologram, then they print all of it at once, from the bottom up.
## Two bridges roll along the rails under the roof. Two robots hang from each on masts that
## come down with the work, so that the arms can be short.
## Lives in the space of Station.HANGAR, which moves with the hangar.

signal done(ship: Ship)
signal mended(ship: Ship)

const SIZE := 0.55 # of the robots, next to how they are modelled
const RAIL := 16.15 # height of the rails under the roof
const RAILS: Array[float] = [-30.0, -10.0]
const RAIL_FROM := 62.0 # how far the bridges can go
const RAIL_TO := 91.0
const APART := 3.6 # metres between the two bridges, and between two robots on one
const HANG := 15.62 # height of the trolleys on the bridges
const REACH_FROM := -28.3 # how far the trolleys can go
const REACH_TO := -11.7
const MAST := 14.85 # where the masts begin
const SHOULDER := -1.35 * SIZE # from the end of the mast to the joint
const HIGHEST := 14.1 # and lowest place of that joint
const LOWEST := 6.4
const ABOVE := 3.3 # metres it stays above the layer
const UPPER := 7.2 * SIZE # metres, lengths of the arm
const FORE := 8.2 * SIZE # to the tip of the torch
const HOMES: Array[Vector3] = [Vector3(64.6, 11.6, -25.5), Vector3(88.4, 11.6, -25.5), Vector3(64.6, 11.6, -14.5), Vector3(88.4, 11.6, -14.5)] # where the tips rest
const BED := Vector3(76.5, 0.0, -20.0)
const LIMIT := Vector3(16.0, 9.0, 21.0) # width, height and length of a ship that fits
const CLEAR := 0.7 # metres between the platform and the ship
const APPEAR := 3.5 # seconds before the robots start
const LEAVE := 3.0
const TRACE_SPEED := 2.4 # m/s of a torch along its line
const TIP_SPEED := 7.5
const RAIL_SPEED := 2.6
const MAST_SPEED := 2.0

static var _torch: StandardMaterial3D
static var _spark: StandardMaterial3D

var ship: Ship # what is being printed, or null
var mending := false # it is a ship that was there already and gets back what it lost, see mend()
var _from := Transform3D() # where that ship was, and where it is worked on, in the space of the printer
var _goal := Transform3D()
var _covered: Array[Part] = [] # its new parts
var sound: Sound
var stage := "" # "", "show", "print", "leave"
var level := 0.0 # height of the layer that is being printed
var time := 0.0 # in this stage
var length := 1.0 # of this stage
var _robots: Array[Dictionary] = []
var _floor := 3.0
var _bridges: Array[Node3D] = []
var _boxes := [] # [part, lowest, highest] each
var _plan: Array[float] = [] # heights at even steps in time
var _materials := {} # material -> what stands in for it while printing
var _plane := 0.0
var _beads: Array[Dictionary] = [] # welds not shown yet, lowest first
var _bead_wait := 0.0
var _hum: AudioStreamPlayer3D
var _loud := 0.0
var _cooling := 0.0
var _tick := 0.0
var _dice := RandomNumberGenerator.new()


func _ready() -> void:
	for i in 2:
		_bridges.append(_make_bridge(HOMES[i].x))
	for i in 4:
		_robots.append(_make_robot(i))
	for i in 60: # let the arms come to where they rest
		_move_robots(0.1)


func busy() -> bool:
	return ship != null


## How far along it is, 0..1.
func progress() -> float:
	match stage:
		"show": return 0.0
		"print": return time / length
	return 1.0


## Why a ship can't be made here, or "".
static func objection(model: Ship) -> String:
	if model.parts.is_empty():
		return "The design is empty"
	if not model.has_type("core"):
		return "It needs a core"
	if model.groups().size() > 1:
		return "Not everything is welded together"
	var box := box_of(model)
	if box.size.x > LIMIT.x or box.size.y > LIMIT.y or box.size.z > LIMIT.z:
		return "Too large for the hangar: %.0f × %.0f × %.0f m, and it takes %.0f × %.0f × %.0f m" % [box.size.x, box.size.y, box.size.z, LIMIT.x, LIMIT.y, LIMIT.z]
	return ""


static func box_of(model: Ship) -> AABB:
	var box := AABB()
	for part in model.parts:
		var b := part.xform * part.bounds
		box = b if box.size == Vector3.ZERO else box.merge(b)
	return box


## Where a ship stands on the platform, nose towards the launch deck.
func berth(model: Ship) -> Transform3D:
	var box := box_of(model)
	var turn := Basis(Vector3.UP, -PI / 2.0)
	var middle := box.get_center()
	return Transform3D(turn, Vector3(BED.x, _floor + CLEAR + box.size.y / 2.0, BED.z) - turn * middle)


## Begins to print a ship. It is ours until `done`.
func start(model: Ship) -> void:
	ship = model
	ship.freeze = true
	ship.collision_layer = 0
	ship.collision_mask = 0
	ship.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ship.transform = berth(ship)
	_goal = ship.transform
	add_child(ship)
	ship.set_physics_process(false)
	_boxes = []
	_materials = {}
	var low := INF
	for part in ship.parts:
		var box := ship.transform * part.xform * part.bounds
		_boxes.append([part, box.position.y, box.end.y])
		low = minf(low, box.position.y)
		_cover(part.node)
	if ship._tubes:
		_cover(ship._tubes)
	_beads = ship.welds.duplicate()
	_beads.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (ship.transform * a.from).y > (ship.transform * b.from).y)
	ship.welds.clear()
	ship.draw_welds()
	_plan = _pace(_boxes)
	_plane = low - 0.1
	level = low
	_go("show")
	_play("charge", ship.position, 0.0)


## Puts back what a ship has lost by its blueprint. It stays in the world, but nobody can fly it
## until `mended`. What is new is there at once and only looks as if it was still to be printed.
func mend(model: Ship) -> void:
	ship = model
	mending = true
	ship.set_meta("mending", true)
	ship.freeze = true
	ship.trigger = false
	ship.cruise = 0.0
	ship.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_from = (global_transform.affine_inverse() * ship.global_transform).orthonormalized()
	_covered = ship.plan.restore_all(ship)
	_goal = _from
	var box := box_of(ship)
	if box.size.x <= LIMIT.x and box.size.y <= LIMIT.y and box.size.z <= LIMIT.z:
		_goal = berth(ship)
		if _goal.basis.z.dot(_from.basis.z) < 0.0: # its nose stays on the side where it is
			var middle := _goal * box.get_center()
			var turn := Basis(Vector3.UP, PI) * _goal.basis
			_goal = Transform3D(turn, middle - turn * box.get_center())
	_boxes = []
	_materials = {}
	_beads = []
	for part in _covered:
		var b := _goal * part.xform * part.bounds
		_boxes.append([part, b.position.y, b.end.y])
		_cover(part.node)
	var own := {}
	for part in _covered:
		own[part] = true
	_beads = ship.welds.filter(func(w: Dictionary) -> bool: return own.has(w.a) or own.has(w.b))
	_beads.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (_goal * a.from).y > (_goal * b.from).y)
	_draw_beads()
	_plan = _pace(_boxes)
	level = _boxes.reduce(func(low: float, b: Array) -> float: return minf(low, b[1]), INF) if _boxes else _goal.origin.y
	_plane = level - 0.1
	_go("show")
	_play("charge", _goal.origin, 0.0)


## The welds of a ship that is mended, without those that the robots have not come to yet.
func _draw_beads() -> void:
	if ship._beads == null:
		return
	var later := {}
	for w in _beads:
		later[[w.a, w.b, w.from]] = true
	ship._beads.draw(ship.welds.filter(func(w: Dictionary) -> bool: return not later.has([w.a, w.b, w.from])))


func _finish_mending() -> void:
	var made := ship
	ship = null
	mending = false
	_beads.clear()
	_covered = []
	made.draw_welds()
	made.remove_meta("mending")
	made.freeze = false
	made.sleeping = false
	made.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	made.reset_physics_interpolation()
	made.linear_velocity = Orbits.flow(made.world_center())
	made.angular_velocity = Vector3.ZERO
	_play("release", _goal.origin, 2.0)
	mended.emit(made)


func _go(next: String) -> void:
	stage = next
	time = 0.0
	match next:
		"show": length = APPEAR
		"print": length = clampf(10.0 + sqrt(_boxes.size()) * 2.1, 12.0, 45.0) if not mending else clampf(3.0 + sqrt(_boxes.size()) * 2.5, 4.0, 45.0)
		"leave": length = LEAVE


## Heights for even steps in time: quick through thin air, slow where there is much to print.
static func _pace(boxes: Array) -> Array[float]:
	const STEP := 0.05
	const STEPS := 200
	var out: Array[float] = []
	if boxes.is_empty():
		return out
	var low := INF
	var high := -INF
	for b: Array in boxes:
		low = minf(low, b[1])
		high = maxf(high, b[2])
	var costs: Array[float] = []
	var total := 0.0
	for i in ceili((high - low) / STEP) + 1:
		var y := low + i * STEP
		var here := boxes.filter(func(b: Array) -> bool: return b[1] <= y and b[2] >= y).size()
		costs.append(0.1 if here == 0 else 0.6 + sqrt(here) * 0.35)
		total += costs[-1]
	var sum := 0.0
	var k := 0
	for i in STEPS + 1:
		while k < costs.size() - 1 and sum + costs[k] < total * i / STEPS:
			sum += costs[k]
			k += 1
		out.append(low + (k + clampf((total * i / STEPS - sum) / costs[k], 0.0, 1.0)) * STEP)
	return out


# --- How it looks -----------------------------------------------------------------------

## Dresses a part as a hologram that turns into the real thing below the layer being printed.
func _cover(node: MeshInstance3D) -> void:
	for i in node.mesh.get_surface_count():
		node.set_surface_override_material(i, _stand_in(node.mesh.surface_get_material(i)))


func _uncover(node: MeshInstance3D) -> void:
	for i in node.get_surface_override_material_count():
		node.set_surface_override_material(i, null)


func _stand_in(real: Material) -> ShaderMaterial:
	if _materials.has(real):
		return _materials[real]
	var m: ShaderMaterial
	if real is ShaderMaterial and (real as ShaderMaterial).shader.code.contains("structure.gdshaderinc"):
		m = real.duplicate()
		m.shader = _printed((real as ShaderMaterial).shader)
	else:
		m = ShaderMaterial.new()
		m.shader = preload("res://survival/print_plain.gdshader")
		var plain := real as StandardMaterial3D
		if plain:
			m.set_shader_parameter("color", plain.albedo_color)
			m.set_shader_parameter("metal", plain.metallic)
			m.set_shader_parameter("rough", plain.roughness)
			if plain.roughness_texture:
				m.set_shader_parameter("rough_map", plain.roughness_texture)
				m.set_shader_parameter("rough_channel", Vector4(0, 1, 0, 0) if plain.roughness_texture_channel == BaseMaterial3D.TEXTURE_CHANNEL_GREEN else Vector4(0, 0, 1, 0))
			m.set_shader_parameter("size", 1.0 / plain.uv1_scale.x)
			if plain.emission_enabled:
				m.set_shader_parameter("own_light", plain.emission)
				m.set_shader_parameter("own_strength", plain.emission_energy_multiplier)
		else:
			m.set_shader_parameter("color", Color(0.55, 0.52, 0.5))
			m.set_shader_parameter("metal", 0.8)
			m.set_shader_parameter("rough", 0.35)
	var ghost := ShaderMaterial.new()
	ghost.shader = preload("res://survival/hologram.gdshader")
	m.next_pass = ghost
	_materials[real] = m
	return m


static var _shaders := {}

static func _printed(real: Shader) -> Shader:
	if not _shaders.has(real):
		var s := Shader.new()
		s.code = real.code.replace("shader_type spatial;\n", "shader_type spatial;\n#define PRINT\n")
		if s.code.contains("render_mode"):
			s.code = s.code.replace("render_mode ", "render_mode cull_disabled, ")
		else:
			s.code = s.code.replace("#define PRINT\n", "#define PRINT\nrender_mode cull_disabled;\n")
		_shaders[real] = s
	return _shaders[real]


func _show_layers() -> void:
	var up := global_basis.y.normalized()
	var strength := smoothstep(0.0, 1.0, time / 1.6) if stage == "show" else 1.0
	var plane := Vector4(up.x, up.y, up.z, up.dot(global_position) + _plane)
	for m: ShaderMaterial in _materials.values():
		m.set_shader_parameter("print_plane", plane)
		m.next_pass.set_shader_parameter("print_plane", plane)
		m.next_pass.set_shader_parameter("strength", strength)


# --- Time ---------------------------------------------------------------------------------

func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	time += delta
	if mending and (not is_instance_valid(ship) or ship.is_queued_for_deletion()):
		ship = null
		mending = false
		stage = ""
	if mending:
		ship.global_transform = global_transform * _from.interpolate_with(_goal, smoothstep(0.0, 0.8, time / length) if stage == "show" else 1.0)
	match stage:
		"show":
			if time > length:
				_go("print")
		"print":
			if time >= length:
				_cool()
				_go("leave")
				if mending:
					_finish_mending()
				else:
					_finish()
			else:
				var at := time / length * maxi(_plan.size() - 1, 0)
				if not _plan.is_empty():
					level = lerpf(_plan[int(at)], _plan[int(at) + 1], fmod(at, 1.0))
				_plane = level
				_weld_beads(delta)
		"leave":
			if time > length:
				stage = ""
	if ship:
		_show_layers()
	_move_robots(delta)
	_make_noise(delta)


## Parts that are done and no longer hot get their real materials back.
func _cool() -> void:
	for b: Array in _boxes:
		if b[0].node: # or it was taken off in the meantime
			_uncover(b[0].node)
	if ship._tubes:
		_uncover(ship._tubes)


func _weld_beads(delta: float) -> void:
	_bead_wait -= delta
	if _bead_wait > 0.0:
		return
	_bead_wait = 0.15
	var some := false
	while not _beads.is_empty() and (_goal * _beads[-1].from).y < level - 0.05:
		var bead: Dictionary = _beads.pop_back()
		bead.born = Part.clock
		bead.done = Part.clock
		if not mending:
			ship.welds.append(bead)
		some = true
	if some and mending:
		_draw_beads()
	elif some:
		ship.draw_welds()


func _finish() -> void:
	ship.welds.append_array(_beads)
	_beads.clear()
	ship.draw_welds()
	var made := ship
	ship = null
	made.collision_layer = 1
	made.collision_mask = 1
	made.freeze = false
	made.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	_play("release", made.position, 2.0)
	var at := made.global_transform
	remove_child(made)
	made.set_physics_process(true)
	made.transform = at
	done.emit(made)


## Stops everything, for when the station goes away.
func abort() -> void:
	if mending and is_instance_valid(ship):
		_cool()
		_finish_mending()
	if ship:
		ship.queue_free()
		ship = null
	stage = ""


# --- Robots ---------------------------------------------------------------------------------

func _make_robot(index: int) -> Dictionary:
	var r := {"at": Vector3(HOMES[index].x, HIGHEST, HOMES[index].z), "tip": HOMES[index], "goal": HOMES[index], "path": PackedVector3Array(), "along": 0.0, "until": 0.0, "on": false, "arc": 0.0, "speed": 0.0, "angles": Vector3.ZERO, "still": true}
	for name: String in ["base", "turret", "upper", "fore"]:
		var node := MeshInstance3D.new()
		node.mesh = Station.piece("robot_" + name)
		node.set_instance_shader_parameter("place", Vector3(index * 7.3, index * 3.1, 0))
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		node.scale = Vector3.ONE * SIZE
		add_child(node)
		r[name] = node
	r["mast"] = _make_mast()
	if _torch == null:
		_torch = _glow(Color(0.75, 0.88, 1.0), 26.0)
		_spark = _glow(Color(1.0, 0.55, 0.15), 14.0)
	var light := OmniLight3D.new()
	light.light_color = Color(0.72, 0.85, 1.0)
	light.omni_range = 10.0
	light.light_energy = 0.0
	var ball := MeshInstance3D.new()
	ball.mesh = SphereMesh.new()
	ball.mesh.radius = 0.05
	ball.mesh.height = 0.1
	ball.mesh.material = _torch
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sparks := CPUParticles3D.new()
	var bit := BoxMesh.new()
	bit.size = Vector3(0.01, 0.14, 0.01)
	bit.material = _spark
	sparks.mesh = bit
	sparks.emitting = false
	sparks.local_coords = false
	sparks.amount = 70
	sparks.lifetime = 0.8
	sparks.lifetime_randomness = 0.6
	sparks.direction = Vector3.UP
	sparks.spread = 85.0
	sparks.gravity = Vector3.ZERO
	sparks.initial_velocity_min = 1.0
	sparks.initial_velocity_max = 7.5
	sparks.damping_min = 0.5
	sparks.damping_max = 4.0
	sparks.set_particle_flag(CPUParticles3D.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	sparks.scale_amount_curve = shrink
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node: Node3D in [light, ball, sparks]:
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(node)
	r.merge({"light": light, "ball": ball, "sparks": sparks})
	return r


## Girders from one rail to the other, with a wheel box at each end.
func _make_bridge(x: float) -> Node3D:
	var bridge := Node3D.new()
	bridge.position.x = x
	add_child(bridge)
	var wide: float = RAILS[1] - RAILS[0]
	var middle: float = (RAILS[0] + RAILS[1]) / 2.0
	for side: float in [-0.42, 0.42]:
		_block(bridge, Vector3(0.16, 0.5, wide), Vector3(side, 15.86, middle), "o_yellow")
		for edge: float in [-0.25, 0.25]:
			_block(bridge, Vector3(0.26, 0.06, wide - 0.04), Vector3(side, 15.86 + edge, middle), "o_dark")
	for rail in RAILS:
		_block(bridge, Vector3(1.9, 0.42, 0.8), Vector3(0, 16.06, rail), "o_steel")
		for end: float in [-0.7, 0.7]:
			_block(bridge, Vector3(0.36, 0.5, 0.96), Vector3(end, 16.06, rail), "o_dark")
	for k in 8:
		_block(bridge, Vector3(0.72, 0.08, 0.12), Vector3(0, 16.06, RAILS[0] + wide * (k + 0.5) / 8.0), "o_steel")
	return bridge


func _block(host: Node3D, size: Vector3, at: Vector3, look: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.material_override = Station.paint(look)
	node.position = at
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	host.add_child(node)
	return node


## Three tubes that slide into each other, a metre long each until they are stretched.
func _make_mast() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for k in 3:
		var tube := _block(self, Vector3(0.52 - k * 0.11, 1.0, 0.52 - k * 0.11), Vector3.ZERO, ["o_yellow", "o_steel", "o_chrome"][k])
		out.append(tube)
	return out


static func _glow(color: Color, strength: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = strength
	return m


func _move_robots(delta: float) -> void:
	var working := stage == "print"
	for i in _robots.size():
		var r: Dictionary = _robots[i]
		if working:
			r.along += TRACE_SPEED * delta
			if time > r.until or r.path.is_empty():
				_choose_line(i)
			r.goal = _on_line(r) if not r.path.is_empty() else Vector3(r.tip.x, level + 1.5, r.tip.z)
		elif stage == "show": # they reach out over the bed
			r.goal = HOMES[i].lerp(Vector3(BED.x + (HOMES[i].x - BED.x) * 0.55, level + 2.5, BED.z + (HOMES[i].z - BED.z) * 0.6), smoothstep(0.35, 1.0, time / length))
			r.path = PackedVector3Array()
		else:
			r.goal = HOMES[i]
			r.path = PackedVector3Array()
	for i in 2:
		_move_bridge(i, delta)
	for r in _robots:
		var want: Vector3 = r.goal - r.tip
		r.tip += (want * (1.0 - exp(-9.0 * delta))).limit_length(TIP_SPEED * delta)
		r.tip = r.at + (r.tip - r.at).limit_length(UPPER + FORE - 0.1)
		r.on = working and not r.path.is_empty() and r.tip.distance_to(r.goal) < 0.35
		_pose(r, delta)


## Brings a bridge and the two robots on it to where their work is.
func _move_bridge(index: int, delta: float) -> void:
	var pair := [_robots[index], _robots[index + 2]]
	var working := stage in ["show", "print"]
	var side := -1.0 if index == 0 else 1.0
	var other: float = _bridges[1 - index].position.x
	var x: float = (pair[0].goal.x + pair[1].goal.x) / 2.0 + side * 2.6 if working else HOMES[index].x
	x = minf(x, other - APART) if index == 0 else maxf(x, other + APART)
	var here := _slide(_bridges[index].position.x, clampf(x, RAIL_FROM, RAIL_TO), RAIL_SPEED, delta)
	_bridges[index].position.x = here
	var height := clampf(level + ABOVE, LOWEST, HIGHEST) if working else HIGHEST
	for k in 2:
		var r: Dictionary = pair[k]
		var z: float = r.goal.z + (-1.2 if k == 0 else 1.2) if working else HOMES[index + 2 * k].z
		var mate: float = pair[1 - k].at.z
		z = minf(z, mate - APART) if k == 0 else maxf(z, mate + APART)
		r.at = Vector3(here, _slide(r.at.y, height, MAST_SPEED, delta), _slide(r.at.z, clampf(z, REACH_FROM, REACH_TO), RAIL_SPEED, delta))


## Towards a place, slower for the last metre.
static func _slide(from: float, to: float, speed: float, delta: float) -> float:
	return move_toward(from, to, speed * delta * clampf(absf(to - from), 0.1, 1.0))


## Picks something at the height that is being printed, and the line around it to follow.
func _choose_line(index: int) -> void:
	var r: Dictionary = _robots[index]
	r.path = PackedVector3Array()
	r.until = time + _dice.randf_range(0.7, 1.9)
	var best := INF
	var found: Part = null
	for b: Array in _boxes:
		if b[1] > level + 0.02 or b[2] < level - 0.02:
			continue
		var at := _goal * (b[0] as Part).center()
		var cost := Vector2(at.x - r.tip.x, at.z - r.tip.z).length() * 0.6 + Vector2(at.x - HOMES[index].x, at.z - HOMES[index].z).length() + _dice.randf() * 6.0
		for k in _robots.size():
			if k != index and _robots[k].get("part") == b[0]:
				cost += 9.0
		if cost < best:
			best = cost
			found = b[0]
	r["part"] = found
	if found == null:
		return
	var solid: Convex = found.solids[_dice.randi() % found.solids.size()]
	r.path = _outline(solid, _goal * found.xform, level)
	if r.path.is_empty():
		for s in found.solids:
			r.path = _outline(s, _goal * found.xform, level)
			if not r.path.is_empty():
				break
	# Begin at the corner that is nearest.
	r.along = 0.0
	var near := INF
	var run := 0.0
	for k in r.path.size():
		if r.path[k].distance_to(r.tip) < near:
			near = r.path[k].distance_to(r.tip)
			r.along = run
		run += r.path[k].distance_to(r.path[(k + 1) % r.path.size()])


## Where a level plane cuts a solid, as the corners around it.
static func _outline(solid: Convex, at: Transform3D, height: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for face in solid.faces:
		for k in face.size():
			var a := at * face[k]
			var b := at * face[(k + 1) % face.size()]
			if (a.y < height) != (b.y < height):
				points.append(a.lerp(b, (height - a.y) / (b.y - a.y)))
	if points.size() < 3:
		return PackedVector3Array()
	var middle := Vector3.ZERO
	for p in points:
		middle += p / points.size()
	var list := Array(points)
	list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return atan2(a.z - middle.z, a.x - middle.x) < atan2(b.z - middle.z, b.x - middle.x))
	return PackedVector3Array(list)


func _on_line(r: Dictionary) -> Vector3:
	var path: PackedVector3Array = r.path
	var around := 0.0
	for k in path.size():
		around += path[k].distance_to(path[(k + 1) % path.size()])
	var left := fmod(r.along, maxf(around, 0.01))
	for k in path.size():
		var b := path[(k + 1) % path.size()]
		var step := path[k].distance_to(b)
		if left <= step and step > 0.0:
			var p := path[k].lerp(b, left / step)
			return Vector3(p.x, level, p.z)
		left -= step
	return Vector3(path[0].x, level, path[0].z)


## Bends an arm so that its torch is at `tip`.
func _pose(r: Dictionary, delta: float) -> void:
	var shoulder: Vector3 = r.at
	var to: Vector3 = r.tip - shoulder
	var flat := Vector3(to.x, 0, to.z)
	var ahead := flat.normalized() if flat.length() > 0.05 else Vector3.RIGHT
	var side := Vector3.UP.cross(ahead)
	var far := minf(to.length(), UPPER + FORE - 0.05)
	var way := to.normalized()
	var q := (UPPER * UPPER + far * far - FORE * FORE) / (2.0 * far)
	var elbow := shoulder + way * q + way.cross(side) * sqrt(maxf(UPPER * UPPER - q * q, 0.0))
	var size := Vector3.ONE * SIZE
	var foot := shoulder.y - SHOULDER # the lower end of the mast
	r.base.transform = Transform3D(Basis(Vector3.UP, PI / 2.0).scaled(size), Vector3(shoulder.x, HANG, shoulder.z))
	r.turret.transform = Transform3D(Basis(ahead, Vector3.UP, -side).scaled(size), Vector3(shoulder.x, foot, shoulder.z))
	r.upper.transform = Transform3D(_bone(elbow - shoulder, side).scaled(size), shoulder)
	r.fore.transform = Transform3D(_bone(r.tip - elbow, side).scaled(size), elbow)
	for k in 3: # each tube reaches from inside the last one
		var top := lerpf(MAST, foot, k / 3.0) + (0.15 - 0.045 * k if k else 0.0) # no two ends at one height, or they flicker
		var low := lerpf(MAST, foot, (k + 1) / 3.0) - 0.015 * k
		r.mast[k].position = Vector3(shoulder.x, (top + low) / 2.0, shoulder.z)
		r.mast[k].scale.y = maxf(top - low, 0.02)
	# How fast the joints turn is what the motors sound like.
	var angles := Vector3(atan2(ahead.z, ahead.x), asin(clampf((elbow.y - shoulder.y) / UPPER, -1.0, 1.0)), asin(clampf((r.tip.y - elbow.y) / FORE, -1.0, 1.0)))
	var turn: Vector3 = angles - r.angles
	turn.x = wrapf(turn.x, -PI, PI)
	r.angles = angles
	r.speed = lerpf(r.speed, minf(turn.length() / maxf(delta, 0.001), 3.0), 1.0 - exp(-14.0 * delta))
	r.arc = move_toward(r.arc, 1.0 if r.on else 0.0, delta * 14.0)
	var flicker := _dice.randf_range(0.45, 1.0) if _dice.randf() < 0.9 else 0.1
	r.light.position = r.tip + (shoulder - r.tip).normalized() * 0.45
	r.light.light_energy = 7.0 * r.arc * flicker
	r.ball.position = r.tip
	r.ball.visible = r.arc > 0.3
	r.ball.scale = Vector3.ONE * (0.5 + flicker)
	r.sparks.position = r.tip
	r.sparks.emitting = r.on


## Arm pieces point along -Y from their joint.
static func _bone(along: Vector3, side: Vector3) -> Basis:
	var y := -along.normalized()
	return Basis(y.cross(-side), y, -side).orthonormalized()


# --- What you hear ------------------------------------------------------------------------------

func _play(name: String, at: Vector3, db: float) -> void:
	if sound:
		sound.play(name, to_global(at), get_parent() as Ship, db)


func _make_noise(delta: float) -> void:
	if sound == null:
		return
	var here := get_parent() as Ship
	if _hum == null:
		_hum = sound.loop_at("print", self)
		for r in _robots:
			r["motor"] = sound.loop_at("servo", self)
			r["buzz"] = sound.loop_at("arc", self)
	var working := stage == "print"
	_hum.position = Vector3(BED.x, level, BED.z)
	_loud = move_toward(_loud, 1.0 if working else 0.0, delta * 0.8)
	sound.tune(_hum, _loud, 0.9 + 0.2 * progress(), here)
	for i in _robots.size():
		var r: Dictionary = _robots[i]
		r.motor.position = (r.fore as Node3D).position
		r.buzz.position = r.tip
		# A motor under load sounds higher the faster it turns. No two are quite alike.
		var pace := clampf(r.speed / 1.1, 0.0, 1.0)
		sound.tune(r.motor, pow(pace, 0.7) if pace > 0.02 else 0.0, (0.72 + 0.5 * pace) * (0.94 + i * 0.045), here)
		sound.tune(r.buzz, r.arc, 0.92 + i * 0.05, here)
		if (pace > 0.12) != r.still: # it sets off, or comes to a stop
			continue
		r.still = pace <= 0.12
		if r.still or _dice.randf() < 0.4:
			sound.play("joint", to_global(r.fore.position), here, -9.0, _dice.randf_range(0.85, 1.2))
	# Hot metal ticks as it cools, for a while after they are done as well.
	if ship or stage == "leave" or _cooling > 0.0:
		_cooling = 9.0 if working else _cooling - delta
		_tick -= delta
		if _tick <= 0.0 and _cooling > 0.0 and stage != "show":
			_tick = _dice.randf_range(0.05, 0.5) * (1.0 if working else 12.0 / (_cooling + 2.0))
			sound.play("cool", to_global(Vector3(BED.x + _dice.randf_range(-4, 4), level, BED.z + _dice.randf_range(-3, 3))), here, _dice.randf_range(-18.0, -7.0), _dice.randf_range(0.7, 1.5))
