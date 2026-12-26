class_name StorageRoom
extends Fixed
## The storage room of an outer station: lockers and cases anyone can open, and a vault that
## takes a keycard. The card for each vault lies in the room of another station.
## The models are in models/storage.glb and what you bump into is in survival/storage.json.
## Its own space has x along the front, y up and z out of the front door, in metres.

signal opened_vault

const PLACE := Vector3(18.3, 0.0, 0.15) # in the space of the station: at the front of the landing pad, its door to the pad
const DOOR := Vector3(10.77, 0.06, -3.9) # of the vault
const SLIDE := 2.25 # metres that it moves to the back
const READER := Vector3(10.8, 1.3, -2.35)
const LEGS := [Vector3(3.2, 0, -3.9), Vector3(12.6, 0, -3.9)]
const LAMPS := {"case": Vector3(0.0, 0.42, 0.42), "box": Vector3(0.3, 0.32, 0.4), "locker": Vector3(0.26, 1.42, 0.325)}
const HINGES := {"case": Vector3(0, 0.55, -0.4), "box": Vector3(0, 0.6, -0.375), "locker": Vector3(-0.41, 0, 0.32)}
const SWINGS := {"case": Vector3(-1.75, 0, 0), "box": Vector3(-1.75, 0, 0), "locker": Vector3(0, -1.9, 0)} # how far each opens
const LIDS := {"case": "case_lid", "box": "box_lid", "locker": "locker_door"}
const SLOTS := {"case": 12, "box": 6, "locker": 6}
## What stands where: [what, place on the floor, turn in degrees]. The last two are in the vault.
const BOXES := [["case", Vector3(3.5, 0.06, -6.75), 0], ["case", Vector3(4.95, 0.06, -6.75), 0], ["case", Vector3(9.0, 0.06, -6.75), 0],
	["locker", Vector3(0.85, 0.06, -2.2), 90], ["locker", Vector3(0.85, 0.06, -3.15), 90],
	["box", Vector3(14.6, 0.11, -2.7), -90], ["box", Vector3(14.6, 0.11, -5.1), -90]]
const IN_VAULT := 5 # the number of the first of them
const DECOR := [["crate_grey", Vector3(4.6, 0.06, -1.3), 8], ["crate_red", Vector3(3.2, 0.06, -1.25), -4], ["crate_teal", Vector3(3.9, 1.31, -1.25), 14], ["drum", Vector3(9.85, 0.06, -1.05), 0], ["drum", Vector3(12.0, 0.06, -1.2), 0]]

## The rooms. "card" opens the vault of this one. Every box has its name and what may be in
## it: [item, fewest, most]. Items that the game does not know are left out.
const KINDS := {
	"npc_1": {"sign": "supply", "card": "card_supply", "paint": "o_teal", "boxes": [
		["Engine spares", [["part_thruster", 2, 3], ["part_cold", 3, 6], ["part_hardpoint", 4, 8]]],
		["Metal stock", [["ore_iron", 100, 180], ["ore_copper", 60, 110], ["ore_nickel", 30, 60]]],
		["Ship fittings", [["part_gyro", 1, 1], ["part_tank", 1, 2], ["part_access", 1, 2], ["part_ram", 1, 2]]],
		["Crew locker", [["whisky", 1, 2], ["ore_silicon", 5, 15]]],
		["Crew locker", [["card_assay", 1, 1], ["meteorite", 1, 1]]],
		["Vault box", [["part_reactor", 1, 2], ["part_core", 1, 1], ["part_drill", 1, 1]]],
		["Vault box", [["mod_jets", 1, 1], ["data_core", 1, 1], ["ore_uranium", 8, 15]]]]},
	"npc_2": {"sign": "assay", "card": "card_assay", "paint": "o_grey", "boxes": [
		["Ore samples", [["ore_titanium", 25, 45], ["ore_nickel", 20, 40], ["ore_salt", 20, 40]]],
		["Ore samples", [["ore_silicon", 30, 60], ["ore_copper", 40, 80], ["ore_ice", 40, 80]]],
		["Found in the belt", [["meteorite", 2, 3], ["ore_titanium", 10, 20]]],
		["Crew locker", [["card_impound", 1, 1], ["whisky", 1, 1]]],
		["Crew locker", [["part_button", 2, 4], ["ore_gold", 1, 3]]],
		["Vault box", [["ore_gold", 15, 25], ["ore_platinum", 6, 12]]],
		["Vault box", [["mod_magnet", 1, 1], ["ore_uranium", 20, 35], ["meteorite", 1, 1]]]]},
	"npc_3": {"sign": "impound", "card": "card_impound", "paint": "o_brick", "boxes": [
		["Seized guns", [["part_cannon", 1, 2], ["part_hardpoint", 2, 4]]],
		["Smuggled goods", [["whisky", 5, 9], ["ore_uranium", 4, 8]]],
		["Seized cargo", [["ore_titanium", 20, 40], ["part_crate", 2, 3], ["part_seat", 1, 1]]],
		["Crew locker", [["card_supply", 1, 1], ["ore_gold", 1, 2]]],
		["Crew locker", [["whisky", 1, 1], ["part_barrel", 2, 4]]],
		["Vault box", [["part_railgun", 1, 1], ["part_laser", 1, 1]]],
		["Vault box", [["mod_laser", 1, 1], ["data_core", 2, 2]]]]},
}

