class_name Plumber
extends Node3D
## Lays cables and pipes in the shipyard. Press on a port, press along the way for
## corners, press on another port. Either end may be a line that is already there, and a
## second press at the same place leaves the end loose there. With snap on, each stretch finds its own way through
## the beams, see Router. The hull is see-through meanwhile, because ports
## face the inside of the ship.

signal message(text: String)
signal starting # before anything changes
signal finished

const CATCH := 30.0 # pixels around a port that count as on it
const GRID := 0.1
const TINT := {"cable": Color(1.0, 0.6, 0.2, 0.9), "pipe": Color(0.75, 0.85, 1.0, 0.9)}

var kind := "pipe"
var start: Array = [] # an end, see Lines, or empty
var legs: Array = [] # the corners of each stretch so far, one stretch for each press

var _camera: Camera3D
var _marks: SnapMarks
var _end: Array = [] # the port or the line under the cursor
var _next: Array[Vector3] = [] # the stretch that the next press adds
var _router: Router
var _last_aim := [] # what the stretch was worked out for
var _preview := MeshInstance3D.new()
var _under: Dictionary = {} # line under the cursor
var _spot_on := Vector3.ZERO # where on it
var _cursor := Vector2.INF
var _clicked := Vector2.INF # where the last press for a corner was
var _ghosted: Array[MeshInstance3D] = []


func _init(camera: Camera3D, marks: SnapMarks) -> void:
	_camera = camera
	_marks = marks


func _ready() -> void:
	add_child(_preview)


## Every port and loose end this kind of line can go to: [[screen position, colour, end]].
func _ports(ship: Ship) -> Array:
	var out := []
	for p: Array in Connections.free_places(ship, kind):
		if _camera.is_position_behind(p[0]) or _starts_at(p[2]):
			continue
		out.append([_camera.unproject_position(p[0]), p[1], [p[2], p[3]] if p[2] is Part else [p[2].a, Lines.JOINED, p[2], p[0]]])
	return out


## Whether the line begins at this part, or on this other line.
func _starts_at(what: Variant) -> bool:
	return not start.is_empty() and is_same(what, start[0] if start[1] >= 0 else start[2])


## Follows the cursor.
func aim(ship: Ship, screen: Vector2, snap: bool) -> void:
	_see_through(ship)
	var ports := _ports(ship)
	var near := Builder._nearest(ports, screen, CATCH)
	_cursor = screen
	_end = near[2] if not near.is_empty() else []
	_marks.show_marks(ports.map(func(p: Array) -> Array: return [p[0], Parts.FACE, p[1]]), near[0] if not near.is_empty() else Vector2.INF, SnapMarks.GREEN)
	_under = {}
	if _end.is_empty():
		_under = _line_at(ship, screen)
		if not _under.is_empty():
			var from := _camera.project_ray_origin(screen)
			var spot := Lines.branch(_under, from, from + _camera.project_ray_normal(screen) * 200.0)
			_spot_on = spot[3]
			if _under.kind == kind and not _starts_at(_under):
				_end = spot
	if start.is_empty():
		var shown := []
		if not _under.is_empty():
			var part := ship.section(_under, _spot_on)
			shown.append({"kind": _under.kind, "a": null, "i": Lines.LOOSE, "b": null, "k": Lines.LOOSE, "path": Lines.stretch(_under, part[0], part[1])})
		_show(shown, TINT[_under.get("kind", kind)], 1.25)
		return
	var corners := _corners()
	var last: Vector3 = corners[-1] if not corners.is_empty() else Lines.place(start)[0]
	var to: Array = Lines.place(_end) if not _end.is_empty() else [_spot(ship, screen, last, snap), Vector3.ZERO]
	var wanted := [to, snap, legs.size(), kind]
	if wanted != _last_aim:
		_last_aim = wanted
		_next = _stretch(ship, corners, to, snap)
	var draft: Dictionary
	if not _end.is_empty():
		draft = Lines.between(kind, start, _end, corners + _next)
	else:
		draft = {"kind": kind, "a": start[0], "i": start[1], "path": [Lines.place(start)[0]] + corners + _next}
	_show([draft], TINT[kind], 1.1)


func _corners() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for l: Array in legs:
		out.append_array(l)
	return out


## The corners from where the line is to a [place, direction].
func _stretch(ship: Ship, corners: Array[Vector3], to: Array, snap: bool) -> Array[Vector3]:
	if not snap:
		var straight: Array[Vector3] = []
		if _end.is_empty():
			straight.append(to[0])
		return straight
	if _router == null:
		_router = Router.new(ship)
	var from: Array = [corners[-1], Vector3.ZERO] if not corners.is_empty() else Lines.place(start)
	return _router.leg(kind, from, to, [start, _end].filter(func(e: Array) -> bool: return not e.is_empty() and e[1] >= 0).map(func(e: Array) -> Part: return e[0]), corners)


## Where in the ship a line would go: on the surface behind the near wall, or level with the last corner.
func _spot(ship: Ship, screen: Vector2, last: Vector3, snap: bool) -> Vector3:
	var from := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	var hit := ship.pick(from, dir, Parts.HULL)
	var at: Vector3
	if hit.is_empty():
		var facing := -_camera.global_basis.z
		var level: Variant = Plane(facing, facing.dot(last)).intersects_ray(from, dir)
		at = level if level != null else last
	else:
		at = hit.point + hit.normal * (Lines.RADIUS[kind] * 1.4)
	return at.snappedf(GRID / 2.0) if snap else at


