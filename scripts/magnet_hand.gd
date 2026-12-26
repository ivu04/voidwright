class_name MagnetHand
extends Node3D
## The astronaut's bare hand (key 0). A magnet in the palm takes hold of a loose piece and
## carries it: click to take it, click again to let go. A piece has main points: its corners
## and the middles of its edges and faces. The one next to where you grab it is what it is
## held by, and that point is what snaps onto the ship you aim at. Near a hard point that it
## fits, a device is drawn onto that, and a crate onto the side of another. What it carries
## stops at the surface of everything else and slides along it.

signal message(text: String)

const REACH := 6.0
const MOST := 400.0 # the heaviest thing it can move
const FORCE := 900.0
const SPEED := 5.0 # m/s, slow enough that nothing breaks
const TURN_SPEED := 4.0
const CATCH := 0.7 # metres from where a piece would lock on
const NEAREST := 0.9
const SQUARE := 0.35 # radians: pieces nearly in line with the ship are put in line
const POINT := 0.3 # metres from a main point where it is grabbed there
const MARK := 0.05 # how far beside a main point still snaps to it, for each metre of distance
const CLOSE := 1.0 # metres between the piece and a surface to snap to it
const APART := 0.004 # between two pieces that touch, so that they do not push each other
const SKIN := 0.003 # how deep it may press into what it slides along
const STRIDE := 0.05 # the farthest it moves between two looks for what is in its way
const LIGHT := Color(0.35, 0.8, 1.0)

var held: Ship
var idle := false # it is busy with holograms
var aimed := {} # {"ship", "part", "t"} under the crosshair

var _grip := Vector3.ZERO # the spot it is held by, in its own space
var _far := 2.0
var _turn := Basis() # how it should be turned, seen from `_frame`
var _frame: Ship
var _part: Part # what it is held by
var _dock := {} # {"ship", "at", "locks", "part", "mark"}: where it would snap to, in that ship's space
var _tight := false # there is no room for it where you aim
var _leans := false # something kept it from going where it wanted to
var _back := 0.0 # how much closer to you it is pulled to get past that
var _near := [] # [ship, part] that it could bump into
var _look := 0.0
var _through: Array = [] # ships it does not bump into while it is held
var _down := true
var _ray := MeshInstance3D.new()
var _dots := MultiMeshInstance3D.new() # the main points
var _shell := MeshInstance3D.new() # lights up what is aimed at


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var rod := CylinderMesh.new()
	rod.top_radius = 1.0
	rod.bottom_radius = 0.35
	rod.height = 1.0
	rod.radial_segments = 12
	rod.cap_top = false
	rod.cap_bottom = false
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	glow.albedo_color = Color(LIGHT, 0.16)
	rod.material = glow
	_ray.mesh = rod
	_shell.material_override = Parts.overlay(Color(LIGHT, 0.18))
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 12
	ball.rings = 6
	var plain := StandardMaterial3D.new()
	plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.vertex_color_use_as_albedo = true
	plain.no_depth_test = true
	ball.material = plain
	_dots.multimesh = MultiMesh.new()
	_dots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_dots.multimesh.use_colors = true
	_dots.multimesh.mesh = ball
	for node: GeometryInstance3D in [_ray, _shell, _dots]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)


func holding() -> bool:
	return is_instance_valid(held) and not held.parts.is_empty()


static func can_take(ship: Ship) -> bool:
	return not ship is Fixed and not ship.has_type("core") and ship.mass <= MOST


func step(delta: float, flight: Flight, trigger: bool) -> void:
	var press := trigger and not _down
	_down = trigger
	var eye := flight.astronaut.eye()
	var dir := -flight.astronaut.head_basis().z
	if holding():
		if press:
			_put_down(flight)
			return
		_carry(delta, flight, eye, dir)
		return
	held = null
	aimed = {} if idle else flight.first_hit(eye, dir, REACH)
	if not press or idle or aimed.is_empty():
		return
	var ship: Ship = aimed.ship
	if ship is Fixed:
		return
	if ship.has_type("core"):
		message.emit("It is part of a ship. Cut it free first: welder, right click")
	elif ship.mass > MOST:
		message.emit("Too heavy for the hand")
	else:
		_take(flight, ship, aimed.part, eye + dir * (aimed.t as float), eye)