static var _meshes := {} # name -> Mesh
static var _solids := {} # name -> [corner and size, ...]

var id := ""
var kind: Dictionary
var unlocked := false
var containers := {} # what is in the cargo containers by the door, as in Station
var boxes: Array[Part] = [] # in the order of BOXES

var _door := Node3D.new()
var _door_part: Part
var _reader: MeshInstance3D
var _lids: Array[Node3D] = []
var _lamps: Array[MeshInstance3D] = []
var _goods: Array[Node3D] = [] # what is seen of the contents
var _open := -1 # the box that is open now


## `drops`: how much longer than usual each of LEGS has to be.
func _init(for_station: String, drops := [0.0, 0.0]) -> void:
	super()
	id = for_station
	kind = KINDS[id]
	_load()
	var walls := Transform3D()
	_show(self, "room", walls)
	_solid("room", walls)
	for i in LEGS.size():
		var at: Vector3 = LEGS[i]
		if drops[i] > 0.0:
			var longer := MeshInstance3D.new()
			var post := Station.post(drops[i], 1.5, -1.0)
			longer.mesh = Station.piece(post)
			_dress(longer, Transform3D(Basis(), at))
			add_child(longer)
			_outpost_solid(post, longer.transform)
			at.y -= drops[i]
		var leg := MeshInstance3D.new()
		leg.mesh = Station.piece("leg")
		_dress(leg, Transform3D(Basis(), at))
		add_child(leg)
		_outpost_solid("leg", leg.transform)
	for i in DECOR.size():
		var d: Array = DECOR[i]
		var thing := MeshInstance3D.new()
		thing.mesh = Station.piece(d[0])
		_dress(thing, Transform3D(Basis(Vector3.UP, deg_to_rad(d[2])), d[1]))
		add_child(thing)
		var store: Inventory
		if d[0] in Station.CONTAINERS:
			store = Inventory.new(Inventory.CHEST, Inventory.DEEP)
			containers["%s %d" % [d[0], i]] = store
		_outpost_solid(d[0], thing.transform, store)
	_show(self, "sign_" + kind.sign, Transform3D(Basis(), Vector3(7.8, 4.25, -0.05)))
	add_child(_door)
	_door.position = DOOR
	_show(_door, "vault_door", Transform3D(), DOOR)
	_door_part = _solid("vault_door", Transform3D(Basis(), DOOR))[0]
	_reader = _lamp_at(self, READER + Vector3(-0.11, 0.12, 0), Vector3(0, -PI / 2.0, 0), 2.0)
	for i in BOXES.size():
		_box(i)
	center_of_mass = Vector3(7.9, 1.0, -3.9)
	_radius = 13.0
	_light()
	_colour(_reader, false)


static func _load() -> void:
	if not _meshes.is_empty():
		return
	var scene: Node = load("res://models/storage.glb").instantiate()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = node.mesh
		for i in m.get_surface_count():
			m.surface_set_material(i, Station.paint(m.surface_get_material(i).resource_name))
		_meshes[String(node.name)] = m
	scene.free()
	_solids = JSON.parse_string(FileAccess.get_file_as_string("res://survival/storage.json"))


