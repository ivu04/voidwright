class_name Astronaut
extends Node3D
## The player: a person in a suit who floats, walks on hulls with magnetic boots,
## and flies ships from a seat.
##
## Movement is worked out relative to the nearest ship, in that ship's own space,
## while the velocity is kept in world space. So when a ship accelerates, the
## astronaut is left behind until a deck pushes back: thrust acts as gravity
## without any special case for it.

signal message(text: String)

const RADIUS := 0.28
const FOOT := -0.55 # the three spheres that make up the body, along its height
const HEAD := 0.5
const EYE := 0.62
const WALK_SPEED := 3.6
const RUN_SPEED := 6.8 # holding Shift
const JET := 12.0
const BRAKE := 3.0 # how much harder the dampers stop you than the jets speed you up
const SINK := 2.0 # m/s: how fast the dampers let you come down where there is gravity
const BOOT_PULL := 14.0 # m/s² the boots can hold against
const BOOT_REACH := 0.14 # how far below the soles they catch hold of something
const BOOT_KEEP := 0.45 # and how far they follow it once you stand, down a step or into a dip
const STEPS: Array[float] = [0.0, 0.3, 0.65, 1.1] # metres around you where the boots feel for the ground
const HIGHEST := 0.58 # and what counts as ground there, above and below the soles
const LOWEST := -0.6
const CLIMB := 0.5 # metres: rocks and steps up to this high are walked over
const RISE := 0.8 # and this high in all, out of a pit in broken rock
const REACH := 3.0
const NEAR := 25.0 # ships closer than this carry the astronaut along
const SHOULDER := Vector3(0.19, 0.375, 0.0)
const HIP := Vector3(0.082, -0.03, 0.0)
const UPPER_ARM := 0.27 # lengths of the limbs
const FOREARM := 0.25
const THIGH := 0.38
const HAND := Vector3(0.24, 0.17, -0.42)
const LOOK_SPEED := 0.0025
const FREE_SPEED := 0.004
const ZOOM_STEP := 1.18
const FREE_BLEND := 0.15 # seconds to swing into the free camera and back

var velocity := Vector3.ZERO # world space
var _flow := Vector3.ZERO # the velocity that counts as standing still here, see Orbits
var ship: Ship # the ship used as reference, or null
var seat_ship: Ship
var seat: Part
var boots := true
var grounded := false
var weight := Vector3.ZERO # apparent gravity, world space
var third_person := false
var roaming := false # the camera goes around you while a key is held, see set_free()
var far := 1.0 # zoom of the third-person camera
var target := {} # part under the crosshair
var relative_speed := 0.0
var boost := 1.0 # how much stronger the suit jets are than usual
var jetpack := true # without it you only drift, fall and walk
var dampers := false: # the suit jets stop you wherever you do not steer, as a ship's do
	set(on):
		if on != dampers:
			reference = null # switching them ends the match
		dampers = on
var reference: SpeedMatch # what they keep level with, or null for the nearest ship or the belt
var aiming := false # in the seat of a ship that follows the mouse: you look along `aim`
var aim := Basis()
var jetting := 0 # in how many directions the suit jets fire, rolling included
var tools := Tools.new(self)

var _local := Vector3.ZERO # position in `ship` space
var _previous := Vector3.ZERO
var _view := Basis() # body orientation, world space
var _pitch := 0.0
var _ship_basis := Basis()
var _airtime := 0.0
var _under := Vector3.ZERO # which way is up from the ground you walk on, in ship space, evened out over rough ground
var _heading := Vector3.ZERO # where you last walked to, in ship space
var _gap := 0.0 # between the soles and that ground
var _steady := false # the boots hold you over the ground around you, see _feel_ground()
var _level := 0.0 # how much higher that is than the soles
var _rise := 0.0 # how far above the ground broken rock has made you step, until you are past it
var _over_hole := false # there is only ground around you, none below
var _hop := Vector3.ZERO # what is left of the last step up, in ship space, so that the view rises smoothly
var _hop_before := Vector3.ZERO # and what it was one step earlier
var _body := Node3D.new()
var _camera := Camera3D.new()
var _lamp := SpotLight3D.new()
var _limbs := {} # name -> MeshInstance3D, with "left" and "right" ones
var _stride := 0.0 # distance walked, for the legs
var _free_turn := Vector2.ZERO # yaw and pitch of the free camera
var _free_far := 0.0 # its distance; 0 looks out of your own eyes
var _free_part := 0.0 # 0 is the normal camera, 1 the free one
var _facing := 30.0 # distance to whatever is straight ahead


