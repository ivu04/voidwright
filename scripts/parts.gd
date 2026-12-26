class_name Parts
extends RefCounted
## Part definitions. Sizes are in metres. Every part points forward along -Z:
## a thruster's exhaust leaves along +Z, so an unrotated one pushes forward.
##
## "structure" parts can be resized on the axes listed in "resize", and can be
## cracked into shards or burned by weapons. "voxel" is the size of the burned detail. "device" parts have a fixed
## size and break as a whole.

const DEFS := {
	"beam": {"name": "Beam", "size": Vector3(0.2, 0.2, 4.0), "resize": [2], "voxel": 0.05, "density": 12.0, "hp": 130.0, "strength": 1400000.0, "color": Color(0.85, 0.5, 0.16)},
	"plate": {"name": "Plate", "size": Vector3(2.0, 0.1, 2.0), "resize": [0, 2, 1], "voxel": 0.05, "density": 8.0, "hp": 55.0, "strength": 700000.0, "color": Color(0.66, 0.7, 0.76)},
	"corner": {"name": "Angled", "size": Vector3(0.2, 1.2, 1.2), "resize": [2, 1], "voxel": 0.05, "density": 12.0, "hp": 130.0, "strength": 1400000.0, "color": Color(0.85, 0.5, 0.16)},
	"angled": {"name": "Old angled", "size": Vector3(0.2, 1.2, 1.4), "resize": [2], "voxel": 0.05, "density": 12.0, "hp": 130.0, "strength": 1400000.0, "color": Color(0.85, 0.5, 0.16)}, # only in ships saved before version 11
	"triangle": {"name": "Triangle", "size": Vector3(2.0, 0.1, 2.0), "resize": [0, 2, 1], "voxel": 0.05, "density": 8.0, "hp": 55.0, "strength": 700000.0, "color": Color(0.66, 0.7, 0.76)},
	"armor": {"name": "Armor", "size": Vector3(2.0, 0.2, 2.0), "resize": [0, 2], "voxel": 0.05, "density": 16.0, "hp": 190.0, "strength": 900000.0, "color": Color(0.25, 0.3, 0.38)},
	"glass": {"name": "Glass", "size": Vector3(1.0, 0.1, 1.0), "resize": [0, 2], "voxel": 0.05, "density": 5.0, "hp": 15.0, "strength": 200000.0, "color": Color(0.6, 0.85, 1.0, 0.07)},
	"grate": {"name": "Walkway", "size": Vector3(2.0, 0.05, 2.0), "resize": [0, 2], "voxel": 0.05, "density": 6.0, "hp": 22.0, "strength": 220000.0, "color": Color(0.5, 0.52, 0.55)}, # open grating to walk on, see through and weak
	"core": {"name": "Core", "size": Vector3(0.8, 0.8, 0.8), "mass": 8.0, "hp": 300.0, "color": Color(0.2, 0.62, 0.75), "gyro": 120.0, "power": 20.0},
	"seat": {"name": "Seat", "size": Vector3(0.7, 1.4, 0.5), "mass": 3.0, "hp": 120.0, "color": Color(0.8, 0.35, 0.15)},
	"reactor": {"name": "Reactor", "size": Vector3(1.0, 1.0, 1.4), "mass": 12.0, "hp": 200.0, "color": Color(0.35, 0.95, 0.6), "power": 100.0, "blast": 2.9},
	"thruster": {"name": "Engine", "size": Vector3(0.7, 0.7, 1.0), "mass": 5.0, "hp": 170.0, "color": Color(0.42, 0.42, 0.46), "thrust": 700.0, "draw": 15.0, "burn": 1.0},
	"heavy": {"name": "Large engine", "size": Vector3(2.2, 2.2, 1.9), "mass": 40.0, "hp": 900.0, "color": Color(0.42, 0.42, 0.46), "thrust": 6600.0, "draw": 90.0, "burn": 8.0}, # stands on up to nine hard points, three by three
	"huge": {"name": "Extra large engine", "size": Vector3(4.0, 4.0, 3.4), "mass": 140.0, "hp": 3400.0, "color": Color(0.42, 0.42, 0.46), "thrust": 20000.0, "draw": 240.0, "burn": 20.0}, # the same, five by five
	"cold": {"name": "Cold gas thruster", "size": Vector3(0.2, 0.2, 0.26), "mass": 0.5, "hp": 45.0, "color": Color(0.42, 0.42, 0.46), "thrust": 360.0, "burn": 0.6}, # weaker than an engine, but it needs nothing but a pipe
	"jet": {"name": "Maneuvering", "size": Vector3(0.44, 0.44, 0.62), "mass": 1.8, "hp": 90.0, "color": Color(0.42, 0.42, 0.46), "thrust": 500.0, "draw": 5.0, "burn": 0.8}, # only in ships from before version 16
	"gyro": {"name": "Gyro", "size": Vector3(0.8, 0.8, 0.8), "mass": 6.0, "hp": 160.0, "color": Color(0.65, 0.45, 0.9), "gyro": 400.0, "draw": 5.0},
	"cannon": {"name": "Autocannon", "size": Vector3(0.4, 0.4, 1.8), "mass": 5.0, "hp": 170.0, "color": Color(0.7, 0.22, 0.2)},
	"railgun": {"name": "Railgun", "size": Vector3(0.4, 0.4, 1.8), "mass": 8.0, "hp": 150.0, "color": Color(0.6, 0.65, 0.7), "draw": 10.0},
	"laser": {"name": "Laser", "size": Vector3(0.48, 0.48, 1.64), "mass": 6.0, "hp": 130.0, "color": Color(0.75, 0.75, 0.72), "draw": 10.0},
	"cannon_swivel": {"name": "Swivel autocannon", "size": Vector3(0.46, 0.46, 2.3), "mass": 8.0, "hp": 180.0, "color": Color(0.7, 0.22, 0.2), "draw": 5.0}, # these turn towards the mouse, see Swivel
	"railgun_swivel": {"name": "Swivel railgun", "size": Vector3(0.46, 0.46, 2.3), "mass": 12.0, "hp": 160.0, "color": Color(0.6, 0.65, 0.7), "draw": 15.0},
	"laser_swivel": {"name": "Swivel laser", "size": Vector3(0.54, 0.54, 2.2), "mass": 9.0, "hp": 140.0, "color": Color(0.75, 0.75, 0.72), "draw": 15.0},
	"drill": {"name": "Mining drill", "size": Vector3(0.46, 0.5, 1.6), "mass": 7.0, "hp": 170.0, "color": Color(0.75, 0.75, 0.72), "draw": 8.0},
	"pdc": {"name": "Autocannon PDC", "size": Vector3(0.8, 0.8, 1.0), "mass": 9.0, "hp": 200.0, "color": Color(0.7, 0.22, 0.2), "draw": 8.0},
	"pdc_rail": {"name": "Railgun PDC", "size": Vector3(0.8, 0.8, 1.0), "mass": 13.0, "hp": 190.0, "color": Color(0.6, 0.65, 0.7), "draw": 16.0},
	"targeter": {"name": "Targeting computer", "size": Vector3(0.8, 0.8, 0.8), "mass": 6.0, "hp": 140.0, "color": Color(0.2, 0.62, 0.75), "draw": 6.0},
	"grinder": {"name": "Grinder", "size": Vector3(0.86, 1.52, 1.9), "mass": 14.0, "hp": 320.0, "color": Color(0.75, 0.75, 0.72), "draw": 12.0}, # takes other pieces apart, see Grinder
	"tank": {"name": "Fuel tank", "size": Vector3(1.0, 0.84, 1.4), "mass": 14.0, "hp": 160.0, "color": Color(0.8, 0.8, 0.78), "fuel": 2000.0, "blast": 2.2},
	"hardpoint": {"name": "Hard point", "size": Vector3(0.72, 0.72, 0.36), "mass": 2.0, "hp": 220.0, "color": Color(0.6, 0.62, 0.64)},
	"nozzle_point": {"name": "Pipe hard point", "size": Vector3(0.2, 0.2, 0.1), "mass": 0.6, "hp": 130.0, "color": Color(0.6, 0.62, 0.64)},
	"dock": {"name": "Connector", "size": Vector3(1.0, 1.0, 0.5), "mass": 12.0, "hp": 420.0, "color": Color(0.75, 0.75, 0.72)}, # see Docks
	"crate": {"name": "Storage", "size": Vector3(1.0, 1.0, 1.0), "mass": 6.0, "hp": 200.0, "color": Color(0.75, 0.72, 0.66), "slots": 24},
	"access": {"name": "Access port", "size": Vector3(0.72, 0.72, 0.22), "mass": 2.0, "hp": 120.0, "color": Color(0.7, 0.7, 0.68)},
	"chest": {"slots": 24, "name": "Old storage", "size": Vector3(0.9, 0.7, 0.7), "mass": 4.0, "hp": 150.0, "color": Color(0.75, 0.72, 0.66)}, # only in ships saved before version 14
	"barrel": {"name": "Barrel hinge", "size": Vector3(0.2, 0.2, 0.295), "mass": 1.5, "hp": 170.0, "color": Color(0.7, 0.7, 0.68), "torque": 400.0, "fastest": 180.0, "most": 180.0}, # torque in Nm, degrees a second, degrees
	"barrel_b": {"name": "Barrel hinge", "size": Vector3(0.2, 0.2, 0.295), "mass": 1.5, "hp": 170.0, "color": Color(0.7, 0.7, 0.68)}, # the turning half, see Hinge
	"ram": {"name": "Ram hinge", "size": Vector3(0.4, 0.4, 0.69), "mass": 8.0, "hp": 340.0, "color": Color(0.7, 0.7, 0.68), "torque": 4000.0, "fastest": 45.0, "most": 90.0},
	"ram_b": {"name": "Ram hinge", "size": Vector3(0.4, 0.4, 0.69), "mass": 7.0, "hp": 340.0, "color": Color(0.7, 0.7, 0.68)},
	"point": {"name": "Small hard point", "size": Vector3(0.2, 0.2, 0.03), "mass": 0.3, "hp": 60.0, "color": Color(0.6, 0.62, 0.64)},
	"button": {"name": "Button", "size": Vector3(0.2, 0.2, 0.075), "mass": 0.3, "hp": 40.0, "color": Color(1.0, 0.35, 0.24)},
	"light_bar": {"name": "Light bar", "size": Vector3(1.2, 0.14, 0.08), "resize": [0], "longest": 6.0, "mass": 0.4, "hp": 40.0, "color": Color(1.0, 0.95, 0.85), "draw": 0.2},
	"light_round": {"name": "Round light", "size": Vector3(0.2, 0.2, 0.12), "mass": 0.2, "hp": 35.0, "color": Color(1.0, 0.95, 0.85), "draw": 0.05},
	"light_square": {"name": "Square light", "size": Vector3(0.2, 0.2, 0.09), "mass": 0.2, "hp": 35.0, "color": Color(1.0, 0.95, 0.85), "draw": 0.05},
	"beacon": {"name": "Beacon", "size": Vector3(0.2, 0.2, 0.22), "mass": 0.3, "hp": 35.0, "color": Color(1.0, 0.2, 0.1), "draw": 0.1},
	"antenna": {"name": "Long antenna", "size": Vector3(0.2, 0.2, 6.0), "mass": 1.5, "hp": 60.0, "color": Color(0.7, 0.7, 0.68)}, # see Radio
	"panel": {"name": "Control panel", "size": Vector3(1.2, 0.4, 0.03), "mass": 0.6, "hp": 90.0, "color": Color(0.33, 0.35, 0.37)}, # see Panels
	"panel_bend": {"name": "Angled panel", "size": Vector3(0.4, 0.2, 0.03), "mass": 0.2, "hp": 60.0, "color": Color(0.33, 0.35, 0.37)},
	"screen": {"name": "Screen", "size": Vector3(0.4, 0.4, 0.05), "mass": 0.5, "hp": 40.0, "color": Color(0.1, 0.1, 0.12)}, # see PanelScreen
	"station": {"name": "Station", "size": Vector3.ONE, "mass": 1000.0, "hp": 1e9, "color": Color(0.4, 0.4, 0.4)}, # what never breaks: the outpost, and rock too deep to dig
	"rock": {"name": "Rock", "size": Vector3.ONE, "resize": [], "voxel": 0.25, "density": 3.0, "hp": 70.0, "color": Color(0.36, 0.31, 0.27)},
}
## What the player can place, in hotkey order.
const PALETTE := ["beam", "corner", "plate", "triangle", "armor", "glass", "grate", "core", "seat", "reactor", "thruster",
	"heavy", "huge", "hardpoint", "cold", "nozzle_point", "gyro", "tank", "crate", "access", "dock", "drill", "grinder", "cannon", "railgun", "laser", "cannon_swivel", "railgun_swivel", "laser_swivel", "pdc", "pdc_rail", "targeter", "barrel", "ram", "point", "button", "panel", "panel_bend", "screen",
	"light_bar", "light_round", "light_square", "beacon", "antenna"]
