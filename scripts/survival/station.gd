class_name Station
extends Fixed
## The mining outpost: separate pieces with one floor height, see PLACES and StationPiece. The one at home can be
## changed at its station desk, see PlannerScreen.
## The hangar is open at the front and at the back, so ships can fly straight through.
## No two surfaces that are seen may lie at the same height, or they flicker: tests/surface_tests.gd.
## The models are in models/outpost.glb and what you bump into is in survival/collision.json.
## Its own space has x along the front, y up and z out of the front, in metres.

signal changed_pieces

## Where everything stands before anything is moved, see StationPiece. As in the Blender source: x, y to the back, z up, then its turn
## around the vertical and its tilt, in degrees.
const PLACES := {
	"landing_pad": [[0, 0, 0]], "hose_post": [[28.4, 21.6, 0]], "light_mast": [[1.15, 32.05, 0, 45], [1.15, 1.05, 0, 135]],
	"walkway_6m": [[30, 0, 0], [36, 0, 0], [42, 0, 0], [48, 0, 0], [54, 0, 0], [60, 0, 0], [66, 0, 0], [72, 0, 0], [78, 0, 0], [84, 0, 0], [90, 0, 0], [96, 0, 0]],
	"bridge": [[30, 14, 0]], "trade_step": [[41, 3, 0]],
	"container_shop": [[35, 10, 0]], "container_store": [[35, 18.2, 0]], "container_office": [[36.2, 11.6, 3.85]],
	"sign_trade": [[41.3, 11.6, 5.75]], "roof_vent": [[44, 17.2, 7.55], [46.7, 17.2, 7.55]], "antenna": [[38, 17.6, 7.55]], "dish": [[40.6, 17, 7.55]],
	"ore_silo": [[37, 31.5, 0], [45, 31.5, 0]],
	"bunker_end_door": [[61.5, 6, 0]], "bunker_middle_15m": [[61.5, 6, 0], [76.5, 6, 0]], "bunker_end_gate": [[91.5, 6, 0]],
	"roof_plant": [[76.5, 21, 21.1]], "exhaust_stack": [[65, 28, 20.9], [88, 28, 20.9]], "sign_hangar": [[76.5, 3.6, 17.2], [76.5, 36.4, 17.2, 180]],
	"holo_door_front": [[76.5, 7.4, 0], [76.5, 32.6, 0, 180]], "holo_door_gate": [[99.95, 20.5, 0, 270, 13.1]],
	"holo_door_small": [[43.2, 10.26, -0.05], [35.26, 15.3, -0.05, 90], [50.54, 15.3, -0.05, 90], [53.6, 15.3, -0.09, 90]], # sunk, so that only the line of light sticks out of the doorsill
	"control_desk": [[60, 11.6, 0]], "build_platform": [[76.5, 20, 0]], "platform_stairs": [[88.5, 20, 0], [64.5, 20, 0, 180]],
	"launch_deck": [[102, 0, 0]], "ramp": [[20, 0, 0], [109, 0, 0]],
	"trade_terminal": [[43, 22.2, 0.06], [45.2, 22.2, 0.06]],
	"crate_teal": [[56.4, 9.0, 0], [2.2, 30.6, 0]], "crate_red": [[58, 8.9, 0], [3.8, 30.4, 0], [2.4, 28.9, 0]], "crate_grey": [[57.2, 10.5, 0], [57.2, 9.0, 1.25]],
	"drum": [[94, 9, 0], [95.05, 9, 0], [94.5, 10, 0]],
	"leg": [[4, 4, 0], [4, 29, 0], [15, 4, 0], [15, 29, 0], [26, 4, 0], [26, 29, 0], [106, 4, 0], [106, 29, 0], [116, 4, 0], [116, 29, 0],
		[36, 1.5, 0], [48, 1.5, 0], [60, 1.5, 0], [72, 1.5, 0], [84, 1.5, 0], [96, 1.5, 0],
		[57, 9, 0], [57, 29, 0], [69, 9, 0], [69, 29, 0], [84, 9, 0], [84, 29, 0], [97, 9, 0], [97, 29, 0], [38, 14, 0], [48, 14, 0]],
}
## What the F key works on before anything is moved: [place, what for]
const SPOTS := [[Vector3(43, 1.5, -21.9), "trade"], [Vector3(45.2, 1.5, -21.9), "trade"], [Vector3(60, 1.5, -11.6), "hangar"], [Vector3(28.4, 1.2, -21.6), "tether"]]
const HANGAR := AABB(Vector3(57, -1, -35), Vector3(43, 19, 30)) # the room inside
const CONTAINERS := ["crate_teal", "crate_red", "crate_grey"] # the pieces that hold things, see hold()
const FEET := -5.5 # height of the ground under the legs
const RAMP := Vector3(0, -5.2, 11) # from the top of a ramp to its end
const SILO_FEET := 2.19 # from the middle of an ore silo to its legs, on both sides
const PAD := Vector3(15, 0, -16.5) # the middle of the landing pad, before anything is moved
const FARTHEST := 105.0 # metres from the middle to the middle of a piece
const LOWEST := -0.9 # how high the ground may be under a floor
const FITS := 0.16 # how deep two pieces with a floor may be in each other: rails and frames stick out
const FITS_IN := 0.09 # and all others
## Materials that are light, or nearly plain: colour, metallic, roughness, glow
const PLAIN := {
	"o_red": [Color(1.0, 0.06, 0.03), 0.0, 0.5, 4.0], "o_cyan": [Color(0.2, 0.75, 1.0), 0.0, 0.5, 2.5],
	"o_fire": [Color(1.0, 0.16, 0.015), 0.0, 0.5, 0.35],
	"o_lamp": [Color(1.0, 0.9, 0.74), 0.0, 0.5, 5.0], "o_window": [Color(1.0, 0.72, 0.4), 0.0, 0.3, 1.1],
	"o_green": [Color(0.2, 1.0, 0.45), 0.0, 0.5, 2.0], "o_chrome": [Color(0.5, 0.5, 0.5), 1.0, 0.22, 0.0],
	"o_screen": [Color(0.01, 0.016, 0.02), 0.0, 0.18, 0.0],
}