## Switches the lamp on the helmet.
func switch_lamp() -> void:
	_lamp.visible = not _lamp.visible


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.far = 250000.0
	_camera.near = 0.05
	_camera.fov = 78.0
	add_child(_camera)
	add_child(_body)
	_lamp.spot_range = 30.0
	_lamp.spot_angle = 50.0
	_lamp.spot_attenuation = 0.6
	_lamp.light_energy = 3.0
	_lamp.light_color = Color(1.0, 0.96, 0.88)
	_lamp.position = Vector3(0, 0.1, 0)
	_lamp.light_cull_mask = 1 | RoomLight.INDOORS # not the tools in hand
	_camera.add_child(_lamp)
	_build_body()
	tools.message.connect(message.emit)
	add_child(tools)


func enter_world(at: Vector3, look_at_point: Vector3, up := Vector3.FORWARD) -> void:
	global_position = at
	_local = at
	_previous = at
	velocity = Orbits.flow(at)
	_hop = Vector3.ZERO
	_hop_before = Vector3.ZERO
	ship = null
	seat = null
	seat_ship = null
	tools.rest()
	_pitch = 0.0
	_view = Basis.looking_at(look_at_point - at, up)
	_camera.make_current()


func seated() -> bool:
	return seat != null and is_instance_valid(seat_ship)


## The ship this person is flying, if the seat is still connected to a core.
func flying() -> Ship:
	return seat_ship if seated() and seat_ship.answers(seat) else null


func look(motion: Vector2) -> void:
	if seated():
		return
	_view = _view * Basis(Vector3.UP, -motion.x * LOOK_SPEED)
	if grounded:
		_pitch = clampf(_pitch - motion.y * LOOK_SPEED, -1.5, 1.5)
	else:
		_view = _view * Basis(Vector3.RIGHT, -motion.y * LOOK_SPEED)
	_view = _view.orthonormalized()


func head_basis() -> Basis:
	return _view * Basis(Vector3.RIGHT, _pitch)


func eye() -> Vector3:
	return global_position + _view.y * EYE


## Where the eyes are in the picture being drawn, between physics steps.
func eye_transform() -> Transform3D:
	return Transform3D(head_basis(), _drawn_position() + _view.y * EYE)


## Where the right hand holds things when seen from outside.
func hand_transform() -> Transform3D:
	return Transform3D(head_basis(), _drawn_position() + _view * HAND)


func _drawn_position() -> Vector3:
	var f := Engine.get_physics_interpolation_fraction()
	if is_instance_valid(ship):
		return ship.get_global_transform_interpolated() * (_previous.lerp(_local, f) - _hop_before.lerp(_hop, f))
	return _previous.lerp(_local, f) if ship == null else global_position


## Sit in the seat being looked at, or get up.
func interact() -> void:
	if seated():
		stand()
	elif not target.is_empty() and target.part.type == "seat":
		if target.part.pilot:
			if ship.answers(target.part) and not target.part.slain:
				message.emit("Someone is sitting here")
				return
			ship.pull_out(target.part)
			message.emit("You pulled the pilot out of the seat")
			return
		seat = target.part
		seat_ship = ship
		_pitch = 0.0
		message.emit("Seated" if ship.answers(seat) else "Seated, but no cable runs from here to a flight computer" if ship.has_type("core") else "Seated, but this wreck has no core to fly it")


## Takes a seat at once, for a saved game.
func sit(in_ship: Ship, in_seat: Part) -> void:
	seat = in_seat
	seat_ship = in_ship
	ship = in_ship


func stand() -> void:
	if seated():
		var s := seat.xform
		ship = seat_ship
		ship.move_input = Vector3.ZERO
		ship.turn_input = Vector3.ZERO
		ship.trigger = false
		_ship_basis = ship.global_basis
		_view = (ship.global_basis * s.basis).orthonormalized()
		_local = _place_to_stand(s)
		_previous = _local
		velocity = _velocity_at(ship, ship.global_transform * _local)
		global_position = ship.global_transform * _local
	seat = null
	seat_ship = null