const ENGINES := ["thruster", "heavy", "huge", "jet", "cold"]
const PIPE_ONLY := ["cold"] # valves that open by radio: they work without a cable
const GUNS := ["cannon", "railgun", "laser", "cannon_swivel", "railgun_swivel", "laser_swivel", "drill", "grinder"] # what the trigger can fire, in the order of the number keys
const DIGGERS := ["drill", "grinder"] # those of them that are not weapons
const HULL := ["plate", "triangle", "armor", "glass", "grate"]
const MIN_LENGTH := 0.4
const MAX_LENGTH := 12.0
const MIN_THICKNESS := 0.1 # plates and triangles can be made thicker
const MAX_THICKNESS := 4.0
const ANGLED_END := 0.2 # length of the straight piece at each end of an angled beam

## Where cables and pipes plug in: [place, direction they come out].
const PORTS := {
	"hardpoint": [[Vector3(-0.135, 0.135, 0.184), Vector3.BACK], [Vector3(0.135, 0.135, 0.184), Vector3.BACK], [Vector3(-0.135, -0.135, 0.184), Vector3.BACK], [Vector3(0.135, -0.135, 0.184), Vector3.BACK]],
	"crate": [[Vector3(0, 0, -0.5), Vector3.FORWARD], [Vector3(0, 0, 0.5), Vector3.BACK], [Vector3(-0.5, 0, 0), Vector3.LEFT], [Vector3(0.5, 0, 0), Vector3.RIGHT], [Vector3(0, 0.5, 0), Vector3.UP], [Vector3(0, -0.5, 0), Vector3.DOWN]],
	"tank": [[Vector3(0, 0, -0.75), Vector3.FORWARD], [Vector3(0, 0, 0.75), Vector3.BACK], [Vector3(-0.5, 0, 0), Vector3.LEFT], [Vector3(0.5, 0, 0), Vector3.RIGHT]],
	"core": [[Vector3(0, -0.32, -0.45), Vector3.FORWARD], [Vector3(0, -0.32, 0.45), Vector3.BACK], [Vector3(-0.45, -0.32, 0), Vector3.LEFT], [Vector3(0.45, -0.32, 0), Vector3.RIGHT]],
	"targeter": [[Vector3(0, -0.32, -0.45), Vector3.FORWARD], [Vector3(0, -0.32, 0.45), Vector3.BACK], [Vector3(-0.45, -0.32, 0), Vector3.LEFT], [Vector3(0.45, -0.32, 0), Vector3.RIGHT]],
	"reactor": [[Vector3(-0.24, -0.36, -0.75), Vector3.FORWARD], [Vector3(0.24, -0.36, -0.75), Vector3.FORWARD], [Vector3(-0.24, -0.36, 0.75), Vector3.BACK], [Vector3(0.24, -0.36, 0.75), Vector3.BACK]],
	"seat": [[Vector3(0, -0.55, 0.25), Vector3.BACK], [Vector3(0.122, -0.55, 0.25), Vector3.BACK]], # orders, and storage
	"nozzle_point": [[Vector3(0.1, 0, 0), Vector3.RIGHT]],
	"point": [[Vector3(0.095, 0, 0.003), Vector3.RIGHT], [Vector3(-0.095, 0, 0.003), Vector3.LEFT], [Vector3(0, -0.095, 0.003), Vector3.DOWN], [Vector3(0, 0.095, 0.003), Vector3.UP]],
	"panel": [[Vector3(-0.595, 0, 0.003), Vector3.LEFT], [Vector3(0.595, 0, 0.003), Vector3.RIGHT], [Vector3(0, -0.195, 0.003), Vector3.DOWN], [Vector3(0, 0.195, 0.003), Vector3.UP]],
	"panel_bend": [[Vector3(-0.195, 0, 0.003), Vector3.LEFT], [Vector3(0.195, 0, 0.003), Vector3.RIGHT]],
	"barrel": [[Vector3(0, -0.105, 0.0325), Vector3.DOWN], [Vector3(-0.1, -0.03, 0.12), Vector3.LEFT], [Vector3(0.1, -0.03, 0.12), Vector3.RIGHT]],
	"ram": [[Vector3(0, -0.205, 0.095), Vector3.DOWN], [Vector3(-0.2, 0, 0.29), Vector3.LEFT], [Vector3(0.2, 0, 0.29), Vector3.RIGHT]],
}
## What each of them takes, see takes(). A hard point passes on both.
const TAKES := {"hardpoint": ["cable", "pipe"], "crate": ["pipe"], "tank": ["pipe"], "core": ["cable"], "targeter": ["cable"], "reactor": ["cable"], "seat": ["cable", "pipe"],
	"point": ["cable"], "panel": ["cable"], "panel_bend": ["cable"], "nozzle_point": ["pipe"], "barrel": ["cable"], "ram": ["cable"]}