static var _meshes := {} # name -> Mesh
static var _paints := {}
static var _solids := {} # name -> [place, size, Convex] each

var printer: Printer
var containers := {} # "crate_red 0" -> Inventory: what lies in the cargo containers, saved with the game
var works: Works
var spots := [] # what the F key works on here, see _changed()
var pieces: Array[StationPiece] = [] # all that can be moved, with the modules of the works
var yours := false # it has a desk where you can change it
var edited := false
var _into: StationPiece # what install() puts up now belongs to it
var _to_hangar := Transform3D()
var _areas: Array[AABB] = [] # around each piece


var ground: BigRock # the asteroid it stands on, or null for one that is not in the world


func _init(on: BigRock = null, mine := false) -> void:
	super()
	ground = on
	yours = mine
	_load()
	center_of_mass = Vector3(60, 6, -17)
	printer = Printer.new()
	add_child(printer)
	works = Works.new()
	add_child(works)
	build(first())


## The pieces of a station that nobody changed.
func first() -> Array[StationPiece]:
	var out: Array[StationPiece] = []
	for f: Array in StationPiece.FIRST:
		var one := StationPiece.new(f[0], StationPiece.first_place(f[1][0]), StationPiece.bits_of(f[1]))
		if f[0] in CONTAINERS:
			one.key = f[1][0]
		out.append(one)
	if yours:
		out.append(StationPiece.new("planner", StationPiece.PLANNER))
	return out


## Puts these pieces up instead of all that stands here. The modules of the works are not among them.
func build(list: Array[StationPiece]) -> void:
	for old in pieces.duplicate():
		if not old.info("works"):
			_take_down(old)
			pieces.erase(old)
	containers.clear()
	for one in list:
		put(one)
	_changed()


# --- Its pieces --------------------------------------------------------------------------------

## Adds a piece.
func put(one: StationPiece) -> void:
	pieces.append(one)
	if one.kind in CONTAINERS:
		if one.key.is_empty() or containers.has(one.key):
			var n := 0
			while containers.has("%s %d" % [one.kind, n]):
				n += 1
			one.key = "%s %d" % [one.kind, n]
		containers[one.key] = Inventory.new(Inventory.CHEST, Inventory.DEEP)
	_put_up(one)


func remove(one: StationPiece) -> void:
	_take_down(one)
	pieces.erase(one)
	containers.erase(one.key)
	_changed()