func _take(flight: Flight, ship: Ship, part: Part, at: Vector3, eye: Vector3) -> void:
	held = ship
	ship.set_meta("handled", true) # it is not cleared away any more
	_part = part
	_grip = part.xform * nearest_point(part, part.xform.affine_inverse() * ship.to_local(at), POINT)
	_far = maxf(eye.distance_to(at), NEAREST)
	_dock = {}
	_back = 0.0
	_near.clear()
	_frame = flight.reference(ship)
	var base := _frame_basis()
	# In line with the ship if it nearly is: a piece that was cut off goes back the way it was.
	var now := base.inverse() * ship.global_basis.orthonormalized() * part.xform.basis.orthonormalized()
	var square := squared(now)
	_turn = (square if Quaternion(now).angle_to(Quaternion(square)) < SQUARE else now) * part.xform.basis.orthonormalized().inverse()
	flight.sound.play_close("place", -12.0, 1.5)


func _frame_basis() -> Basis:
	return _frame.global_basis.orthonormalized() if is_instance_valid(_frame) else Basis()


## The main point of a part next to a place on it, or that place. All in the part's own space.
static func nearest_point(part: Part, at: Vector3, reach: float) -> Vector3:
	var out := at
	for p: Dictionary in Parts.snap_points(part.type, part.size):
		if not p.hidden and p.at.distance_to(at) < reach:
			reach = p.at.distance_to(at)
			out = p.at
	if out == at and part.type == "beam": # along a beam it is held by the middle of that side
		var across := 0 if absf(at.x) < absf(at.y) else 1
		out[across] = 0.0
		out.z = snappedf(out.z, 0.1)
	return out


## The nearest basis with all its axes along those of the space it is in.
static func squared(b: Basis) -> Basis:
	var x := Vector3.ZERO
	x[b.x.abs().max_axis_index()] = signf(b.x[b.x.abs().max_axis_index()])
	var rest := b.y - x * b.y.dot(x)
	var y := Vector3.ZERO
	y[rest.abs().max_axis_index()] = signf(rest[rest.abs().max_axis_index()])
	return Basis(x, y, x.cross(y))


func _carry(delta: float, flight: Flight, eye: Vector3, dir: Vector3) -> void:
	var frame := flight.reference(held)
	if frame != _frame:
		var kept := _frame_basis() * _turn
		_frame = frame
		_turn = _frame_basis().inverse() * kept
	_look -= delta
	if _look <= 0.0:
		_look = 0.05
		_dock = {}
		_tight = false
		_find_dock(flight, eye, dir)
		if _dock.is_empty():
			_find_touch(flight, eye, dir)
		_pass_through(flight)
		_find_near(flight)
	var carrier := flight.astronaut.velocity
	var center := held.world_center()
	var goal: Vector3
	var turned: Basis
	if _dock.is_empty():
		turned = _frame_basis() * _turn
		goal = eye + dir * _far + turned * (held.center_of_mass - _grip)
	else:
		var place: Transform3D = _dock.ship.global_transform * _dock.at
		turned = place.basis.orthonormalized()
		goal = place * held.center_of_mass
		carrier = Astronaut._velocity_at(_dock.ship, goal)
	# Stuck behind something beside the line of sight, it comes closer to you until it is past.
	var beside := (center - goal - dir * (center - goal).dot(dir)).length()
	_back = clampf(_back + (3.0 if _leans and beside > 0.2 else -3.0) * delta, 0.0, maxf(eye.distance_to(goal) - NEAREST, 0.0))
	goal -= dir * _back
	if center.distance_to(goal) > REACH * 1.5:
		message.emit("It slipped out of reach")
		let_go()
		return
	var strength := minf(FORCE / held.mass, 40.0)
	var gap := goal - center
	# As fast as it can still brake from, so that heavy pieces do not swing past.
	var pace := minf(minf(gap.length() * 8.0, sqrt(gap.length() * strength)), SPEED)
	held.linear_velocity = held.linear_velocity.move_toward(carrier + gap.normalized() * pace, strength * delta)
	var off := Quaternion((turned * held.global_basis.orthonormalized().inverse()).orthonormalized())
	if off.w < 0.0:
		off = -off
	var angle := off.get_angle()
	var spin := off.get_axis() * minf(angle * 8.0, TURN_SPEED) if angle > 0.002 else Vector3.ZERO
	if is_instance_valid(_frame):
		spin += _frame.angular_velocity
	held.angular_velocity = held.angular_velocity.move_toward(spin, clampf(strength, 4.0, 40.0) * delta)
	_keep_out(delta)