## Devices that sit on a hard point: [their side that locks on, how far that is from their middle].
const MOUNTS := {"thruster": [Vector3.FORWARD, 0.5], "heavy": [Vector3.FORWARD, 0.95], "huge": [Vector3.FORWARD, 1.7], "cold": [Vector3.FORWARD, 0.13], "dock": [Vector3.BACK, 0.25], "jet": [Vector3.FORWARD, 0.31], "cannon": [Vector3.BACK, 0.9], "railgun": [Vector3.BACK, 0.9],
	"cannon_swivel": [Vector3.BACK, 1.15], "railgun_swivel": [Vector3.BACK, 1.15], "laser_swivel": [Vector3.BACK, 1.1],
	"pdc": [Vector3.BACK, 0.5], "pdc_rail": [Vector3.BACK, 0.5], "laser": [Vector3.BACK, 0.8], "drill": [Vector3.BACK, 0.8], "grinder": [Vector3.BACK, 0.95], "access": [Vector3.BACK, 0.11], "button": [Vector3.BACK, 0.0375], "screen": [Vector3.BACK, 0.025],
	"light_bar": [Vector3.BACK, 0.04], "light_round": [Vector3.BACK, 0.06], "light_square": [Vector3.BACK, 0.045], "beacon": [Vector3.BACK, 0.11], "antenna": [Vector3.BACK, 3.0]}
