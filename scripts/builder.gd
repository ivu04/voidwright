class_name Builder
extends Node3D
## The shipyard: place parts of any size, at any angle, onto the ship.

signal message(text: String)
signal placed
signal removed
signal weld_mode_changed
signal asked_paint # the menu of the paint gun
signal painted
signal hinge_stopped # one was tried out from the arm screen

const UNDO_LIMIT := 60
const MARK_REACH := 16.0 # pixels between the cursor and a marker to snap to it
const GRIP_REACH := 70.0
const TAP := 0.25 # seconds

var ship: Ship
var type := "beam"
var size := Vector3.ONE
var spin := Basis() # rotation of the new part relative to the surface it sits on
var mirror := true
var snap := true
var grip := -1 # which of the part's snap points it is held by; -1 is the middle of its underside
var gripping := false # choosing that point
var active := false
var saved_as := "" # which ship of the library this is, or "" for a new one
var welding := false # the welder is in hand instead of a part
var welder := Welder.new()
var painting := false # the paint gun is in hand
var laying := false # a cable or pipe is in hand
var plumber: Plumber
var selecting := false # the select tool is in hand
var selector: Selector
var quarter := 0 # how a device is turned on a hard point

var _yaw := 2.5 # looking at the bow and the sunny side
var _pitch := -0.25
var _distance := 14.0
var _focus := Vector3.ZERO
var _camera := Camera3D.new()
var _ghost := MeshInstance3D.new()
var _ghost_mirror := MeshInstance3D.new()
var _ghost_ok := _ghost_material(Color(0.3, 1.0, 0.5, 0.45))
var _ghost_bad := _ghost_material(Color(1.0, 0.28, 0.2, 0.45)) # there is no room for it
var _ghost_remove := _ghost_material(Color(1.0, 0.25, 0.2, 0.5))
var _target := {}
var _place := Transform3D()
var _undo: Array = [] # [blueprint, saved_as] pairs
var _marks := SnapMarks.new()
var _hover := -1 # the point under the cursor while choosing
var _grip_time := 0.0
var _grip_from := Vector2.ZERO
var _guides := MeshInstance3D.new() # where parts touch a beam but are not welded to it
var _arc_light := OmniLight3D.new()
var _drag := 0.0
var _pressing := false # the button went down over the ship and not over a menu
var testing := false # looking at the structure test, see set_testing()
var pointed: Part # the beam under the cursor there
var view := LoadView.new()
var result: LoadTest # the last structure test, null while it is running
var strength := {} # the highest load in it: {"load", "case"}
var _test: LoadTest # the one that is running
var _test_ship: Ship
var _retest := false


static func _ghost_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)
	var work_light := DirectionalLight3D.new() # so the side facing you is never black
	work_light.light_energy = 0.9
	work_light.light_specular = 0.3
	work_light.rotation = Vector3(-0.35, 0.4, 0)
	work_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_camera.add_child(work_light)
	add_child(view)
	add_child(_ghost)
	add_child(_ghost_mirror)
	var overlay := CanvasLayer.new()
	overlay.layer = 0 # under the panels
	overlay.add_child(_marks)
	add_child(overlay)
	add_child(welder)
	welder.message.connect(message.emit)
	welder.starting.connect(_remember)
	welder.finished.connect(_welds_changed)
	plumber = Plumber.new(_camera, _marks)
	add_child(plumber)
	plumber.message.connect(message.emit)
	plumber.starting.connect(_remember)
	plumber.finished.connect(func() -> void:
		ship.refresh()
		test_structure()
		placed.emit())
	selector = Selector.new(_camera)
	add_child(selector)
	selector.message.connect(message.emit)
	selector.starting.connect(_remember)
	selector.finished.connect(func(added: bool) -> void:
		_welds_changed()
		(placed if added else removed).emit())
	_guides.visible = false
	add_child(_guides)
	_arc_light.light_color = Color(0.65, 0.8, 1.0)
	_arc_light.omni_range = 5.0
	_arc_light.visible = false
	add_child(_arc_light)
	select("beam")


