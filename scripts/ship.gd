class_name Ship
extends RigidBody3D
## A rigid body assembled from freely placed parts held together by welds.
## Player ships, enemies, wreckage and asteroids are all this class, so
## everything is built and broken by the same rules.

signal part_lost(world_position: Vector3, type: String, ship: Ship)
signal cracked(world_position: Vector3, type: String, ship: Ship) # material broke off
signal bumped(world_position: Vector3, speed: float, ship: Ship)
signal debris(mesh: Mesh, at: Transform3D, velocity: Vector3)
signal chipped(world_position: Vector3, type: String, ship: Ship) # a device lost a few pieces
signal wrecked(part: Part, at: Transform3D, velocity: Vector3, from: Vector3) # a device breaks up; `from` is in the part
signal split_off(piece: Ship)
signal snapped(world_position: Vector3, ship: Ship)
signal mined(world_position: Vector3, id: String, kg: float, ship: Ship)
signal spilled(world_position: Vector3, stacks: Array, ship: Ship) # what was in a broken storage part
signal fired(from: Vector3, direction: Vector3, ship: Ship, gun: String)
signal beamed(from: Vector3, direction: Vector3, ship: Ship, gun: Part) # every step that a laser, a drill or a grinder is on
signal line_cut(world_position: Vector3, kind: String, ship: Ship)

const SHAPE_EVERY := 6 # steps that the shape for collisions may lag behind under fire
const TURN_RATE := 1.6 # rad/s at full stick
const TURN_FREELY := 10.0 # metres from the middle to the farthest part; longer ships turn more slowly, see turn_rate()
const FIRE_INTERVAL := {"cannon": 0.22, "railgun": 2.2, "laser": 0.0, "cannon_swivel": 0.22, "railgun_swivel": 2.2, "laser_swivel": 0.0, "drill": 0.0, "grinder": 0.0}
const RAIL_KICK := 90.0
const CRASH_SPEED := 6.0 # impacts slower than this do no damage
const IMPACT_TIME := 0.12 # seconds an impact is spread over in the structure check
const SNIP := 0.06 # metres that a cable or a pipe loses to either side of a hit
const DEBRIS_SIZE := 0.45 # loose shards smaller than this are only for show
const CLOSE := 1.5 # metres, see near()

var plan: RepairPlan # the blueprint it carries, to be repaired by, or null
var parts: Array[Part] = []
var welds: Array[Dictionary] = [] # see Weld
var lines: Array[Dictionary] = [] # cables and pipes, see Lines
## Whether things only work when they are connected. Ships from before version 14, and
## those of others, do without cables, pipes and fuel.
var wired := false
var latches: Array[Dictionary] = [] # what hard points and hinge pins hold and crates that touch, as welds
var hinges := HingeSet.new(self)
var lights := LightSet.new(self)
var rooms: RoomLight # how much light gets into it, for ships in the game world
var far: FarShip # how it looks from far away, for the same ones
var shadow: ShipShadow # what casts its shadows, for the same ones
var blocks: PartBlocks # finds the parts near a place, for big ones in the game world

# Controls, in the ship's local space. Each component is -1..1.
var move_input := Vector3.ZERO
var turn_input := Vector3.ZERO
var trigger := false
var panel := [Vector3.ZERO, Vector3.ZERO, false] # what buttons add to these three, see Commands.pushes()
var weapon := "" # what the trigger fires; "" is every gun but the drills and grinders
var dampers := true:
	set(on):
		if on != dampers:
			reference = null # switching them ends the match
		dampers = on
var reference: SpeedMatch # what the dampers keep level with, or null for `flow`
var manned := false # somebody has the controls in this step
var _touching := false # something, in the last step
var gravity := Vector3.ZERO # where it is, m/s²
var flow := Vector3.ZERO # the velocity that counts as standing still here, see Orbits
var in_orbit := false # Belt keeps it on its orbit
var docks: Array[Part] = [] # its connectors
var led := false # another ship that it is connected to does the flying
var feet_on := false # its magnetic landing feet are switched on, see Feet
var held := false # and they hold on to something: its engines rest, and its guns and drills still work
var train := {} # what it moves along with itself: {"mass", "center", "inertia"} of it all, in ship space, see haul()
var cruise := 0.0 # steady forward throttle, 0..1. Keeps burning with nobody in the seat.
var aim_point := Vector3.ZERO
var mouse_point := Vector3.INF # what the pilot points at with the mouse in this step, for the guns that swivel

var power_ratio := 1.0
var _trimming := 0.0 # how hard the gyros worked in the last step, 0..1
var _thrusters: Array[Part] = []
var _guns: Array[Part] = [] # the ones that answer
var pdcs: Array[Part] = [] # the ones that are connected, see Gunnery
var targeters: Array[Part] = [] # targeting computers that are; they share the settings of the first
var _tanks: Array = [] # for each thruster, the tanks it drinks from
var _nets := {} # "cable" or "pipe" -> {part: number of its net}
var _heads := {} # cable nets with a flight computer in them
var _torn := {} # [part, part] pairs of latches that gave way
var _tubes: MeshInstance3D
var _lines_changed := false
var drawn_lines: Mesh # what the lines of a new ship look like, if that is known already, because making it is slow
var _throttles: Array[float] = []
var _pushes: Array[Vector3] = [] # force of each thruster at full power
var _twists: Array[Vector3] = [] # and the torque it makes around the centre of mass
var acceleration := Vector3.ZERO # of the centre of mass, in world space
var stress := 0.0 # highest load found by the last structure check; 1.0 breaks
var show_stress := false
var loaded := false # weighed with full tanks and storage, for the structure test
var _last_velocity := Vector3.ZERO
var _forces: Array[Vector3] = [] # outside force on each part this tick
var _torques: Array[Vector3] = []
var _impacts: Array[Dictionary] = []
var _check: Structure
var _check_job := {}
var _check_task := -1
var _check_revision := -1
var _check_parts: Array[Part] = []
var _revision := 0
var _has_core := false
var _gyro := 0.0
var _crash_wait := 0.0
var _burns := [] # weapon hits waiting to be worked out
var _job := -1 # worker task busy with _job_work, or -1
var _job_burns := []
var _job_blast := {}
var _job_work := [] # one entry for each part, see _prepare()
var _hurt := {} # device that has bites coming -> where it was hit, in the device
var _bite_job := {} # the one that a worker is busy with, see _step_bites()
var _bite_task := -1
var _spots := [] # [point, radius cleared, radius checked] around burns, for the welds
var _lost := false # the lot being applied removed material
var _gentle := false # what comes loose now was let go on purpose, see free_part()
var _editing := false # taken out of the physics space while its shapes change
var _radius := -1.0
var _by_type := {} # type -> the parts of it, see of_type(). Empty when it is out of date
var _by_type_of := -1 # how many parts there were then
var _gyros := PackedInt32Array() # which parts turn the ship
var _engines := PackedInt32Array() # and which are thrusters, in the same order as _thrusters
var _trim := Vector3.ZERO # what the gyros did in the last step
var _solved := {} # the loads that the last finished structure check was for, see _loads_changed()
var _calm := 0.0 # seconds since something about it changed, see _drifts()
var _calm_revision := -1
var _pull_wait := 0 # steps until gravity and the orbit of a drifting piece are worked out again
var _seams := {} # see _seams_of()
var _stale := {} # burned parts that do not yet look and collide the way they are
var _kick := Vector3.ZERO # see shatter()
var _blasts := [] # explosions still to go off, one per step so a chain never stalls the game
var velocity_before := Vector3.ZERO # at the start of the last physics step
var _cooldown := {} # gun type -> seconds
var _crashes := []
var _bump := [] # the hardest touch since the last step: [world position, speed]
var _bump_wait := 0.0
var _age := 0.0
var _beads: Beads
var _loose := false # parts came off and are still to be sorted out
var _loss_wait := 0.0 # seconds until that may happen again
var _refresh_due := false
var _sort := {} # what a worker works out after a loss, see _sort_out()
var _sorted := {} # the same when it is done, for _connect_all()
var _junk := [] # large things nobody needs any more. The next worker lets go of them, for that takes a while too
var _handing := false # parts are being swapped one after the other, and their welds follow together
var _handed := {} # part that was swapped -> what is left of it, see _hand_over()
var _cutting := {} # what a worker works out about the welds, see _find_cuts()
var _copies := {} # Part -> its copy for the strength check, while that still holds
var _under_fire := false # damage is being shown, so that the shape for collisions may wait
var _shape_due := {} # parts whose shape for collisions is out of date
var _shapes_gone: Array[int] = [] # owners of shapes whose part is gone
var _shape_wait := 0 # steps since the first of them
var _bit_by_bit := false # the work of a hit is being spread over several steps
var _check_wait := 0.0 # seconds until the next structure check
var _tubes_task := -1 # a worker thread that makes the mesh of all cables and pipes
var _tubes_job := {}
var _tubes_late := false
var _links_now := {} # links() while the ship is being sorted out after a loss
var _flames: MultiMeshInstance3D
static var _flame: ShaderMaterial
static var _checking := 0 # structure checks under way, of all ships
static var _left_over := {} # tasks of ships that are gone -> whether it is a structure check
## So many at a time. They are long, and the damage of hits has to wait for a free thread behind them.
const CLOSE_CALL := 0.8 # of the load that breaks something
static var MOST_CHECKS := maxi(1, int(OS.get_processor_count() * 0.3) - 1)


func _init() -> void:
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	contact_monitor = true
	max_contacts_reported = 8


# --- Building -----------------------------------------------------------------

## Adds a part. With `fasten`, welds it to every beam it touches. A beam is welded to all it touches.
func add_part(part: Part, fasten := true) -> void:
	if fasten and not Panels.light(part.type):
		for other in parts:
			var beam := _beam_of(other, part)
			if beam and not Panels.light(other.type):
				var held := part if beam == other else other
				for seam: Array in Weld.main_seams(beam, held):
					welds.append(Weld.make(beam, held, seam[0], seam[1]))
	parts.append(part)
	_sync(part)


func remove_part(part: Part) -> void:
	welds = welds.filter(func(w: Dictionary) -> bool: return w.a != part and w.b != part)
	_drop(part)


func _drop(part: Part) -> void:
	if plan:
		plan.remember(part)
	parts.erase(part)
	_stale.erase(part)
	_radius = -1.0
	_by_type.clear()
	_shape_due.erase(part)
	_copies.erase(part)
	if part.shape_owner >= 0:
		_shapes_gone.append(part.shape_owner)
		part.shape_owner = -1
		_reshape()
	if part.node:
		part.node.queue_free()
		part.node = null
	if shadow:
		shadow.drop(part)
	if blocks:
		blocks.drop(part)


## Under fire a big ship changes in nearly every step. The physics engine takes long to put it
## together again, so there it waits a moment and does several changes at once.
func _reshape() -> void:
	const BIG := 150 # parts
	if not _under_fire or parts.size() < BIG or not is_inside_tree():
		_shape_now()


func _shape_now() -> void:
	_shape_wait = 0
	if _shape_due.is_empty() and _shapes_gone.is_empty():
		return
	_edit_shapes()
	for old in _shapes_gone:
		remove_shape_owner(old)
	_shapes_gone.clear()
	for part: Part in _shape_due:
		if part.shape_owner < 0:
			part.shape_owner = create_shape_owner(self)
		shape_owner_clear_shapes(part.shape_owner)
		shape_owner_set_transform(part.shape_owner, part.xform)
		for shape in part.shapes():
			shape_owner_add_shape(part.shape_owner, shape)
	_shape_due.clear()


## The physics engine puts a body together again after every single shape that
## changes, unless it is out of its space. So it steps out for the changes of one
## physics step, and is put together once.
func _edit_shapes() -> void:
	if _editing or not is_inside_tree():
		return
	_editing = true
	PhysicsServer3D.body_set_space(get_rid(), RID())
	_end_edit.call_deferred() # runs before the physics engine's own step


func _end_edit() -> void:
	if not _editing:
		return
	_editing = false
	if is_inside_tree():
		PhysicsServer3D.body_set_space(get_rid(), get_world_3d().space)


## Rebuilds a part's collision and mesh from its remaining boxes.
func _sync(part: Part) -> void:
	_stale.erase(part)
	_radius = -1.0
	_by_type.clear()
	_shape_due[part] = true
	_copies.erase(part)
	_reshape()
	if part.node == null:
		part.node = MeshInstance3D.new()
		if part.type in Parts.MOUNT_FACE or ShipLight.is_light(part.type): # flat, and mostly under what it holds, or next to a lamp
			part.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part.node)
	part.node.mesh = part.mesh()
	if Parts.is_structure(part.type):
		part.node.set_instance_shader_parameter("part_size", part.size)
		Coat.show(part.node, part.coat, part.plating)
		PartLayers.show(part)
	part.node.transform = part.xform
	if part.type in PushButton.TYPES:
		PushButton.dress(part)
	elif ShipLight.is_light(part.type):
		ShipLight.dress(part, part.live.get("level", 1.0))
	elif part.type == "screen":
		PanelScreen.dress(part, self)
	elif part.type in Pdc.TYPES:
		Pdc.dress(part)
	elif part.type in Swivel.TYPES:
		Swivel.dress(part)
	elif part.type == "grinder":
		Grinder.dress(part)
	if not part.worn.is_empty():
		Wreck.dress(part)
	if rooms:
		rooms.dress(part)
	if far and FarShip.takes(part):
		FarShip.hide_behind(part.node)
	if shadow:
		shadow.touch(part)
	if blocks:
		blocks.touch(part)