## Where to get up to: in front of the seat, or else behind or beside it, wherever there
## is room for a whole person and no wall in between.
func _place_to_stand(s: Transform3D) -> Vector3:
	var near := ship.parts.filter(func(p: Part) -> bool: return p != seat and p.distance_to(s.origin) < 2.0)
	for spot: Vector3 in [Vector3(0, 0, -0.75), Vector3(0, 0, 0.8), Vector3(0, 0, 1.1), Vector3(-0.75, 0, 0), Vector3(0.75, 0, 0), Vector3(0, 0, 1.5), Vector3(0, -1.0, 0.8)]:
		for rise: float in [0.0, 0.2]: # with the seat right on the floor, their feet would be in it
			var way := spot + Vector3(0, rise, 0)
			var at := s * way
			var along := (at - s.origin).normalized()
			var free := true
			for p: Part in near:
				for height: float in [FOOT, 0.0, HEAD]:
					free = free and not p.within(at + s.basis.y * height, RADIUS)
				var hit := p.raycast(s.origin + s.basis.y * EYE, along)
				free = free and (hit.is_empty() or hit.t > way.length())
				if not free:
					break
			if free:
				return at
	return s * Vector3(0, 0, -0.75)


## Keeps the seat when the ship breaks up: the astronaut stays with their piece.
func on_split(piece: Ship) -> void:
	if seat and piece.parts.has(seat):
		seat_ship = piece


func on_part_lost(part_ship: Ship) -> void:
	if seat and part_ship == seat_ship and not seat_ship.parts.has(seat):
		message.emit("Your seat was destroyed")
		stand()


func push(from: Vector3, strength: float) -> void:
	if not seated():
		velocity += (global_position - from).normalized() * strength


static func _velocity_at(body: Ship, point: Vector3) -> Vector3:
	return body.linear_velocity + body.angular_velocity.cross(point - body.world_center())


func step(delta: float, ships: Array, move: Vector3, roll: float) -> void:
	jetting = 0
	if seat and not is_instance_valid(seat_ship):
		seat = null
	if seated():
		ship = seat_ship
		global_position = ship.global_transform * seat.xform.origin
		velocity = _velocity_at(ship, global_position)
		weight = ship.gravity - ship.acceleration
		relative_speed = 0.0
		target = {}
		return
	_choose_ship(ships)
	var pull := Gravity.at(global_position)
	var orbit := Orbits.at(global_position)
	_flow = orbit[0]
	velocity += (pull + orbit[1]) * delta
	if ship == null:
		grounded = false
		weight = pull
		_float(delta, move, roll)
		_previous = global_position
		global_position += velocity * delta
		_local = global_position
		relative_speed = (velocity - _flow).length()
		target = {}
		return
	if grounded:
		# Standing on a hull that turns, turns you with it.
		_view = (ship.global_basis * _ship_basis.inverse() * _view).orthonormalized()
	_ship_basis = ship.global_basis
	if grounded: # standing on something that a hinge moves
		var lift: Variant = ship.hinges.carry(_local + ship.global_basis.inverse() * _view.y * FOOT)
		if lift != null:
			_local = lift * _local
			_view = (ship.global_basis * lift.basis * ship.global_basis.inverse() * _view).orthonormalized()
	var here := ship.global_transform * _local
	var carried := _velocity_at(ship, here)
	weight = weight.lerp(pull - (ship.acceleration + ship.angular_velocity.cross(ship.angular_velocity.cross(here - ship.world_center()))), 1.0 - exp(-10.0 * delta))
	_hop_before = _hop
	_hop *= exp(-11.0 * delta)
	_rise = move_toward(_rise, 0.0, 1.2 * delta)
	_steady = grounded and boots and _feel_ground()
	if not _steady:
		_rise = 0.0
	if _steady and _over_hole and move.y < 0.0: # let go, and down through it
		_steady = false
		_airtime = 0.6
		velocity -= _view.y * 2.0
	var ground := _under if _steady else _find_ground()
	if _steady:
		pass
	elif ground == Vector3.ZERO:
		_under = Vector3.ZERO
	else: # small bumps do not throw you about, a real slope still turns you
		_under = ground if _under == Vector3.ZERO or not grounded or _under.dot(ground) > 0.99999 else _under.slerp(ground, 1.0 - exp(-12.0 * delta)).normalized()
		ground = _under
	if ground != Vector3.ZERO and _airtime <= 0.0:
		_walk(delta, ground, carried, move)
	else:
		if grounded:
			# Leaving the ground: turn the head tilt into body tilt, so the view stays put.
			_view = head_basis()
			_pitch = 0.0
		grounded = false
		_float(delta, move, roll)
	_airtime -= delta

	# Move in ship space, in short steps so thin plates are not skipped.
	var relative := ship.global_basis.inverse() * (velocity - carried)
	relative_speed = relative.length()
	_previous = _local
	var steps := clampi(ceili(relative.length() * delta / 0.1), 1, 24)
	for i in steps:
		var before := _local
		var wanted := relative
		_local += relative * delta / steps
		relative = _collide(relative)
		if grounded and boots and (not _steady or ship is BigRock) and not move.is_zero_approx() and _climb(before, wanted, delta / steps):
			relative = wanted - _up_here() * minf(wanted.dot(_up_here()), 0.0)
	velocity = carried + ship.global_basis * relative
	global_position = ship.global_transform * _local
	var head := head_basis()
	target = ship.pick(eye(), -head.z)
	_facing = target.get("t", 30.0)
	if not target.is_empty() and target.t > REACH:
		target = {}