## One of the models. The teal ones wear the colour of this room.
func _show(on: Node3D, name: String, at: Transform3D, offset := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _meshes[name]
	for i in node.mesh.get_surface_count():
		for edge: String in ["", "_edge"]:
			if node.mesh.surface_get_material(i) == Station.paint("o_teal" + edge):
				node.set_surface_override_material(i, Station.paint(kind.paint + edge))
	_dress(node, at, offset)
	on.add_child(node)
	return node


## Puts it in place, with wear that differs from that of its neighbours.
static func _dress(node: MeshInstance3D, at: Transform3D, offset := Vector3.ZERO) -> void:
	node.transform = at
	var q := at.basis.get_rotation_quaternion()
	node.set_instance_shader_parameter("turn", Vector4(q.x, q.y, q.z, q.w))
	node.set_instance_shader_parameter("place", at.origin + offset)


func _solid(name: String, at: Transform3D, type := "station") -> Array[Part]:
	var out: Array[Part] = []
	for b: Array in _solids[name]:
		var size := Vector3(b[3], b[4], b[5])
		out.append(_add_solid(at * Transform3D(Basis(), Vector3(b[0], b[1], b[2]) + size / 2.0), size, Convex.from_box(AABB(-size / 2.0, size)), type))
	return out


func _outpost_solid(name: String, at: Transform3D, store: Inventory = null) -> void:
	for s: Array in Station._solids[name]:
		var part := _add_solid(at * Transform3D(Basis(), s[0]), s[1], s[2], "station")
		if store:
			Station.hold(part, store)


func _add_solid(at: Transform3D, size: Vector3, solid: Convex, type: String) -> Part:
	var part := Part.new()
	part.type = type
	part.xform = at
	part.size = size
	part.hp = INF
	part.solids = [solid] as Array[Convex]
	part.measure()
	parts.append(part)
	_file(part)
	part.shape_owner = create_shape_owner(self)
	shape_owner_set_transform(part.shape_owner, at)
	shape_owner_add_shape(part.shape_owner, solid.shape())
	return part


func _box(i: int) -> void:
	var what: String = BOXES[i][0]
	var at := Transform3D(Basis(Vector3.UP, deg_to_rad(BOXES[i][2])), BOXES[i][1])
	var part := _solid(what, at, "chest")[0] # the F key opens it as it does the storage of a ship
	part.store = Inventory.new(SLOTS[what])
	part.set_meta("title", kind.boxes[i][0])
	boxes.append(part)
	_show(self, what + "_base", at)
	var lid := Node3D.new()
	lid.transform = at * Transform3D(Basis(), HINGES[what])
	add_child(lid)
	_show(lid, LIDS[what], Transform3D(), at.origin)
	_lids.append(lid)
	var goods := Node3D.new()
	goods.transform = at
	goods.visible = false
	add_child(goods)
	_goods.append(goods)
	_lamps.append(_lamp_at(self, at * LAMPS[what], at.basis.get_euler(), 1.0))
	part.store.changed.connect(_look.bind(i))
	_look(i)


func _lamp_at(on: Node3D, at: Vector3, turn: Vector3, size: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _meshes.lamp
	node.transform = Transform3D(Basis.from_euler(turn).scaled(Vector3.ONE * size), at)
	on.add_child(node)
	return node


## Green for open and for a box with something in it.
static func _colour(lamp: MeshInstance3D, good: bool, off := "o_red") -> void:
	lamp.material_override = Station.paint("o_green" if good else off)


## Draws what is in a box, and its lamp.
func _look(i: int) -> void:
	var store := boxes[i].store
	_colour(_lamps[i], not store.empty(), "o_black")
	for old in _goods[i].get_children():
		_goods[i].remove_child(old)
		old.queue_free()
	var full := store.slots.filter(func(s: Dictionary) -> bool: return not s.is_empty())
	var what: String = BOXES[i][0]
	for k in mini(full.size(), 3):
		var at := Vector3((k - (mini(full.size(), 3) - 1) / 2.0) * (0.3 if what == "box" else 0.38), 0.3, 0.0)
		if what == "locker":
			at = Vector3(0.0, [1.2, 1.78, 0.3][k], 0.0)
		var room := AABB()
		var meshes := Items.meshes(full[k].id)
		for m: Mesh in meshes:
			room = m.get_aabb() if room.size == Vector3.ZERO else room.merge(m.get_aabb())
		var size := minf(0.34 / maxf(room.size[room.size.max_axis_index()], 0.01), 1.0)
		for m: Mesh in meshes:
			var node := MeshInstance3D.new()
			node.mesh = m
			node.transform = Transform3D(Basis(Vector3.UP, 0.4).scaled(Vector3.ONE * size), at - Basis(Vector3.UP, 0.4) * room.get_center() * size)
			_goods[i].add_child(node)


func _light() -> void:
	for lamp: Array in [[Vector3(3, 2.9, -3.9), 2.0, 8.5, Color(1.0, 0.88, 0.7)], [Vector3(8, 2.9, -3.9), 2.0, 8.5, Color(1.0, 0.88, 0.7)], [Vector3(13.3, 2.8, -3.9), 1.8, 6.0, Color(0.55, 0.85, 1.0)], [Vector3(7.8, 2.9, 0.9), 0.7, 6.0, Color(1.0, 0.88, 0.7)]]:
		var light := OmniLight3D.new()
		light.position = lamp[0]
		light.light_energy = lamp[1]
		light.omni_range = lamp[2]
		light.light_color = lamp[3]
		light.light_specular = 0.4
		light.distance_fade_enabled = true
		light.distance_fade_begin = 120.0
		light.distance_fade_length = 40.0
		add_child(light)


## Fills the boxes for a new game.
func stock() -> void:
	for i in boxes.size():
		for entry: Array in kind.boxes[i][1]:
			if Items.DEFS.has(entry[0]):
				boxes[i].store.add(entry[0], randi_range(entry[1], entry[2]))


## Shows a box open or closed. `part` is the box, or null for none.
func show_open(part: Part) -> void:
	var now := boxes.find(part)
	if now == _open:
		return
	for i: int in [_open, now]:
		if i < 0:
			continue
		var on := i == now
		if on:
			_goods[i].visible = true
		var what: String = BOXES[i][0]
		var to := Basis(Vector3.UP, deg_to_rad(BOXES[i][2])) * Basis.from_euler(SWINGS[what] if on else Vector3.ZERO)
		var tween := create_tween()
		tween.tween_property(_lids[i], "quaternion", to.get_rotation_quaternion(), 0.45).set_trans(Tween.TRANS_CUBIC)
		if not on:
			tween.tween_callback(_goods[i].hide)
	_open = now


# --- The vault ------------------------------------------------------------------------------

## Whether somebody looks at the closed door or its card reader from close by.
func at_door(eye: Vector3, dir: Vector3) -> bool:
	if unlocked:
		return false
	var from := to_local(eye)
	var way := global_basis.inverse() * dir
	for spot: Vector3 in [READER, DOOR + Vector3(0, 1.4, 0)]:
		var to := spot - from
		if from.x < DOOR.x and to.length() < Astronaut.REACH and to.normalized().dot(way) > 0.8:
			return true
	return false


func unlock(at_once := false) -> void:
	if unlocked:
		return
	unlocked = true
	_colour(_reader, true)
	# Where it was there is nothing to bump into any more. It is in nobody's way where it goes.
	parts.erase(_door_part)
	for cell: Array in _grid.values():
		cell.erase(_door_part)
	shape_owner_set_disabled(_door_part.shape_owner, true)
	var to := DOOR + Vector3(0, 0, -SLIDE)
	if at_once:
		_door.position = to
		return
	opened_vault.emit()
	create_tween().tween_property(_door, "position", to, 2.2).set_trans(Tween.TRANS_SINE)


# --- Saving -----------------------------------------------------------------------------------

func to_data() -> Dictionary:
	return {"unlocked": unlocked, "boxes": boxes.map(func(p: Part) -> Array: return p.store.to_data()), "containers": Station.contents(containers)}


## Takes over what was saved, or stocks the room if there is nothing.
func from_data(data: Variant) -> void:
	if not data is Dictionary or not data.get("boxes") is Array:
		stock()
		return
	for i in mini(boxes.size(), data.boxes.size()):
		boxes[i].store.load_data(data.boxes[i])
	Station.fill(containers, data.get("containers"))
	if data.get("unlocked") is bool and data.unlocked:
		unlock(true)
