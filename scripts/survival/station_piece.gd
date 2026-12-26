class_name StationPiece
extends RefCounted
## One piece of a station that can be moved, bought and sold as a whole: a landing pad with its legs, a
## shop with its sign, a crate. Station.PLACES says what each looks like and where the first ones stand.
## To add a kind: a line in KINDS, and where one of it stands in FIRST.

## floor: it stands on its own legs, with its floor at the height of all others, and `foot` is how much of the
## ground plan it takes: x, z, width, depth. All others stand on whatever is below them.
## price: in $, or nothing for what can't be bought. keep: a station never goes without one of it.
const KINDS := {
	"walkway": {"name": "Walkway", "price": 150, "floor": true, "foot": Rect2(0, -3, 6, 3)},
	"bridge": {"name": "Wide walkway", "price": 200, "floor": true, "foot": Rect2(0, -6, 5, 6)},
	"step": {"name": "Shop step", "price": 80, "floor": true, "foot": Rect2(0, -7, 4, 7)},
	"ramp": {"name": "Ramp to the ground", "price": 300, "floor": true, "foot": Rect2(0, 0, 4, 11)},
	"pad": {"name": "Landing pad", "price": 2500, "floor": true, "foot": Rect2(0, -33, 30, 33), "keep": true},
	"deck": {"name": "Launch deck", "price": 1800, "floor": true, "foot": Rect2(0, -34, 18, 34)},
	"shop": {"name": "Shop", "price": 2200, "floor": true, "foot": Rect2(0, -8.2, 16, 8.2)},
	"store": {"name": "Cargo room", "price": 2000, "floor": true, "foot": Rect2(0, -7.9, 16, 7.9)},
	"office": {"name": "Office", "price": 1500, "lift": 0.15},
	"hangar": {"name": "Hangar", "floor": true, "foot": Rect2(-10.5, -31, 51, 34), "keep": true},
	"silo": {"name": "Ore silo", "price": 900, "floor": true, "foot": Rect2(-2.5, -2.5, 5, 5)},
	"terminal": {"name": "Trade terminal", "price": 800, "keep": true},
	"refinery": {"name": "Refinery", "price": 4000, "works": true, "keep": true},
	"crafter": {"name": "Crafting table", "price": 3500, "works": true, "keep": true},
	"desk": {"name": "Hangar desk", "keep": true},
	"planner": {"name": "Station desk", "keep": true},
	"hose": {"name": "Tether post", "keep": true},
	"crate_teal": {"name": "Teal container", "price": 200},
	"crate_red": {"name": "Red container", "price": 200},
	"crate_grey": {"name": "Grey container", "price": 200},
	"mast": {"name": "Floodlight", "price": 250},
	"drum": {"name": "Drum", "price": 40},
	"antenna": {"name": "Antenna", "price": 150},
	"dish": {"name": "Dish", "price": 200},
	"vent": {"name": "Roof vent", "price": 80},
}
const BACK := 0.5 # what you get for a piece, as a share of its price
## The pieces a station begins with: the kind, and which of Station.PLACES belong to it. The first of
## those is where the piece itself is. What is bought looks like the first one of its kind here.
const FIRST := [
	["pad", ["landing_pad 0", "leg 0", "leg 1", "leg 2", "leg 3", "leg 4", "leg 5"]],
	["walkway", ["walkway_6m 1", "leg 10"]], ["walkway", ["walkway_6m 0"]], ["walkway", ["walkway_6m 2"]], ["walkway", ["walkway_6m 3", "leg 11"]],
	["walkway", ["walkway_6m 4"]], ["walkway", ["walkway_6m 5", "leg 12"]], ["walkway", ["walkway_6m 6"]], ["walkway", ["walkway_6m 7", "leg 13"]],
	["walkway", ["walkway_6m 8"]], ["walkway", ["walkway_6m 9", "leg 14"]], ["walkway", ["walkway_6m 10"]], ["walkway", ["walkway_6m 11", "leg 15"]],
	["bridge", ["bridge 0"]], ["step", ["trade_step 0"]],
	["shop", ["container_shop 0", "sign_trade 0", "holo_door_small 0", "holo_door_small 1", "holo_door_small 2", "leg 24", "leg 25"]],
	["store", ["container_store 0"]], ["office", ["container_office 0"]],
	["vent", ["roof_vent 0"]], ["vent", ["roof_vent 1"]], ["antenna", ["antenna 0"]], ["dish", ["dish 0"]],
	["silo", ["ore_silo 0"]], ["silo", ["ore_silo 1"]],
	["hangar", ["bunker_end_door 0", "bunker_middle_15m 0", "bunker_middle_15m 1", "bunker_end_gate 0", "roof_plant 0", "exhaust_stack 0", "exhaust_stack 1", "sign_hangar 0", "sign_hangar 1",
		"holo_door_front 0", "holo_door_front 1", "holo_door_gate 0", "holo_door_small 3", "build_platform 0", "platform_stairs 0", "platform_stairs 1",
		"leg 16", "leg 17", "leg 18", "leg 19", "leg 20", "leg 21", "leg 22", "leg 23"]],
	["desk", ["control_desk 0"]], ["terminal", ["trade_terminal 0"]], ["terminal", ["trade_terminal 1"]], ["hose", ["hose_post 0"]],
	["mast", ["light_mast 0"]], ["mast", ["light_mast 1"]],
	["deck", ["launch_deck 0", "leg 6", "leg 7", "leg 8", "leg 9"]], ["ramp", ["ramp 0"]], ["ramp", ["ramp 1"]],
	["crate_teal", ["crate_teal 0"]], ["crate_teal", ["crate_teal 1"]], ["crate_red", ["crate_red 0"]], ["crate_red", ["crate_red 1"]], ["crate_red", ["crate_red 2"]],
	["crate_grey", ["crate_grey 0"]], ["crate_grey", ["crate_grey 1"]], ["drum", ["drum 0"]], ["drum", ["drum 1"]], ["drum", ["drum 2"]],
]
const PLANNER := Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3(28.6, 0, -8.6)) # where the station desk stands at home
## What the F key works on, from the piece: [place, what for]
const SPOTS := {"terminal": [Vector3(0, 1.44, 0.3), "trade"], "desk": [Vector3(0, 1.5, 0), "hangar"], "hose": [Vector3(0, 1.2, 0), "tether"], "planner": [Vector3(0, 1.5, 0), "planner"]}