func _up_here() -> Vector3:
	return (ship.global_basis.inverse() * _view.y).normalized()


## Something low is in the way of the feet: steps up onto it, if there is room for the whole
## body up there and something to stand on. `before` is where this short move began.
func _climb(before: Vector3, wanted: Vector3, time: float) -> bool:
	var up := _up_here()
	var ahead := wanted - up * wanted.dot(up)
	var length := ahead.length() * time
	if length < 0.002:
		return false
	var way := ahead.normalized()
	if (_local - before).dot(way) > length * 0.6:
		return false
	for i in range(1, 11):
		var rise := CLIMB * i / 10.0
		var there := before + up * rise + way * maxf(length, 0.05)
		if not _fits(there, up):
			continue
		if _steady: # the shards of a dug pit: over them
			if _rise + rise > RISE:
				return false
			_rise += rise
		elif not _stands(there + way * 0.1, up, rise): # only something steep, or thin air
			continue
		var lifted := up * rise # the body is up there at once, the eyes follow
		_hop += lifted
		_hop_before += lifted
		_previous += lifted
		_local = there
		return true
	return false


## Whether the whole body has room at a place.
func _fits(at: Vector3, up: Vector3) -> bool:
	for part in ship.near(at):
		if part.xform.origin.distance_to(at) > part.size.length() / 2.0 + 1.3:
			continue
		for offset: float in [0.0, HEAD] if _steady else [FOOT, 0.0, HEAD]:
			if part.within(at + up * offset, RADIUS - 0.012):
				return false
	return true


## Whether there is something to stand on, less than `down` below the soles.
func _stands(at: Vector3, up: Vector3, down: float) -> bool:
	var foot := at + up * FOOT
	for part in ship.near(foot):
		if part.xform.origin.distance_to(foot) > part.size.length() / 2.0 + 1.3:
			continue
		var hit := part.raycast(foot, -up)
		if not hit.is_empty() and hit.t > RADIUS - 0.06 and hit.t < RADIUS + down + 0.05 and hit.normal.dot(up) > 0.5:
			return true
	return false


## What you stand on is taken away.
func step_off() -> void:
	ship = null
	grounded = false
	target = {}
	_local = global_position
	_previous = global_position
	_hop = Vector3.ZERO
	_hop_before = Vector3.ZERO


## Stay where you are when the ship you stand on becomes part of another.
func move_over(other: Ship) -> void:
	var shift := other.global_transform.affine_inverse() * ship.global_transform
	_under = Vector3.ZERO
	_hop = Vector3.ZERO
	_hop_before = Vector3.ZERO
	_local = shift * _local
	_previous = shift * _previous
	ship = other
	_ship_basis = other.global_basis


func _choose_ship(ships: Array) -> void:
	var here := global_position
	if is_instance_valid(ship):
		here = ship.global_transform * _local
	else:
		ship = null
	var best: Ship = null
	var best_gap := NEAR
	for s: Ship in ships:
		if s.world_center().distance_to(here) > s.radius() + NEAR:
			continue
		var gap := s.gap_to(s.to_local(here))
		if s == ship:
			gap -= 0.4 # avoid flicking between two ships at equal distance
		if gap < best_gap:
			best_gap = gap
			best = s
	if best != ship:
		ship = best
		grounded = false
		_local = best.to_local(here) if best else here
		_hop = Vector3.ZERO
		_hop_before = Vector3.ZERO
		_previous = _local
		global_position = here
		if best:
			_ship_basis = best.global_basis


func _float(delta: float, move: Vector3, roll: float) -> void:
	if not jetpack:
		return
	for push_on: float in [move.x, move.y, move.z, roll]:
		jetting += 0 if is_zero_approx(push_on) else 1
	velocity += _view * move.limit_length(1.0) * JET * boost * delta
	_view = (_view * Basis(Vector3.BACK, roll * 1.8 * delta)).orthonormalized()
	if dampers and _airtime <= 0.0: # not while you jump
		_dampen(delta, move)