## The parts of other ships and pieces that it could reach before the next look.
func _find_near(flight: Flight) -> void:
	const AHEAD := 0.6 # metres
	_near.clear()
	var middle := held.world_center()
	var reach := held.radius() + AHEAD
	for ship: Ship in flight.ships():
		if ship == held or ship is Fixed or ship.world_center().distance_to(middle) > ship.radius() + reach:
			continue
		var here := ship.to_local(middle)
		for part in ship.parts:
			if (part.xform * part.bounds.get_center()).distance_to(here) < part.bounds.size.length() / 2.0 + reach:
				_near.append([ship, part])


## Changes how it moves so that it stops at the surface of other pieces. The physics does not
## do that, because then it would push whole ships around.
func _keep_out(delta: float) -> void:
	_leans = false
	_near = _near.filter(func(n: Array) -> bool: return is_instance_valid(n[0]))
	if _near.is_empty():
		return
	var deep := {} # index in _near -> how deep it is in that now
	# First as it would like to, then without turning, and then without getting out of what it
	# already is in, for pieces of ships that were built into each other.
	for way in 3:
		var spin := held.angular_velocity if way == 0 else _frame.angular_velocity if is_instance_valid(_frame) else Vector3.ZERO
		var move: Variant = _way_free(held.linear_velocity, spin, delta, deep, way == 2)
		if move != null:
			_leans = way > 0 or (move as Vector3).distance_to(held.linear_velocity * delta) > 0.001
			held.linear_velocity = (move as Vector3) / delta
			held.angular_velocity = spin
			return
	_leans = true
	var by: Ship = _near[0][0]
	for n: Array in _near:
		if deep.get(n[1], -1.0) >= 0.0:
			by = n[0]
	held.linear_velocity = Astronaut._velocity_at(by, held.world_center())
	held.angular_velocity = by.angular_velocity


## How far it moves in one step at this speed when it slides along what it meets, or null if
## it can't.
func _way_free(speed: Vector3, spin: Vector3, delta: float, deep: Dictionary, stay: bool) -> Variant:
	var by: Ship = _near[0][0]
	var center := held.world_center()
	var fast := (speed - Astronaut._velocity_at(by, center)).length() + (spin - by.angular_velocity).length() * held.radius()
	var strides := clampi(ceili(fast * delta / STRIDE), 1, 6)
	var moved := Vector3.ZERO
	for i in strides:
		var time := delta * (i + 1) / strides
		moved += speed * delta / strides
		var free := false
		for attempt in 6:
			var here := _after(held.global_transform, center, moved, spin * time)
			var worst := 0.0002
			var out := Vector3.ZERO
			var there := {}
			for n: Array in _near:
				var ship: Ship = n[0]
				if not there.has(ship):
					there[ship] = _after(ship.global_transform, ship.world_center(), ship.linear_velocity * time, ship.angular_velocity * time)
				var found := _depth(here, n[1], there[ship])
				if found[0] <= SKIN:
					continue
				var most := maxf(_room(n[1]), _now_in(n, deep) + (0.0005 if stay else -0.0005))
				if found[0] - most > worst:
					worst = found[0] - most
					out = found[1]
			if out == Vector3.ZERO:
				free = true
				break
			moved += out * (worst + 0.0002)
		if not free:
			return null
	return moved


## How deep it may be in another part. What locks on where it is drawn to goes a bit deeper.
func _room(other: Part) -> float:
	return Overlap.MOUNTED if _dock.get("locks", false) and held.parts.any(func(p: Part) -> bool: return Parts.locks_on(p.type, other.type)) else SKIN


func _now_in(n: Array, deep: Dictionary) -> float:
	if not deep.has(n[1]):
		deep[n[1]] = _depth(held.global_transform, n[1], n[0].global_transform)[0]
	return deep[n[1]]


## [how deep it would be in another part, the way out], with both ships placed in the world.
func _depth(here: Transform3D, other: Part, there: Transform3D) -> Array:
	var best := [0.0, Vector3.ZERO]
	for piece in held.parts:
		var found := Overlap.between_parts(piece, here * piece.xform, other, there * other.xform)
		if found[0] > best[0]:
			best = found
	return best


