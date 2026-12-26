class_name Pdc
extends RefCounted
## Point defence: guns that turn on their mount, aimed by a targeting computer. This is how they
## are put together and how they turn; what they aim at is in Gunnery.
##
## A PDC stands on hard points like any gun, with its -Z leading away from the hull. Its
## pieces are modelled upright instead, with the guns along -Z and up along +Y, see frame().

const TYPES := ["pdc", "pdc_rail"]
const AXLE := {"pdc": -0.155, "pdc_rail": -0.155} # where the pieces have their origin, along Z of the part
const TURN := {"pdc": 3.4, "pdc_rail": 1.7} # rad/s
const LOWEST := {"pdc": -0.1, "pdc_rail": -0.1} # radians below level that the guns go
const HIGHEST := {"pdc": 1.5, "pdc_rail": 1.5}
const MUZZLE := {"pdc": 0.96, "pdc_rail": 1.26} # metres from the origin
const EVERY := {"pdc": 0.1, "pdc_rail": 2.6} # seconds between shots
const PARTS := {"pdc": ["pdc_yoke", "pdc_gun", "pdc_barrels", "pdc_radar"], "pdc_rail": ["pdc_yoke", "pdc_rail_gun", "", "pdc_radar"]}
const BASE := {"pdc_rail": "pdc"} # looks like this one from below
const RADAR_AT := {"pdc": Vector3(0, 0.25, 0.28), "pdc_rail": Vector3(0, 0.25, 0.28)}
const RADAR_SPEED := 3.2 # rad/s
const REST := 0.12 # radians above level


## Where the upright pieces have their origin and axes, in the space of the part.
static func frame(type: String) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP), Vector3(0, 0, AXLE[type]))


static func _yaw(part: Part) -> float:
	return part.live.get("yaw", 0.0)


static func _pitch(part: Part) -> float:
	return part.live.get("pitch", REST)


## The part that turns around, in ship space. `f` is how far the picture is between the last
## two physics steps.
static func cabin(part: Part, f := 1.0) -> Transform3D:
	return part.xform * frame(part.type) * Transform3D(Basis(Vector3.UP, lerp_angle(part.live.get("yaw_before", _yaw(part)), _yaw(part), f)), Vector3.ZERO)


## Where the guns point, in ship space.
static func aim(part: Part) -> Vector3:
	return (cabin(part).basis * Basis(Vector3.RIGHT, _pitch(part)) * Vector3.FORWARD).normalized()


## The mouth of the gun, in ship space.
static func muzzle(part: Part) -> Vector3:
	return cabin(part) * (Basis(Vector3.RIGHT, _pitch(part)) * Vector3(0, 0, -MUZZLE[part.type]))


## [yaw, pitch] for a direction in ship space, or [] if the mount does not let it look there.
static func angles(part: Part, way: Vector3) -> Array:
	var d := ((part.xform * frame(part.type)).basis.inverse() * way).normalized()
	var pitch := asin(clampf(d.y, -1.0, 1.0))
	if pitch < LOWEST[part.type] or pitch > HIGHEST[part.type]:
		return []
	return [atan2(-d.x, -d.z), pitch]


## Turns towards a yaw and a pitch as fast as the motors can. Returns how far off it still is.
static func turn(part: Part, yaw: float, pitch: float, delta: float, strength := 1.0) -> float:
	var step: float = TURN[part.type] * delta * strength
	pitch = clampf(pitch, LOWEST[part.type], HIGHEST[part.type])
	part.live["yaw"] = wrapf(rotate_toward(_yaw(part), yaw, step), -PI, PI)
	part.live["pitch"] = move_toward(_pitch(part), pitch, step)
	return maxf(absf(angle_difference(part.live.yaw, yaw)) * cos(pitch), absf(part.live.pitch - pitch))


## Call before anything turns in a physics step.
static func begin_step(part: Part) -> void:
	part.live["yaw_before"] = _yaw(part)
	part.live["pitch_before"] = _pitch(part)


# --- Looks ----------------------------------------------------------------------------

## The mesh of the piece that stands still.
static func base(type: String) -> Mesh:
	return Looks.mesh("devices", BASE.get(type, type))


## Puts the turning pieces on a part that has a node.
static func dress(part: Part) -> void:
	if part.node == null or part.node.has_node("yaw"):
		return
	var pieces: Array = PARTS[part.type]
	var yaw := _node("yaw", pieces[0], part.node)
	var gun := _node("gun", pieces[1], yaw)
	if pieces[2]:
		_node("barrels", pieces[2], gun)
	_node("radar", pieces[3], yaw).position = RADAR_AT[part.type]
	pose(part)


static func _node(name: String, model: String, under: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = name
	node.mesh = Looks.mesh("devices", model)
	under.add_child(node)
	return node


## Moves the pieces to where they are now.
static func pose(part: Part) -> void:
	if part.node == null:
		return
	var yaw: Node3D = part.node.get_node_or_null("yaw")
	if yaw == null:
		return
	yaw.transform = frame(part.type) * Transform3D(Basis(Vector3.UP, _yaw(part)), Vector3.ZERO)
	yaw.get_node("gun").basis = Basis(Vector3.RIGHT, _pitch(part))
	yaw.get_node("radar").basis = Basis(Vector3.UP, part.live.get("radar", 0.0))
	if part.type == "pdc":
		yaw.get_node("gun/barrels").basis = Basis(Vector3.BACK, part.live.get("spin", 0.0))


## Everything there is to see, at rest: [name of the mesh, place in the part] each.
static func pieces(type: String) -> Array:
	var at := frame(type)
	var gun := at * Transform3D(Basis(Vector3.RIGHT, REST), Vector3.ZERO)
	var out := [[BASE.get(type, type), Transform3D()], [PARTS[type][0], at], [PARTS[type][1], gun]]
	if type == "pdc":
		out.append(["pdc_barrels", gun])
	out.append(["pdc_radar", at * Transform3D(Basis(), RADAR_AT[type])])
	return out