## The velocity that counts as standing still for you, while you float.
func still() -> Vector3:
	if reference and reference.alive() and (ship == null or reference.body != ship):
		return reference.velocity()
	return _velocity_at(ship, global_position) if is_instance_valid(ship) else _flow


## Slows you down in the directions you do not steer in, until you hang still beside what you
## matched, the nearest ship, or in open space.
func _dampen(delta: float, move: Vector3) -> void:
	var goal := still()
	var pull := Gravity.at(global_position)
	if pull != Vector3.ZERO: # but it lets you sink to the ground
		var down := pull.normalized()
		goal += down * clampf((velocity - goal).dot(down), 0.0, SINK)
	var off := _view.inverse() * (velocity - goal)
	var command := Vector3.ZERO
	for a in 3:
		if is_zero_approx(move[a]) and absf(off[a]) > 0.03:
			command[a] = clampf(-off[a] * 0.6, -1.0, 1.0)
	if command != Vector3.ZERO:
		velocity += _view * command * minf(JET * boost * BRAKE, 1.0 / delta) * delta
		jetting += 1


func _walk(delta: float, ground: Vector3, carried: Vector3, move: Vector3) -> void:
	if not grounded:
		grounded = true
	var up := (ship.global_basis * ground).normalized()
	# Lean onto the surface you stand on.
	var axis := _view.y.cross(up)
	if axis.length() > 0.0001:
		var angle := _view.y.angle_to(up)
		_view = (Basis(axis.normalized(), minf(angle, 7.0 * delta)) * _view).orthonormalized()
	var relative := velocity - carried
	var walk := (_view.x * move.x + _view.z * move.z)
	walk = (walk - up * walk.dot(up)).limit_length(1.0) * (RUN_SPEED if Input.is_action_pressed("run") else WALK_SPEED)
	if walk.length() > 0.1:
		_heading = (ship.global_basis.inverse() * walk).normalized()
	var along := relative - up * relative.dot(up)
	# Grip: boots plus weight. In a very hard burn you slide.
	var hold := (BOOT_PULL if boots else 0.0) + maxf(-weight.dot(up), 0.0)
	along = along.move_toward(walk, (6.0 + hold * 1.5) * delta)
	var lift := minf(relative.dot(up), 0.0)
	if _steady:
		lift = clampf(_level * 14.0, -4.0, 5.0)
	elif boots:
		lift -= 1.5 * delta * BOOT_PULL * 0.5
		if _gap > 0.05: # the ground falls away: the boots pull you down to it
			lift = minf(lift, -clampf(_gap * 14.0, 0.5, 4.0))
	velocity = carried + along + up * lift
	if move.y > 0.0:
		_airtime = 0.35
		velocity += up * 3.0


## Feels for the ground all around the feet and evens it out, so that bumps, broken ground and
## small holes neither turn you nor throw you about. Sets _under and _level. Returns false where
## that is not enough to stand on: at the edge of a hull, which the boots then follow around.
func _feel_ground() -> bool:
	var up := _up_here()
	if (ship.global_basis.inverse() * weight).dot(up) > BOOT_PULL:
		return false
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.7 else Vector3.BACK).normalized()
	var ahead := side.cross(up)
	var parts: Array[Part] = []
	for part in ship.near(_local + up * FOOT):
		if part.xform.origin.distance_to(_local) < part.size.length() / 2.0 + 2.1:
			parts.append(part)
	var sole := FOOT - RADIUS
	var found := [] # [across, ahead, height, weight]
	var pairs := false
	var middle := false
	var highest := LOWEST
	for ring in (4 if ship is BigRock else 3): # rock is rougher than a hull
		var held := []
		for i in (8 if ring else 1):
			var way: Vector2 = Vector2.from_angle(TAU * i / 8.0) * STEPS[ring]
			var from: Vector3 = _local + side * way.x + ahead * way.y + up * 0.1
			var best := INF
			for part in parts:
				var hit := part.raycast(from, -up)
				if not hit.is_empty() and hit.t < best:
					best = hit.t
			var height := 0.1 - best - sole
			var spread := 0.35 if ring == 3 else 0.0 # a slope goes further up and down out there
			var good := height > LOWEST - _rise - spread and height < HIGHEST + spread
			held.append(good)
			if good:
				found.append([way.x, way.y, height, 1.0 if ring < 2 else 0.6])
				if ring < 2:
					highest = maxf(highest, height)
		if ring == 0:
			middle = held[0]
		else:
			for i in 4:
				pairs = pairs or (held[i] and held[i + 4])
	if found.size() < 5 or not (middle or pairs):
		return false
	# The plane that fits best: height = a + b * across + c * ahead.
	var sums := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var right := Vector3.ZERO
	for f: Array in found:
		var row := Vector3(1.0, f[0], f[1])
		sums.x += row * f[3]
		sums.y += row * f[0] * f[3]
		sums.z += row * f[1] * f[3]
		right += row * f[2] * f[3]
	if absf(sums.determinant()) < 0.02:
		return false
	var plane := sums.inverse() * right
	var normal := (up - side * plane.y - ahead * plane.z).normalized()
	_under = up.slerp(normal, 1.0 - exp(-(5.0 if ship is BigRock else 8.0) * get_physics_process_delta_time())).normalized() if normal.dot(up) < 0.99999 else normal
	# You walk over a pit on its rim, not through it: one stone that sticks out of the plane
	# lifts you a little, ground on three sides as far as it goes.
	var above := []
	for f: Array in found:
		above.append(f[2] - plane.dot(Vector3(1.0, f[0], f[1])))
	above.sort()
	_level = maxf(plane.x + maxf(minf(above[-1], 0.25), above[-3]), highest - 0.12)
	_level += _rise
	_gap = 0.0
	_over_hole = not middle
	return true