func open(blueprint: Array) -> void:
	active = true
	visible = true
	_camera.make_current()
	_set_ship(blueprint)


func close() -> void:
	set_selecting(false)
	welder.cancel()
	welder.visible = false
	plumber.put_away()
	_stop_grip()
	set_testing(false)
	_marks.show_marks([])
	active = false
	visible = false
	if ship:
		ship.queue_free()
		ship = null


func _set_ship(blueprint: Array) -> void:
	welder.cancel()
	plumber.cancel()
	if ship:
		ship.queue_free()
	ship = Ship.new()
	ship.freeze = true
	ship.load_blueprint(blueprint)
	add_child(ship)
	selector.forget(ship)
	ship.hinges.stopped.connect(func(_hinge: Hinge) -> void:
		test_structure()
		_draw_guides()
		hinge_stopped.emit())
	test_structure()
	_draw_guides()


func select(new_type: String) -> void:
	set_testing(false)
	set_welding(false)
	set_laying("")
	set_selecting(false)
	painting = false
	_stop_grip()
	grip = -1
	type = new_type
	size = Parts.DEFS[type].size
	_refresh_ghost()


func resize(axis: int, amount: float) -> void:
	var axes: Array = Parts.DEFS[type].get("resize", [])
	if axes.is_empty():
		message.emit("%s has a fixed size" % Parts.DEFS[type].name)
		return
	size[axes[mini(axis, axes.size() - 1)]] += amount
	size = Parts.legal_size(type, size)
	_refresh_ghost()


func rotate_part(axis: Vector3, fine: bool) -> void:
	if not _target.is_empty() and Parts.locks_on(type, _target.part.type):
		quarter = (quarter + 1) % 4 # it can only turn around its own axis there
		return
	spin = (Basis(axis, deg_to_rad(15.0 if fine else 90.0)) * spin).orthonormalized()


func _refresh_ghost() -> void:
	_ghost.mesh = Part.create(type, Transform3D(), size).mesh() if Parts.is_structure(type) else Parts.model(type)
	_ghost_mirror.mesh = _ghost.mesh
	_ghost.material_override = _ghost_ok
	_ghost_mirror.material_override = _ghost_ok


## Hold the key, point at a corner, edge or face of the part in hand and let go: from
## then on it is placed and turned by that point. A short tap goes back to the middle.
func start_grip(screen: Vector2) -> void:
	if welding or laying or painting or selecting or gripping:
		return
	gripping = true
	_hover = -1
	_grip_time = 0.0
	_grip_from = screen
	if not _ghost.visible:
		_place = Transform3D(_place.basis, _focus)
	_ghost_mirror.visible = false


func end_grip(screen: Vector2) -> void:
	if not gripping:
		return
	if _grip_time < TAP and screen.distance_to(_grip_from) < 8.0:
		grip = -1
		message.emit("Held by the middle")
	elif _hover >= 0:
		grip = _hover
		message.emit("Held by %s" % grip_name())
	_stop_grip()


func _stop_grip() -> void:
	gripping = false
	_hover = -1


func grip_name() -> String:
	if grip < 0:
		return "the middle"
	return ["a corner", "an edge", "a face"][Parts.snap_points(type, size)[grip].kind]


## Snap points of a part that face the camera, on the screen: [[position, kind, index]].
func _points_on_screen(of_type: String, of_size: Vector3, at: Transform3D) -> Array:
	var out := []
	var points := Parts.snap_points(of_type, of_size)
	for i in points.size():
		var p: Vector3 = at * points[i].at
		if points[i].hidden or _camera.is_position_behind(p):
			continue
		var to_eye := _camera.global_position - p
		if points[i].normals.any(func(n: Vector3) -> bool: return (at.basis * n).dot(to_eye) > 0.0):
			out.append([_camera.unproject_position(p), points[i].kind, i])
	return out