const MOUNT_ON := {"button": "point", "cold": "nozzle_point", "screen": "panel",
	"light_bar": "point", "light_round": "point", "light_square": "point", "beacon": "point", "antenna": "point"} # what it locks onto, if that is not a hard point. For panels see also Panels.takes()
const WIDE := {"heavy": 0.85, "huge": 1.6} # devices that stand on several hard points: how far from their middle those may be
const MOUNT_FACE := {"hardpoint": 0.15, "point": 0.015, "nozzle_point": 0.05, "panel": 0.015, "panel_bend": 0.015} # from the middle of a hard point to where a device locks on, along -Z
const KG := 10.0 # kilograms in one unit of mass
const FUEL_KG := 1.0 # a litre of propellant
const ORE_KG := 50.0 # a full slot, see Items
const RIM := 0.0675 # and to the back of its rim, which lies on the hull

enum {CORNER, EDGE, FACE} # kinds of snap points
const SHORT_EDGE := 0.25 # the middle of a shorter edge is too close to its corners to be of use

static var _materials := {}
static var _shaders := {} # type -> Shader
static var _own: Array[WeakRef] = [] # see own_material()
static var _snap_points := {}


static func stat(type: String, key: String) -> float:
	return DEFS[type].get(key, 0.0)


## Whether a cable or a pipe goes into a port. The two of a seat are not alike.
static func takes(type: String, index: int, kind: String) -> bool:
	return kind in TAKES.get(type, []) and (type != "seat" or index == TAKES.seat.find(kind))


