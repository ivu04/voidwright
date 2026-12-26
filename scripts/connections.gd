class_name Connections
extends Node3D
## What there is to connect to while the wire tool or the pipe tool is in hand, seen through
## everything: orange balls at the ports of things that are not connected yet, green ones at
## the other free ports, yellow ones at loose ends, and a glow on the lines themselves.

const ORANGE := Color(1.0, 0.35, 0.05)
const GREEN := Color(0.33, 0.88, 0.54)
const YELLOW := Color(1.0, 0.85, 0.29)
const NEAR := 12.0 # metres from the outside of a ship at which it still shows
const FAR := 25.0 # and from the eye to a port. What is not connected shows from anywhere on the ship.
const EVERY := 0.25 # seconds between two looks at the ships
const MOST := 400

var missing := {} # name -> how many of them are not connected yet

var _kind := ""
var _wait := 0.0
var _spots: Array = [] # [ship, place, colour]
var _balls := MultiMeshInstance3D.new()
var _glows := {} # ship -> the glow on its lines

static var _paints := {}


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var paint := _paint(Color(1, 1, 1, 0.8), 2)
	paint.vertex_color_use_as_albedo = true
	sphere.material = paint
	_balls.multimesh = MultiMesh.new()
	_balls.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_balls.multimesh.use_colors = true
	_balls.multimesh.mesh = sphere
	_balls.multimesh.instance_count = MOST
	_balls.multimesh.visible_instance_count = 0
	_balls.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_balls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_balls)