static func _nearest(marks: Array, screen: Vector2, reach: float) -> Array:
	var best := []
	for m: Array in marks:
		var d := screen.distance_to(m[0])
		if d < reach:
			reach = d
			best = m
	return best


## Where a new part goes when it is put on a surface.
func placement(hit: Dictionary) -> Transform3D:
	return place_on(hit, type, size, spin, snap, grip, quarter)


## The same for any part. The astronaut's holograms are placed with it too.
static func place_on(hit: Dictionary, type: String, size: Vector3, spin: Basis, snap := true, grip := -1, quarter := 0) -> Transform3D:
	var base: Part = hit.part
	if Panels.takes(type, base.type):
		return Panels.place(type, base, base.xform.affine_inverse() * hit.point, quarter)
	if Parts.locks_on(type, base.type):
		return Parts.mounted(type, base.xform, quarter)
	if base.type == "crate" and type == "crate":
		return base.xform * Transform3D(Basis(), (base.xform.basis.inverse() * hit.normal).round())
	var local: Vector3 = base.xform.affine_inverse() * hit.point
	var local_normal: Vector3 = base.xform.basis.inverse() * hit.normal
	if hit.has("mark"):
		local = hit.mark
	elif looks_out(type) and base.type in Structure.BEAMS:
		local = _onto_beam(base, local, local_normal)
	elif snap:
		for a in 3:
			if absf(local_normal[a]) < 0.5:
				local[a] = snappedf(local[a], 0.1)
	if type == "hardpoint" and grip < 0:
		return base.xform * Transform3D(_hard_point_turn(local_normal, spin), local + local_normal * (0.18 if not base.type in Parts.HULL else -Parts.RIM))
	if looks_out(type) and grip < 0:
		return base.xform * Transform3D(_hard_point_turn(local_normal, spin), local + local_normal * size.z / 2.0)
	if grip >= 0:
		var held: Vector3 = Parts.snap_points(type, size)[grip].at
		return base.xform * Transform3D(spin, local - local_normal * 0.01 - spin * held)
	return base.xform * Transform3D(spin, local - local_normal * 0.01 - spin * foot(type, size, spin.inverse() * local_normal))


## The face, edge or corner of a part that points at the surface it is put on. That goes
## exactly where you click, so tilted parts stand on the cursor. `n` points out of the
## surface, in the part's own space.
static func foot(type: String, size: Vector3, n: Vector3) -> Vector3:
	var low := INF
	var area := AABB()
	for solid in Parts.solids(type, size):
		for p in solid.corners():
			var d := n.dot(p)
			if d < low - 0.01:
				low = d
				area = AABB(p, Vector3.ZERO)
			elif d < low + 0.01:
				area = area.expand(p)
	return area.get_center()


## Parts that always stand straight on what they are put on.
static func looks_out(of: String) -> bool:
	return Parts.MOUNT_FACE.has(of) or Hinge.HALVES.has(of)


## A hard point always looks straight out. The keys that turn parts turn it around that.
static func _hard_point_turn(out: Vector3, spin: Basis) -> Basis:
	var up := spin.y if absf(spin.y.dot(out)) < 0.9 else spin.z
	return Basis.looking_at(out, up - out * up.dot(out))


## The middle of a beam's end or side, so that the beam lands between the ports.
static func _onto_beam(beam: Part, at: Vector3, normal: Vector3) -> Vector3:
	if beam.type != "beam":
		return at
	for a in 3:
		if absf(normal[a]) < 0.5 and (a != 2 or absf(normal.z) > 0.5):
			at[a] = 0.0
	return at


func place() -> void:
	if gripping:
		return
	var t := Transform3D(spin, Vector3.ZERO)
	if not ship.parts.is_empty():
		if _target.is_empty():
			return
		t = _place
	var trouble := _no_room(t)
	if trouble:
		message.emit(trouble)
		return
	_remember()
	for at in _spots(t):
		_add(at)
	ship.refresh()
	test_structure()
	_draw_guides()
	placed.emit()