## Recalculates mass, balance and equipment. Call after changing parts. Under fire the
## welds, cables and pipes may be drawn a few frames later.
func refresh(soon := false) -> void:
	_radius = -1.0
	_by_type.clear()
	_revision += 1
	_thrusters.clear()
	_guns.clear()
	pdcs.clear()
	targeters.clear()
	docks.clear()
	_connect_all()
	_gyro = 0.0
	_has_core = false
	PartLayers.put(_sorted.layers if _sorted.has("layers") else PartLayers.plan(parts))
	var supply := 0.0
	var draw := 0.0
	var busy: Array[Part] = _sorted.busy if _sorted.has("busy") else _find_busy()
	for part in busy:
		if linked(part):
			supply += Parts.stat(part.type, "power")
		draw += Parts.stat(part.type, "draw")
		_gyro += Parts.stat(part.type, "gyro")
		match part.type:
			"thruster", "heavy", "huge", "jet", "cold": _thrusters.append(part)
			"dock": docks.append(part)
			"cannon", "railgun", "laser", "cannon_swivel", "railgun_swivel", "laser_swivel", "drill", "grinder":
				if linked(part):
					_guns.append(part)
			"pdc", "pdc_rail":
				if linked(part):
					pdcs.append(part)
			"targeter":
				if linked(part):
					targeters.append(part)
			"core": _has_core = true
	for part in targeters:
		part.setup = targeters[0].setup
	power_ratio = clampf(supply / draw, 0.0, 1.0) if draw > 0.0 else 1.0
	_throttles.resize(_thrusters.size())
	_throttles.fill(0.0)
	_tanks.clear()
	for t in _thrusters:
		_tanks.append(tanks_for(t))
	for part in busy:
		if part.pilot and part.node:
			Crew.dress(part, answers(part))
	draw_welds(soon)
	_draw_lines(soon)
	balance(_sorted.get("weighed", {}))


## The parts that refresh() has to look at: whatever does something. Most of a ship is only structure.
func _find_busy() -> Array[Part]:
	const DOES := ["thruster", "heavy", "huge", "jet", "cold", "dock", "cannon", "railgun", "laser", "cannon_swivel",
		"railgun_swivel", "laser_swivel", "drill", "grinder", "pdc", "pdc_rail", "targeter", "core"]
	return parts.filter(func(p: Part) -> bool:
		if p.type in DOES or not p.pilot.is_empty():
			return true
		var def: Dictionary = Parts.DEFS[p.type]
		return def.has("power") or def.has("draw") or def.has("gyro"))


## Recalculates mass, centre and what each thruster does. Enough when parts only moved.
## `weighed` is what _weigh() gives, if a worker has done that already.
func balance(weighed := {}) -> void:
	if weighed.is_empty():
		weighed = _weigh()
	var total: float = weighed.mass
	if total <= 0.0:
		return
	_radius = -1.0
	var com: Vector3 = weighed.center
	var moment: Vector3 = weighed.moment
	mass = total
	center_of_mass = com
	inertia = moment.max(Vector3.ONE * 0.001)
	_pushes.clear()
	_twists.clear()
	for i in _thrusters.size():
		var t := _thrusters[i]
		var runs := linked(t) and (not wired or _fuel_in(_tanks[i]) > 0.0)
		var push := _push_dir(t) * Parts.stat(t.type, "thrust") * (power_ratio if Parts.stat(t.type, "draw") > 0.0 else 1.0) if runs else Vector3.ZERO
		_pushes.append(push)
		_twists.append((t.center() - pivot()).cross(push))


## Adds up all parts: {"mass", "center", "moment"}. It changes nothing, so a worker can do it.
func _weigh() -> Dictionary:
	var total := 0.0
	var com := Vector3.ZERO
	var masses: Array[float] = []
	var centers: Array[Vector3] = []
	for part in parts:
		masses.append(part.mass() + (Parts.payload(part.type) if loaded else 0.0))
		centers.append(part.center())
		total += masses[-1]
		com += centers[-1] * masses[-1]
	if total <= 0.0:
		return {"mass": 0.0}
	com /= total
	var moment := Vector3.ZERO
	for i in parts.size():
		var r := centers[i] - com
		var extent := parts[i].extent()
		var e := parts[i].xform.basis.x.abs() * extent.x + parts[i].xform.basis.y.abs() * extent.y + parts[i].xform.basis.z.abs() * extent.z
		moment += masses[i] * Vector3(r.y * r.y + r.z * r.z, r.x * r.x + r.z * r.z, r.x * r.x + r.y * r.y)
		moment += masses[i] / 12.0 * Vector3(e.y * e.y + e.z * e.z, e.x * e.x + e.z * e.z, e.x * e.x + e.y * e.y)
	return {"mass": total, "center": com, "moment": moment}


## Tells the flight computer what else it moves: ships on its connectors, see Docks. Empty for nothing.
func haul(what: Dictionary) -> void:
	if what.is_empty() and train.is_empty():
		return
	train = what
	for i in mini(_thrusters.size(), _pushes.size()):
		_twists[i] = (_thrusters[i].center() - pivot()).cross(_pushes[i])


## What everything that flies together turns around, in ship space.
func pivot() -> Vector3:
	return train.get("center", center_of_mass)


## The mass of everything that flies together.
func moved_mass() -> float:
	return train.get("mass", mass)


func has_type(type: String) -> bool:
	_sort_types()
	return _by_type.has(type)


## All parts of one type, in the order of `parts`. Shared: do not change the list.
func of_type(type: String) -> Array[Part]:
	const NONE: Array[Part] = []
	_sort_types()
	return _by_type.get(type, NONE)


## Asked many times in every step, so a big ship must not go through all of its parts each time.
func _sort_types() -> void:
	if _by_type_of == parts.size() and not _by_type.is_empty():
		return
	_by_type.clear()
	_by_type_of = parts.size()
	_gyros.clear()
	_engines.clear()
	for i in parts.size():
		var type := parts[i].type
		if not _by_type.has(type):
			_by_type[type] = [] as Array[Part]
		_by_type[type].append(parts[i])
		if type in Parts.ENGINES:
			_engines.append(i)
		elif Parts.stat(type, "gyro") > 0.0:
			_gyros.append(i)


func weld_length() -> float:
	var sum := 0.0
	var seen := {} # a bead that holds several parts is there once for each
	for w in welds:
		if not seen.has([w.from, w.to]):
			seen[[w.from, w.to]] = true
			sum += Weld.length(w)
	return sum


## Whether a part is welded to a beam, or sits on a hard point that is.
func on_frame(part: Part) -> bool:
	return welds.any(func(w: Dictionary) -> bool:
		return w.b == part and w.a != part) or latches.any(func(l: Dictionary) -> bool:
		return l.b == part and Parts.MOUNT_FACE.has(l.a.type) and on_frame(l.a))


# --- Cables, pipes and hard points --------------------------------------------------

func add_line(line: Dictionary) -> void:
	if line.is_empty():
		return
	lines.append(line)
	_lines_changed = true


## Whether nothing is plugged into a port yet.
func port_free(part: Part, index: int) -> bool:
	return index < 0 or not lines.any(func(l: Dictionary) -> bool:
		return (l.a == part and l.i == index) or (l.b == part and l.k == index))


## Whether a line can still go to an end, see Lines.
func end_free(end: Array) -> bool:
	if end[1] >= 0:
		return parts.has(end[0]) and port_free(end[0], end[1])
	return end[1] == Lines.LOOSE or _line_index(end[2]) >= 0


## The lines that a straight stretch in the world comes within `reach` of, as
## [line, how far along], nearest first.
func lines_across(world_from: Vector3, world_dir: Vector3, length: float, reach: float) -> Array:
	var from := to_local(world_from)
	var to := to_local(world_from + world_dir * length)
	var out := []
	for l in lines:
		var near := INF
		for n in l.path.size() - 1:
			var two := Geometry3D.get_closest_points_between_segments(from, to, l.path[n], l.path[n + 1])
			if two[0].distance_to(two[1]) < reach + Lines.RADIUS[l.kind]:
				near = minf(near, two[0].distance_to(from))
		if near < INF:
			out.append([l, near])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	return out


## Cuts every line that a round or a beam goes through on its way, and leaves a gap there.
## They stop nothing.
func snip(world_from: Vector3, world_dir: Vector3, length: float, reach: float, soon := false) -> void:
	var hit := lines_across(world_from, world_dir, length, reach)
	if not hit.is_empty() and _job >= 0 and not _sort.is_empty(): # it is reading them
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
	for h: Array in hit:
		var at := world_from + world_dir * (h[1] as float)
		if safe_at(at):
			return
		_cut_around(h[0], to_local(at), maxf(reach, SNIP))
		line_cut.emit(at, h[0].kind, self)
	if hit.is_empty():
		return
	if soon: # whatever they fed is off in the next step
		_refresh_due = true
	else:
		refresh()


func remove_line(line: Dictionary) -> void:
	_cut_line(line, 0.0, INF)


func _line_index(line: Dictionary) -> int:
	for n in lines.size():
		if is_same(lines[n], line):
			return n
	return -1


## The section of a line that a spot is on: [where it begins, where it ends], in metres along it.
func section(line: Dictionary, at: Vector3) -> Array[float]:
	var here := Lines.along(line, at)
	var out: Array[float] = [0.0, Lines.length(line)]
	for t in _joints(line):
		if t <= here:
			out[0] = maxf(out[0], t)
		else:
			out[1] = minf(out[1], t)
	return out


## How far along a line others are joined to it, but not those at its very ends.
func _joints(line: Dictionary) -> Array[float]:
	var out: Array[float] = []
	var all := Lines.length(line)
	for l in lines:
		for side: Array in [["from", 0], ["on", -1]]:
			if l.has(side[0]) and is_same(l[side[0]], line):
				var t := Lines.along(line, l.path[side[1]])
				if t > Lines.SAME and t < all - Lines.SAME:
					out.append(t)
	return out


## Takes away the section that a spot is on. What is joined to the line there stays.
func cut_section(line: Dictionary, at: Vector3) -> void:
	var s := section(line, at)
	_cut_line(line, s[0], s[1])


func _cut_around(line: Dictionary, at: Vector3, reach: float) -> void:
	var t := Lines.along(line, at)
	_cut_line(line, t - reach, t + reach)


## Takes the stretch between two distances out of a line. Whatever was joined to it there
## has a loose end now, and the rest of the line has one on each side.
func _cut_line(line: Dictionary, from: float, to: float) -> void:
	const SCRAP := 0.3 # a shorter bit that hangs on nothing is gone as well
	var index := _line_index(line)
	if index < 0:
		return
	var left := Lines.without(line, from, to)
	var before: Variant = left[0]
	var after: Variant = left[1]
	var joined := false
	lines.remove_at(index)
	var others: Array = [line.get("from"), line.get("on")].filter(func(o: Variant) -> bool: return o != null) # what else is there at the ends
	for l: Dictionary in lines.slice(index):
		for side: Array in [["from", 0, "a", "i"], ["on", -1, "b", "k"]]:
			if not l.has(side[0]) or not is_same(l[side[0]], line):
				continue
			var at: Vector3 = l.path[side[1]]
			var t := Lines.along(line, at)
			var host: Variant = null
			if before != null and t <= from + 0.01:
				host = before
			elif after != null and t >= to - 0.01:
				host = after
			else:
				for o: Dictionary in others:
					if Lines.gap(o, at) < Lines.SAME:
						host = o
						break
			if host != null:
				l[side[0]] = host
				joined = joined or is_same(host, before) or is_same(host, after)
			else:
				l.erase(side[0])
				l[side[2]] = null
				l[side[3]] = Lines.LOOSE
				others.append(l) # the next one here can hold on to it
	for piece: Variant in [after, before]:
		if piece == null or (not joined and piece.i == Lines.LOOSE and piece.k == Lines.LOOSE and Lines.length(piece) < SCRAP):
			continue
		lines.insert(index, piece)
	_name_ends()
	_lines_changed = true


## An end on another line goes by the part which that one starts at.
func _name_ends() -> void:
	for l in lines:
		if l.has("from"):
			l.a = l.from.a
		if l.has("on"):
			l.b = l.on.a


## Something at one end of a line is gone, and the section up to it goes too. If nothing but
## one other end is left at the far side of that section, then that one led nowhere else, and
## its section goes as well.
func lose_end(line: Dictionary, first: bool) -> void:
	var s := section(line, line.path[0] if first else line.path[-1])
	if first:
		s[0] = 0.0
	else:
		s[1] = Lines.length(line)
	var part := Lines.stretch(line, s[0], s[1])
	var at := part[-1] if first else part[0]
	_cut_line(line, s[0], s[1])
	for l in lines:
		for side: Array in [["i", 0], ["k", -1]]:
			if l[side[0]] == Lines.LOOSE and l.path[side[1]].distance_to(at) < Lines.SAME and not _joined_at(l, at):
				lose_end(l, side[1] == 0)
				return


func _joined_at(line: Dictionary, at: Vector3) -> bool:
	return lines.any(func(l: Dictionary) -> bool:
		return (l.has("from") and is_same(l.from, line) and l.path[0].distance_to(at) < Lines.SAME) or (l.has("on") and is_same(l.on, line) and l.path[-1].distance_to(at) < Lines.SAME))


## Takes away the sections that led to parts and lines which are not here any more.
func _lose_ends(here: Dictionary) -> void:
	var n := 0
	while n < lines.size():
		var l := lines[n]
		var first: bool = not here.has(l.a) if l.i >= 0 else l.has("from") and _line_index(l.from) < 0
		var last: bool = not here.has(l.b) if l.k >= 0 else l.has("on") and _line_index(l.on) < 0
		if first or last:
			lose_end(l, first)
			n = 0
		else:
			n += 1


## Works out what holds on to what without welds, and what is connected to what.
func _connect_all() -> void:
	if _sorted.is_empty():
		_find_ends()
		latches = _find_latches()
		_nets = {"cable": _net("cable", latches), "pipe": _net("pipe", latches)}
	else:
		latches = _sorted.latches
		_junk.append(_nets)
		_nets = _sorted.nets
	hinges.wire()
	lights.find()
	lights.wire()
	_heads = {}
	for part in _sorted.busy if _sorted.has("busy") else parts:
		if part.type == "core":
			_heads[_nets.cable[part]] = true


## What has to be right before anything else is worked out: cables and pipes that lead nowhere, and hinges.
func _find_ends() -> void:
	var here := {}
	for part in parts:
		here[part] = true
	_lose_ends(here)
	hinges.find()