## Moves pieces, all in the same way: a turn and a shift in the space of the station.
func move(these: Array[StationPiece], by: Transform3D) -> void:
	for one in these:
		if not one.info("works"):
			_take_down(one)
	for one in these:
		one.at = (by * one.at).orthonormalized()
		if one.info("works"):
			works.move(one, one.at)
		else:
			_put_up(one)
	_changed()


## A piece and all that stands on it or in it.
func group(one: StationPiece) -> Array[StationPiece]:
	var out: Array[StationPiece] = [one]
	var plan := one.plan()
	for other in pieces:
		if other == one or StationPiece.is_floor(other.kind) or not plan.has_point(Vector2(other.at.origin.x, other.at.origin.z)):
			continue
		if StationPiece.is_floor(one.kind) or other.at.origin.y > one.at.origin.y + 0.5:
			out.append(other)
	return out


func count_of(kind: String) -> int:
	return pieces.filter(func(p: StationPiece) -> bool: return p.kind == kind).size()


func first_piece(kind: String) -> StationPiece:
	for one in pieces:
		if one.kind == kind:
			return one
	return null


## The piece that something in the station belongs to, or null.
func piece_of(part: Part) -> StationPiece:
	for one in pieces:
		if part in one.parts:
			return one
	return null


## How far the first piece of a kind is from where it was at the beginning.
func shift(kind: String) -> Transform3D:
	var one := first_piece(kind)
	return one.at * StationPiece.home(kind).affine_inverse() if one else Transform3D()


## A place in the world, in the space that HANGAR and Printer use.
func to_hangar(at: Vector3) -> Vector3:
	return _to_hangar * to_local(at)


func in_hangar(at: Vector3) -> bool:
	return HANGAR.has_point(to_hangar(at))


## The height of what something at a place in the plan would stand on, but nothing above `cut`. NAN for thin air.
func top_at(x: float, z: float, cut: float, but: Array[StationPiece] = []) -> float:
	var best := NAN
	for one in pieces:
		if one in but or not _over(one.box, x, z):
			continue
		for b in one.boxes:
			if b.end.y <= cut and _over(b, x, z) and not b.end.y <= best:
				best = b.end.y
	return best


static func _over(b: AABB, x: float, z: float) -> bool:
	return x >= b.position.x and x <= b.end.x and z >= b.position.z and z <= b.end.z


## Why a piece can't stand somewhere, or "". `but` are pieces that will be gone from where they are.
func trouble(kind: String, at: Transform3D, but: Array[StationPiece] = []) -> String:
	var boxes := StationPiece.boxes_at(kind, at)
	var whole := StationPiece.around(boxes)
	if Vector2(whole.get_center().x - center_of_mass.x, whole.get_center().z - center_of_mass.z).length() > FARTHEST:
		return "That is too far from the station"
	if StationPiece.is_floor(kind) and ground:
		var plan := StationPiece.plan_at(kind, at)
		var zero := SurvivalWorld.stands(ground)
		for i in 4:
			for k in 4:
				var p := plan.position + plan.size * Vector2(i, k) / 3.0
				if kind != "ramp" and ground.ground_below(zero.x + p.x, zero.z + p.y) - ground.plateau + FEET > LOWEST:
					return "The ground is in the way"
	for one in pieces:
		if one in but or not whole.intersects(one.box):
			continue
		var most := FITS if StationPiece.is_floor(kind) and StationPiece.is_floor(one.kind) else FITS_IN
		for a in one.boxes:
			if not whole.intersects(a):
				continue
			for b in boxes:
				if b.intersects(a):
					var both := b.intersection(a).size
					if minf(both.x, minf(both.y, both.z)) > most:
						return "%s is in the way" % StationPiece.KINDS[one.kind].name
	return ""


func _put_up(one: StationPiece) -> void:
	one.measure()
	_into = one
	for bit: Array in one.bits:
		var name: String = bit[0]
		var at: Transform3D = one.at * bit[1]
		match name:
			"leg":
				at.basis = Basis()
				var deeper := drop(at.origin, 1.6)
				if deeper > 0.0:
					install(post(deeper, 1.5, -1.0), at)
				at.origin.y -= deeper
			"ore_silo":
				for corner: Vector3 in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
					var foot := at * (corner * SILO_FEET)
					var deeper := drop(foot, 0.2)
					if deeper > 0.0:
						install(post(deeper + 0.5, 0.4, FEET), Transform3D(Basis(), foot))
			"ramp":
				for more in 4: # as many behind each other as it takes to get down
					var end := at * (RAMP + Vector3(2, 0, 0))
					if drop(end, 0.0) <= FEET - end.y + 0.3:
						break
					install(name, at)
					at.origin += at.basis * RAMP
		install(name, at, containers.get(one.key))
	_light(one)
	_into = null