## Direction away from the surface under the feet, in ship space, or zero.
func _find_ground() -> Vector3:
	var up := (ship.global_basis.inverse() * _view.y).normalized()
	var foot := _local + up * FOOT
	var pull := ship.global_basis.inverse() * weight
	var held_on := boots and grounded
	var best := RADIUS + (BOOT_KEEP if held_on else BOOT_REACH if boots else 0.07)
	var normal := Vector3.ZERO
	_gap = 0.0
	for part in ship.near(foot):
		if part.xform.origin.distance_to(foot) > part.size.length() / 2.0 + 0.9:
			continue
		var near := part.closest(foot, 0.8)
		var gap: float = near.gap
		if gap >= best or gap <= 0.0001:
			continue
		var n: Vector3 = (foot - near.point) / gap
		if n.dot(up) < (0.3 if held_on else 0.45): # touching with the side of the foot is not standing
			continue
		var held := boots and pull.dot(n) < BOOT_PULL
		if held or pull.dot(n) < -0.15:
			best = gap
			_gap = gap - RADIUS
			normal = near.normal if near.normal.dot(n) > 0.7 else n
	# Over the edge of something low, the boots take the step down instead of going round the edge.
	if held_on and normal != Vector3.ZERO and normal.dot(up) < 0.97:
		var below := _below(foot, up)
		if not below.is_empty() and below.normal.dot(up) > maxf(normal.dot(up), 0.7):
			if _heading.dot(normal) > 0.0:
				_gap = below.t - RADIUS
				normal = below.normal
			else: # still on the way up onto it
				normal = up
	return normal


## The ground straight below the feet, if a step down leads to it, or nothing.
func _below(foot: Vector3, up: Vector3) -> Dictionary:
	var best := {}
	for part in ship.near(foot):
		if part.xform.origin.distance_to(foot) > part.size.length() / 2.0 + 1.3:
			continue
		var hit := part.raycast(foot, -up)
		if not hit.is_empty() and hit.t < RADIUS + CLIMB + 0.1 and (best.is_empty() or hit.t < best.t):
			best = hit
	return best


## Pushes the body out of the ship and stops motion into it.
func _collide(relative: Vector3) -> Vector3:
	var up := (ship.global_basis.inverse() * _view.y).normalized()
	for pass_index in 3:
		var touched := false
		for part in ship.near(_local):
			if part.xform.origin.distance_to(_local) > part.size.length() / 2.0 + 1.3:
				continue
			for offset: float in [0.0, HEAD] if _steady else [FOOT, 0.0, HEAD]: # the legs step over what is low
				var near := part.closest(_local + up * offset, RADIUS)
				if near.gap >= RADIUS:
					continue
				var n: Vector3 = near.normal
				if near.gap > 0.0001:
					n = (_local + up * offset - near.point) / near.gap
				_local += n * (RADIUS - near.gap)
				var into := relative.dot(n)
				if into < 0.0:
					relative -= n * into
				touched = true
		if not touched:
			break
	return relative