## Devices held by hard points, crates that lie side by side, and the halves of hinges.
func _find_latches() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for h in hinges.all:
		var size := h.a.size
		if not _torn.has([h.a, h.b]):
			_latch(out, h.a, h.b, Hinge.PIN[h.a.type], Vector3(size.x, 0, 0), Vector3(0, 0, size.y * 0.3))
	var points := parts.filter(func(p: Part) -> bool: return Parts.MOUNT_FACE.has(p.type))
	var crates := parts.filter(func(p: Part) -> bool: return p.type == "crate")
	if not points.is_empty():
		var places := PackedVector3Array()
		var widest := 0.0
		for point: Part in points:
			places.append(point.xform.origin)
			widest = maxf(widest, point.size.length())
		for part in parts:
			if not Parts.MOUNTS.has(part.type):
				continue
			var from := part.xform.origin
			var far: float = Parts.MOUNTS[part.type][1] + Parts.WIDE.get(part.type, 0.0) * 1.5 + (part.size.length() + widest) / 2.0 + 0.1
			for i in points.size():
				if from.distance_squared_to(places[i]) > far * far:
					continue
				var point: Part = points[i]
				if Parts.is_mounted(part, point) and not _torn.has([point, part]):
					var wide := point.size.x * 0.7
					_latch(out, point, part, Vector3(0, 0, -Parts.MOUNT_FACE[point.type]), Vector3(wide, 0, 0), Vector3(0, wide / 2.0, 0))
					if not Parts.WIDE.has(part.type):
						break # one device sits on one hard point
	for i in crates.size():
		for k in range(i + 1, crates.size()):
			if Parts.crates_meet(crates[i], crates[k]) and not _torn.has([crates[i], crates[k]]):
				var way: Vector3 = crates[i].xform.basis.inverse() * (crates[k].xform.origin - crates[i].xform.origin) / 2.0
				var along := Vector3.UP if absf(way.y) < 0.4 else Vector3.RIGHT
				_latch(out, crates[i], crates[k], way, along * 0.8, along.cross(way.normalized()) * 0.4)
	for pair: Array in Panels.find(parts, _torn):
		var mid: Vector3 = pair[1].xform.origin
		out.append(Weld.make(pair[0], pair[1], mid, mid + pair[1].xform.basis.x * 0.1, Weld.RADIUS))
	return out


## Two bars of metal across the place where two parts meet.
static func _latch(into: Array[Dictionary], a: Part, b: Part, at: Vector3, along: Vector3, aside: Vector3) -> void:
	for side: Vector3 in [aside, -aside]:
		into.append(Weld.make(a, b, a.xform * (at + side - along / 2.0), a.xform * (at + side + along / 2.0), Weld.THICKEST))


## Numbers the groups of parts joined by one kind of line. Lines take part as well, because
## one can lead on to others without a part of its own.
func _net(kind: String, held: Array[Dictionary]) -> Dictionary:
	var number := {}
	for part in parts:
		number[part] = number.size() + 1
	var up := range(number.size() + lines.size() + 1) # lines come after the parts
	var top := func(n: int) -> int:
		while up[n] != n:
			n = up[n]
		return n
	var join := func(a: int, b: int) -> void:
		up[top.call(a)] = top.call(b)
	for n in lines.size():
		var l := lines[n]
		if l.kind != kind:
			continue
		var me := number.size() + 1 + n
		if l.i >= 0:
			join.call(number[l.a], me)
		if l.k >= 0:
			join.call(number[l.b], me)
		for key: String in ["from", "on"]:
			if l.has(key):
				join.call(number.size() + 1 + _line_index(l[key]), me)
	for l in held:
		if l.a.type == "hardpoint" or l.a.type in (["crate", "nozzle_point"] if kind == "pipe" else ["point"]) or (kind == "cable" and Panels.passes(l.a, l.b)):
			join.call(number[l.a], number[l.b])
	var out := {}
	for part in parts:
		out[part] = top.call(number[part])
	return out


## Whether a part gets orders from a flight computer. Without cables every part does.
func linked(part: Part) -> bool:
	return not wired or part.type in Parts.PIPE_ONLY or _heads.has(_nets.cable.get(part, 0))


## Whether someone in this seat can fly the ship.
func answers(seat: Part) -> bool:
	return has_type("core") and linked(seat)


## Whether someone other than you sits in one of the seats and can still fly it.
func has_pilot() -> bool:
	return of_type("seat").any(func(p: Part) -> bool: return p.pilot != "" and not p.slain and answers(p))


## Whether anybody of its crew is alive, able to fly it or not.
func has_crew() -> bool:
	return of_type("seat").any(func(p: Part) -> bool: return p.pilot != "" and not p.slain)


## Takes whoever sits in a seat out of it. They float off.
func pull_out(seat: Part) -> void:
	if seat.pilot.is_empty():
		return
	var at := global_transform * seat.xform * Transform3D(Basis(), Crew.PLACE)
	debris.emit(Crew.mesh(seat.pilot, false), at, linear_velocity + angular_velocity.cross(at.origin - world_center()) + global_basis * (seat.xform.basis * Vector3(0, 0.7, -0.5)))
	seat.pilot = ""
	seat.slain = false
	if seat.node:
		Crew.dress(seat, false)


func _piped(part: Part, type: String) -> Array[Part]:
	var net: int = _nets.get("pipe", {}).get(part, 0)
	return of_type(type).filter(func(p: Part) -> bool: return not wired or _nets.pipe.get(p, -1) == net)


## The storage crates a part has a pipe to.
func crates_for(part: Part) -> Array[Part]:
	return _piped(part, "crate")


## The storage somebody can look into from here. The seat sees all of the ship's, piped to it or not.
func storage_from(part: Part) -> Array[Part]:
	if part.type == "chest":
		return [part]
	if part.type != "seat":
		return crates_for(part)
	return parts.filter(func(p: Part) -> bool: return p.store != null)


func tanks_for(part: Part) -> Array[Part]:
	return _piped(part, "tank") if wired else [] as Array[Part]


static func _fuel_in(tanks: Array) -> float:
	var sum := 0.0
	for t: Part in tanks:
		sum += t.fuel
	return sum


## How full all the tanks are, 0..1, or -1 for a ship that needs no fuel.
func fuel_left() -> float:
	if not wired:
		return -1.0
	var tanks := of_type("tank")
	return _fuel_in(tanks) / (Parts.stat("tank", "fuel") * tanks.size()) if not tanks.is_empty() else 0.0


## [litres in all the tanks, litres that fit]
func propellant() -> Array[float]:
	var tanks := of_type("tank")
	return [_fuel_in(tanks), Parts.stat("tank", "fuel") * tanks.size()]


## [slots in use, slots in all, kilograms of ore, whether there is only ore] of all the
## storage on board. A slot that is half full counts as half.
func cargo() -> Array:
	var used := 0.0
	var slots := 0
	var ore := 0
	var pure := true
	for part: Part in _holds():
		slots += part.store.slots.size()
		for s in part.store.slots:
			if s.is_empty():
				continue
			used += float(s.count) / part.store.stack_of(s.id)
			if Items.is_ore(s.id):
				ore += s.count
			else:
				pure = false
	return [used, slots, ore, pure]


## The parts that things can be stored in.
func _holds() -> Array:
	_sort_types()
	var out := []
	for type: String in _by_type:
		if Parts.DEFS[type].has("slots"):
			out.append_array(_by_type[type])
	return out


func _burn_fuel(delta: float) -> void:
	for i in _thrusters.size():
		var need := _throttles[i] * Parts.stat(_thrusters[i].type, "burn") * delta
		if need <= 0.0:
			continue
		var full: Array = _tanks[i].filter(func(t: Part) -> bool: return t.fuel > 0.0)
		for t: Part in full:
			t.fuel = maxf(t.fuel - need / full.size(), 0.0)
		if _fuel_in(full) <= 0.0:
			_pushes[i] = Vector3.ZERO
			_twists[i] = Vector3.ZERO
			_throttles[i] = 0.0


func _draw_lines(soon := false) -> void:
	if not _lines_changed:
		return
	_tubes_late = soon and not is_inside_tree()
	if _tubes_late:
		return # in its first step
	if soon and _tubes_task >= 0:
		if not WorkerThreadPool.is_task_completed(_tubes_task):
			return # once those are done
	_lines_changed = false
	_end_tubes()
	if _tubes == null:
		_tubes = MeshInstance3D.new()
		_tubes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # thin, and hundreds of thousands of triangles
		add_child(_tubes)
		if far:
			FarShip.hide_behind(_tubes)
	var still := lines if hinges.moving.is_empty() else lines.filter(func(l: Dictionary) -> bool: return not hinges.draws(l))
	if soon and is_inside_tree() and not still.is_empty():
		var copies: Array[Dictionary] = []
		for l in still:
			copies.append(l.duplicate())
			copies[-1].path = l.path.duplicate()
		_tubes_job = {"lines": copies}
		_tubes_task = WorkerThreadPool.add_task(_make_tubes.bind(_tubes_job), true)
	else:
		_tubes.mesh = null if still.is_empty() else drawn_lines if drawn_lines else Lines.mesh(still)
	drawn_lines = null # it only fits the lines as they were at first


static func _make_tubes(job: Dictionary) -> void:
	job["mesh"] = Lines.mesh(job.lines)


## Shows the cables and pipes that a worker thread has made.
func _end_tubes() -> void:
	if _tubes_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_tubes_task)
		_tubes_task = -1
		_tubes.mesh = _tubes_job.mesh
		_tubes_job = {}


## Thruster force available along each local axis direction.
func thrust_along(direction: Vector3) -> float:
	var sum := 0.0
	for push in _pushes:
		sum += maxf(0.0, push.dot(direction))
	return sum


## How fast the thrusters can start a turn around an axis, in rad/s².
func turn_along(axis: Vector3) -> float:
	var before := _throttles.duplicate() # this only asks, the thrusters go on as they are
	var t := steer(Vector3.ZERO, axis * 1e5, 40)
	_throttles.assign(before)
	return maxf(t[1].dot(axis), 0.0) / (train.get("inertia", inertia) as Vector3).dot(axis.abs())


## What gives power and what uses it: {"made", "most", "now", "users"}. `most` is with
## everything running at once, which is what power_ratio goes by; `now` is what runs at this
## moment. `users` is type -> [how many, what they use at most together].
func power() -> Dictionary:
	var out := {"made": 0.0, "most": 0.0, "now": 0.0, "users": {}}
	for part in parts:
		if linked(part):
			out.made += Parts.stat(part.type, "power")
		var draw := Parts.stat(part.type, "draw")
		if draw <= 0.0:
			continue
		out.most += draw
		var user: Array = out.users.get_or_add(part.type, [0, 0.0])
		user[0] += 1
		user[1] += draw
		var work := 0.0
		if part.type in Parts.ENGINES:
			var i := _thrusters.find(part)
			work = _throttles[i] if i >= 0 else 0.0
		elif part.type in Parts.GUNS:
			work = 1.0 if trigger and part in _guns and (part.type == weapon if weapon else not part.type in Parts.DIGGERS) else 0.0
		elif part.type in Pdc.TYPES:
			work = 1.0 if part.live.has("goal") else 0.25
		elif Parts.stat(part.type, "gyro") > 0.0:
			work = _trimming
		elif ShipLight.is_light(part.type):
			work = 1.0 if lights.wanted(part) else 0.0
		else:
			work = 1.0
		out.now += draw * work
	out.now = minf(out.now, out.made) # there is no more to have
	return out


## How hard each thruster is firing, 0..1.
func throttles() -> Array[float]:
	return _throttles


## The middle of the thrusters that are firing, in ship space.
func burn_center() -> Vector3:
	var sum := 0.0
	var at := Vector3.ZERO
	for i in _thrusters.size():
		at += _thrusters[i].center() * _throttles[i]
		sum += _throttles[i]
	return at / sum if sum > 0.0 else center_of_mass


func world_center() -> Vector3:
	return global_transform * center_of_mass


func radius() -> float:
	if _radius < 0.0:
		_radius = 1.0
		for part in parts:
			_radius = maxf(_radius, part.center().distance_to(center_of_mass) + part.extent().length() / (1.0 if part.type == "rock" else 2.0))
	return _radius


func to_blueprint() -> Array:
	var out := []
	var number := {}
	for part in parts:
		number[part] = number.size()
		var q := part.xform.basis.get_rotation_quaternion()
		var o := part.xform.origin
		out.append({"t": part.type, "p": [o.x, o.y, o.z], "q": [q.x, q.y, q.z, q.w], "s": [part.size.x, part.size.y, part.size.z]})
		if part.store and not part.store.empty():
			out[-1]["c"] = part.store.to_data()
		if not part.setup.is_empty():
			out[-1]["u"] = part.setup.duplicate()
		if not part.coat.is_empty():
			out[-1]["k"] = Coat.to_data(part.coat)
		if part.plating > 0:
			out[-1]["mat"] = part.plating
		if part.foot > 0.0:
			out[-1]["foot"] = part.foot
		if part.pilot:
			out[-1]["o"] = part.pilot
			if part.slain:
				out[-1]["slain"] = true
	# Without this mark a ship is from before there were welds, and gets them for free.
	out.append({"welded": true, "wired": true} if wired else {"welded": true})
	for w in welds:
		out.append({"weld": [number.get(w.a, -1), number.get(w.b, -1)], "p": [w.from.x, w.from.y, w.from.z, w.to.x, w.to.y, w.to.z], "r": w.r})
	for l in lines:
		var path := []
		for p: Vector3 in l.path.slice(1, -1):
			path.append_array([p.x, p.y, p.z])
		out.append({"line": [number.get(l.a, -1), l.i, number.get(l.b, -1), l.k], "kind": l.kind, "path": path})
		if l.has("from"):
			out[-1]["from"] = _line_index(l.from) # among the lines, in this order
		if l.has("on"):
			out[-1]["on"] = _line_index(l.on)
		if l.i < 0:
			out[-1]["at"] = [l.path[0].x, l.path[0].y, l.path[0].z]
		if l.k < 0:
			out[-1]["to"] = [l.path[-1].x, l.path[-1].y, l.path[-1].z]
	return out


## Replaces all parts. Skips entries that are not valid.
func load_blueprint(data: Array) -> void:
	go_on_loading(start_loading(data))


## The first step of loading a blueprint bit by bit, for ships that turn up during the game.
## Returns what go_on_loading() needs.
func start_loading(data: Array) -> Dictionary:
	for part in parts.duplicate():
		remove_part(part)
	var old := not data.any(func(d: Variant) -> bool: return d is Dictionary and d.has("welded"))
	wired = data.any(func(d: Variant) -> bool: return d is Dictionary and d.has("wired")) or not data.any(func(d: Variant) -> bool: return d is Dictionary and d.has("t"))
	lines.clear()
	_lines_changed = true
	_torn.clear()
	# made: parts by their place in the list, null where one was skipped. laid: the same for lines, with {}.
	return {"data": data, "next": 0, "old": old, "made": [] as Array[Part], "laid": [] as Array[Dictionary]}