func _take_down(one: StationPiece) -> void:
	for node in one.nodes:
		node.get_parent().remove_child(node)
		node.queue_free()
	var gone := {}
	for part in one.parts:
		gone[part] = true
		_unfile(part)
		remove_shape_owner(part.shape_owner)
	parts.assign(parts.filter(func(p: Part) -> bool: return not gone.has(p)))
	one.parts.clear()
	one.nodes.clear()
	one.areas.clear()


## Brings everything up to date that depends on where the pieces are.
func _changed() -> void:
	_areas.clear()
	_radius = 78.0
	for one in pieces:
		_areas.append_array(one.areas)
		for i in 8:
			_radius = maxf(_radius, one.box.get_endpoint(i).distance_to(center_of_mass))
	spots.clear()
	for kind: String in ["terminal", "desk", "hose", "works", "planner"]:
		if kind == "works":
			for m in works.modules:
				spots.append([m.at * (Works.KINDS[m.kind].spot as Vector3), m.kind])
			continue
		for one in pieces:
			if one.kind == kind:
				var s: Array = StationPiece.SPOTS[kind]
				spots.append([one.at * (s[0] as Vector3), s[1]])
	printer.transform = shift("hangar")
	_to_hangar = printer.transform.affine_inverse()
	changed_pieces.emit()


## The pieces for the saved game.
func layout() -> Array:
	return pieces.filter(func(p: StationPiece) -> bool: return not p.info("works")).map(func(p: StationPiece) -> Array: return p.to_data())


## Takes over saved pieces, unless something is missing that no station can do without.
func from_layout(data: Variant) -> void:
	if not data is Array:
		return
	var list: Array[StationPiece] = []
	var has := {}
	for d: Variant in data:
		if d is Array and d.size() == 6 and d[0] is String and StationPiece.KINDS.has(d[0]) and not StationPiece.KINDS[d[0]].has("works") and Ship._numbers(d.slice(1, 5), 4):
			var one := StationPiece.new(d[0], StationPiece.place(d[1], d[2], d[3], d[4]))
			one.key = str(d[5])
			list.append(one)
			has[one.kind] = true
	for kind: String in StationPiece.KINDS:
		if StationPiece.KINDS[kind].has("keep") and not StationPiece.KINDS[kind].has("works") and not has.has(kind):
			return
	build(list)
	edited = true


## Puts up one piece, with what you bump into. A cargo container comes with its storage.
func install(name: String, at: Transform3D, store: Inventory = null) -> MeshInstance3D:
	var area := AABB()
	for s: Array in _solids.get(name, []):
		var part := Part.new()
		part.type = "station"
		part.xform = at * Transform3D(Basis(), s[0])
		part.size = s[1]
		part.hp = INF
		part.solids = [s[2]] as Array[Convex]
		part.measure()
		if store:
			hold(part, store)
		parts.append(part)
		if _into:
			_into.parts.append(part)
		_file(part)
		part.shape_owner = create_shape_owner(self)
		shape_owner_set_transform(part.shape_owner, part.xform)
		shape_owner_add_shape(part.shape_owner, (s[2] as Convex).shape())
		var box := part.xform * part.bounds
		area = box if area.size == Vector3.ZERO else area.merge(box)
	if area.size != Vector3.ZERO:
		if _into:
			_into.areas.append(area)
		_areas.append(area)
	return _show(name, at)


## How much lower than FEET the ground is below a place, at the lowest of the corners of something
## that reaches this far to each side.
func drop(at: Vector3, reach: float) -> float:
	if ground == null:
		return 0.0
	var zero := SurvivalWorld.stands(ground)
	var lowest := INF
	for corner: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
		var p := zero + at + Vector3(corner.x, 0, corner.y) * reach
		lowest = minf(lowest, ground.ground_below(p.x, p.z))
	return maxf(ground.plateau - lowest, 0.0)