static func _after(now: Transform3D, center: Vector3, moved: Vector3, turned: Vector3) -> Transform3D:
	var turn := Basis(turned.normalized(), turned.length()) if turned.length() > 1e-6 else Basis()
	return Transform3D(turn * now.basis, center + moved + turn * (now.origin - center))


## Whether it has room at a place in the space of a ship.
func _fits(flight: Flight, ship: Ship, at: Transform3D) -> bool:
	var place := ship.global_transform * at
	for other: Ship in flight.ships():
		if other == held or other is Fixed or other.world_center().distance_to(place * held.center_of_mass) > other.radius() + held.radius():
			continue
		var there := at if other == ship else other.global_transform.affine_inverse() * place
		for piece in held.parts:
			if Overlap.first(piece, there * piece.xform, other):
				return false
	return true


## The physics leaves ships and other loose pieces alone while it is on its way, so that it
## does not push them around. Only the ground and the station stop it like that.
func _pass_through(flight: Flight) -> void:
	for ship: Ship in flight.ships():
		if ship != held and not ship is Fixed and not ship in _through and ship.world_center().distance_to(held.world_center()) < ship.radius() + held.radius() + 2.0:
			_through.append(ship)
			held.add_collision_exception_with(ship)


func _solid_again(piece: Ship) -> void:
	for ship: Variant in _through:
		if is_instance_valid(ship) and is_instance_valid(piece):
			piece.remove_collision_exception_with(ship)
	_through.clear()


## Turns the piece by a key: around the axis of the ship that is nearest to `way`, a
## direction in the world.
func turn(way: Vector3, angle: float) -> void:
	var local := _frame_basis().inverse() * way
	var axis := Vector3.ZERO
	axis[local.abs().max_axis_index()] = signf(local[local.abs().max_axis_index()])
	_turn = (Basis(axis, angle) * _turn).orthonormalized()


## Turns it with the mouse.
func twist(motion: Vector2, view: Basis) -> void:
	var base := _frame_basis()
	var by := Basis(view.y, motion.x * 0.006) * Basis(view.x, motion.y * 0.006)
	_turn = (base.inverse() * by * base * _turn).orthonormalized()


func pull(way: float) -> void:
	_far = clampf(_far - way * 0.25, NEAREST, REACH)


## Looks for a hard point that takes the device, or a crate that takes the crate.
func _find_dock(flight: Flight, eye: Vector3, dir: Vector3) -> void:
	if held.parts.size() != 1:
		return
	var piece := held.parts[0]
	if not Parts.MOUNTS.has(piece.type) and not Panels.TYPES.has(piece.type) and piece.type != "crate":
		return
	var wanted := eye + dir * _far + (_frame_basis() * _turn) * (piece.xform.origin - _grip)
	var best := CATCH
	for ship: Ship in flight.ships():
		if ship == held or ship is Fixed or ship.world_center().distance_to(wanted) > ship.radius() + 2.0:
			continue
		var here := ship.to_local(wanted)
		var facing := ship.global_basis.orthonormalized().inverse() * _frame_basis() * _turn * piece.xform.basis
		for part in ship.parts:
			if part.xform.origin.distance_to(here) > 3.0:
				continue
			var spots: Array[Transform3D] = []
			if Panels.takes(piece.type, part.type):
				spots = Panels.spots(piece.type, part)
			elif Parts.locks_on(piece.type, part.type) and not ship.latches.any(func(l: Dictionary) -> bool: return l.a == part):
				for quarter in 4:
					spots.append(Parts.mounted(piece.type, part.xform, quarter))
			elif piece.type == "crate" and part.type == "crate":
				var turned := part.xform.basis * squared(part.xform.basis.inverse() * facing)
				for axis in 3:
					for side: float in [-1.0, 1.0]:
						var way := Vector3.ZERO
						way[axis] = side
						var at := part.xform * way
						if not ship.parts.any(func(p: Part) -> bool: return p.type == "crate" and p.xform.origin.distance_to(at) < 0.5):
							spots.append(Transform3D(turned, at))
			for spot in spots:
				var twisted := Quaternion(spot.basis.orthonormalized()).angle_to(Quaternion(facing.orthonormalized()))
				var gap := spot.origin.distance_to(here) + (twisted * 0.02 if piece.type != "crate" else 0.0)
				if gap < best:
					if not _fits(flight, ship, spot * piece.xform.affine_inverse()):
						_tight = true
						continue
					best = gap
					_dock = {"ship": ship, "at": spot * piece.xform.affine_inverse(), "locks": true, "part": part}