## Loads for about this long, in milliseconds. Returns whether the ship is finished.
func go_on_loading(job: Dictionary, most := INF) -> bool:
	var data: Array = job.data
	var made: Array[Part] = job.made
	var laid: Array[Dictionary] = job.laid
	var start := Time.get_ticks_usec()
	while job.next < data.size():
		if Time.get_ticks_usec() - start > most * 1000.0:
			return false
		var d: Variant = data[job.next]
		job.next += 1
		if d is Dictionary and _numbers(d.get("weld"), 2) and _numbers(d.get("p"), 6):
			var i := int(d.weld[0])
			var k := int(d.weld[1])
			var a: Part = made[i] if i >= 0 and i < made.size() else null
			var b: Part = made[k] if k >= 0 and k < made.size() else null
			# Saves of version 9 may also hold welds without a beam. Those are gone.
			if a and b and _beam_of(a, b) == b:
				b = a
				a = made[k]
			if a and b and Weld.is_beam(a):
				welds.append(Weld.make(a, b, Vector3(d.p[0], d.p[1], d.p[2]), Vector3(d.p[3], d.p[4], d.p[5]), clampf(float(d.get("r", Weld.RADIUS)), Weld.THINNEST, Weld.THICKEST)))
			continue
		if d is Dictionary and _numbers(d.get("line"), 4):
			laid.append(_load_line(d, made, laid))
			if not laid[-1].is_empty():
				laid[-1]["slot"] = int(d.get("n", laid.size() - 1))
			continue
		if not (d is Dictionary and d.get("t") is String):
			continue
		made.append(null)
		var type: String = "core" if d.t == "cockpit" else d.t # older saves
		if not Parts.DEFS.has(type):
			continue
		if not (_numbers(d.get("p"), 3) and _numbers(d.get("q"), 4) and _numbers(d.get("s"), 3)):
			continue
		var q := Quaternion(d.q[0], d.q[1], d.q[2], d.q[3])
		if q.length_squared() < 0.01:
			continue
		made[-1] = Part.create(type, Transform3D(Basis(q.normalized()), Vector3(d.p[0], d.p[1], d.p[2])), Vector3(d.s[0], d.s[1], d.s[2]))
		if made[-1].store:
			made[-1].store.load_data(d.get("c"))
		made[-1].slot = int(d.get("n", made.size() - 1))
		made[-1].setup = Parts.settings(type, d.get("u"))
		made[-1].coat = Coat.from_data(d.get("k"))
		made[-1].plating = Coat.plating_from(type, d.get("mat"))
		made[-1].foot = Feet.clean(d.get("foot"))
		if type == "seat" and Crew.SUITS.has(d.get("o")):
			made[-1].pilot = d.o
			made[-1].slain = d.get("slain") == true
		add_part(made[-1], job.old)
	if most < INF and Time.get_ticks_usec() - start > 1000:
		return false # the last step takes long enough by itself
	refresh()
	return true


func _load_line(d: Dictionary, made: Array[Part], laid: Array[Dictionary]) -> Dictionary:
	const MOST := 200 # corners
	var ends := [int(d.line[0]), int(d.line[2])]
	var ports := [int(d.line[1]), int(d.line[3])]
	if not (d.get("kind") is String and Lines.RADIUS.has(d.kind) and d.get("path") is Array) or d.path.size() > MOST * 3 or not _numbers(d.path, d.path.size()):
		return {}
	var found := []
	for e in 2:
		if ports[e] >= 0:
			if ends[e] < 0 or ends[e] >= made.size() or made[ends[e]] == null:
				return {}
			var type := made[ends[e]].type
			if ports[e] >= Parts.PORTS.get(type, []).size() or not Parts.takes(type, ports[e], d.kind) or not port_free(made[ends[e]], ports[e]):
				return {}
			found.append([made[ends[e]], ports[e]])
			continue
		var spot: Variant = d.get("to" if e else "at")
		if not _numbers(spot, 3):
			return {}
		var at := Vector3(spot[0], spot[1], spot[2])
		if ports[e] == Lines.LOOSE:
			found.append(Lines.loose_at(at))
			continue
		var on: Variant = d.get("on" if e else "from")
		if ports[e] != Lines.JOINED or not _numbers([on], 1) or on < 0 or on >= laid.size() or laid[int(on)].get("kind") != d.kind:
			return {}
		found.append([laid[int(on)].a, Lines.JOINED, laid[int(on)], at])
	if ports[0] >= 0 and ports[1] >= 0 and ends[0] == ends[1]:
		return {}
	var corners: Array[Vector3] = []
	for i in d.path.size() / 3:
		corners.append(Vector3(d.path[i * 3], d.path[i * 3 + 1], d.path[i * 3 + 2]))
	var line := Lines.between(d.kind, found[0], found[1], corners)
	add_line(line)
	return line


static func _numbers(value: Variant, count: int) -> bool:
	return value is Array and value.size() == count and value.all(func(n: Variant) -> bool: return (n is float or n is int) and is_finite(n))


## The parts that could be within CLOSE of a ship-space point. All of them, except for bodies
## so large that they know better.
func near(_point: Vector3) -> Array[Part]:
	return parts


## Distance from a ship-space point to the nearest material.
func gap_to(point: Vector3) -> float:
	var gap := INF
	for part in parts:
		gap = minf(gap, part.distance_to(point))
	return gap


## Finds the part under a world-space ray: {"part", "point", "normal"} in ship space, or {}.
## With a control panel in hand (`holding`), the bracket of a seat counts as a surface.
func pick(world_from: Vector3, world_dir: Vector3, skip := [], holding := "") -> Dictionary:
	var inv := global_transform.affine_inverse()
	var best := {}
	var some: Array = parts
	if blocks and holding.is_empty():
		some = blocks.on_ray(inv * world_from, inv.basis * world_dir)
	for part: Part in some:
		if part.type in skip:
			continue
		var h := part.raycast(inv * world_from, inv.basis * world_dir)
		if part.type == "seat" and Panels.TYPES.has(holding):
			var there := Panels.bracket(part, inv * world_from, inv.basis * world_dir)
			if there.get("t", INF) < h.get("t", INF):
				h = there
		if not h.is_empty() and h.t < best.get("t", INF):
			best = h
			best["part"] = part
	return best


# --- Welding ----------------------------------------------------------------------

## Adds the welds from Weld.plan(), in place of `instead`. Going over a weld that is
## already there leaves the thicker of the two. Returns the welds that were added.
func put_welds(plan: Array[Dictionary], instead: Array, born: float) -> Array:
	const SAME := 0.015
	_finish_job()
	var added := []
	var kept: Array[Dictionary] = []
	for w in welds:
		if instead.any(func(o: Dictionary) -> bool: return is_same(o, w)):
			continue
		var left: Array[Dictionary] = [w]
		for n in plan:
			if n.r > w.r and n.a == w.a and (n.b == w.b or w.a == w.b) and Weld.gap(n, Geometry3D.get_closest_points_between_segments(n.from, n.to, w.from, w.to)[1]) < SAME:
				var rest: Array[Dictionary] = []
				for piece in left:
					rest.append_array(Weld.without(piece, n, SAME))
				left = rest
		kept.append_array(left)
	welds = kept
	for n in plan:
		var left: Array[Dictionary] = [n]
		for w in kept:
			if w.r >= n.r and n.a == w.a and (n.b == w.b or n.a == n.b) and Weld.gap(n, Geometry3D.get_closest_points_between_segments(n.from, n.to, w.from, w.to)[1]) < SAME:
				var rest: Array[Dictionary] = []
				for piece in left:
					rest.append_array(Weld.without(piece, w, SAME))
				left = rest
		for piece in left:
			piece.born = born
			piece.done = Part.clock
			welds.append(piece)
			added.append(piece)
	return added


## Takes away the welds next to a ship-space point.
func unweld(point: Vector3) -> int:
	var before := welds.size()
	welds = welds.filter(func(w: Dictionary) -> bool: return Weld.gap(w, point) > w.r + 0.03)
	return before - welds.size()


## The seams between a beam and another part, remembered for as long as both stay as they are.
func _seams_of(a: Part, b: Part) -> Array:
	var key := [a.get_instance_id(), a.solids.size(), b.get_instance_id(), b.solids.size()]
	if not _seams.has(key):
		if _seams.size() > 4000:
			_seams.clear()
		_seams[key] = Weld.main_seams(a, b) if a.solids.size() * b.solids.size() < 900 else []
	return _seams[key]


## The nearest spot on a seam within `reach` of a ship-space point, or the point itself.
func snap_to_seam(point: Vector3, reach: float) -> Vector3:
	var near: Array[Part] = []
	for part in parts:
		if part.within(point, reach):
			near.append(part)
	var best := reach
	var out := point
	for i in near.size():
		for k in range(i + 1, near.size()):
			var beam := _beam_of(near[i], near[k])
			if beam == null:
				continue
			for seam: Array in _seams_of(beam, near[k] if beam == near[i] else near[i]):
				var p := Geometry3D.get_closest_point_to_segment(point, seam[0], seam[1])
				if p.distance_to(point) < best:
					best = p.distance_to(point)
					out = p
	return out


## The first of two parts that is a beam, or null.
static func _beam_of(a: Part, b: Part) -> Part:
	return a if Weld.is_beam(a) else b if Weld.is_beam(b) else null


## What only locks on and is never welded.
static func _unwelded(type: String) -> bool:
	return Parts.MOUNT_ON.has(type) or Panels.light(type)


## The seams between beams and parts that touch them without being welded to them, as
## [from, to, beam, part]. A door may touch its frame: what turns on a hinge is not to be welded
## to what holds that hinge.
func open_seams() -> Array:
	var whole := {} # which piece of the ship each part belongs to
	var sides := {} # and the same with every hinge taken apart
	if not hinges.all.is_empty():
		for by: Array in [[links(), whole], [links(hinges.all), sides]]:
			for part in parts:
				if not by[1].has(part):
					for near in reached(part, by[0]):
						by[1][near] = part
	var laid := {}
	for w in welds:
		laid[[w.a, w.b]] = true
		laid[[w.b, w.a]] = true
	var out := []
	var areas := parts.map(func(p: Part) -> AABB: return (p.xform * p.bounds).grow(Weld.TOUCH))
	for i in parts.size():
		var area: AABB = areas[i]
		for k in range(i + 1, parts.size()):
			var beam := _beam_of(parts[i], parts[k])
			if beam == null or _unwelded(parts[i].type) or _unwelded(parts[k].type) or not area.intersects(areas[k]) or laid.has([parts[i], parts[k]]):
				continue
			if whole.get(parts[i]) == whole.get(parts[k]) and sides.get(parts[i]) != sides.get(parts[k]):
				continue
			var other := parts[k] if beam == parts[i] else parts[i]
			for seam: Array in _seams_of(beam, other):
				out.append([seam[0], seam[1], beam, other])
	return out


## What is still to be welded between one part and the beams it touches, or between a beam
## and all that touches it, as [from, to, beam, part]. Half a weld leaves the other half.
func open_runs(part: Part) -> Array:
	const SAME := 0.015
	var out := []
	if _unwelded(part.type):
		return out
	var area := (part.xform * part.bounds).grow(Weld.TOUCH)
	for other in parts:
		var beam := _beam_of(other, part)
		if other == part or beam == null or _unwelded(other.type) or not area.intersects(other.xform * other.bounds):
			continue
		var held := part if beam == other else other
		var laid := welds.filter(func(w: Dictionary) -> bool: return (w.a == beam and w.b == held) or (w.a == held and w.b == beam))
		for seam: Array in _seams_of(beam, held):
			var left: Array[Dictionary] = [Weld.make(beam, held, seam[0], seam[1])]
			for w: Dictionary in laid:
				var rest: Array[Dictionary] = []
				for piece in left:
					if Weld.gap(w, Geometry3D.get_closest_points_between_segments(w.from, w.to, piece.from, piece.to)[1]) < SAME:
						rest.append_array(Weld.without(piece, w, SAME))
					else:
						rest.append(piece)
				left = rest
			for piece in left:
				if Weld.length(piece) > Weld.STEP * 1.2 or laid.is_empty():
					out.append([piece.from, piece.to, beam, held])
	return out


## Whether a part, wherever it would be in this ship, is held by it: by a weld to a beam that
## it touches, by a hard point, or as a storage crate next to another.
func would_hold(part: Part) -> bool:
	var area := (part.xform * part.bounds).grow(Weld.TOUCH)
	for other in parts:
		if not area.intersects(other.xform * other.bounds):
			continue
		if Parts.is_mounted(part, other) or Parts.is_mounted(other, part) or Panels.hold(part, other) or Parts.crates_meet(part, other):
			return true
		var beam := _beam_of(other, part)
		if beam and not _unwelded(part.type) and not _unwelded(other.type) and not Weld.main_seams(beam, part if beam == other else other).is_empty():
			return true
	return false


## Cuts a part free from all its welds, and a device from its hard point. What hung on it
## alone stays with it. Returns false if nothing held it.
func free_part(part: Part) -> bool:
	_finish_job()
	var before := welds.size()
	welds = welds.filter(func(w: Dictionary) -> bool: return w.a != part and w.b != part)
	var loose := welds.size() < before
	if Parts.MOUNTS.has(part.type) or part.type == "crate":
		for l in latches:
			if l.a == part or l.b == part:
				_torn[[l.a, l.b]] = true
				_torn[[l.b, l.a]] = true
				loose = true
	if Panels.TYPES.has(part.type): # what sits on it stays on it
		for l in latches:
			if (l.a == part or l.b == part) and not Panels.DEVICES.has(l.a.type) and not Panels.DEVICES.has(l.b.type):
				loose = true
		if loose:
			for other in parts:
				if other != part and not Panels.DEVICES.has(other.type):
					_torn[[part, other]] = true
					_torn[[other, part]] = true
	if loose:
		come_apart()
	return loose


## Lets go of whatever nothing holds any more, without a jolt.
func come_apart() -> void:
	latches = _find_latches()
	_gentle = true
	_after_loss()
	_gentle = false