## Where the part in hand goes: one place, or two with the mirror on.
func _spots(at: Transform3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = [at]
	if mirror and absf(at.origin.x) > 0.05:
		out.append(Parts.mirrored(type, at))
	return out


## Why the part in hand can't be placed there, or "": it must not share space with another.
func _no_room(at: Transform3D) -> String:
	var placed_so_far: Array[Part] = [] # none, or what the mirror image is of
	for spot in _spots(at):
		var parts := FieldBuilder.make(type, size, spot)
		for part in parts:
			if placed_so_far.any(func(p: Part) -> bool: return Overlap.share(part, part.xform, p, p.xform)):
				return "No room: it would be inside its mirror image. X turns the mirror off"
			var other := Overlap.first(part, part.xform, ship)
			if other:
				return "No room: %s" % Overlap.names(other)
		placed_so_far.append_array(parts)
	return ""


## Adds the part in hand. It still has to be welded.
func _add(at: Transform3D) -> void:
	ship.add_part(Part.create(type, at, size), false)
	if Hinge.HALVES.has(type):
		ship.add_part(Part.create(Hinge.HALVES[type], Hinge.other_side(type, at)), false)


## Takes a part away, and with one half of a hinge the other.
func _take_out(part: Part) -> void:
	var half := ship.hinges.partner(part)
	if half:
		ship.remove_part(half)
	ship.remove_part(part)


## Whether the part under the cursor has settings, see ArmScreen.
func aimed_at_setup() -> Part:
	if not active or welding or laying or painting or selecting or gripping or _target.is_empty():
		return null
	var part: Part = _target.part
	if Hinge.is_half(part.type):
		var hinge := ship.hinges.of(part)
		return hinge.a if hinge else null
	return part if not part.setup.is_empty() else null


## The arm screen is about to change a part.
func start_setup() -> void:
	_remember()
	pause(true)


## It changed one: the twin on the other side is set the same way.
func setup_changed(part: Part) -> void:
	var other := twin(part) if mirror else null
	if other:
		other.setup = part.setup.duplicate()
		ship._sync(other)


## The part mirrored across the centre line from this one, if there is one.
func twin(part: Part) -> Part:
	return twin_in(ship, part)


static func twin_in(of: Ship, part: Part) -> Part:
	var wanted := Parts.mirrored(part.type, part.xform)
	for p in of.parts:
		if p != part and p.type == part.type and p.size.is_equal_approx(part.size) and p.xform.origin.distance_to(wanted.origin) < 0.02:
			return p
	return null


func remove() -> void:
	if _target.is_empty():
		return
	_remember()
	if mirror:
		var other := twin(_target.part)
		if other:
			_take_out(other)
	if ship.parts.has(_target.part):
		_take_out(_target.part)
	ship.refresh()
	test_structure()
	removed.emit()


## Copies the type, size and angle of the part under the cursor.
func copy_target() -> void:
	if _target.is_empty():
		return
	if type != _target.part.type:
		grip = -1
	type = _target.part.type
	if type in Hinge.HALVES.values(): # you hold both halves by the fixed one
		type = Hinge.HALVES.find_key(type)
	size = _target.part.size
	_refresh_ghost()
	message.emit("Copied %s" % Parts.DEFS[type].name)


func set_welding(on: bool) -> void:
	if on == welding:
		return
	if on:
		set_testing(false)
		set_laying("")
		set_selecting(false)
		painting = false
	welder.cancel()
	welder.visible = on
	_stop_grip()
	welding = on
	_draw_guides()
	weld_mode_changed.emit()


## Takes a part or a tool in hand, by its name in the inventory bars.
func take(id: String) -> void:
	match id:
		"welder": set_welding(true)
		"cable", "pipe": set_laying(id)
		"paint": set_painting(true)
		"select": set_selecting(true)
		_: select(id)


func in_hand() -> String:
	return "select" if selecting else "paint" if painting else "welder" if welding else plumber.kind if laying else type


## Takes a cable or a pipe in hand, or puts it away with "".
func set_laying(kind: String) -> void:
	if kind:
		set_testing(false)
		set_welding(false)
		set_selecting(false)
		painting = false
	if laying == (kind != "") and (kind == "" or plumber.kind == kind):
		return
	_stop_grip()
	plumber.put_away()
	laying = kind != ""
	if laying:
		plumber.kind = kind
	_marks.show_marks([])
	weld_mode_changed.emit()


## Takes the paint gun in hand, or puts it away.
func set_painting(on: bool) -> void:
	if on:
		set_testing(false)
		set_welding(false)
		set_laying("")
		set_selecting(false)
		_stop_grip()
		_marks.show_marks([])
	painting = on


## Takes the select tool in hand, or puts it away, and with it what is selected.
func set_selecting(on: bool) -> void:
	if on == selecting:
		return
	if on:
		set_testing(false)
		set_welding(false)
		set_laying("")
		painting = false
		_stop_grip()
		_target = {}
		_marks.show_marks([])
		_ghost.visible = false
		_ghost_mirror.visible = false
	selecting = on
	selector.forget(ship)
	weld_mode_changed.emit()


## Paints what is under the cursor, and its twin. With `first`, it can be undone up to here.
func paint(first: bool) -> void:
	if _target.is_empty() or not ship.parts.has(_target.part):
		return
	var part: Part = _target.part
	if first and Input.is_key_pressed(KEY_CTRL):
		if Coat.pick_up(part, _target.normal):
			message.emit("Took this %s into the paint gun" % ("colour" if Coat.material < 0 else "material"))
		_pressing = false
		return
	if first:
		if not Coat.works_on(part):
			message.emit(Coat.refusal())
		_remember()
	if Coat.whole_ship and not first:
		return
	var other := twin(part) if mirror and not Coat.whole_ship else null
	var count := Coat.spray(ship, part, _target.normal)
	if other:
		count += Coat.spray(ship, other, _target.normal * Vector3(-1, 1, 1))
	if count > 0:
		painted.emit()


func _welds_changed() -> void:
	ship.refresh()
	test_structure()
	_draw_guides()


## Forgets the first point of a line, or takes away the weld under the ball.
func remove_weld() -> void:
	if welder.first != Welder.NOWHERE:
		welder.cancel()
		return
	if _target.is_empty():
		return
	_remember()
	var at := welder.spot
	var count := ship.unweld(at)
	if mirror:
		count += ship.unweld(at * Vector3(-1, 1, 1))
	if count == 0:
		_undo.pop_back()
		return
	_welds_changed()
	removed.emit()


func weld_all() -> void:
	selector.cancel()
	_remember()
	ship.weld_all()
	_welds_changed()
	message.emit("Every part that touches a beam is welded to it")


## Bright lines where parts touch a beam without being welded to it.
func _draw_guides() -> void:
	_guides.visible = welding
	if not welding or ship == null:
		return
	var lines := PackedVector3Array()
	for seam: Array in ship.open_seams():
		lines.append(seam[0])
		lines.append(seam[1])
	_guides.mesh = null
	if lines.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var paint := _ghost_material(Color(0.3, 0.75, 1.0, 0.95))
	paint.no_depth_test = true
	mesh.surface_set_material(0, paint)
	_guides.mesh = mesh


func _remember() -> void:
	_undo.append([ship.to_blueprint(), saved_as])
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()


func undo() -> void:
	if selector.carried:
		selector.cancel()
	elif not _undo.is_empty():
		var last: Array = _undo.pop_back()
		_set_ship(last[0])
		saved_as = last[1]


func replace_all(blueprint: Array, from := "") -> void:
	_remember()
	_set_ship(blueprint)
	saved_as = from


## While a menu is open, keys and the mouse belong to it.
func pause(on: bool) -> void:
	plumber.cancel()
	welder.cancel()
	selector.cancel()
	_pressing = false
	_stop_grip()
	_marks.show_marks([])
	set_process(not on)
	set_process_unhandled_input(not on)


## Checks the loaded ship against full thrust and hard turns each way, on worker threads.
func test_structure() -> void:
	strength = {}
	result = null
	pointed = null
	if testing:
		repaint()
	if _test:
		_retest = true
		return
	_retest = false
	if ship.parts.size() < 2 or ship.groups().size() > 1:
		return
	_test_ship = ship
	_test = LoadTest.new(ship)


func _finish_test() -> void:
	if _test == null or not _test.done():
		return
	var finished := _test
	_test = null
	if ship == null:
		return
	if _retest or _test_ship != ship:
		test_structure()
		return
	result = finished
	strength = result.worst()
	if testing:
		repaint()


## Shows or leaves the structure test, where only the beams are solid and nothing can be placed.
func set_testing(on: bool) -> void:
	if on == testing:
		return
	if on:
		set_welding(false)
		set_laying("")
		set_selecting(false)
		painting = false
		_stop_grip()
		_target = {}
		_marks.show_marks([])
		_ghost.visible = false
		_ghost_mirror.visible = false
	testing = on
	pointed = null
	if on:
		repaint()
	else:
		view.clear(ship)


func repaint() -> void:
	view.paint(ship, result)


## The beam that the test shows numbers of: the one under the cursor, or else the one
## with the highest load.
func inspected() -> Part:
	if pointed or result == null:
		return pointed
	var best: Part = null
	var highest := -1.0
	for i in result.parts.size():
		if not LoadTest.is_beam(result.parts[i]):
			continue
		var load: float = result.loads(view.case)[i] if view.kind < 0 else result.most(view.case)[i][view.kind]
		if load > highest:
			highest = load
			best = result.parts[i]
	return best


func _exit_tree() -> void:
	if _test:
		_test.wait()


## Problems worth knowing about before launch.
func warnings() -> Array[String]:
	var out: Array[String] = []
	if not ship.has_type("core"):
		out.append("No core: the ship can't be flown")
	if not ship.has_type("seat"):
		out.append("No seat: nobody can fly it")
	if strength.get("load", 0.0) > 1.0:
		out.append("Breaks in the test with full tanks and storage: %s (load %d%%). Press B to see where" % [strength.case, int(strength.load * 100.0)])
	elif result:
		var n := result.count(-1)
		var weak: int = n.beams[LoadTest.BAD] + n.welds[LoadTest.BAD] + n.hull[LoadTest.BAD]
		if weak > 0:
			out.append("Below the 1.5 safety factor in %d place%s, see the structure test (B)" % [weak, "" if weak == 1 else "s"])
	if ship.has_type("core") and not ship.parts.is_empty():
		var stuck: Array[String] = []
		for turn: Array in [["pitch", Vector3.RIGHT], ["yaw", Vector3.UP], ["roll", Vector3.BACK]]:
			if minf(ship.turn_along(turn[1]), ship.turn_along(-turn[1])) < 0.1:
				stuck.append(turn[0])
		if not stuck.is_empty():
			out.append("Hardly turns (%s): mount thrusters farther from the centre" % ", ".join(stuck))
	var unheld := ship.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES and not ship.on_frame(p)).size()
	if unheld > 0:
		out.append("%d engine(s) not held by a beam" % unheld)
	out.append_array(Plumber.warnings(ship))
	out.append_array(ship.hinges.warnings())
	if ship.power_ratio < 0.999:
		out.append("Low power: thrust at %d%%, add a reactor" % int(ship.power_ratio * 100.0))
	var loose := ship.groups().size() - 1
	if loose > 0:
		out.append("%d section(s) not welded to a beam, they will drift away" % loose)
	return out