## A square post, down from `top`, that makes a leg longer. Gives the name of the piece.
static func post(long: float, thick: float, top: float) -> String:
	long = ceilf(long * 4.0) / 4.0
	var name := "post %.2f %.2f %.2f" % [long, thick, top]
	if not _meshes.has(name):
		var size := Vector3(thick, long, thick)
		var beam := BoxMesh.new()
		beam.size = size
		beam.material = paint("o_armor")
		var mesh := ArrayMesh.new()
		var made := SurfaceTool.new()
		made.append_from(beam, 0, Transform3D(Basis(), Vector3(0, top - long / 2.0, 0)))
		made.commit(mesh)
		mesh.surface_set_material(0, beam.material)
		_meshes[name] = mesh
		_solids[name] = [[Vector3(0, top - long / 2.0, 0), size, Convex.from_box(AABB(-size / 2.0, size))]]
	return name


## Makes a part of a cargo container open with the F key. All parts of one have the same storage.
static func hold(part: Part, store: Inventory) -> void:
	part.type = "chest"
	part.store = store
	part.set_meta("title", "Cargo container")


## What is in some containers, for the saved game.
static func contents(of: Dictionary) -> Dictionary:
	var out := {}
	for key: String in of:
		if not of[key].empty():
			out[key] = of[key].to_data()
	return out


static func fill(these: Dictionary, data: Variant) -> void:
	for key: String in these:
		these[key].load_data(data.get(key) if data is Dictionary else null)


## A place in PLACES as the game has it.
static func spot(p: Array) -> Transform3D:
	var turn := Basis(Vector3.UP, deg_to_rad(p[3] if p.size() > 3 else 0)) * Basis(Vector3.RIGHT, deg_to_rad(p[4] if p.size() > 4 else 0.0))
	return Transform3D(turn, Vector3(p[0], p[2], -p[1]))


static func _load() -> void:
	if not _meshes.is_empty():
		return
	for file: String in ["outpost", "works"]:
		var scene: Node = load("res://models/%s.glb" % file).instantiate()
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = node.mesh
			for i in m.get_surface_count():
				m.surface_set_material(i, paint(m.surface_get_material(i).resource_name))
			_meshes[String(node.name)] = m
		scene.free()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://survival/collision.json"))
	for name: String in data:
		var list := []
		for b: Array in data[name].boxes:
			var size := Vector3(b[3], b[4], b[5])
			list.append([Vector3(b[0], b[1], b[2]) + size / 2.0, size, Convex.from_box(AABB(-size / 2.0, size))])
		for h: Array in data[name].hulls:
			var rough := _hull(h, Vector3.ZERO)
			if rough:
				var middle := rough.bounds.get_center()
				list.append([middle, rough.bounds.size, _hull(h, middle)])
		_solids[name] = list


## The solid inside a list of planes, with `middle` moved to the origin.
static func _hull(planes: Array, middle: Vector3) -> Convex:
	var solid := Convex.from_box(AABB(-Vector3.ONE * 60.0, Vector3.ONE * 120.0))
	for p: Array in planes:
		var n := Vector3(p[0], p[1], p[2])
		solid = solid.clip(Plane(n, p[3] - n.dot(middle)))
		if solid == null:
			return null
	return solid


static func piece(name: String) -> Mesh:
	_load()
	return _meshes[name]


static func paint(name: String) -> Material:
	if _paints.has(name):
		return _paints[name]
	var out: Material
	if name.begins_with("o_holo"):
		var glass := ShaderMaterial.new()
		glass.shader = preload("res://survival/holo.gdshader")
		glass.set_shader_parameter("color", Color(1.0, 0.68, 0.25) if name == "o_holo" else Color(1.0, 0.73, 0.35))
		glass.set_shader_parameter("cover", 0.045 if name == "o_holo" else 0.5)
		out = glass
	elif PLAIN.has(name):
		var look: Array = PLAIN[name]
		var plain := StandardMaterial3D.new()
		plain.albedo_color = look[0].linear_to_srgb()
		plain.metallic = look[1]
		plain.roughness = look[2]
		if look[3] > 0.0:
			plain.emission_enabled = true
			plain.emission = look[0].linear_to_srgb()
			plain.emission_energy_multiplier = look[3]
		out = plain
	else:
		var looks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://survival/looks.json"))
		var look: Dictionary = looks[name]
		var worn := ShaderMaterial.new()
		worn.shader = preload("res://survival/worn.gdshader")
		for map: Array in [["wear_map", "wear"], ["marks_map", "marks"], ["dents_map", "dents_n"], ["tread_map", "tread"], ["tread_bend", "tread_n"]]:
			worn.set_shader_parameter(map[0], load("res://survival/textures/%s.png" % map[1]))
		worn.set_shader_parameter("paint", Vector3(look.color[0], look.color[1], look.color[2]))
		worn.set_shader_parameter("bare", 1.0 if look.bare else 0.0)
		for key: String in ["wear", "rough", "grime", "streak", "tread"]:
			worn.set_shader_parameter(key, float(look[key]))
		out = worn
	_paints[name] = out
	return out