## The things on a ship that do something, for the arm screen.
static func is_component(type: String) -> bool:
	return not is_structure(type) and not type in ["hardpoint", "point", "nozzle_point", "station"] and not Panels.TYPES.has(type) and not type in Hinge.HALVES.values()


## What its contents weigh when it is full: propellant, or ore in every slot. In flight
## they weigh nothing yet; only the shipyard's structure test counts them, see LoadTest.
static func payload(type: String) -> float:
	return (stat(type, "fuel") * FUEL_KG + stat(type, "slots") * ORE_KG) / KG


static func is_structure(type: String) -> bool:
	return DEFS[type].has("voxel")


## Limits a requested size to what this type allows.
static func legal_size(type: String, size: Vector3) -> Vector3:
	var out: Vector3 = DEFS[type].size
	for axis in DEFS[type].get("resize", []):
		out[axis] = clampf(snappedf(size[axis], 0.1), MIN_THICKNESS if axis == 1 else MIN_LENGTH, MAX_THICKNESS if axis == 1 else DEFS[type].get("longest", MAX_LENGTH))
	if type == "angled": # always 45 degrees, so it rises as much as it runs
		out.z = maxf(out.z, ANGLED_END * 2.0 + 0.2)
		out.y = out.z - ANGLED_END * 2.0 + out.x
	if type == "corner":
		for axis in [1, 2]:
			out[axis] = clampf(snappedf(size[axis], 0.1), 0.5, MAX_LENGTH)
	return out