func _process(delta: float) -> void:
	_finish_test()
	if not active:
		return
	Parts.set_clock(Part.clock + delta) # so fresh welds cool
	var pan := Vector3(
		Input.get_axis("left", "right"), Input.get_axis("down", "up"), Input.get_axis("forward", "back"))
	if not Input.is_key_pressed(KEY_CTRL):
		_focus += Basis(Vector3.UP, _yaw) * pan * delta * _distance * 0.6
	_focus = _focus.limit_length(40.0)
	var look := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	_camera.transform = Transform3D(look, _focus + look.z * _distance)
	_grip_time += delta
	aim(get_viewport().get_mouse_position())
	_arc_light.visible = welding and welder.burning()
	if welding:
		_ghost.visible = false
		_ghost_mirror.visible = false
		welder.step(ship, _target.get("point", Welder.NOWHERE), _pressing and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), delta, maxf(0.03, _distance * 0.006), mirror)
		_pressing = _pressing and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if painting and _pressing:
		_pressing = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		if _pressing:
			paint(false)
	if _arc_light.visible:
		_arc_light.position = welder.spot + (_camera.position - welder.spot).normalized() * 0.2
		_arc_light.light_energy = randf_range(1.0, 3.5)


## Points the tool at whatever is under a screen position.
func aim(screen: Vector2) -> void:
	if testing:
		var hit := {} if get_viewport().gui_get_hovered_control() else ship.pick(_camera.project_ray_origin(screen), _camera.project_ray_normal(screen), Parts.DEFS.keys().filter(func(t: String) -> bool: return not t in Structure.BEAMS))
		pointed = hit.get("part")
		return
	if selecting:
		selector.snap = snap
		selector.aim(screen)
		return
	if gripping:
		_ghost.visible = true
		_ghost.transform = _place
		var own := _points_on_screen(type, size, _place)
		var near := _nearest(own, screen, GRIP_REACH)
		_hover = near[2] if not near.is_empty() else -1
		_marks.show_marks(own, near[0] if not near.is_empty() else Vector2.INF, SnapMarks.YELLOW)
		return
	if laying:
		_target = {}
		_ghost.visible = false
		_ghost_mirror.visible = false
		plumber.aim(ship, screen, snap)
		return
	if painting:
		_target = {} if get_viewport().gui_get_hovered_control() else ship.pick(_camera.project_ray_origin(screen), _camera.project_ray_normal(screen))
		_ghost.visible = false
		_ghost_mirror.visible = false
		return
	var last := _target
	_target = ship.pick(_camera.project_ray_origin(screen), _camera.project_ray_normal(screen), [], type)
	if welding or not snap or (not _target.is_empty() and (Parts.locks_on(type, _target.part.type) or looks_out(type) or type == "crate" and _target.part.type == "crate")):
		_marks.show_marks([])
	else:
		_snap_to_mark(screen, last)
	var show_ghost := not _target.is_empty() or ship.parts.is_empty()
	if not _target.is_empty():
		_place = placement(_target)
	else:
		_place = Transform3D(spin, Vector3.ZERO)
	_ghost.visible = show_ghost
	_ghost.transform = _place
	_ghost_mirror.visible = show_ghost and mirror and absf(_place.origin.x) > 0.05
	_ghost_mirror.transform = Parts.mirrored(type, _place)
	if show_ghost:
		_ghost.material_override = _ghost_bad if not welding and _no_room(_place) else _ghost_ok
		_ghost_mirror.material_override = _ghost.material_override