func _line_at(ship: Ship, screen: Vector2) -> Dictionary:
	var best := {}
	var nearest := 14.0
	for l in ship.lines:
		for n in l.path.size() - 1:
			if _camera.is_position_behind(l.path[n]) or _camera.is_position_behind(l.path[n + 1]):
				continue
			var d := Geometry2D.get_closest_point_to_segment(screen, _camera.unproject_position(l.path[n]), _camera.unproject_position(l.path[n + 1])).distance_to(screen)
			if d < nearest:
				nearest = d
				best = l
	return best


func press(ship: Ship, mirror: bool) -> void:
	if start.is_empty():
		if _end.is_empty():
			message.emit("Start on a %s that is already there, or on a port: a hard point, %s" % [kind, "a flight computer, a seat, a reactor, a button's small hard point or a hinge" if kind == "cable" else "a seat, a fuel tank or a storage crate"])
			return
		start = _end
		_end = []
		return
	var corners := _corners()
	if _end.is_empty() and not legs.is_empty() and _cursor.distance_to(_clicked) < 5.0:
		_end = Lines.loose_at(corners.pop_back())
		_next = []
	if _end.is_empty():
		if not _next.is_empty():
			legs.append(_next)
			_next = []
			_clicked = _cursor
		return
	corners += _next
	starting.emit()
	# The ship is still the same one: only its blueprint was written down.
	ship.add_line(Lines.between(kind, start, _end, corners))
	if mirror:
		_lay_twin(ship, start, _end, corners)
	cancel()
	finished.emit()


## The same line on the other side, if both its ends have a twin there or lie on the centre line.
func _lay_twin(ship: Ship, a: Array, b: Array, corners: Array[Vector3]) -> void:
	var ends := []
	for end: Array in [a, b]:
		if end[1] == Lines.LOOSE:
			ends.append(Lines.loose_at(end[3] * Vector3(-1, 1, 1)))
			continue
		if end[1] < 0:
			var there: Vector3 = end[3] * Vector3(-1, 1, 1)
			var twins := ship.lines.filter(func(l: Dictionary) -> bool: return l.kind == kind and Lines.gap(l, there) < Lines.RADIUS[kind])
			if twins.is_empty():
				return
			ends.append(Lines.branch(twins[0], there, there + Vector3.UP * 0.001))
			continue
		var part: Part = Builder.twin_in(ship, end[0])
		if part == null:
			if absf(end[0].xform.origin.x) > 0.05:
				return
			part = end[0]
		var port: int = end[1] if part.type == "seat" else Lines.nearest_port(part, Lines.port(end[0], end[1])[0] * Vector3(-1, 1, 1))
		if not ship.port_free(part, port):
			return
		ends.append([part, port])
	if ends[0][0] == ends[1][0] and ends[0][1] >= 0 and ends[1][1] >= 0:
		return
	var over: Array[Vector3] = []
	for c in corners:
		over.append(c * Vector3(-1, 1, 1))
	ship.add_line(Lines.between(kind, ends[0], ends[1], over))


## Takes back the last stretch, or the section of a line under the cursor.
func back(ship: Ship) -> void:
	if not legs.is_empty():
		legs.pop_back()
		_clicked = Vector2.INF
	elif not start.is_empty():
		start = []
	elif not _under.is_empty():
		starting.emit()
		ship.cut_section(_under, _spot_on)
		_under = {}
		finished.emit()


func cancel() -> void:
	start = []
	legs.clear()
	_next = []
	_last_aim = []
	_router = null
	_end = []
	_under = {}
	_clicked = Vector2.INF
	_preview.mesh = null


## Leaves the hull solid again.
func put_away() -> void:
	cancel()
	for node in _ghosted:
		if is_instance_valid(node):
			node.transparency = 0.0
	_ghosted.clear()


func _see_through(ship: Ship) -> void:
	for part in ship.parts:
		if part.type in Parts.HULL and part.type != "glass" and part.node and part.node.transparency == 0.0:
			part.node.transparency = 0.82
			_ghosted.append(part.node)


func _show(some: Array, color: Color, fat: float) -> void:
	var list: Array[Dictionary] = []
	list.assign(some)
	if list.is_empty():
		_preview.mesh = null
		return
	_preview.mesh = Lines.mesh(list, fat)
	_preview.material_override = Parts.overlay(color)


## What is wrong with the connections of a ship, for the list of warnings.
static func warnings(ship: Ship) -> Array[String]:
	var out: Array[String] = []
	if not ship.wired or not ship.has_type("core"):
		return out
	var dead := func(types: Array) -> int:
		return ship.parts.filter(func(p: Part) -> bool: return p.type in types and not ship.linked(p)).size()
	if dead.call(["seat"]) > 0:
		out.append("No cable from the seat to the flight computer")
	if dead.call(["reactor"]) > 0:
		out.append("%d reactor(s) without a cable" % dead.call(["reactor"]))
	if dead.call(Parts.ENGINES) > 0:
		out.append("%d engine(s) without a cable" % dead.call(Parts.ENGINES))
	if dead.call(Parts.GUNS) > 0:
		out.append("%d gun(s), drill(s) or grinder(s) without a cable" % dead.call(Parts.GUNS))
	if dead.call(Pdc.TYPES) > 0:
		out.append("%d PDC(s) without a cable" % dead.call(Pdc.TYPES))
	if ship.targeters.is_empty() and ship.parts.any(func(p: Part) -> bool: return p.type in Pdc.TYPES):
		out.append("The PDCs need a targeting computer with a cable")
	var dry := ship.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES and ship.tanks_for(p).is_empty()).size()
	if dry > 0:
		out.append("%d engine(s) without a fuel pipe" % dry)
	if ship.parts.any(func(p: Part) -> bool: return p.type in ["drill", "grinder", "access"] and ship.crates_for(p).is_empty()):
		out.append("A drill, grinder or access port has no pipe to storage")
	return out