## Looks for a surface under the crosshair, and lays the piece against it by the point it is
## held by. It keeps the way it is turned as far as that lets it lie on that surface.
func _find_touch(flight: Flight, eye: Vector3, dir: Vector3) -> void:
	if not held.parts.has(_part):
		return
	var found := flight.first_hit(eye, dir, minf(_far + CLOSE, REACH), held.get_rid())
	if found.is_empty() or found.ship is Fixed or found.ship.has_type("rock"):
		return
	var ship: Ship = found.ship
	var hit := ship.pick(eye, dir, [], _part.type)
	if hit.is_empty():
		return
	var part: Part = hit.part
	var to_part := part.xform.affine_inverse()
	var normal: Vector3 = (to_part.basis * (hit.normal as Vector3)).normalized()
	var spot: Vector3 = to_part * (hit.point as Vector3)
	var marked := false
	var best := MARK
	for p: Dictionary in Parts.snap_points(part.type, part.size):
		if p.hidden or not p.normals.any(func(n: Vector3) -> bool: return n.dot(normal) > 0.99):
			continue
		var to: Vector3 = ship.to_global(part.xform * (p.at as Vector3)) - eye
		var off := (to - dir * to.dot(dir)).length() / to.length()
		if off < best:
			best = off
			spot = p.at
			marked = true
	if not marked and part.type in Structure.BEAMS:
		spot = Builder._onto_beam(part, spot, normal)
	if not marked:
		for axis in 3:
			if absf(normal[axis]) < 0.5:
				spot[axis] = snappedf(spot[axis], 0.1)
	var now := (to_part.basis * ship.global_basis.orthonormalized().inverse() * _frame_basis() * _turn * _part.xform.basis).orthonormalized()
	var turned: Variant = _lay(now, normal)
	if turned == null:
		return
	var grip := _part.xform.affine_inverse() * _grip
	var at := Transform3D(turned, spot + normal * APART - (turned as Basis) * grip)
	var place := part.xform * at * _part.xform.affine_inverse()
	if not _fits(flight, ship, place):
		_tight = true
		return
	_tight = false
	_dock = {"ship": ship, "at": place, "locks": false, "part": part}
	if marked:
		_dock["mark"] = spot


## The right-angled way to turn the part nearest to `now`, with nothing of it reaching past the
## point it is held by, through a surface that looks along `normal`. A part that was turned
## to an odd angle on purpose stays that way if it can. Null if there is none.
func _lay(now: Basis, normal: Vector3) -> Variant:
	const NEARLY := 0.2
	var grip := _part.xform.affine_inverse() * _grip
	var corners := PackedVector3Array()
	for solid in Parts.solids(_part.type, _part.size):
		corners.append_array(solid.corners())
	var best: Variant = null
	var least := INF
	for x in 3:
		for y in 3:
			if x == y:
				continue
			for signs in 4:
				var a := Vector3.ZERO
				var b := Vector3.ZERO
				a[x] = 1.0 if signs & 1 else -1.0
				b[y] = 1.0 if signs & 2 else -1.0
				var turned := Basis(a, b, a.cross(b))
				var angle := Quaternion(turned).angle_to(Quaternion(now)) - absf(turned.z.dot(now.z)) * 0.05 # turned over, it still points the same way
				if angle < least and _clear_of(corners, turned.inverse() * normal, grip):
					least = angle
					best = turned
	if least > NEARLY and _clear_of(corners, now.inverse() * normal, grip):
		return now
	return best


static func _clear_of(corners: PackedVector3Array, n: Vector3, grip: Vector3) -> bool:
	for p in corners:
		if n.dot(p - grip) < -0.012:
			return false
	return true