func _process(delta: float) -> void:
	if not _camera.current:
		return
	# The lamp dims when you face something close, so it does not wash it out.
	_lamp.light_energy = lerpf(_lamp.light_energy, clampf(_facing / 3.5, 0.2, 3.0), 1.0 - exp(-8.0 * delta))
	_free_part = move_toward(_free_part, 1.0 if roaming else 0.0, delta / FREE_BLEND)
	if outside():
		_pose(delta)
	_body.visible = outside()
	var normal: Transform3D
	var middle: Vector3 # what the free camera goes around
	var frame: Basis
	if seated():
		var hull := seat_ship.get_global_transform_interpolated()
		var t := hull * seat.xform
		_body.global_transform = t * Transform3D(Basis(), Vector3(0, 0.0, -0.1))
		frame = aim if aiming else t.basis.orthonormalized()
		normal = Transform3D(frame, t.orthonormalized() * Vector3(0, 0.5, -0.15))
		middle = normal.origin
		if third_person:
			middle = hull * seat_ship.center_of_mass
			normal = Transform3D(frame, middle + frame * Vector3(0, 0.55, 1.9) * seat_ship.radius() * far)
	else:
		_body.global_transform = Transform3D(_view, _drawn_position())
		normal = eye_transform()
		middle = normal.origin
		frame = normal.basis
		if third_person:
			normal.origin += (frame.z * 3.2 + frame.y * 0.5 + frame.x * 0.8) * far
	if _free_part > 0.0:
		var turned := frame * Basis(Vector3.UP, _free_turn.x) * Basis(Vector3.RIGHT, _free_turn.y)
		normal = normal.interpolate_with(Transform3D(turned, middle + turned.z * _free_far), smoothstep(0.0, 1.0, _free_part))
	_camera.global_transform = normal


## Where the camera is and looks, for what you do with your hands in the seat.
func camera_transform() -> Transform3D:
	return _camera.global_transform


## Whether you see yourself from outside.
func outside() -> bool:
	return third_person or (_free_part > 0.0 and _free_far > 0.0)


## Lets the camera go around the point where you are, without turning you or the ship.
func set_free(on: bool) -> void:
	if on == roaming:
		return
	roaming = on
	if on:
		_free_far = (seat_ship.radius() * 1.98 if seated() else 3.35) * far if third_person else 0.0
		_free_turn = Vector2(0, -0.28 if third_person and seated() else 0.0)
	elif third_person: # keeps the distance you zoomed to
		far = _free_far / (seat_ship.radius() * 1.98 if seated() else 3.35)


func turn_free(motion: Vector2) -> void:
	_free_turn.x = wrapf(_free_turn.x - motion.x * FREE_SPEED, -PI, PI)
	_free_turn.y = clampf(_free_turn.y - motion.y * FREE_SPEED, -1.5, 1.5)


## Zooms the free camera. From your own eyes it pulls back out of your head, and back in again.
func zoom(way: float) -> void:
	const NEAR := 1.2
	var most := seat_ship.radius() * 8.0 if seated() else 40.0
	if way > 0.0:
		_free_far /= ZOOM_STEP
		if _free_far < NEAR:
			_free_far = NEAR if third_person else 0.0
	else:
		_free_far = clampf(_free_far * ZOOM_STEP, NEAR, most)


## The world was moved under us so that it stays near the origin.
func shift(offset: Vector3) -> void:
	global_position += offset
	if ship == null:
		_local += offset
		_previous += offset


func _build_body() -> void:
	var add := func(name: String, model: String) -> void:
		var m := MeshInstance3D.new()
		m.mesh = Looks.mesh("astronaut", model)
		_body.add_child(m)
		_limbs[name] = m
	add.call("body", "body")
	for side: String in ["left", "right"]:
		add.call(side + "_upper", "upper")
		add.call(side + "_fore", "fore")
		add.call(side + "_hand", "hand_l" if side == "left" else "hand_r")
		add.call(side + "_thigh", "thigh")
		add.call(side + "_shin", "shin")
	_strap_screen(_limbs["left_fore"])


## The arm screen, folded, on the left forearm. For now it is the first-person model as it is.
func _strap_screen(fore: MeshInstance3D) -> void:
	# The same places ArmScreen gives them before it unfolds.
	var held := Transform3D(Basis(Vector3.BACK, PI / 2.0) * Basis(Vector3.UP, PI), Vector3(-0.17, -0.062, 0))
	var axle := Transform3D(Basis(), Vector3(0, 0.054, -0.026))
	var panel := axle * Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, -0.115, 0))
	var places := {"arm_base": Transform3D(), "arm_yoke": axle, "arm_panel": panel,
		"arm_wing_l": panel * Transform3D(Basis(), Vector3(0.082, 0, 0)), "arm_wing_r": panel * Transform3D(Basis(), Vector3(-0.082, 0, 0))}
	for part: String in places:
		var m := MeshInstance3D.new()
		m.mesh = Looks.mesh("controls", part)
		m.transform = held.affine_inverse() * places[part]
		fore.add_child(m)