## The same for ships that are put together in code or loaded: their plates and beams come to the
## centimetre, so that slanting faces close without a gap.
static func exact_size(type: String, size: Vector3) -> Vector3:
	var out := legal_size(type, size)
	if type in HULL or type == "beam":
		for axis in DEFS[type].resize:
			if axis != 1:
				out[axis] = clampf(snappedf(size[axis], 0.01), 0.05, MAX_LENGTH)
	return out


## The undamaged material of a part, around its middle.
## - triangle: half a plate, cut corner to corner. The square corner is at -X, +Z.
## - corner: a beam that comes from +Z, slants, and leaves towards -Y. Its height and
##   length are free, and the slant follows: 45 degrees when they are equal.
## - angled: a beam that runs level, climbs 45 degrees towards +Y and runs level again.
static func solids(type: String, size: Vector3) -> Array[Convex]:
	var block := Convex.from_box(AABB(-size / 2.0, size))
	var out: Array[Convex] = []
	match type:
		"triangle":
			out.append(block.clip(Plane(Vector3(size.z, 0, -size.x).normalized(), 0.0)))
		"corner":
			var w := size.x / 2.0
			var turn := Vector3(0, size.y / 2.0 - w, w - size.z / 2.0) # where the two ends would meet
			var points := [Vector3(0, turn.y, size.z / 2.0), Vector3(0, turn.y, size.z / 2.0 - ANGLED_END),
				Vector3(0, ANGLED_END - size.y / 2.0, turn.z), Vector3(0, -size.y / 2.0, turn.z)]
			for i in 3:
				var way: Vector3 = (points[i + 1] - points[i]).normalized()
				var side := Vector3(0, -way.z, way.y)
				var before: Vector3 = way if i == 0 else (way + (points[i] - points[i - 1]).normalized()).normalized()
				var after: Vector3 = way if i == 2 else (way + (points[i + 2] - points[i + 1]).normalized()).normalized()
				var at := side.dot(points[i])
				out.append(block.clip(Plane(side, at + w)).clip(Plane(-side, w - at)).clip(Plane(-before, -before.dot(points[i]))).clip(Plane(after, after.dot(points[i + 1]))))
		"angled":
			var w := size.x / 2.0
			var rise := size.y / 2.0 - w
			var joint := Vector3(0, sin(PI / 8.0), cos(PI / 8.0)) # halfway between level and slope
			var bend := Plane(joint, joint.dot(Vector3(0, rise, rise)))
			var up := Vector3(0, 1, -1).normalized()
			for side: float in [-1.0, 1.0]:
				var level := Convex.from_box(AABB(Vector3(-w, side * rise - w, -size.z / 2.0), Vector3(w * 2.0, w * 2.0, size.z)))
				out.append(level.clip(-bend if side > 0.0 else -Plane(-joint, bend.d)))
			out.append(block.clip(bend).clip(Plane(-joint, bend.d)).clip(Plane(up, w)).clip(Plane(-up, w)))
		"grinder": # the motor, and the wheels under their guards
			out.append(Convex.from_box(AABB(Vector3(-size.x / 2.0, -0.36, 0.3), Vector3(size.x, 0.72, size.z / 2.0 - 0.3))))
			var wheels := block
			for i in 8:
				var way := Vector3(0, cos(i * TAU / 8.0), sin(i * TAU / 8.0))
				wheels = wheels.clip(Plane(way, way.dot(Grinder.AXLE) + size.y / 2.0))
			out.append(wheels)
		_:
			out.append(block)
	return out