## Takes a part out for good without breaking anything, both halves of a hinge. Returns the stacks
## that were in it.
func grind_away(part: Part) -> Array:
	_finish_job()
	if not parts.has(part):
		return []
	pull_out(part)
	var held := []
	if part.store:
		held = part.store.slots.filter(func(slot: Dictionary) -> bool: return not slot.is_empty())
		part.store.load_data([])
	for gone: Part in [part, hinges.partner(part)]:
		if gone:
			remove_part(gone)
	latches = _find_latches()
	_gentle = not has_meta("npc")
	_after_loss()
	_gentle = false
	return held


## Welds every seam that is still open.
func weld_all() -> void:
	for run: Array in open_seams():
		welds.append(Weld.make(run[2], run[3], run[0], run[1], Weld.RADIUS, Part.clock))
	refresh()


## Takes over all parts of another ship, where it is now. The two move on together.
func absorb(other: Ship) -> void:
	_finish_job()
	other._finish_job()
	var shift := global_transform.affine_inverse() * other.global_transform
	shift.basis = shift.basis.orthonormalized()
	_seams.clear()
	var total := mass + other.mass
	var v := (linear_velocity * mass + other.linear_velocity * other.mass) / total
	var w := (angular_velocity * mass + other.angular_velocity * other.mass) / total
	for part: Part in other.parts.duplicate():
		other._drop(part)
		part.xform = shift * part.xform
		part.layer_at = shift * part.layer_at
		part.slot = plan.place_for(self, part) if plan else -1
		add_part(part, false)
		for pair: Array in _torn.keys(): # it can lock on again
			if part in pair:
				_torn.erase(pair)
	for bead in other.welds:
		welds.append(Weld.make(bead.a, bead.b, shift * bead.from, shift * bead.to, bead.r, bead.born))
	other.welds = []
	for l in other.lines:
		for i in l.path.size():
			l.path[i] = shift * l.path[i]
		l.erase("slot")
		add_line(l)
	other.lines = []
	wired = wired or other.wired
	other.queue_free()
	refresh()
	linear_velocity = v
	angular_velocity = w


# --- Destruction ----------------------------------------------------------------

## What each part is held by: {part: [parts]}, without the pins of some hinges if asked.
func links(but: Array[Hinge] = []) -> Dictionary:
	var links := {}
	for part in parts:
		links[part] = []
	for w in welds:
		links[w.a].append(w.b)
		links[w.b].append(w.a)
	for l in latches:
		if links.has(l.a) and links.has(l.b) and not but.any(func(h: Hinge) -> bool: return l.a == h.a and l.b == h.b):
			links[l.a].append(l.b)
			links[l.b].append(l.a)
	return links


## Everything that hangs together with a part.
static func reached(start: Part, by: Dictionary) -> Array[Part]:
	var seen := {start: true}
	var group: Array[Part] = [start]
	var i := 0
	while i < group.size():
		for other: Part in by[group[i]]:
			if not seen.has(other):
				seen[other] = true
				group.append(other)
		i += 1
	return group


## Sets of parts still welded together. A healthy ship has exactly one.
func groups(by := {}) -> Array:
	if by.is_empty():
		by = links()
	var seen := {}
	var out := []
	for start in parts:
		if seen.has(start):
			continue
		var group := reached(start, by)
		for part in group:
			seen[part] = true
		out.append(group)
	return out


## Whether nothing can be damaged at a place on it: it is in the hangar of a station, or that place is.
func safe_at(world_position: Vector3) -> bool:
	if Shelter.stations.is_empty() or not is_inside_tree() or has_type("rock"):
		return false
	return Shelter.covers(world_position) or Shelter.covers(world_center())


## A weapon hit at a world position: burns a small hole with glowing edges.
func hit(world_position: Vector3, damage: float, spread: float) -> void:
	_burn_now({"points": PackedVector3Array([to_local(world_position)]), "damage": damage, "device": damage, "spread": spread, "melt": false})


## A cutting beam that passed over these ship-space points, oldest first. It melts
## glass as well, where a shot would break it.
func cut(points: PackedVector3Array, damage: float, device_damage: float, spread: float) -> void:
	_burn_now({"points": points, "damage": damage, "device": device_damage, "spread": spread, "melt": true})


## The same two, worked out on a worker thread. The damage shows a few steps later,
## and everything that hits in the meantime is done in one go, so a barrage costs
## little more than a single shot.
func hit_soon(local_position: Vector3, damage: float, spread: float) -> void:
	_burn_soon({"points": PackedVector3Array([local_position]), "damage": damage, "device": damage, "spread": spread, "melt": false})


func _burn_soon(burn: Dictionary) -> void:
	if not safe_at(to_global(burn.points[-1])):
		_burns.append(burn)


## A bullet: a narrow hole along its path, given as ship-space points.
func pierce_soon(points: PackedVector3Array, damage: float, device_damage: float, spread: float) -> void:
	_burn_soon({"points": points, "damage": damage, "device": device_damage, "spread": spread, "melt": false})


func cut_soon(points: PackedVector3Array, damage: float, device_damage: float, spread: float) -> void:
	_burn_soon({"points": points, "damage": damage, "device": device_damage, "spread": spread, "melt": true})


func _burn_now(burn: Dictionary) -> void:
	if safe_at(to_global(burn.points[-1])):
		return
	_finish_job()
	_job_burns = [burn]
	_job_work = _prepare(_job_burns)
	_work(_job_work)
	_finish_job()
	for part: Part in _stale.keys():
		_sync(part)


## Damage is worked out in lots, one at a time: a worker thread changes copies of
## the parts, and the main thread then swaps them in, a few each step.
func _step_work() -> void:
	const BUDGET := 3500 # microseconds a step
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job):
			return
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
	_loss_wait -= get_physics_process_delta_time()
	if not _cutting.is_empty():
		_bit_by_bit = true
		_end_cuts()
		_bit_by_bit = false
		return
	if not _sort.is_empty():
		_end_sort()
		return
	if _refresh_due and not _busy():
		_begin_sort()
		return
	if _busy():
		_apply_some(BUDGET)
	if _busy() or not is_inside_tree():
		return
	if _loose and _loss_wait <= 0.0:
		# A large ship takes a while to sort out, so under steady fire it does that a few times a second.
		_loss_wait = clampf(parts.size() / 5000.0, 0.03, 0.25)
		_begin_sort()
		return
	if not _blasts.is_empty() and safe_at(world_center()):
		_blasts.clear() # it got into a hangar just in time
	if not _blasts.is_empty():
		_job_blast = _blasts[0]
		_job_work = _prepare_blast(_job_blast)
	elif not _burns.is_empty():
		const MOST := 8
		_job_burns = _burns.slice(0, MOST)
		_burns = _burns.slice(MOST)
		_job_work = _prepare(_job_burns)
	else:
		return
	_job = WorkerThreadPool.add_task(_work.bind(_job_work), true)


## Under fire a worker finds out what still holds together and what is connected to what, while
## the ship waits with further damage. On a big ship that is most of the work after a loss.
func _begin_sort() -> void:
	_loose = false
	_refresh_due = false
	if parts.is_empty():
		queue_free()
		return
	_find_ends()
	_sort = {"by": self, "junk": _junk}
	_junk = []
	_job = WorkerThreadPool.add_task(_sort_out.bind(_sort), true)


## Runs on a worker. It only looks at the ship, and nothing may change until it is done.
func _sort_out(job: Dictionary) -> void:
	job.junk.clear()
	job["links"] = links()
	job["groups"] = groups(job.links)
	if job.groups.size() == 1:
		var held := _find_latches()
		job["latches"] = held
		job["nets"] = {"cable": _net("cable", held), "pipe": _net("pipe", held)}
		job["layers"] = PartLayers.plan(parts)
		job["busy"] = _find_busy()
		job["weighed"] = _weigh()


func _end_sort() -> void:
	var done := _sort
	_sort = {}
	_links_now = done.links
	if done.groups.size() > 1:
		done.groups = _part_ways(done.groups, false)
		if done.groups.size() > 1: # the rest of them in the next steps
			_sort = done
			_links_now = {}
			_shape_now()
			return
		_loose = true # and once more, for what is left
		_loss_wait = 0.0
		_links_now = {}
		_shape_now() # or what came off would be stuck in the old shape
		return
	_sorted = done
	_settle_down()
	_sorted = {}
	_junk.append(done)


## Whether a lot is on its way.
func _working() -> bool:
	return _busy() or _loose or _refresh_due


func _busy() -> bool:
	return _job >= 0 or not _job_burns.is_empty() or not _job_blast.is_empty() or not _spots.is_empty()


## Anything else that changes parts must call this first, or wait until not _working().
func _finish_job() -> void:
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
	while not _sort.is_empty():
		_end_sort()
	if not _cutting.is_empty():
		_end_cuts()
	if _busy():
		_apply_some(1 << 40)
	if _loose:
		_loose = false
		_after_loss()
	if _refresh_due:
		_refresh_due = false
		_settle_down()


## Finds which parts the burns could reach: {"part", "copy", "burns"} each.
func _prepare(burns: Array) -> Array:
	var work := []
	var places := []
	var widest := 0.0
	for burn: Dictionary in burns:
		places.append_array(burn.points)
		widest = maxf(widest, burn.spread)
	for part: Part in blocks.close_to(places, widest * Chunk.GLOW + 0.1) if blocks else parts:
		if not Parts.is_structure(part.type):
			continue
		if part.type == "glass": # it does not burn through, it breaks
			var by := []
			for burn: Dictionary in burns:
				if not burn.melt and part.within(burn.points[-1], burn.spread * 0.5):
					by.append(burn)
			if not by.is_empty():
				work.append({"part": part, "copy": part.copy(), "glass": by})
				continue
		var reach := 1.7 if part.type == "rock" else 1.0
		var some := []
		for burn: Dictionary in burns:
			if part.type == "glass" and not burn.melt:
				continue
			for point: Vector3 in burn.points:
				if part.in_reach(point, burn.spread * reach):
					some.append([point, burn.damage, burn.spread * reach])
		if not some.is_empty():
			work.append({"part": part, "copy": part.copy(), "burns": some})
	return work


## An explosion cracks a large area, worked through from the centre outwards:
## {"part", "copy", "crack"} each, without a copy for devices.
func _prepare_blast(blast: Dictionary) -> Array:
	const MOST := 12
	if not blast.has("near"):
		blast["near"] = _parts_within(blast.at, blast.radius)
		blast["count"] = blast.near.size()
		_cut_welds([[blast.at, blast.radius * 0.75, 0.0]])
	var work := []
	for part: Part in blast.near.slice(0, MOST):
		if not parts.has(part):
			continue
		var item := {"part": part}
		if Parts.is_structure(part.type):
			item["copy"] = part.copy()
			item["crack"] = [blast.at, blast.radius * (2.0 if part.type == "glass" else 1.0), _shard_count(blast.radius, blast.count)]
		work.append(item)
	blast.near = blast.near.slice(MOST)
	return work


## The slow part. Touches nothing but the copies.
static func _work(work: Array) -> void:
	for w: Dictionary in work:
		if not w.has("copy"):
			continue
		var copy: Part = w.copy
		w["dug"] = false
		if w.has("glass"):
			w["broken"] = [] as Array[Part]
			for burn: Dictionary in w.glass:
				w.broken.append_array(copy.shatter(burn.points[-1], 1.2, 14))
			w["changed"] = not w.broken.is_empty()
			for shard: Part in w.broken:
				shard.build()
		elif w.has("crack"):
			w["broken"] = copy.shatter(w.crack[0], w.crack[1], w.crack[2])
			w["changed"] = not w.broken.is_empty()
			for shard: Part in w.broken:
				shard.build()
		else:
			w["changed"] = false
			for b: Array in w.burns:
				w.changed = copy.burn(b[0], b[1], b[2]) or w.changed
			if w.changed:
				w.dug = copy.finish()
		if w.changed:
			w["remains"] = copy.fragments()
			for r: Part in w.remains:
				r.build()


func _apply_some(budget: int) -> void:
	var swaps := 4 if _job_blast.is_empty() else 1 # parts a step, for handing over their welds takes long too, most of all in an explosion
	var began := Time.get_ticks_usec()
	_bit_by_bit = budget < 1 << 40
	_handing = true
	while _busy():
		if not _job_work.is_empty():
			_apply(_job_work.pop_front())
			if _job_work.is_empty():
				_hand_over()
		elif not _job_burns.is_empty():
			_side_effects(_job_burns.pop_front())
		elif not _job_blast.is_empty():
			_end_blast()
		else:
			if Time.get_ticks_usec() - began > 1000 and budget < 1 << 40:
				break # it is a big step, so it gets one of its own
			_end_burns()
			if _job >= 0:
				break
		_revision += 1 # a structure check under way no longer matches the parts
		if Time.get_ticks_usec() - began > budget or (_handed.size() >= swaps and budget < 1 << 40):
			break
	_hand_over()
	_handing = false
	_bit_by_bit = false


## Something came off. Under fire that is sorted out in one of the next steps.
func _lose() -> void:
	if _bit_by_bit:
		_loose = true
	else:
		_after_loss()


func _end_blast() -> void:
	var blast := _job_blast
	_job_blast = {}
	if blast.near.is_empty():
		_blasts.erase(blast)
		_cut_welds([[blast.at, 0.0, blast.radius * 2.0]])
		_lose()


func _apply(w: Dictionary) -> void:
	var part: Part = w.part
	if not parts.has(part):
		return
	if not w.has("copy"):
		_hurt_device(part, _job_blast.at, 360.0, _job_blast.radius)
		return
	if not w.changed:
		return
	_report(part, w.copy.mined)
	for piece: Part in w.remains + w.get("broken", []): # a hinge may have moved it meanwhile
		piece.xform = part.xform
	if w.has("crack"):
		part.adopt(w.copy) # a part with nothing left must not come back whole
		_shards(part, w.broken, _job_blast.at, 9.0, DEBRIS_SIZE if _job_blast.count < 12 else DEBRIS_SIZE * 2.0, w.remains)
		return
	if w.has("glass"):
		part.adopt(w.copy)
		_shards(part, w.broken, w.glass[0].points[-1], 2.0, DEBRIS_SIZE, w.remains)
		_lost = true
		for burn: Dictionary in w.glass:
			burn["broke"] = true # and the welds further around it are checked
		return
	_lost = _lost or w.dug
	if w.remains.size() == 1 and w.remains[0] == w.copy and w.copy.visible():
		part.adopt(w.copy)
		_stale[part] = true
		_copies.erase(part)
		return
	var kept: Array[Part] = []
	for r: Part in w.remains:
		if r.bounds.size.length() < 0.2:
			_throw(r, r.center(), 1.5)
		else:
			kept.append(r)
	_replace(part, kept)