static var _shapes := {} # kind -> boxes around its solids, from the piece

var kind := ""
var at := Transform3D() # in the space of the station
var bits: Array = [] # [name in Station.PLACES, place from the piece] each
var key := "" # of a container, see Station.containers
var boxes: Array[AABB] = [] # what is in the way of other pieces, in the space of the station. Not the legs
var box := AABB() # around all of them
var parts: Array[Part] = []
var nodes: Array[Node3D] = []
var areas: Array[AABB] = []


func _init(what: String, place: Transform3D, of: Array = []) -> void:
	kind = what
	at = place
	bits = of if of else looks(what)


func info(what: String) -> Variant:
	return KINDS[kind].get(what)


static func is_floor(what: String) -> bool:
	return KINDS[what].has("floor")


static func price(what: String) -> int:
	return KINDS[what].get("price", 0)


## The bits of a piece in FIRST.
static func bits_of(names: Array) -> Array:
	var from := first_place(names[0]).affine_inverse()
	return names.map(func(n: String) -> Array: return [n.get_slice(" ", 0), from * first_place(n)])


static func first_place(entry: String) -> Transform3D:
	return Station.spot(Station.PLACES[entry.get_slice(" ", 0)][int(entry.get_slice(" ", 1))])


static func first_of(what: String) -> Array:
	for f: Array in FIRST:
		if f[0] == what:
			return f[1]
	return []


## Where the first piece of a kind stands in a station that nobody changed.
static func home(what: String) -> Transform3D:
	var names := first_of(what)
	return first_place(names[0]) if names else Transform3D()


## What a new piece of a kind is made of.
static func looks(what: String) -> Array:
	if what == "planner":
		return [["control_desk", Transform3D()]]
	if KINDS[what].has("works"):
		return [[what, Transform3D()]]
	return bits_of(first_of(what))


static func is_leg(name: String) -> bool:
	return name == "leg" or name.begins_with("post")


static func shape(what: String) -> Array:
	if not _shapes.has(what):
		Station._load()
		var out: Array[AABB] = []
		for bit: Array in looks(what):
			if is_leg(bit[0]):
				continue
			for s: Array in Station._solids.get(bit[0], []):
				for b in _layers(s[2]):
					out.append(bit[1] * Transform3D(Basis(), s[0]) * b)
		if out.is_empty(): # nothing to bump into, but it takes its room
			for bit: Array in looks(what):
				out.append(bit[1] * Station.piece(bit[0]).get_aabb())
		_shapes[what] = out
	return _shapes[what]


## Boxes around a solid: one for a box, and one for each metre of height of a slanted wall.
static func _layers(solid: Convex) -> Array[AABB]:
	var all := solid.bounds
	var out: Array[AABB] = []
	if solid.is_box:
		return [all]
	var count := ceili(all.size.y)
	for i in count:
		var slab: Convex = solid.clip(Plane(Vector3.UP, all.position.y + all.size.y * (i + 1) / count))
		if slab:
			slab = slab.clip(Plane(Vector3.DOWN, -(all.position.y + all.size.y * i / count)))
		if slab:
			out.append(slab.bounds)
	return out


static func boxes_at(what: String, place: Transform3D) -> Array[AABB]:
	var out: Array[AABB] = []
	for b: AABB in shape(what):
		out.append(place * b)
	return out


static func around(all: Array[AABB]) -> AABB:
	var out := all[0]
	for b in all:
		out = out.merge(b)
	return out


## What a kind takes of the ground plan at a place: x and z, as a Rect2.
static func plan_at(what: String, place: Transform3D) -> Rect2:
	var b: AABB
	if is_floor(what):
		var f: Rect2 = KINDS[what].foot
		b = place * AABB(Vector3(f.position.x, 0, f.position.y), Vector3(f.size.x, 0.1, f.size.y))
	else:
		b = around(boxes_at(what, place))
	return Rect2(b.position.x, b.position.z, b.size.x, b.size.z)


func plan() -> Rect2:
	return plan_at(kind, at)


func measure() -> void:
	boxes = boxes_at(kind, at)
	box = around(boxes)


## The turn around the vertical, in degrees.
func turned() -> float:
	return rad_to_deg(atan2(-at.basis.x.z, at.basis.x.x))


static func place(x: float, y: float, z: float, degrees: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(degrees)), Vector3(x, y, z))


func to_data() -> Array:
	return [kind, snappedf(at.origin.x, 0.001), snappedf(at.origin.y, 0.001), snappedf(at.origin.z, 0.001), snappedf(turned(), 0.1), key]
