class_name Fixed
extends Ship
## Something far too big to push or break: a station and the asteroid it stands on.
## People, tools and shots treat it as a ship that stays where it is, or in the belt goes its way, see moves().

const CELL := 4.0 # metres, of the grid that finds what is near a place
const HEAVY := 1e7
const RAY_LAYER := 1 << 10 # these bodies are also on this layer, so that a ray can look for them alone

var _grid := {} # Vector3i -> Array[Part]
var _none: Array[Part] = []


func _init() -> void:
	super()
	contact_monitor = false
	max_contacts_reported = 0
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	mass = HEAVY
	collision_layer = 1 | RAY_LAYER
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## From now on it is moved by go_to(), and what stands on it or bumps into it is carried or pushed along.
func moves() -> void:
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON


## One step of its way.
func go_to(place: Vector3, v: Vector3) -> void:
	position = place
	linear_velocity = v
	velocity_before = v


## Everything that people can bump into here.
func bodies() -> Array[RID]:
	return [get_rid()]


## Moves it with the rest of the world, see Flight._recentre(). A moving body would sweep all the way there.
func jump(offset: Vector3) -> void:
	var all: Array[RID] = []
	if freeze_mode == RigidBody3D.FREEZE_MODE_KINEMATIC:
		all = bodies()
	for body in all:
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	global_position += offset
	for body in all:
		PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, global_transform)
		PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_KINEMATIC)


## Puts a part in the grid, in every cell from which it could be touched.
func _file(part: Part) -> void:
	var area := (part.xform * part.bounds).grow(CLOSE)
	var low := Vector3i((area.position / CELL).floor())
	var high := Vector3i((area.end / CELL).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				if not _grid.has(key):
					_grid[key] = [] as Array[Part]
				_grid[key].append(part)


func _unfile(part: Part) -> void:
	var area := (part.xform * part.bounds).grow(CLOSE)
	var low := Vector3i((area.position / CELL).floor())
	var high := Vector3i((area.end / CELL).floor())
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				if _grid.has(key):
					_grid[key].erase(part)


func near(point: Vector3) -> Array[Part]:
	return _grid.get(Vector3i((point / CELL).floor()), _none)


func refresh(_soon := false) -> void:
	pass


func has_type(type: String) -> bool: # its parts come and go in other ways than those of a ship
	return parts.any(func(p: Part) -> bool: return p.type == type)


func draw_welds(_soon := false) -> void:
	pass


func _physics_process(_delta: float) -> void:
	pass


func _integrate_forces(_state: PhysicsDirectBodyState3D) -> void:
	pass


# Nothing here wears off.
func hit_soon(_local_position: Vector3, _damage: float, _spread: float) -> void:
	pass


func pierce_soon(_points: PackedVector3Array, _damage: float, _device_damage: float, _spread: float) -> void:
	pass


func cut_soon(_points: PackedVector3Array, _damage: float, _device_damage: float, _spread: float) -> void:
	pass


func shatter(_world_position: Vector3, _radius: float, _force: float, _count := 0, _kick := Vector3.ZERO) -> void:
	pass


## The first of the shapes on `layer` that a ray from outside meets, as the physics engine tells it.
func _ray(world_from: Vector3, world_dir: Vector3, layer: int, length := 2000.0) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(world_from, world_from + world_dir * length, layer)
	return get_world_3d().direct_space_state.intersect_ray(query) if is_inside_tree() else {}