## The points of a part that it can be held by and that others snap to:
## [{"at", "kind", "normals", "hidden"}], where normals are those of the faces around it.
## Their order does not change when the part is resized.
static func snap_points(type: String, size: Vector3) -> Array:
	var key := [type, size.snappedf(0.001)]
	if _snap_points.has(key):
		return _snap_points[key]
	if _snap_points.size() > 200:
		_snap_points.clear()
	var found := {}
	var add := func(at: Vector3, kind: int, normal: Vector3, hidden := false) -> void:
		var where := Vector3i((at * 500.0).round())
		if not found.has(where):
			found[where] = {"at": at, "kind": kind, "normals": [], "hidden": hidden}
		found[where].normals.append(normal)
	var all := solids(type, size)
	for solid in all:
		for i in solid.faces.size():
			var face := solid.faces[i]
			var middle := Vector3.ZERO
			for p in face:
				middle += p / face.size()
			var inside := all.any(func(o: Convex) -> bool: # where two pieces of one part meet
				return o != solid and o.distance_to(middle) < 0.002)
			if inside:
				continue
			var normal := solid.planes[i].normal
			add.call(middle, FACE, normal)
			for k in face.size():
				var next := face[(k + 1) % face.size()]
				add.call(face[k], CORNER, normal)
				add.call((face[k] + next) / 2.0, EDGE, normal, face[k].distance_to(next) < SHORT_EDGE)
	_snap_points[key] = found.values()
	return _snap_points[key]


## Where a device goes that is locked onto a hard point, turned by quarter turns.
static func mounted(type: String, point: Transform3D, quarter := 0) -> Transform3D:
	var side: Vector3 = MOUNTS[type][0]
	# The side that locks on has to look along +Z of the hard point.
	var turn := Basis() if side == Vector3.BACK else Basis(Vector3.UP, PI)
	return point * Transform3D(Basis(Vector3.BACK, quarter * PI / 2.0) * turn, Vector3(0, 0, -MOUNT_FACE[MOUNT_ON.get(type, "hardpoint")] - MOUNTS[type][1]))


## Whether a device of this type locks onto that type of hard point.
static func locks_on(type: String, point: String) -> bool:
	return Panels.takes(type, point) or (MOUNTS.has(type) and MOUNT_ON.get(type, "hardpoint") == point)


## Whether a device sits right in the middle of a hard point, facing away from it. A large
## engine sits on every hard point below it.
static func is_mounted(device: Part, point: Part) -> bool:
	if not locks_on(device.type, point.type):
		return false
	if Panels.takes(device.type, point.type):
		return Panels.hold(device, point)
	var here := point.xform.affine_inverse() * device.xform
	var off := here.origin - Vector3(0, 0, -MOUNT_FACE[point.type] - MOUNTS[device.type][1])
	if WIDE.has(device.type):
		return absf(off.z) < 0.03 and maxf(absf(off.x), absf(off.y)) < WIDE[device.type] and (here.basis * (MOUNTS[device.type][0] as Vector3)).z > 0.99
	return off.length() < 0.03 and (here.basis * (MOUNTS[device.type][0] as Vector3)).z > 0.99


## Whether two storage crates lie side by side, face to face.
static func crates_meet(a: Part, b: Part) -> bool:
	if a.type != "crate" or b.type != "crate":
		return false
	var shift := a.xform.basis.inverse() * (b.xform.origin - a.xform.origin)
	var way := shift.abs().max_axis_index()
	for axis in 3:
		if absf(absf(shift[axis]) - (1.0 if axis == way else 0.0)) > 0.03:
			return false
	var turned := (b.xform.basis.inverse() * a.xform.basis.x).abs()
	return turned[turned.max_axis_index()] > 0.99