## Shows the snap points of the part under the cursor and aims at one that is close.
func _snap_to_mark(screen: Vector2, last: Dictionary) -> void:
	# Just past the rim of the part that was aimed at, its corners still catch.
	var from := _target if not _target.is_empty() else last
	if from.is_empty() or not ship.parts.has(from.part):
		_marks.show_marks([])
		return
	var part: Part = from.part
	var marks := _points_on_screen(part.type, part.size, part.xform)
	# On thin plates two corners lie almost on top of each other: the face you point at wins.
	var points := Parts.snap_points(part.type, part.size)
	var normal: Vector3 = part.xform.basis.inverse() * from.normal
	var near := _nearest(marks.filter(func(m: Array) -> bool:
		return points[m[2]].normals.any(func(n: Vector3) -> bool: return n.dot(normal) > 0.99)), screen, MARK_REACH)
	if near.is_empty():
		near = _nearest(marks, screen, MARK_REACH)
	if _target.is_empty() and near.is_empty():
		_marks.show_marks([])
		return
	if near.is_empty():
		var held := Vector2.INF
		if grip >= 0:
			held = _camera.unproject_position(placement(_target) * Parts.snap_points(type, size)[grip].at)
		_marks.show_marks(marks, held, SnapMarks.YELLOW)
		return
	if _target.is_empty():
		_target = from.duplicate()
	_target["mark"] = points[near[2]].at
	_marks.show_marks(marks, near[0], SnapMarks.GREEN)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_stop_grip()
		if selector:
			selector.cancel()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventKey and not event.pressed and event.physical_keycode == KEY_V:
		end_grip(get_viewport().get_mouse_position())
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
		_drag += event.relative.length()
		_yaw -= event.relative.x * 0.006
		_pitch = clampf(_pitch - event.relative.y * 0.006, -1.5, 1.5)
	elif event is InputEventMouseButton:
		_on_button(event)
	elif event is InputEventKey and event.pressed:
		_on_key(event)


