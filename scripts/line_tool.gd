class_name LineTool
extends Node3D
## The wire tool and the pipe tool in the astronaut's hand. Press at a port, then at
## another one, and the line finds its way through the beams between them. Either end may
## also be a spot on a line that is already there, or a loose end. A press on anything else
## makes it go by there, and a second press at the same place leaves the end loose there.
## See Plumber for the same thing in the shipyard.

signal message(text: String)
signal laid(at: Vector3, on: Ship)

const REACH := 4.0
const CATCH := 0.09 # how far beside a port still counts as on it, for each metre of distance
const SLOW := 0.1 # metres the aim has to move for the line to be worked out again

var kind := "cable"
var ship: Ship # the one the line is on
var start: Array = [] # an end, see Lines, or empty

var marks := Connections.new()

var _legs: Array = [] # corners, one list for each press
var _next: Array[Vector3] = []
var _end: Array = []
var _spot := Vector3.INF # what is aimed at, in ship space
var _under := {} # a line that is already there
var _section := {} # the stretch of it that a right click takes away
var _clicked := Vector3.INF # where the last press went by
var _router: Router
var _last_to: Array = []
var _held := true # so that a press that began before counts for nothing
var _ball := MeshInstance3D.new()
var _preview := MeshInstance3D.new()
var _shown := []


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	_ball.mesh = sphere
	var paint := StandardMaterial3D.new()
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.no_depth_test = true
	_ball.material_override = paint
	for node: MeshInstance3D in [_ball, _preview]:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	add_child(marks)
	visible = false


func step(flight: Flight, eye: Vector3, dir: Vector3, trigger: bool) -> void:
	if not start.is_empty() and not (is_instance_valid(ship) and ship.end_free(start)):
		cancel()
	_aim(flight, eye, dir)
	if trigger and not _held:
		_press()
	_held = trigger
	if is_instance_valid(ship):
		global_transform = ship.get_global_transform_interpolated()
	_draw(eye)
	marks.show_for(flight, kind, ship if not start.is_empty() else null, eye, get_physics_process_delta_time())


func _aim(flight: Flight, eye: Vector3, dir: Vector3) -> void:
	_end = []
	_under = {}
	_spot = Vector3.INF
	var hit := flight.first_hit(eye, dir, REACH)
	var best := INF
	for s: Ship in [ship] if not start.is_empty() else flight.ships():
		if s.has_type("rock") or s.world_center().distance_to(eye) > s.radius() + REACH:
			continue
		var from := s.to_local(eye)
		var way := s.global_basis.inverse() * dir
		for l in s.lines:
			if l.kind != kind or _starts_on(l):
				continue
			for end in Lines.loose_ends(l):
				var to: Vector3 = (end[3] as Vector3) - from
				var far := to.dot(way)
				if far < 0.1 or far > REACH:
					continue
				var off := (to - way * far).length() / far
				if off < minf(best, CATCH) and _in_view(flight, eye, s.to_global(end[3])):
					best = off
					_end = end
					ship = s
		for part in s.parts:
			if not kind in Parts.TAKES.get(part.type, []) or (not start.is_empty() and part == start[0] and start[1] >= 0) or part.center().distance_to(from) > REACH + 1.5:
				continue
			for i in Parts.PORTS[part.type].size():
				var to: Vector3 = (Lines.port(part, i)[0] as Vector3) - from
				var far := to.dot(way)
				if far < 0.1 or far > REACH:
					continue
				var off := (to - way * far).length() / far
				if Parts.takes(part.type, i, kind) and off < minf(best, CATCH) and s.port_free(part, i) and _in_view(flight, eye, s.to_global(from + to)):
					best = off
					_end = [part, i]
					ship = s
	if _end.is_empty():
		_find_line(flight, eye, dir, hit.get("t", REACH))
	if not _end.is_empty():
		_spot = Lines.place(_end)[0]
	elif not hit.is_empty() and hit.ship == ship:
		_spot = ship.to_local(eye + dir * ((hit.t as float) - Lines.RADIUS[kind] * 1.4))
	if start.is_empty() or _spot == Vector3.INF:
		_next = []
		_last_to = []
		return
	var to: Array = Lines.place(_end) if not _end.is_empty() else [_spot, Vector3.ZERO]
	if not _last_to.is_empty() and to[1] == _last_to[1] and to[0].distance_to(_last_to[0]) < (SLOW if _end.is_empty() else 0.001):
		return
	_last_to = to
	if _router == null:
		_router = Router.new(ship)
	var before := _corners()
	var from: Array = [before[-1], Vector3.ZERO] if not before.is_empty() else Lines.place(start)
	_next = _router.leg(kind, from, to, [start, _end].filter(func(e: Array) -> bool: return not e.is_empty() and e[1] >= 0).map(func(e: Array) -> Part: return e[0]), before)