static func _paint(color: Color, order: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	m.render_priority = order
	m.albedo_color = color
	return m


## The free places on a ship for one kind of line: [[place, colour, part, port]], where a
## loose end has the line in place of the part, and -1.
static func free_places(ship: Ship, kind: String) -> Array:
	var used := {}
	var out := []
	for l in ship.lines:
		if l.kind == kind:
			for end in Lines.loose_ends(l):
				out.append([end[3], YELLOW, l, -1])
		for end: Array in [[l.a, l.i], [l.b, l.k]]:
			if end[1] >= 0:
				used[end[0]] = used.get(end[0], 0) | 1 << (end[1] as int)
	var apart := lacking(ship, kind)
	for part in ship.parts:
		if not kind in Parts.TAKES.get(part.type, []):
			continue
		for i in Parts.PORTS[part.type].size():
			if Parts.takes(part.type, i, kind) and not used.get(part, 0) & 1 << i:
				out.append([Lines.port(part, i)[0], ORANGE if apart.has(part) else GREEN, part, i])
	return out


## The parts with ports that still need a cable or a pipe to work: part -> name of what needs it.
static func lacking(ship: Ship, kind: String) -> Dictionary:
	var out := {}
	if not ship.wired:
		return out
	var under := {} # device -> the hard points that hold it
	for l in ship.latches:
		if Parts.MOUNT_FACE.has(l.a.type):
			under.get_or_add(l.b, {})[l.a] = true
	var nets: Dictionary = ship._nets.get(kind, {})
	var controls := {} # nets of cable with a button, and with something for one to work
	var worked := {}
	for part in ship.parts:
		if part.type == "button" and part.setup.does == "":
			controls[nets.get(part, 0)] = true
		elif part.type in ["barrel", "ram"] or (ShipLight.is_light(part.type) and nets.has(part)):
			worked[nets.get(part, 0)] = true
	for part in ship.parts:
		var lacks := false
		if kind == "pipe":
			lacks = (part.type in Parts.ENGINES and ship.tanks_for(part).is_empty()) or (part.type in Parts.DIGGERS + ["access"] and ship.crates_for(part).is_empty())
		elif part.type in ["seat", "reactor"] or part.type in Parts.GUNS or part.type in Pdc.TYPES or part.type == "targeter" or (part.type in Parts.ENGINES and not part.type in Parts.PIPE_ONLY):
			lacks = not ship.linked(part)
		elif part.type in ["barrel", "ram"]:
			lacks = not ship.linked(part) and not controls.has(nets.get(part, 0))
		elif part.type == "screen" or (part.type == "button" and Commands.is_command(part.setup.does)):
			lacks = not ship.linked(part)
		elif part.type == "button" and part.setup.does == "":
			lacks = not ship.linked(part) and not worked.has(nets.get(part, 0))
		if not lacks:
			continue
		if Parts.TAKES.has(part.type):
			out[part] = Parts.DEFS[part.type].name
		for point: Part in under.get(part, {}):
			if kind in Parts.TAKES.get(point.type, []):
				out[point] = Parts.DEFS[part.type].name
	return out


## Call in every frame that the tool is in hand. `only` is the ship a line is being laid on.
func show_for(flight: Flight, kind: String, only: Ship, eye: Vector3, delta: float) -> void:
	visible = true
	_wait -= delta
	if _wait <= 0.0 or kind != _kind:
		_wait = EVERY
		_kind = kind
		_look(flight, only, eye)
	var n := 0
	var beat := 1.0 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
	for s: Array in _spots:
		if not is_instance_valid(s[0]):
			continue
		var at: Vector3 = (s[0] as Ship).get_global_transform_interpolated() * (s[1] as Vector3)
		var size := clampf(at.distance_to(eye) * 0.006, 0.012, 0.09) * (1.5 * beat if s[2] == ORANGE else 1.4 if s[2] == YELLOW else 1.0)
		_balls.multimesh.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
		n += 1
	_balls.multimesh.visible_instance_count = n
	for ship: Variant in _glows:
		if is_instance_valid(ship):
			_glows[ship].global_transform = ship.get_global_transform_interpolated()


func _look(flight: Flight, only: Ship, eye: Vector3) -> void:
	_spots.clear()
	missing.clear()
	var seen := {}
	for ship: Ship in [only] if is_instance_valid(only) else flight.ships():
		if ship.has_type("rock") or ship.world_center().distance_to(eye) > ship.radius() + NEAR:
			continue
		seen[ship] = true
		var from := ship.to_local(eye)
		for p in free_places(ship, _kind):
			if p[1] == ORANGE or from.distance_to(p[0]) < FAR:
				_spots.append([ship, p[0], p[1]])
		var things := {}
		var names := lacking(ship, _kind)
		for part: Part in names: # an engine on several hard points is one engine
			var key: Variant = part
			for l in ship.latches:
				if l.a == part and Parts.MOUNTS.has(l.b.type):
					key = l.b
			if not things.has(key):
				things[key] = true
				missing[names[part]] = missing.get(names[part], 0) + 1
		_glow(ship)
	if _spots.size() > MOST:
		_spots.sort_custom(func(a: Array, b: Array) -> bool:
			return (a[0].to_global(a[1]) as Vector3).distance_squared_to(eye) < (b[0].to_global(b[1]) as Vector3).distance_squared_to(eye))
		_spots.resize(MOST)
	for n in _spots.size():
		_balls.multimesh.set_instance_color(n, _spots[n][2])
	for ship: Variant in _glows.keys():
		if not is_instance_valid(ship) or not seen.has(ship):
			_glows[ship].queue_free()
			_glows.erase(ship)


## Draws what the ship draws of its lines once more, on top of everything.
func _glow(ship: Ship) -> void:
	var mesh: Mesh = ship._tubes.mesh if ship._tubes else null
	if not _glows.has(ship):
		_glows[ship] = MeshInstance3D.new()
		_glows[ship].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_glows[ship])
	var node: MeshInstance3D = _glows[ship]
	node.mesh = mesh
	if _paints.is_empty():
		for kind: String in Lines.RADIUS:
			_paints[kind] = _paint(Color(Plumber.TINT[kind], 0.3), 1)
		_paints[""] = _paint(Color(0, 0, 0, 0), 0)
	for i in mesh.get_surface_count() if mesh else 0:
		# A surface of tubes, and then one with their collars.
		node.set_surface_override_material(i, _paints[_kind if mesh.surface_get_material(i) == Looks.paint(Lines.LOOK[_kind]) else ""])


func put_away() -> void:
	visible = false
	_wait = 0.0
	missing.clear()


## What the colours mean, for the line of text under the crosshair.
func legend() -> String:
	if not visible or _spots.is_empty():
		return ""
	var out: Array[String] = []
	if not missing.is_empty():
		var names: Array = missing.keys().map(func(n: String) -> String: return n if missing[n] == 1 else "%s ×%d" % [n, missing[n]])
		out.append("Orange   no %s yet: %s" % [_kind, ", ".join(names)])
	if _spots.any(func(s: Array) -> bool: return s[2] == YELLOW):
		out.append("Yellow   loose end")
	out.append("Green   free connection")
	return "      ".join(out)