func _show(name: String, at: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _meshes[name]
	node.transform = at
	var q := at.basis.get_rotation_quaternion()
	node.set_instance_shader_parameter("turn", Vector4(q.x, q.y, q.z, q.w))
	node.set_instance_shader_parameter("place", at.origin)
	if name.begins_with("holo"):
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	if _into:
		_into.nodes.append(node)
	return node


## The lights of a piece. Places are those in a station that nobody changed.
func _light(one: StationPiece) -> void:
	var moved := one.at * StationPiece.home(one.kind).affine_inverse()
	match one.kind:
		"hangar":
			for x: float in [60.0, 68.5, 76.5, 84.5, 93.0]:
				for y: float in [14.0, 25.0]:
					_lamp(moved * Vector3(x, 15.5 if x > 66.0 and x < 88.0 else 12.0, -y), 3.2, 24.0, Color(1.0, 0.9, 0.76))
			for x: float in [65.3, 72.7, 80.3, 87.7]:
				_spot_light(moved * Vector3(x, 14.8, -4.4), moved.basis * Vector3(0, -19.8, 4.4), 7.0, 26.0, 43.0, Color(1.0, 0.9, 0.7))
		"shop", "store":
			for x: float in [38.5, 43.0, 47.5]:
				_lamp(moved * Vector3(x, 3.2, -14.0 if one.kind == "shop" else -22.0), 0.9, 7.0, Color(1.0, 0.86, 0.65))
		"mast": # shines on what is in front of it
			_spot_light(one.at * Vector3(0, 8.9, 0.2), one.at.basis * Vector3(0, -8.9, 21.0), 9.0, 45.0, 50.0, Color(1.0, 0.95, 0.86))


func _spot_light(at: Vector3, way: Vector3, energy: float, far: float, wide: float, color: Color) -> void:
	var beam := SpotLight3D.new()
	beam.position = at
	beam.basis = Basis.looking_at(way)
	beam.light_color = color
	beam.light_energy = energy
	beam.spot_range = far
	beam.spot_angle = wide
	add_child(beam)
	_into.nodes.append(beam)


func _lamp(at: Vector3, energy: float, far: float, color: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_energy = energy
	lamp.omni_range = far
	lamp.light_color = color
	lamp.light_specular = 0.4
	add_child(lamp)
	_into.nodes.append(lamp)


func gap_to(point: Vector3) -> float:
	var gap := INF
	for part in near(point):
		gap = minf(gap, part.distance_to(point))
	if gap < CLOSE:
		return gap
	for area in _areas:
		gap = minf(gap, maxf((point - point.clamp(area.position, area.end)).length(), CLOSE))
	return gap


func pick(world_from: Vector3, world_dir: Vector3, _skip := [], _holding := "") -> Dictionary:
	var hit := _ray(world_from, world_dir, RAY_LAYER)
	if hit.is_empty():
		return hit
	var inv := global_transform.affine_inverse()
	var owner_id := shape_find_owner(hit.shape)
	for part in parts:
		if part.shape_owner == owner_id:
			return {"t": world_from.distance_to(hit.position), "point": inv * (hit.position as Vector3), "normal": inv.basis * (hit.normal as Vector3), "part": part}
	return {}


## What somebody could use from here, "" if nothing.
func usable(eye: Vector3, dir: Vector3) -> String:
	var from := to_local(eye)
	var way := global_basis.inverse() * dir
	var best := 0.80
	var out := ""
	for s: Array in spots:
		var to: Vector3 = s[0] - from
		if to.length() < Astronaut.REACH and to.normalized().dot(way) > best:
			best = to.normalized().dot(way)
			out = s[1]
	return out