func _starts_on(line: Dictionary) -> bool:
	return not start.is_empty() and start[1] < 0 and is_same(start[2], line)


static func _in_view(flight: Flight, eye: Vector3, port: Vector3) -> bool:
	var far := eye.distance_to(port)
	return flight.first_hit(eye, (port - eye) / far, far - 0.12).is_empty()


## A line of this kind under the crosshair. A new one can branch off from it, and a right
## click takes it away.
func _find_line(flight: Flight, eye: Vector3, dir: Vector3, far: float) -> void:
	for s: Ship in flight.ships() if start.is_empty() else [ship]:
		if s.lines.is_empty() or s.world_center().distance_to(eye) > s.radius() + REACH:
			continue
		var found := s.lines_across(eye, dir, far + 0.1, 0.03).filter(func(c: Array) -> bool: return c[0].kind == kind and not _starts_on(c[0]))
		if not found.is_empty():
			ship = s
			_under = found[0][0]
			_end = Lines.branch(_under, s.to_local(eye), s.to_local(eye + dir * (far + 0.1)))
			if start.is_empty():
				var part := s.section(_under, _end[3])
				_section = {"kind": kind, "a": null, "i": Lines.LOOSE, "b": null, "k": Lines.LOOSE, "path": Lines.stretch(_under, part[0], part[1])}
			return


func _corners() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for l: Array in _legs:
		out.append_array(l)
	return out


func _press() -> void:
	if start.is_empty():
		if _end.is_empty():
			message.emit("Start at a %s that is already there, or at a port: a hard point, %s" % [kind, "a flight computer, a seat, a reactor, a button's small hard point or a hinge" if kind == "cable" else "a seat, a fuel tank or a storage crate"])
		else:
			start = _end
			_end = []
		return
	var corners := _corners()
	if _again():
		_end = Lines.loose_at(corners.pop_back())
		_next = []
	if _end.is_empty():
		if not _next.is_empty():
			_legs.append(_next)
			_next = []
			_last_to = []
			_clicked = _spot
		return
	ship.add_line(Lines.between(kind, start, _end, corners + _next))
	ship.refresh() # now it counts
	laid.emit(ship.to_global(_spot), ship)
	cancel()


## Whether a press would be at the same place as the one before, which ends the line there.
func _again() -> bool:
	return _end.is_empty() and not _legs.is_empty() and _spot.distance_to(_clicked) < 0.12


## Takes back the last press, or the section of a line under the crosshair.
func back() -> void:
	if not _legs.is_empty():
		_legs.pop_back()
		_last_to = []
		_clicked = Vector3.INF
	elif not start.is_empty():
		cancel()
	elif not _under.is_empty() and is_instance_valid(ship):
		ship.cut_section(_under, _end[3])
		ship.refresh()
		_under = {}
		_end = []


func cancel() -> void:
	start = []
	_legs.clear()
	_next = []
	_end = []
	_under = {}
	_last_to = []
	_clicked = Vector3.INF
	_router = null


func put_away() -> void:
	cancel()
	marks.put_away()
	visible = false
	_held = true


## What to do next, for the line of text under the crosshair.
func hint() -> String:
	if start.is_empty() and not _under.is_empty():
		return "Click   Branch off here      Right click   Remove this section"
	if start.is_empty():
		return "Click   Start here" if not _end.is_empty() else ""
	if _again():
		return "Click again   Leave the end here, to connect later"
	return "Click   Connect to this %s" % kind if not _under.is_empty() else "Click   Connect" if not _end.is_empty() else "Click a port or another %s to connect, or anything else to go by there" % kind


func _draw(eye: Vector3) -> void:
	visible = true
	_preview.visible = is_instance_valid(ship)
	_ball.visible = _spot != Vector3.INF and _preview.visible
	if _ball.visible:
		var far := ship.to_global(_spot).distance_to(eye)
		_ball.position = _spot
		_ball.scale = Vector3.ONE * maxf(Lines.RADIUS[kind] * 1.3, far * 0.008)
		(_ball.material_override as StandardMaterial3D).albedo_color = Color(Welder.YELLOW if _end.is_empty() else Welder.GREEN, 0.6)
	var line := {}
	if not start.is_empty():
		var corners := _corners()
		if not _end.is_empty():
			line = Lines.between(kind, start, _end, corners + _next)
		elif not (corners + _next).is_empty():
			line = {"kind": kind, "a": start[0], "i": start[1], "path": [Lines.place(start)[0]] + corners + _next}
	elif not _under.is_empty():
		line = _section
	var now: Array = [line.get("path"), start.is_empty()]
	if now == _shown:
		return
	_shown = now.duplicate(true)
	_preview.mesh = null if line.is_empty() else Lines.mesh([line] as Array[Dictionary], 1.15)
	_preview.material_override = Parts.overlay(Plumber.TINT[kind])