## What a burn does to devices, and to the welds around it.
func _side_effects(burn: Dictionary) -> void:
	var at: Vector3 = burn.points[-1]
	var reach: float = 2.6 if burn.has("broke") else burn.spread * 1.7 + 0.3
	for part: Part in blocks.close_to([at], burn.spread + 0.1) if blocks else parts.duplicate():
		if not Parts.is_structure(part.type):
			_lost = _hurt_device(part, at, burn.device, burn.spread) or _lost
	for point: Vector3 in burn.points:
		_spots.append([point, burn.spread * 0.4, reach])


## Welds near the burns melt, and what they held comes loose.
func _end_burns() -> void:
	var spots := _spots
	_spots = []
	if _bit_by_bit and blocks:
		_cutting = _plan_cuts(spots)
		_job = WorkerThreadPool.add_task(_find_cuts.bind(_cutting), true)
	else:
		_lose_welds(_cut_welds(spots))


func _end_cuts() -> void:
	var done := _cutting
	_cutting = {}
	_lose_welds(_put_cuts(done) if is_same(done.welds, welds) else _cut_welds(done.spots))


func _lose_welds(cut: bool) -> void:
	if cut or _lost:
		_lost = false
		_lose()


## Shows burned parts the way they are now, a few each step.
func _catch_up() -> void:
	const BUDGET := 2500 # microseconds a step
	var began := Time.get_ticks_usec()
	for part: Part in _stale.keys():
		_sync(part)
		if Time.get_ticks_usec() - began > BUDGET:
			return


## A crash or a blow at a world position: cracks parts into jagged shards at once.
## `kick` is a world velocity given to the pieces knocked loose.
## `count` asks for more shards in each part than the radius alone would give.
func shatter(world_position: Vector3, radius: float, force: float, count := 0, kick := Vector3.ZERO) -> void:
	if safe_at(world_position):
		return
	_finish_job()
	_kick = kick
	var at := to_local(world_position)
	var near := _parts_within(at, radius)
	var lost := _cut_welds([[at, radius * 0.35, radius * 0.35]])
	_handing = true
	for part in near:
		lost = _crack(part, at, radius, force, near.size(), count) or lost
	_hand_over()
	_handing = false
	if lost:
		_cut_welds([[at, 0.0, radius * 2.0]])
		_after_loss()
	_kick = Vector3.ZERO


func _parts_within(at: Vector3, radius: float) -> Array[Part]:
	var found := []
	for part: Part in blocks.close_to([at], radius + 0.1) if blocks else parts:
		if part.within(at, radius):
			found.append([part.distance_to(at), part])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array[Part] = []
	for f in found:
		out.append(f[1])
	return out


func _crack(part: Part, at: Vector3, radius: float, force: float, near: int, wanted := 0) -> bool:
	if not parts.has(part):
		return false
	if not Parts.is_structure(part.type):
		return _hurt_device(part, at, force * 40.0, radius)
	var broken := part.shatter(at, radius * (2.0 if part.type == "glass" else 1.0), _shard_count(radius, near, wanted))
	if broken.is_empty():
		return false
	_shards(part, broken, at, force, DEBRIS_SIZE if near < 12 else DEBRIS_SIZE * 2.0)
	return true


## Fewer shards each when many parts break at once.
static func _shard_count(radius: float, near: int, wanted := 0) -> int:
	return clampi(mini(maxi(int(radius * 7.0), wanted), 50 / maxi(near, 1)), 3, 12)


## Devices have hit points. As they lose them, pieces break off, and when none are left the
## rest shatters. Returns true if this one is destroyed.
func _hurt_device(part: Part, at: Vector3, damage: float, spread: float) -> bool:
	if not part.within(at, spread) or not parts.has(part):
		return false
	var gap := part.distance_to(at)
	part.hp -= damage * (1.0 - gap / spread)
	if part.pilot and not part.slain and part.hp <= Parts.stat(part.type, "hp") - Crew.LIFE:
		part.slain = true
		if part.node:
			Crew.dress(part, false)
	if part.hp > 0.0:
		if Wreck.due(part) > part.bitten:
			_hurt[part] = part.xform.affine_inverse() * at
		return false
	pull_out(part)
	_hurt.erase(part)
	var where := part.center()
	var world := global_transform * where
	wrecked.emit(part, global_transform * part.xform, linear_velocity + angular_velocity.cross(world - world_center()), part.xform.affine_inverse() * at)
	remove_part(part)
	if part.store and not part.store.empty():
		spilled.emit(global_transform * where, part.store.slots.filter(func(slot: Dictionary) -> bool: return not slot.is_empty()), self)
		part.store.load_data([])
	part_lost.emit(global_transform * where, part.type, self)
	if Parts.stat(part.type, "blast") > 0.0:
		_blasts.append({"at": where, "radius": Parts.stat(part.type, "blast")})
	return true


## Pieces break off damaged devices, one device at a time. A worker cuts them out of its mesh.
func _step_bites() -> void:
	if _bite_task >= 0:
		if not WorkerThreadPool.is_task_completed(_bite_task):
			return
		WorkerThreadPool.wait_for_task_completion(_bite_task)
		_bite_task = -1
		_end_bites()
	if _hurt.is_empty():
		return
	var part: Part = _hurt.keys()[0]
	var at: Vector3 = _hurt[part]
	_hurt.erase(part)
	var count := mini(Wreck.due(part) - part.bitten, Wreck.AT_ONCE)
	if count <= 0 or part.node == null or not parts.has(part):
		return
	part.bitten = Wreck.due(part)
	_bite_job = {"part": part, "skins": Wreck.skins_of(part), "at": at, "count": count, "size": Wreck.bite_size(part), "solids": part.solids, "box": part.bounds, "now": Part.clock}
	if Parts.MOUNTS.has(part.type):
		_bite_job["mount"] = Plane(Parts.MOUNTS[part.type][0], Parts.MOUNTS[part.type][1])
	_bite_task = WorkerThreadPool.add_task(Wreck.bite.bind(_bite_job), true)


func _end_bites() -> void:
	var job := _bite_job
	_bite_job = {}
	var part: Part = job.part
	if job.worn.is_empty() or not parts.has(part): # it broke up meanwhile, or belongs to a piece that came off
		return
	part.worn.merge(job.worn, true)
	Wreck.dress(part)
	if part.solids != job.solids:
		part.solids = job.solids
		_stale[part] = true
		_copies.erase(part)
	var spin := global_basis * part.xform.basis
	for shard: Array in job.shards:
		var world := global_transform * (part.xform * (shard[1] as Vector3))
		var out: Vector3 = (shard[1] - part.bounds.get_center()).normalized() + Vector3(randfn(0, 0.4), randfn(0, 0.4), randfn(0, 0.4))
		debris.emit(shard[0], Transform3D(spin.orthonormalized(), world), linear_velocity + angular_velocity.cross(world - world_center()) + spin * out * randf_range(0.8, 2.6))
	chipped.emit(global_transform * (part.xform * job.marks[0]), part.type, self)


## Makes a damaged device as good as new, with all the pieces that had broken off.
func mend_device(part: Part) -> void:
	_hurt.erase(part)
	if _bite_job.get("part") == part: # its next pieces are not to come off now
		WorkerThreadPool.wait_for_task_completion(_bite_task)
		_bite_task = -1
		_bite_job = {}
	part.hp = Parts.stat(part.type, "hp")
	if part.bitten == 0 and part.worn.is_empty():
		return
	part.bitten = 0
	part.worn = {}
	part.solids = Parts.solids(part.type, part.size)
	if part.node:
		part.node.queue_free()
		part.node = null
	_sync(part)


## Deals with freshly broken shards: small ones fly off as debris, larger ones
## stay in play and drift away unless a weld still holds them.
func _shards(part: Part, broken: Array[Part], at: Vector3, force: float, small := DEBRIS_SIZE, left: Array[Part] = []) -> void:
	var remains := left if not left.is_empty() else part.fragments()
	if part.type == "rock":
		small = maxf(small, 1.5) # crumbles, so that the ore in it comes free
	for shard in broken:
		if shard.bounds.size.length() < small:
			_throw(shard, at, force)
		else:
			remains.append(shard)
	cracked.emit(global_transform * at, part.type, self)
	_replace(part, remains)


## Tells of ore that came loose from a part.
func _report(part: Part, found: Dictionary) -> void:
	for kind: int in found:
		mined.emit(global_transform * (part.xform * (found[kind][1] / found[kind][0])), Ore.KINDS[kind], found[kind][0], self)


func _throw(shard: Part, from: Vector3, force: float) -> void:
	if shard.empty():
		return
	_report(shard, shard.ore_inside())
	var mid := shard.center()
	var out := (mid - from).normalized() + Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), randf_range(-0.5, 0.5))
	var world := global_transform * mid
	var shift := shard.xform.affine_inverse() * mid
	var data := shard.surface()
	if data[Mesh.ARRAY_VERTEX].is_empty():
		return # from a gap between the bars of a beam
	data[Mesh.ARRAY_VERTEX] = Transform3D(Basis(), -shift) * data[Mesh.ARRAY_VERTEX] # centred, so it tumbles around its middle
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	m.surface_set_material(0, shard.paint() if Parts.is_structure(shard.type) else Looks.paint(["a_white", "a_dark", "a_alu"].pick_random()))
	m.set_meta("size", shard.size)
	m.set_meta("coat", shard.coat)
	m.set_meta("plating", shard.plating)
	m.set_meta("shift", shift)
	debris.emit(m, Transform3D((global_basis * shard.xform.basis).orthonormalized(), world),
		linear_velocity + angular_velocity.cross(world - world_center()) + global_basis * out * force * randf_range(0.3, 1.0) + _kick * randf_range(-0.5, 1.0))


## Takes weld away around damage, see Weld.trim(). Returns true if any was lost.
func _cut_welds(spots: Array) -> bool:
	var job := _plan_cuts(spots)
	_find_cuts(job)
	return _put_cuts(job)


func _plan_cuts(spots: Array) -> Dictionary:
	var job := {"spots": spots, "welds": welds}
	if blocks: # the parts there, whose welds are the only ones that can be hit
		var close := {}
		for spot: Array in spots:
			for part: Part in blocks.close_to([spot[0]], maxf(spot[1], spot[2]) + 0.5):
				close[part] = true
		job["close"] = close
	return job


## Works out what is left of the welds there. It changes nothing, so a worker can do it.
static func _find_cuts(job: Dictionary) -> void:
	var spots: Array = job.spots
	var from: Array[Dictionary] = job.welds
	var close: Variant = job.get("close")
	var changed := {} # index -> what is left of that weld
	job["changed"] = changed
	if spots.is_empty() or (close != null and close.is_empty()):
		return
	var area := AABB()
	for spot: Array in spots:
		var reach := maxf(maxf(spot[1], spot[2]), 0.001)
		var box := AABB(spot[0] - Vector3.ONE * reach, Vector3.ONE * reach * 2.0)
		area = area.merge(box) if area.has_volume() else box
	var middle := area.get_center()
	var far := pow(area.size.length() * 0.5 + 0.01, 2.0)
	for i in from.size(): # a big ship has thousands, nearly all of them far from here
		var w := from[i]
		if Geometry3D.get_closest_point_to_segment(middle, w.from, w.to).distance_squared_to(middle) > far:
			continue
		if close != null and not close.has(w.a) and not close.has(w.b):
			continue
		var left := Weld.trim(w, spots)
		if left.size() != 1 or not is_same(left[0], w):
			changed[i] = left


func _put_cuts(job: Dictionary) -> bool:
	var spots: Array = job.spots
	var changed: Dictionary = job.changed
	var lost := false
	if not changed.is_empty():
		lost = true
		var kept: Array[Dictionary] = []
		var from := 0
		for i: int in changed:
			kept.append_array(welds.slice(from, i))
			kept.append_array(changed[i])
			from = i + 1
		kept.append_array(welds.slice(from))
		welds = kept
	for l: Dictionary in lines.duplicate():
		for spot: Array in spots:
			if spot[1] > 0.0 and Lines.gap(l, spot[0]) < spot[1] * 1.3 + Lines.RADIUS[l.kind]:
				_cut_around(l, spot[0], maxf(spot[1] * 1.3, SNIP))
				lost = true
				line_cut.emit(global_transform * (spot[0] as Vector3), l.kind, self)
				break
	return lost


## Swaps a part for its fragments and hands each weld to the fragments it sits on.
func _replace(part: Part, remains: Array[Part]) -> void:
	remains = remains.filter(func(piece: Part) -> bool: return piece.visible())
	_drop(part)
	for piece in remains:
		piece.shape_owner = -1
		piece.node = null
		parts.append(piece)
		_sync(piece)
	_handed[part] = remains
	if not _handing:
		_hand_over()


## Gives the welds of the parts that were swapped to what is left of them. A big ship has thousands
## of welds, so parts that break together go through them once.
func _hand_over() -> void:
	if _handed.is_empty():
		return
	var kept: Array[Dictionary] = []
	for w in welds:
		if not _handed.has(w.a) and not _handed.has(w.b):
			kept.append(w)
			continue
		var some: Array[Dictionary] = [w]
		for part: Part in [w.a, w.b]:
			if _handed.has(part):
				var next: Array[Dictionary] = []
				for one in some:
					next.append_array(Weld.hand_over(one, part, _handed[part]))
				some = next
		kept.append_array(some)
	_handed.clear()
	welds = kept


## Detaches everything that is no longer welded on, then rebalances.
func _after_loss() -> void:
	if parts.is_empty():
		queue_free()
		return
	_links_now = links()
	_part_ways(groups(_links_now), true)
	_settle_down()


## Lets go of what is on its own, and returns what is still to go, with the ship itself.
func _part_ways(found: Array, all: bool) -> Array:
	var old_center := world_center()
	var v := linear_velocity
	var w := angular_velocity
	if found.size() > 1:
		# The section with the core stays "the ship"; otherwise the heaviest does.
		var keep := 0
		var best := -1.0
		for i in found.size():
			var score := 0.0
			for part: Part in found[i]:
				score += part.mass() + (1e6 if part.type == "core" else 0.0)
			if score > best:
				best = score
				keep = i
		const AT_ONCE := 3
		var gone := 0
		var left := [found[keep]]
		for i in found.size():
			if i != keep:
				if all or gone < AT_ONCE:
					_detach(found[i], old_center, v, w)
				else:
					left.append(found[i])
				gone += 1
		return left
	return found