func _on_button(event: InputEventMouseButton) -> void:
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if testing:
				return
			if selecting:
				if event.pressed:
					selector.press(event.ctrl_pressed or event.shift_pressed)
				else:
					selector.release()
			elif event.pressed and laying:
				plumber.press(ship, mirror)
			elif event.pressed and painting:
				_pressing = true
				paint(true)
			elif event.pressed and welding:
				_pressing = true
			elif event.pressed:
				place()
		MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_drag = 0.0
			elif testing:
				return
			elif _drag < 6.0: # a click, not a camera drag
				if selecting:
					selector.back()
				elif laying:
					plumber.back(ship)
				elif painting:
					asked_paint.emit()
				elif welding:
					remove_weld()
				else:
					remove()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not event.pressed:
				return
			var way := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if testing or selecting:
				_distance = clampf(_distance * (1.0 - way * 0.1), 3.0, 70.0)
			elif event.shift_pressed:
				resize(1, way * 0.2)
			elif event.alt_pressed:
				resize(2, way * 0.1)
			elif event.ctrl_pressed and welding:
				welder.thicken(way)
			elif event.ctrl_pressed:
				resize(0, way * 0.2)
			else:
				_distance = clampf(_distance * (1.0 - way * 0.1), 3.0, 70.0)