func _put_down(flight: Flight) -> void:
	var piece := held
	if _dock.is_empty() and not _fits(flight, held, Transform3D()):
		message.emit("Not here: it is inside something")
		return
	held = null
	flight.sound.play_close("remove", -12.0, 1.4)
	_solid_again(piece)
	if not _dock.is_empty() and is_instance_valid(_dock.ship):
		var place: Transform3D = _dock.ship.global_transform * _dock.at
		if (piece.global_transform * piece.center_of_mass).distance_to(place * piece.center_of_mass) < 0.3:
			piece.global_transform = place
			piece.reset_physics_interpolation()
			if _dock.locks:
				flight.join(_dock.ship, piece)
				flight.sound.play_close("place", -5.0)
				return
			piece.linear_velocity = Astronaut._velocity_at(_dock.ship, piece.world_center())
			piece.angular_velocity = _dock.ship.angular_velocity
			return
	# It stays where it is, seen from the ship it was held at.
	var by := flight.reference(piece)
	piece.linear_velocity = Astronaut._velocity_at(by, piece.world_center()) if by else flight.astronaut.velocity
	piece.angular_velocity = by.angular_velocity if by else Vector3.ZERO


func let_go() -> void:
	_solid_again(held)
	held = null
	aimed = {}
	_down = true


## For the line under the crosshair.
func hint() -> String:
	if holding():
		var turning := "      R T Y or right drag  turn      Ctrl + wheel  nearer, farther"
		if _dock.is_empty():
			return ("No room there      " if _tight else "") + "Click  let go" + turning
		return "Click  lock it on" if _dock.locks else "Click  leave it here" + turning
	if aimed.is_empty() or not is_instance_valid(aimed.ship) or aimed.ship is Fixed:
		return ""
	return "Click  take hold" if can_take(aimed.ship) else ""


## Dots on the main points of the piece, and of the part it would snap to.
func _show_dots(ship: Ship) -> void:
	_dots.visible = ship != null
	var spots := [] # [place, colour, size]
	var camera := get_viewport().get_camera_3d()
	if ship == null or camera == null:
		return
	var part: Part = _part if ship == held else aimed.part
	var eye := camera.global_position
	if ship.parts.has(part):
		var there := ship.get_global_transform_interpolated() * part.xform
		var chosen := part.xform.affine_inverse() * _grip
		if ship != held:
			chosen = nearest_point(part, there.affine_inverse() * (eye - camera.global_basis.z * (aimed.t as float)), POINT)
		for p: Dictionary in Parts.snap_points(part.type, part.size):
			if not p.hidden and not p.at.is_equal_approx(chosen):
				spots.append([there * (p.at as Vector3), LIGHT, 0.0045])
		spots.append([there * chosen, Color(1.0, 0.82, 0.1), 0.009])
	if ship == held and not _dock.is_empty() and is_instance_valid(_dock.ship) and not _dock.locks:
		var on: Part = _dock.part
		var there: Transform3D = _dock.ship.get_global_transform_interpolated() * on.xform
		for p: Dictionary in Parts.snap_points(on.type, on.size):
			if not p.hidden:
				spots.append([there * (p.at as Vector3), Color(0.3, 1.0, 0.5), 0.008 if _dock.has("mark") and p.at.is_equal_approx(_dock.mark) else 0.0045])
	var mm := _dots.multimesh
	if mm.instance_count < spots.size():
		mm.instance_count = spots.size() + 16
	mm.visible_instance_count = spots.size()
	_dots.global_transform = Transform3D()
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(eye.distance_to(spots[i][0]) * spots[i][2], 0.004)), spots[i][0]))
		mm.set_instance_color(i, spots[i][1])


## `palm` is where the pull comes from, in the world.
func show_pull(palm: Vector3, on: bool) -> void:
	var ship: Ship = null
	if on and holding():
		ship = held
	elif on and not aimed.is_empty() and is_instance_valid(aimed.ship) and can_take(aimed.ship):
		ship = aimed.ship
	_ray.visible = on and holding()
	_show_dots(ship)
	_shell.visible = ship != null and ship != held and ship.parts.has(aimed.part)
	if _shell.visible:
		var part: Part = aimed.part
		_shell.mesh = part.node.mesh
		_shell.global_transform = ship.get_global_transform_interpolated() * part.xform * Transform3D(Basis.from_scale(Vector3.ONE * 1.004), Vector3.ZERO)
	if _ray.visible:
		var to := ship.get_global_transform_interpolated() * _grip
		var along := to - palm
		if along.length() < 0.05:
			_ray.visible = false
			return
		var side := along.cross(Vector3.UP if absf(along.normalized().y) < 0.9 else Vector3.RIGHT).normalized()
		var width := 0.07 + 0.008 * sin(Time.get_ticks_msec() * 0.02)
		_ray.global_transform = Transform3D(Basis(side * width, along, side.cross(along.normalized()) * width), (palm + to) / 2.0)