## Takes stock after parts were lost.
func _settle_down() -> void:
	var old_center := world_center()
	var v := linear_velocity
	var w := angular_velocity
	refresh(true)
	_links_now = {}
	linear_velocity = v + w.cross(world_center() - old_center)


static func _nearer(point: Vector3, group: Array, rest: Array) -> bool:
	var least := func(some: Array) -> float:
		var out := INF
		for part: Part in some:
			out = minf(out, part._bounds_gap(part.xform.affine_inverse() * point))
		return out
	return least.call(group) < least.call(rest)


func _detach(group: Array, old_center: Vector3, v: Vector3, w: Vector3) -> void:
	_revision += 1 # a strength check of the ship as it was no longer fits
	var piece := Ship.new()
	var members := {}
	for part: Part in group:
		members[part] = true
		_drop(part)
		piece.add_part(part, false)
	for bead in welds:
		if members.has(bead.a):
			piece.welds.append(bead)
	welds = welds.filter(func(bead: Dictionary) -> bool: return not members.has(bead.a))
	piece.wired = wired
	for l: Dictionary in lines.duplicate():
		var goes: bool
		if l.i == Lines.LOOSE and l.k == Lines.LOOSE:
			goes = _nearer(l.path[l.path.size() / 2], group, parts)
		else:
			goes = (l.i < 0 or members.has(l.a)) and (l.k < 0 or members.has(l.b)) and (not l.has("from") or piece._line_index(l.from) >= 0) and (not l.has("on") or piece._line_index(l.on) >= 0)
		if goes:
			piece.add_line(l)
			lines.remove_at(_line_index(l)) # what was joined to it here is sorted out in refresh()
			_lines_changed = true
	piece.refresh(true)
	piece.transform = global_transform
	# Each piece keeps the motion its own centre had while attached.
	var offset := global_transform * piece.center_of_mass - old_center
	piece.linear_velocity = v + w.cross(offset) + offset.normalized() * (0.03 if _gentle else 0.6)
	if _gentle: # it is still somebody's
		piece.set_meta("built", true)
		piece.set_meta("name", get_meta("name", "Loose parts"))
	piece.linear_velocity += _kick * minf(1.0, 6.0 / piece.mass) # light shards fly, whole sections hardly notice
	piece.angular_velocity = w
	split_off.emit(piece)


# --- Flight ---------------------------------------------------------------------

func _push_dir(part: Part) -> Vector3:
	return part.xform.basis * Vector3.FORWARD


## Whether this is a rock that lies still, or goes round with the belt, and has nothing to work out.
func _at_rest() -> bool:
	return (sleeping or in_orbit) and parts.size() == 1 and parts[0].type == "rock" and _burns.is_empty() and _blasts.is_empty() and _stale.is_empty() \
		and _crashes.is_empty() and _bump.is_empty() and not _working()


## Whether this is a piece that only drifts: nothing on it works, nothing hit it, and it has been
## like that for a while. After a fight there are dozens of them.
func _drifts(delta: float) -> bool:
	if _calm_revision != _revision or not _burns.is_empty() or not _blasts.is_empty() or not _stale.is_empty() or not _crashes.is_empty() \
			or not _bump.is_empty() or not _impacts.is_empty() or not _hurt.is_empty() or _bite_task >= 0 or _working() or _editing or freeze:
		_calm_revision = _revision
		_calm = 0.0
		_leave_drift()
		return false
	_calm += delta
	if _calm < 1.0 or _age < 1.0 or _has_core or led or show_stress or hinges.source or not hinges.moving.is_empty() or (rooms and parts.size() > 20) \
			or _check_task >= 0 or (parts.size() > 1 and _loaded_now() and _loads_changed()):
		_leave_drift()
		return false
	return true


func _drift() -> void:
	const EVERY := 8 # steps
	acceleration = (linear_velocity - _last_velocity) * Engine.physics_ticks_per_second
	_last_velocity = linear_velocity
	velocity_before = linear_velocity
	_pull_wait -= 1
	if _pull_wait > 0:
		return
	_pull_wait = randi_range(EVERY - 2, EVERY) # so that they take turns
	gravity = Gravity.at(world_center())
	var pull := gravity
	if not in_orbit:
		var orbit := Orbits.at(world_center())
		flow = orbit[0]
		pull += orbit[1]
	constant_force = pull * mass


func _leave_drift() -> void:
	if _pull_wait != 0:
		_pull_wait = 0
		constant_force = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if not _left_over.is_empty():
		_end_left_over()
	if _tubes_late:
		_draw_lines(true)
	if _tubes_task >= 0 and WorkerThreadPool.is_task_completed(_tubes_task):
		_end_tubes()
		if _lines_changed:
			_draw_lines(true)
	if far:
		far.step(delta)
	if shadow:
		shadow.step(delta)
	if not _shape_due.is_empty() or not _shapes_gone.is_empty():
		_shape_wait += 1
		if _shape_wait >= SHAPE_EVERY:
			_shape_now()
	if _age > 1.0 and _at_rest():
		acceleration = Vector3.ZERO
		_last_velocity = linear_velocity
		velocity_before = linear_velocity
		return
	if _drifts(delta):
		_drift()
		return
	_age += delta
	acceleration = (linear_velocity - _last_velocity) / delta if _age > delta * 2.0 else Vector3.ZERO
	_last_velocity = linear_velocity
	velocity_before = linear_velocity
	_crash_wait -= delta
	_bump_wait -= delta
	if not _bump.is_empty():
		if _bump_wait <= 0.0:
			_bump_wait = 0.3
			bumped.emit(_bump[0], _bump[1], self)
		_bump.clear()
	_under_fire = true
	if _stale.is_empty() or _working():
		_step_work()
	else:
		_catch_up()
	_under_fire = false
	_step_bites()
	if not _crashes.is_empty() and _crash_wait <= 0.0 and not _working():
		# One crash gives many contacts. Only the hardest of them cracks the ship.
		var worst: Array = _crashes[0]
		for crash in _crashes:
			if crash[1] > worst[1]:
				worst = crash
		_crashes.clear()
		_crash_wait = 0.12
		# Broken material no longer stops the ship, so it ploughs on with part of its speed.
		var after := linear_velocity
		var had := parts.size()
		var before := mass
		shatter(worst[0], clampf(worst[1] * 0.05, 0.4, 2.4), minf(worst[1] * 0.3, 12.0))
		if parts.size() != had or mass != before:
			linear_velocity += (worst[2] - after) * 0.55
	if not _working():
		hinges.step(delta)
		lights.step()
		if rooms:
			rooms.step(delta)
	if freeze or parts.is_empty():
		return
	_forces.resize(parts.size())
	_forces.fill(Vector3.ZERO)
	_torques.resize(parts.size())
	_torques.fill(Vector3.ZERO)
	_end_edit() # forces need the body in its space
	gravity = Gravity.at(world_center())
	if gravity != Vector3.ZERO and not sleeping:
		apply_central_force(gravity * mass)
	if not in_orbit:
		var orbit := Orbits.at(world_center())
		flow = orbit[0]
		if flow != Vector3.ZERO:
			apply_central_force(orbit[1] * mass)
	if _has_core and not led:
		_fly(delta)
	else:
		_throttles.fill(0.0)
		_trim = Vector3.ZERO
	_update_flames()
	_check_structure()


## Chooses how hard each thruster should fire to come closest to a wanted force
## and torque (ship space). There is no hidden thrust: a ship can only push and
## turn the way its thrusters are mounted. Returns the [force, torque] they give.
func steer(force: Vector3, torque: Vector3, passes := 10) -> Array:
	const TURN_FIRST := 3.0 # turning matters more than speed when both can't be had
	const TRAIN_FIRST := 60.0 # much more with ships on the connectors: their weight pulls it round
	const THRIFT := 0.004 # avoids firing thrusters against each other
	if _throttles.size() != _pushes.size():
		_throttles.resize(_pushes.size())
		_throttles.fill(0.0)
	var heavy: Vector3 = train.get("inertia", inertia)
	var arm := sqrt((heavy.x + heavy.y + heavy.z) / 3.0 / moved_mass())
	var weight := (TURN_FIRST if train.is_empty() else TRAIN_FIRST) / (arm * arm)
	var f := Vector3.ZERO
	var t := Vector3.ZERO
	for i in _pushes.size():
		f += _pushes[i] * _throttles[i]
		t += _twists[i] * _throttles[i]
	for pass_index in passes:
		for i in _pushes.size():
			var size := _pushes[i].length_squared() + weight * _twists[i].length_squared()
			if size <= 0.0:
				continue
			var gain := _pushes[i].dot(force - f) + weight * _twists[i].dot(torque - t) - THRIFT * size * _throttles[i]
			var next := clampf(_throttles[i] + gain / (size * (1.0 + THRIFT)), 0.0, 1.0)
			var change := next - _throttles[i]
			_throttles[i] = next
			f += _pushes[i] * change
			t += _twists[i] * change
	for i in _throttles.size():
		if _throttles[i] < 0.015:
			f -= _pushes[i] * _throttles[i]
			t -= _twists[i] * _throttles[i]
			_throttles[i] = 0.0
	return [f, t]


## Flies one step: thrusters do the work, gyros only trim what is left over.
## Fills in the force and torque on each part and returns the total [force, torque, force that was asked for].
func apply_command(command: Vector3, torque: Vector3, forces: Array[Vector3], torques: Array[Vector3], passes := 10) -> Array:
	var force := Vector3.ZERO
	for a in 3:
		var way := Vector3.ZERO
		way[a] = signf(command[a])
		force += way * absf(command[a]) * thrust_along(way)
	var fine := torque.limit_length(gyro_limit())
	var given := steer(force, torque - fine, passes)
	var trim: Vector3 = (torque - given[1]).limit_length(gyro_limit())
	_trimming = trim.length() / gyro_limit() if _gyro > 0.0 else 0.0
	_trim = trim
	_sort_types()
	for t in _engines.size():
		forces[_engines[t]] += _pushes[t] * _throttles[t]
	if _gyro > 0.0:
		for i in _gyros:
			torques[i] += trim * Parts.stat(parts[i].type, "gyro") / _gyro
	return [given[0], given[1] + trim, force]


## How fast the flight computer lets the ship turn, in rad/s. The ends of a long ship would
## tear off at the pace of a small one.
func turn_rate() -> float:
	return TURN_RATE * minf(1.0, pow(TURN_FREELY / maxf(radius(), 0.1), 2.0))


func gyro_limit() -> float:
	return _gyro * maxf(power_ratio, 0.3)


## The velocity that counts as standing still for this ship.
func still() -> Vector3:
	return reference.velocity() if reference and reference.alive() else flow


func _fly(delta: float) -> void:
	if held:
		manned = false
		_throttles.fill(0.0)
		_trim = Vector3.ZERO
		_shoot(delta)
		return
	var to_ship := global_basis.inverse()
	var v := to_ship * (linear_velocity - still())
	if not train.is_empty():
		v += (to_ship * angular_velocity).cross(pivot() - center_of_mass)
	var lift := -(to_ship * gravity) # what keeps it up
	if not manned and _touching and v.length() < 1.0: # it stands on something, and needs no fuel for that
		lift = Vector3.ZERO
	manned = false
	var push := (move_input + panel[0] as Vector3).clampf(-1.0, 1.0)
	var command := push
	if dampers:
		for a in 3:
			if is_zero_approx(push[a]):
				var wanted_there := -v[a] * 0.6 if absf(v[a]) > (0.03 if lift == Vector3.ZERO else 0.003) else 0.0
				if absf(lift[a]) > 0.001:
					var way := Vector3.ZERO
					way[a] = signf(lift[a])
					wanted_there += signf(lift[a]) * absf(lift[a]) / maxf(thrust_along(way) / moved_mass(), 0.01)
				command[a] = clampf(wanted_there, -1.0, 1.0)
	if cruise > 0.0 and is_zero_approx(push.z):
		command.z = -cruise
	var wanted := (turn_input + panel[1] as Vector3).clampf(-1.0, 1.0) * turn_rate() - to_ship * angular_velocity
	var total := apply_command(command, train.get("inertia", inertia) * wanted * 4.0, _forces, _torques)
	# Engines that only fire to turn the ship don't push it along as well, so that it turns around its
	# middle however they are spread over it. They never give more than was asked for, nor another way.
	var asked: Vector3 = total[2]
	var moved: Vector3 = (total[0] as Vector3).clamp(asked.min(Vector3.ZERO), asked.max(Vector3.ZERO))
	apply_central_force(global_basis * moved)
	# The force acts on this ship's own middle, which is not where a train turns around.
	apply_torque(global_basis * (total[1] - (center_of_mass - pivot()).cross(moved)))

	if wired:
		_burn_fuel(delta)
	_shoot(delta)


## The swivel guns of one type that answer.
func swivels(type: String) -> Array:
	return _guns.filter(func(gun: Part) -> bool: return gun.type == type and gun.type in Swivel.TYPES)


func _shoot(delta: float) -> void:
	for type: String in _cooldown:
		_cooldown[type] -= delta
	for gun in _guns:
		if gun.type in Swivel.TYPES:
			Swivel.step(self, gun, mouse_point if mouse_point.is_finite() else aim_point if trigger or panel[2] else Vector3.INF, delta * maxf(power_ratio, 0.3))
	mouse_point = Vector3.INF
	if not trigger and not panel[2]:
		return
	var firing := {}
	for gun in _guns:
		if (gun.type != weapon if weapon else gun.type in Parts.DIGGERS) or _cooldown.get(gun.type, 0.0) > 0.0:
			continue
		firing[gun.type] = true
		var forward := global_basis * _push_dir(gun)
		var muzzle := global_transform * (gun.xform * Vector3(0, 0, -gun.size.z / 2.0 - 0.05))
		var aim := (aim_point - muzzle).normalized()
		var way := aim if aim.dot(forward) > 0.95 else forward
		if gun.type in Swivel.TYPES: # it goes where the barrel points
			muzzle = global_transform * Swivel.muzzle(gun)
			forward = global_basis * Swivel.aim(gun)
			way = forward
		var kind := Swivel.kind(gun.type)
		match kind:
			"cannon", "railgun":
				fired.emit(muzzle + forward * 0.15, way, self, kind)
				if kind == "railgun":
					apply_impulse(-forward * RAIL_KICK, muzzle - global_position)
			_: beamed.emit(muzzle, way, self, gun)
	for type: String in firing:
		_cooldown[type] = FIRE_INTERVAL[type]