func _on_key(event: InputEventKey) -> void:
	if testing:
		if event.physical_keycode in [KEY_B, KEY_ESCAPE] and not event.echo:
			set_testing(false)
			get_viewport().set_input_as_handled()
		return
	if event.ctrl_pressed and event.physical_keycode == KEY_V and not selecting and not Selector.clip.is_empty():
		set_selecting(true)
	if selecting and selector.key(event):
		get_viewport().set_input_as_handled()
		return
	var fine := event.shift_pressed
	match event.physical_keycode:
		KEY_R: rotate_part(Vector3.UP, fine)
		KEY_T: rotate_part(Vector3.RIGHT, fine)
		KEY_Y: rotate_part(Vector3.BACK, fine)
		KEY_BACKSPACE: spin = Basis()
		KEY_Z:
			if event.ctrl_pressed:
				undo()
	if event.echo:
		return
	match event.physical_keycode:
		KEY_X:
			mirror = not mirror
			message.emit("Mirror %s" % ("on" if mirror else "off"))
		KEY_N:
			snap = not snap
			message.emit("Snap %s" % ("on, to markers and every 10 cm" if snap else "off, place anywhere"))
		KEY_V: start_grip(get_viewport().get_mouse_position())
		KEY_E: set_welding(not welding)
		KEY_Q: set_selecting(not selecting)
		KEY_MINUS: set_laying("" if laying and plumber.kind == "cable" else "cable")
		KEY_EQUAL: set_laying("" if laying and plumber.kind == "pipe" else "pipe")
		KEY_F: copy_target()
		KEY_P:
			if painting:
				asked_paint.emit()
		KEY_B:
			if not ship.parts.is_empty():
				set_testing(true)
