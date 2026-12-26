class_name Swivel
extends RefCounted
## Guns on a ball joint that turn towards the mouse of whoever flies the ship. They shoot what
## the fixed gun of their kind shoots. The ball is behind the gun, on the axis of the part.

const TYPES := ["cannon_swivel", "railgun_swivel", "laser_swivel"]
const KIND := {"cannon_swivel": "cannon", "railgun_swivel": "railgun", "laser_swivel": "laser"} # the fixed gun it is made from
const MOST := deg_to_rad(35.0) # how far it turns away from straight ahead, to every side
const TURN := {"cannon_swivel": 2.8, "railgun_swivel": 1.6, "laser_swivel": 2.0} # rad/s
const BALL := 0.32 # metres from the back of the part to the middle of the ball
const MUZZLE := {"cannon_swivel": 2.05, "railgun_swivel": 2.05, "laser_swivel": 1.9} # from there to the mouth
const FAR := 400.0 # metres to where the guns of a ship meet when there is nothing under the mark


## What a gun shoots like: the type of the fixed one.
static func kind(type: String) -> String:
	return KIND.get(type, type)


## The middle of the ball, in the space of the part.
static func ball(type: String) -> Transform3D:
	return Transform3D(Basis(), Vector3(0, 0, Parts.DEFS[type].size.z / 2.0 - BALL))


## Which way the barrel points, in the space of the part.
static func _way(part: Part) -> Vector3:
	return part.live.get("way", Vector3.FORWARD)


## Which way the barrel points, in ship space.
static func aim(part: Part) -> Vector3:
	return (part.xform.basis * _way(part)).normalized()


## The mouth of the gun, in ship space.
static func muzzle(part: Part) -> Vector3:
	return part.xform * (ball(part.type).origin + _way(part) * MUZZLE[part.type])


## The way closest to `way` that the joint lets it look, in the space of the part. What is behind
## the gun is out of its reach altogether: then it looks straight ahead.
static func reach(way: Vector3) -> Vector3:
	var off := Vector3.FORWARD.angle_to(way)
	if off <= MOST:
		return way.normalized()
	if off > PI / 2.0:
		return Vector3.FORWARD
	return Vector3.FORWARD.rotated(Vector3.FORWARD.cross(way).normalized(), MOST)


## Turns the gun towards a place in the world, or straight ahead if that is INF.
static func step(ship: Ship, part: Part, place: Vector3, delta: float) -> void:
	var goal := Vector3.FORWARD
	if place.is_finite():
		goal = reach((ship.global_transform * part.xform * ball(part.type)).affine_inverse() * place)
	var now := _way(part)
	var off := now.angle_to(goal)
	if off < 0.00001:
		return
	var most: float = TURN[part.type] * delta
	var axis := now.cross(goal).normalized() # they are never opposite: both are within MOST of straight ahead
	part.live["way"] = goal if off <= most else now.rotated(axis, most).normalized()
	pose(part)


## Which way the pilot points with the mouse, in the world. The middle is straight ahead of the
## seat, and the edge of the stick is as far as the guns turn.
static func mouse_way(flight: Flight, ship: Ship) -> Vector3:
	if flight.aiming():
		return -flight.look.z
	var seat := ship.global_basis * flight.astronaut.seat.xform.basis
	var off := flight.stick.length() * MOST
	var side := Vector3(flight.stick.x, -flight.stick.y, 0).normalized()
	return (seat * (Vector3.FORWARD * cos(off) + side * sin(off))).normalized()


## The place that the pilot points at: what is there, or a spot far out.
static func pointed(flight: Flight, ship: Ship) -> Vector3:
	var eye := flight.astronaut.eye()
	var way := mouse_way(flight, ship)
	var found := flight.first_hit(eye, way, FAR, ship.get_rid())
	return eye + way * (found.get("t", FAR) as float)


# --- Looks ----------------------------------------------------------------------------

static func dress(part: Part) -> void:
	if part.node == null or part.node.has_node("gun"):
		return
	var gun := MeshInstance3D.new()
	gun.name = "gun"
	gun.mesh = Looks.mesh("devices", part.type + "_gun")
	part.node.add_child(gun)
	pose(part)


static func pose(part: Part) -> void:
	var gun: Node3D = part.node.get_node_or_null("gun") if part.node else null
	if gun:
		gun.transform = ball(part.type) * Transform3D(Basis(Quaternion(Vector3.FORWARD, _way(part))), Vector3.ZERO)