# --- Structure --------------------------------------------------------------------

## Collects a finished structure check and starts the next one on a worker thread.
func _check_structure() -> void:
	if _check_task >= 0:
		if _check_revision != _revision: # the ship is not what it was any more
			_check_job.off.now = true
		if not WorkerThreadPool.is_task_completed(_check_task):
			return
		_end_check()
		_check = _check_job.check
		_check_wait = minf(_check_job.get("took", 0.0) * 4.0, 1.0)
		if _check_revision == _revision:
			_solved = _check_job.loads
			_apply_check()
			if _check_revision != _revision:
				return # something broke: gather fresh loads next tick
	if parts.size() < 2 or not is_inside_tree() or _working():
		return
	# A big ship keeps a processor busy for a while with this, and it need not do so all the time.
	_check_wait -= get_physics_process_delta_time()
	if _check_wait > 0.0 and _impacts.is_empty() and stress < CLOSE_CALL and not show_stress:
		return
	if not _loaded_now():
		stress = 0.0
		_solved = {}
		return
	if not _loads_changed() or _checking >= MOST_CHECKS:
		return
	if _check == null or _check_revision != _revision:
		if not _copy_some():
			return
		var old := [_check, _check_job]
		_check = null
		_check_parts = parts.duplicate()
		_check_revision = _revision
		_check_job = {"parts": parts.map(_copy_of), "own": _check_parts, "beads": welds + latches, "old": old}
	_check_job["check"] = _check
	_check_job["off"] = Structure.Switch.new()
	_check_job["only_worst"] = not show_stress
	_check_job["loads"] = {"revision": _revision, "spin": _spin(), "throttles": _throttles.duplicate(), "trim": _trim, "hit": not _impacts.is_empty()}
	_check_job["forces"] = _forces.duplicate()
	_check_job["torques"] = _torques.duplicate()
	_check_job["impacts"] = _impacts
	_check_job["spin"] = global_basis.inverse() * angular_velocity
	_impacts = []
	_checking += 1
	_check_task = WorkerThreadPool.add_task(_run_check.bind(_check_job))


func _end_check() -> void:
	WorkerThreadPool.wait_for_task_completion(_check_task)
	_check_task = -1
	_checking -= 1


## Clears away the tasks of ships that are gone, once they are done.
static func _end_left_over() -> void:
	for task: int in _left_over.keys():
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			if _left_over[task]:
				_checking -= 1
			_left_over.erase(task)


func _spin() -> Vector3:
	return global_basis.inverse() * angular_velocity


## Whether anything pulls at its parts.
func _loaded_now() -> bool:
	return not _impacts.is_empty() or angular_velocity.length() > 0.3 or _trim != Vector3.ZERO or _throttles.any(func(t: float) -> bool: return t > 0.0)


## Whether the loads are any different from those of the last check, or it was a close thing. The
## check of a big ship takes long, and a wreck that tumbles on and on needs only one.
func _loads_changed() -> bool:
	const SAME := 0.04 # of full thrust, and of what the gyros can do
	if _solved.is_empty() or _solved.revision != _revision or _solved.hit or not _impacts.is_empty() or show_stress:
		return true
	var spin := _spin()
	if (spin - (_solved.spin as Vector3)).length() > maxf(spin.length() * 0.05, 0.02):
		return true
	var still: bool = _throttles == _solved.throttles and _trim == _solved.trim
	if still or _throttles.size() != _solved.throttles.size():
		return not still
	if stress > CLOSE_CALL or (_trim - (_solved.trim as Vector3)).length() > gyro_limit() * SAME:
		return true
	for i in _throttles.size():
		if absf(_throttles[i] - _solved.throttles[i]) > SAME:
			return true
	return false


## Every weld between two parts as [index of one part, index of the other, from, to, amount].
func _weld_list() -> Array:
	return _job_welds({"own": parts, "beads": welds + latches})


## Makes the copies that are missing, a few each step. Returns whether all are there.
func _copy_some() -> bool:
	const BUDGET := 1500 # microseconds a step
	var began := Time.get_ticks_usec()
	for part in parts:
		var old: Part = _copies.get(part)
		if old == null or old.xform != part.xform:
			_copy_of(part)
			if Time.get_ticks_usec() - began > BUDGET:
				return false
	return true


## A copy that the worker can look at while the ship goes on changing. Most parts are still what
## they were for the last check.
func _copy_of(part: Part) -> Part:
	var old: Part = _copies.get(part)
	if old == null or old.xform != part.xform:
		old = part.copy()
		_copies[part] = old
	return old


## As from Structure.weld_list(), out of what _check_structure() noted.
static func _job_welds(job: Dictionary) -> Array:
	var index := {}
	for i in job.own.size():
		index[job.own[i]] = i
	return Structure.weld_list(index, job.beads.filter(func(w: Dictionary) -> bool: return index.has(w.a) and index.has(w.b)))


static func _run_check(job: Dictionary) -> void:
	job.old.clear() # a big one takes a while to let go of
	if job.check == null:
		job.check = Structure.from_copies(job.parts, _job_welds(job))
	var check: Structure = job.check
	check.off = job.off
	check.only_worst = job.only_worst
	check.forces = job.forces
	check.torques = job.torques
	for hit_by: Dictionary in job.impacts:
		var nearest := 0
		var best := INF
		for i in job.parts.size():
			if Panels.light(job.parts[i].type):
				continue
			var d: float = job.parts[i].distance_to(hit_by.pos)
			if d < best:
				best = d
				nearest = i
		var f: Vector3 = hit_by.impulse / IMPACT_TIME
		check.forces[nearest] += f
		check.torques[nearest] += (hit_by.pos - check.centers[nearest]).cross(f)
	var began := Time.get_ticks_usec()
	check.solve(job.spin)
	job["took"] = (Time.get_ticks_usec() - began) / 1e6


func _apply_check() -> void:
	var worst := _check.worst()
	stress = worst.load
	if show_stress:
		paint_stress(_check.part_load, _check.joint_load, _check)
	if stress <= 1.0 or safe_at(world_center()):
		return
	if _working():
		return # these loads are out of date
	# Only the worst spot gives way. What is left is checked again with the load
	# shared out anew, so a failure can spread through the ship.
	if worst.has("joint"):
		var j: int = worst.joint
		var a := _check_parts[_check.joint_a[j]]
		var b := _check_parts[_check.joint_b[j]]
		snapped.emit(global_transform * _check.joint_pos[j], self)
		welds = welds.filter(func(w: Dictionary) -> bool: return not ((w.a == a and w.b == b) or (w.a == b and w.b == a)))
		_torn[[a, b]] = true
		_torn[[b, a]] = true
		latches = _find_latches()
		_punch(a, b, _check.joint_pos[j])
	else:
		var part := _check_parts[worst.part]
		var cut: Array = _check.part_cut[worst.part]
		var spot := part.bounds.get_center()
		spot[cut[0]] = cut[1]
		snapped.emit(global_transform * (part.xform * spot), self)
		_shards(part, part.shatter(part.xform * spot, 0.45, 7), part.xform * spot, 2.5)
		_cut_welds([[part.xform * spot, 0.0, 1.2]])
	if blocks: # a worker sorts that out, as under fire
		_revision += 1
		_loose = true
		_loss_wait = 0.0
	else:
		_after_loss()


## What tears off a sheet takes a piece of it along.
func _punch(a: Part, b: Part, at: Vector3) -> void:
	for pair in [[a, b], [b, a]]:
		var sheet: Part = pair[0]
		var other: Part = pair[1]
		if sheet.type in Structure.SHEETS and not other.type in Structure.SHEETS and not other.type in Structure.BEAMS:
			_shards(sheet, sheet.shatter(at, 0.6, 9), at, 2.5)
			_cut_welds([[at, 0.0, 1.4]])


## Colours parts from green (idle) to red (about to break). A part also shows
## the load of the joints that hold it.
func paint_stress(part_load: Array[float], joint_load: Array[float], check: Structure) -> void:
	var shown := part_load.duplicate()
	for j in joint_load.size():
		shown[check.joint_a[j]] = maxf(shown[check.joint_a[j]], joint_load[j])
		shown[check.joint_b[j]] = maxf(shown[check.joint_b[j]], joint_load[j])
	for i in mini(parts.size(), shown.size()):
		if parts[i].node:
			var level := snappedf(clampf(shown[i], 0.0, 1.0), 0.05)
			var c := Color.from_hsv(0.36 * (1.0 - level), 0.95, 0.95, 0.2 if parts[i].type == "glass" else 0.6)
			parts[i].node.material_overlay = Parts.overlay(c)


func clear_stress_paint() -> void:
	for part in parts:
		if part.node:
			part.node.material_overlay = null


func _exit_tree() -> void:
	# Two workers may go on without the ship, for they only look at copies and models. The game
	# would stand still until they are done.
	if _bite_task >= 0:
		_left_over[_bite_task] = false
		_bite_task = -1
		_bite_job = {}
	_end_tubes()
	if _job >= 0:
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
	if _check_task >= 0:
		_check_job.off.now = true # nobody needs it any more
		_left_over[_check_task] = true
		_check_task = -1
		_check = null
		_check_job = {}


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_touching = state.get_contact_count() > 0
	if _age < 0.3: # Freshly split pieces are still touching each other.
		return
	for i in state.get_contact_count():
		var other := state.get_contact_collider_object(i)
		var m := mass
		if other is RigidBody3D:
			m = mass * other.mass / (mass + other.mass)
		var speed := state.get_contact_impulse(i).length() / m
		if speed > 1.0:
			_impacts.append({"pos": state.transform.affine_inverse() * state.get_contact_collider_position(i),
				"impulse": state.transform.basis.inverse() * state.get_contact_local_normal(i) * state.get_contact_impulse(i).length()})
		# How fast the two were closing in before they touched.
		if other is AnimatableBody3D: # the ground of a larger asteroid that goes round
			other = other.get_parent()
		var theirs: Vector3 = other.velocity_before if other is Ship else Vector3.ZERO
		var closing := -(velocity_before - theirs).dot(state.transform.basis * state.get_contact_local_normal(i))
		speed = maxf(speed, closing) if speed > 0.5 else speed
		if speed > 0.6 and (_bump.is_empty() or speed > _bump[1]):
			_bump = [state.get_contact_collider_position(i), speed]
		if speed > CRASH_SPEED:
			_crashes.append([state.get_contact_collider_position(i), speed, velocity_before])


# --- Visuals ----------------------------------------------------------------------

func _instances(mesh: Mesh, colors := false) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors = colors
	node.multimesh.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func draw_welds(soon := false) -> void:
	if _beads == null:
		if welds.is_empty():
			return
		_beads = _bead_node()
	var still := welds if hinges.moving.is_empty() else welds.filter(func(w: Dictionary) -> bool: return not hinges.moving.has(w.a))
	if soon:
		_beads.draw_soon(still)
	else:
		_beads.draw(still)


## Leaves some parts out of the picture, with their welds, cables and pipes, while the shipyard
## shows them somewhere else. They still belong to the ship. {} shows everything again.
func hide_parts(hidden: Dictionary) -> void:
	for part in parts:
		if part.node:
			part.node.visible = not hidden.has(part)
	if hidden.is_empty():
		draw_welds()
		_lines_changed = true
		_draw_lines()
		return
	if _beads:
		_beads.draw(welds.filter(func(w: Dictionary) -> bool: return not hidden.has(w.a) and not hidden.has(w.b)))
	if _tubes:
		var rest := Lines.clear_of(lines, hidden)
		_tubes.mesh = null if rest.is_empty() else Lines.mesh(rest)


func _bead_node() -> Beads:
	var node := Beads.new()
	add_child(node)
	return node


## Hot exhaust: white blue in the middle, thinning out towards the end and the sides.
static func _flame_material() -> ShaderMaterial:
	if _flame == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;
			render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
			varying float cold; // gas that does not burn: a white puff
			void vertex() { cold = COLOR.r; }
			void fragment() {
				float along = min(UV.y * 2.0, 1.0); // 1 at the nozzle
				float core = pow(abs(dot(NORMAL, VIEW)), 1.6);
				float ring = 0.75 + 0.25 * cos((1.0 - along) * 38.0);
				ALBEDO = mix(vec3(0.25, 0.45, 1.0), vec3(0.85, 0.93, 1.0), core * along) * 1.6;
				ALPHA = core * along * along * ring * 0.75;
				ALBEDO = mix(ALBEDO, vec3(0.75, 0.86, 1.0) * 0.55, cold);
				ALPHA = mix(ALPHA, core * along * 0.5, cold);
			}"
		_flame = ShaderMaterial.new()
		_flame.shader = shader
	return _flame


func _update_flames() -> void:
	if _flames:
		_flames.visible = not _thrusters.is_empty()
	if _thrusters.is_empty():
		return # and never zero instances: the renderer still blends the last ones for a frame
	if _flames == null:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.1
		cone.bottom_radius = 0.3
		cone.height = 1.0
		cone.radial_segments = 20
		cone.cap_top = false
		cone.cap_bottom = false
		cone.material = _flame_material()
		_flames = _instances(cone, true)
	var mm := _flames.multimesh
	if mm.instance_count != _thrusters.size():
		mm.instance_count = _thrusters.size()
	for i in _thrusters.size():
		var width: float = _thrusters[i].size.x / 0.7
		var length := 0.001 + _throttles[i] * randf_range(2.6, 3.1) * (width if width < 2.0 else 1.0 + width * 0.5)
		var cold := _thrusters[i].type in Parts.PIPE_ONLY
		if cold:
			length *= 1.6
		mm.set_instance_color(i, Color.WHITE if cold else Color.BLACK)
		var t := _thrusters[i].xform
		var flame := Transform3D(Basis(Vector3.RIGHT, PI / 2.0) * Basis.from_scale(Vector3(width, length, width)), Vector3(0, 0, _thrusters[i].size.z / 2.0 + length / 2.0))
		mm.set_instance_transform(i, t * flame)