## Where the twin of a part goes on the other side of the centre line.
static func mirrored(type: String, t: Transform3D) -> Transform3D:
	var m := Basis.from_scale(Vector3(-1, 1, 1))
	var basis := m * t.basis * m
	if type == "triangle":
		basis = basis * Basis(Vector3.BACK, PI) # its two sides differ: turn it over
	return Transform3D(basis, t.origin * Vector3(-1, 1, 1))


## The settings that a new part of this type has, or that `data` from a file gives it.
static func settings(type: String, data: Variant = null) -> Dictionary:
	if Hinge.HALVES.has(type):
		return Hinge.clean(type, data)
	if type == "targeter":
		return Gunnery.clean(data)
	if type == "dock":
		return Docks.clean(data)
	if ShipLight.is_light(type):
		return ShipLight.clean(type, data)
	if type == "screen":
		return PanelScreen.clean(data)
	return PushButton.clean(data) if type in PushButton.TYPES else {}


## All there is to see of a device, for pictures and for placing it.
static func model(type: String) -> Mesh:
	if ShipLight.is_light(type) or type == "antenna":
		return LightModels.whole(type, DEFS[type].size)
	var file := "controls" if Looks.has_mesh("controls", type) else "devices"
	var pieces := [[type, Transform3D()]]
	if type in Pdc.TYPES:
		file = "devices"
		pieces = Pdc.pieces(type)
	elif type in Swivel.TYPES:
		pieces.append([type + "_gun", Swivel.ball(type)])
	elif type == "grinder":
		pieces.append(["grinder_drum", Transform3D(Basis(), Grinder.AXLE)])
	if pieces.size() == 1 and file == "devices":
		return Looks.mesh(file, type)
	if Hinge.HALVES.has(type):
		pieces.append([Hinge.HALVES[type], Hinge.other_side(type, Transform3D())])
		if type == "ram":
			var pose := Hinge.ram_pose(0.0)
			for name: String in pose:
				pieces.append([name, pose[name]])
	elif type == "button":
		pieces.append(["button_cap", Transform3D()])
	var out := ArrayMesh.new()
	for piece: Array in pieces:
		var mesh := Looks.mesh(file, piece[0])
		for i in mesh.get_surface_count():
			var tool := SurfaceTool.new()
			tool.append_from(mesh, i, piece[1])
			tool.commit(out)
			out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(i))
	return out


static func material(color: Color, metallic := 0.35, rough := 0.5, glow := 0.0) -> StandardMaterial3D:
	var key := [color, metallic, rough, glow]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metallic
		m.roughness = rough
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		_materials[key] = m
	return _materials[key]


## Material for beams, plates and rock, see shaders/structure.gdshaderinc.
## `one` sets an asteroid apart from others, see Ore.
static func structure_material(type: String, one := 0) -> ShaderMaterial:
	var key := ["structure", type, one]
	if not _materials.has(key):
		if not _shaders.has(type):
			var shader := Shader.new()
			shader.code = "shader_type spatial;\n%s#define %s\n#include \"res://shaders/structure.gdshaderinc\"\n" % [
				"render_mode depth_prepass_alpha;\n" if type in ["glass", "grate"] else "", type.to_upper()]
			_shaders[type] = shader
		var m := ShaderMaterial.new()
		m.shader = _shaders[type]
		m.set_shader_parameter("grain", Looks.GRAIN)
		m.set_shader_parameter("foil", Looks.FOIL)
		_materials[key] = m
	return _materials[key]


## The same for one ship alone, see RoomLight.
static func own_material(type: String) -> ShaderMaterial:
	var m: ShaderMaterial = structure_material(type).duplicate()
	_own = _own.filter(func(w: WeakRef) -> bool: return w.get_ref() != null)
	_own.append(weakref(m))
	return m


## Moves the cooling clock on. Call once a frame.
static func set_clock(now: float) -> void:
	Part.clock = now
	Weld.paint().set_shader_parameter("clock", now)
	Wreck.set_clock(now)
	for key in _materials:
		if key[0] is String and key[0] == "structure":
			_materials[key].set_shader_parameter("clock", now / Chunk.COOLING)
	for w in _own:
		var m: ShaderMaterial = w.get_ref()
		if m:
			m.set_shader_parameter("clock", now / Chunk.COOLING)


static func overlay(color: Color) -> StandardMaterial3D:
	var key := ["overlay", color]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[key] = m
	return _materials[key]