## Moves arms and legs: walking, sitting, floating, holding a tool.
func _pose(delta: float) -> void:
	var walking := clampf(relative_speed / WALK_SPEED, 0.0, 1.0) if grounded and not seated() else 0.0
	var running := smoothstep(WALK_SPEED, RUN_SPEED, relative_speed) if walking > 0.0 else 0.0
	# Counted as an angle, so the legs do not jump when the stride lengthens.
	_stride += relative_speed * delta * lerpf(3.6, 2.6, running) if walking > 0.05 else 0.0
	var swing := sin(_stride) * walking
	for side: float in [-1.0, 1.0]:
		var name := "right" if side > 0.0 else "left"
		var step := swing * side
		# Angles forward at the hip and back at the knee.
		var hip := step * lerpf(0.55, 0.95, running) + 0.12 * running
		var knee := maxf(-step, 0.0) * lerpf(0.7, 1.7, running) + 0.06 + 0.35 * running
		if seated():
			hip = 1.45
			knee = 1.4
		elif not grounded:
			hip = 0.28 + side * 0.1
			knee = 0.6
		var thigh := Transform3D(Basis(Vector3.RIGHT, hip), HIP * Vector3(side, 1, 1))
		_limbs[name + "_thigh"].transform = thigh
		_limbs[name + "_shin"].transform = thigh * Transform3D(Basis(Vector3.RIGHT, -knee), Vector3(0, -THIGH, 0))
		var shoulder := SHOULDER * Vector3(side, 1, 1)
		var hand := shoulder + Vector3(side * 0.07, -0.48, -0.08 - step * 0.2)
		if running > 0.0: # elbows bent, arms pumping
			hand = hand.lerp(shoulder + Vector3(side * 0.06, -0.26 + maxf(-step, 0.0) * 0.08, -0.16 + step * 0.24), running)
		if seated():
			hand = Vector3(side * 0.3, 0.0, -0.3)
		elif not grounded:
			hand = shoulder + Vector3(side * 0.16, -0.36, -0.25)
		var holding := side > 0.0 and (tools.current != Tools.NONE or tools.carrying) and not seated()
		if holding:
			hand = _body.global_transform.affine_inverse() * tools.wrist()
		elif side < 0.0 and tools.two_handed() and not seated():
			holding = true
			hand = _body.global_transform.affine_inverse() * tools.left_wrist()
		_bend_arm(name, shoulder, hand, side)
		_limbs[name + "_hand"].visible = not holding


## The nearest point to a place in the world that the right wrist can get to.
func within_reach(place: Vector3) -> Vector3:
	var shoulder := _body.global_transform * SHOULDER
	return shoulder + (place - shoulder).limit_length((UPPER_ARM + FOREARM) * 0.94)


## Bends an arm at the elbow so that the wrist reaches a point.
func _bend_arm(name: String, shoulder: Vector3, wrist: Vector3, side: float) -> void:
	var bones := arm(shoulder, wrist, side)
	_limbs[name + "_upper"].transform = bones[0]
	_limbs[name + "_fore"].transform = bones[1]
	_limbs[name + "_hand"].transform = bones[2]


## Where the upper arm, the forearm and the hand go. side is 1 for the right arm, -1 for the left.
static func arm(shoulder: Vector3, wrist: Vector3, side: float) -> Array[Transform3D]:
	var line := wrist - shoulder
	var length := clampf(line.length(), 0.15, UPPER_ARM + FOREARM - 0.005)
	var way := line.normalized()
	var along := (length * length + UPPER_ARM * UPPER_ARM - FOREARM * FOREARM) / (2.0 * length)
	var out := Vector3(side * 0.5, -1.0, 0.6) # elbows point down and back
	out = (out - way * out.dot(way)).normalized()
	var elbow := shoulder + way * along + out * sqrt(maxf(UPPER_ARM * UPPER_ARM - along * along, 0.0))
	wrist = shoulder + way * length
	var fore := Transform3D(_hang(wrist - elbow), elbow)
	return [Transform3D(_hang(elbow - shoulder), shoulder), fore, fore * Transform3D(Basis(), Vector3(0, -FOREARM, 0))]


## Limbs are modelled hanging down; this points one along a line, front side forward.
static func _hang(along: Vector3) -> Basis:
	var y := -along.normalized()
	var x := y.cross(Vector3.BACK).normalized() if absf(y.z) < 0.98 else Vector3.RIGHT
	return Basis(x, y, x.cross(y)).orthonormalized()
