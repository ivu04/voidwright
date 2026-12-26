class_name Selector
extends Node3D
## The select tool of the shipyard (Q). Drag a box around parts, or click them, and then move,
## turn, copy, cut, mirror or delete them together. Like icons on a desktop: what is selected
## can be dragged, a box starts anywhere else, and Ctrl adds to the selection.
##
## This is the mouse, the keys and what is seen of it. PartGroup does the work on the ship.
## While parts are carried they stay in the ship, only out of sight, so that whoever saves or
## launches it meanwhile loses nothing.

signal message(text: String)
signal starting # before anything changes
signal finished(added: bool) # false if parts were only taken away

enum {NOTHING, BOX, ARROW, DRAG} # what the button that is down is doing

const CLICK := 6.0 # pixels that the mouse may move during a click
const CATCH := 13.0 # pixels around an arrow that count as on it
const STEP := 0.1
const SLOW := 8000 # microseconds
const SINK := 0.01 # as deep as a new part goes into what it is put on, see Builder.place_on()
const ARROW_LENGTH := 0.15 # of the distance to the camera
const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const WAYS := [["left", "right"], ["down", "up"], ["forward", "back"]] # to either side along them
const AXIS_COLORS := [Color(0.95, 0.3, 0.25), Color(0.4, 0.85, 0.3), Color(0.3, 0.55, 1.0)]
const PICKED := Color(1.0, 0.72, 0.1, 0.42)
const FITS := Color(0.3, 1.0, 0.5, 0.4)
const BLOCKED := Color(1.0, 0.2, 0.15, 0.55)

static var clip: Array = [] # what was copied, also when another ship is opened

var ship: Ship
var picked: Array[Part] = [] # in the order they have in the ship
var carried: Ship # what hangs on the mouse
var moving := false # that is the selection itself and not a copy
var blocked: Array = [] # [carried part, part in its way], see Overlap
var snap := true

var _camera: Camera3D
var _screen := Vector2.ZERO # where the mouse is
var _down := NOTHING
var _going := false # the mouse moved far enough: it is no click
var _from := Vector2.ZERO
var _adding := false
var _before: Array[Part] = [] # selected before the box
var _pose := Transform3D.IDENTITY # where the carried parts are, seen from where they were made
var _changed := false # they were turned or flipped
var _data: Array = []
var _corners: Array[PackedVector3Array] = [] # of each carried part
var _held := Vector3.ZERO # the point of the carried parts that is at the mouse, as they were made
var _depth := Vector3.ZERO # where that was last, for how far away it is in empty space
var _aside := {} # when they are dragged: how far they are from the mouse on the surface they are on
var _quarter := 0
var _lock := {} # the hard point that they lock onto now, as {"part", "at"}
var _checked := Transform3D(Basis(), Vector3.INF)
var _check_time := 0 # how long that took
var _always: Dictionary = {} # pairs that were in each other's way before the move
var _outlines := {} # part -> its corners in ship space, while a box is drawn
var _middle := Vector3.ZERO # of what is selected
var _axis := -1 # the arrow under the mouse or in hand
var _arrow_from := 0.0
var _arrows: Array[Node3D] = []
var _box := Panel.new()
static var _tints := {}


func _init(camera: Camera3D) -> void:
	_camera = camera


func _ready() -> void:
	var over := CanvasLayer.new()
	over.layer = 0 # under the panels
	var frame := UiLook.box(Color(UiLook.ACCENT, 0.12), Color(UiLook.ACCENT, 0.9), 1)
	frame.set_corner_radius_all(0)
	_box.add_theme_stylebox_override("panel", frame)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.visible = false
	over.add_child(_box)
	add_child(over)
	for i in 3:
		_arrows.append(_arrow(i))
		add_child(_arrows[i])


# --- Selecting -----------------------------------------------------------------------------------

## Selects these parts, and with one half of a hinge the other.
func select(parts: Array) -> void:
	for part in picked:
		_tint(part, null)
	picked = PartGroup.completed(ship, parts) if ship else [] as Array[Part]
	var area := AABB()
	for i in picked.size():
		_tint(picked[i], _tinted(PICKED))
		var here := picked[i].xform * picked[i].bounds
		area = here if i == 0 else area.merge(here)
	_middle = area.get_center()


func select_all() -> void:
	cancel()
	select(ship.parts)


static func _tint(part: Part, material: Material) -> void:
	if part.node:
		part.node.material_overlay = material


static func _tinted(color: Color) -> Material:
	if not _tints.has(color):
		_tints[color] = Builder._ghost_material(color)
		_tints[color].cull_mode = BaseMaterial3D.CULL_BACK
	return _tints[color]


## The parts that lie completely inside a rectangle on the screen, those out of sight included.
func inside(area: Rect2) -> Array[Part]:
	if _outlines.is_empty():
		for part in ship.parts:
			_outlines[part] = _corners_of(part, part.xform)
	var out: Array[Part] = []
	for part: Part in _outlines:
		var all := true
		for p: Vector3 in _outlines[part]:
			if _camera.is_position_behind(p) or not area.has_point(_camera.unproject_position(p)):
				all = false
				break
		if all:
			out.append(part)
	return out


static func _corners_of(part: Part, at: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for solid in Parts.solids(part.type, part.size):
		for p in solid.corners():
			out.append(at * p)
	return out


## What is under the mouse, apart from the parts that are being moved: as Ship.pick().
func _under_mouse(screen := _screen) -> Dictionary:
	var from := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	var holding := "panel" if carried and carried.parts.any(func(p: Part) -> bool: return Panels.TYPES.has(p.type)) else ""
	if not (carried and moving):
		return ship.pick(from, dir, [], holding)
	var best := {}
	for part in ship.parts:
		if picked.has(part):
			continue
		var h := part.raycast(from, dir)
		if holding and part.type == "seat":
			var there := Panels.bracket(part, from, dir)
			if there.get("t", INF) < h.get("t", INF):
				h = there
		if not h.is_empty() and h.t < best.get("t", INF):
			best = h
			best["part"] = part
	return best


# --- The mouse ------------------------------------------------------------------------------------

## Follows the mouse, every frame.
func aim(screen: Vector2) -> void:
	_screen = screen
	if _down != NOTHING and not _going and screen.distance_to(_from) > CLICK:
		if _down != BOX:
			_pick_up(PartGroup.blueprint(ship, _set_of(picked)), true)
		_going = true
	if _down == BOX and _going:
		var area := Rect2(_from, Vector2.ZERO).expand(screen)
		_box.visible = true
		_box.position = area.position
		_box.size = area.size
		var found := inside(area)
		if _adding:
			found.append_array(_before)
		if _set_of(PartGroup.completed(ship, found)) != _set_of(picked):
			select(found)
	elif carried and _down == ARROW:
		_slide()
	elif carried:
		_follow()
	elif _down == NOTHING:
		_axis = _arrow_at(screen)
	_draw_arrows()


func press(adding: bool) -> void:
	if carried:
		put_down()
		return
	_from = _screen
	_going = false
	_adding = adding
	_before = picked.duplicate()
	_outlines.clear()
	_axis = _arrow_at(_screen)
	if _axis >= 0:
		_down = ARROW
		_arrow_from = _along(_axis)
	elif not adding and picked.has(_under_mouse().get("part")):
		_down = DRAG
	else:
		_down = BOX


func release() -> void:
	var was := _down
	_down = NOTHING
	_box.visible = false
	_outlines.clear()
	if was == NOTHING:
		return
	if _going:
		if was != BOX and carried:
			put_down()
			cancel() # if there was no room for them
		return
	if was == ARROW:
		return
	var part: Part = _under_mouse().get("part")
	if not _adding:
		select([part] if part else [])
	elif part:
		var now: Array = picked.duplicate()
		if now.has(part):
			for half: Part in PartGroup.completed(ship, [part]):
				now.erase(half)
		else:
			now.append(part)
		select(now)


## The right button: takes back what was begun, or lets go of the selection.
func back() -> bool:
	if carried or _down != NOTHING:
		cancel()
	elif not picked.is_empty():
		select([])
	else:
		return false
	return true


static func _set_of(parts: Array) -> Dictionary:
	var out := {}
	for part: Part in parts:
		out[part] = true
	return out


# --- Carrying -------------------------------------------------------------------------------------

## Takes a group in hand. `as_move` says that it is the selection and not a copy.
func _pick_up(data: Array, as_move: bool) -> void:
	var mode := _down
	cancel()
	_down = mode
	moving = as_move
	_data = data
	_pose = Transform3D.IDENTITY
	_changed = false
	_quarter = 0
	_make_carried()
	_held = _center()
	_aside = {}
	if _down == DRAG:
		var at := ship.pick(_camera.project_ray_origin(_from), _camera.project_ray_normal(_from))
		_held = at.get("point", _held)
	_depth = _held
	_always.clear()
	if moving:
		for pair: Array in Overlap.clashes(picked, ship, picked):
			_always[[picked.find(pair[0]), pair[1]]] = true
		ship.hide_parts(_set_of(picked))
	else:
		select([])
	_place()
	if _down == DRAG: # it goes on from where it is, and does not jump to the mouse
		var on := _under_mouse(_from)
		if not on.is_empty():
			_aside = {"normal": on.normal, "by": (_foot(on.normal, on.part.type in Parts.HULL) - on.point).slide(on.normal)}


func _make_carried() -> void:
	if carried:
		carried.queue_free()
	carried = Ship.new()
	carried.freeze = true
	carried.process_mode = Node.PROCESS_MODE_DISABLED
	carried.load_blueprint(_data)
	add_child(carried)
	carried.transform = _pose
	_corners.clear()
	for part in carried.parts:
		_corners.append(_corners_of(part, part.xform))
	_checked = Transform3D(Basis(), Vector3.INF)


## Leaves everything as it was.
func cancel() -> void:
	_down = NOTHING
	_going = false
	_box.visible = false
	_outlines.clear()
	blocked = []
	_lock = {}
	if carried:
		carried.queue_free()
		carried = null
		if moving and ship:
			ship.hide_parts({})
	moving = false


## The ship is another one now, or the tool is put away.
func forget(new_ship: Ship) -> void:
	cancel()
	for part in picked:
		if is_instance_valid(part.node):
			_tint(part, null)
	picked = []
	ship = new_ship
	_draw_arrows()


## The middle of the box around the carried parts.
func _center() -> Vector3:
	var area := AABB(_pose * _corners[0][0], Vector3.ZERO)
	for some in _corners:
		for p in some:
			area = area.expand(_pose * p)
	return area.get_center()


## Shows the carried parts where they are, green, or red where there is no room for them. With
## many parts that takes a while to find out, and then it waits until the mouse stands still.
func _place(at_once := false) -> void:
	var still := carried.transform.is_equal_approx(_pose)
	carried.transform = _pose
	if _pose.is_equal_approx(_checked) or not (at_once or still or _check_time < SLOW):
		return
	_checked = _pose
	var start := Time.get_ticks_usec()
	var own: Array[Transform3D] = []
	for part in carried.parts:
		own.append(part.xform)
		part.xform = _pose * part.xform
	blocked = Overlap.clashes(carried.parts, ship, picked if moving else []).filter(func(pair: Array) -> bool:
		return not _always.has([carried.parts.find(pair[0]), pair[1]]))
	for i in own.size():
		carried.parts[i].xform = own[i]
	var bad := {}
	for pair: Array in blocked:
		bad[pair[0]] = true
	for part in carried.parts:
		_tint(part, _tinted(BLOCKED if bad.has(part) else FITS))
	_check_time = Time.get_ticks_usec() - start


## Carries the parts along with the mouse: over the surface under it, or through empty space
## at the same distance.
func _follow() -> void:
	if get_viewport().gui_get_hovered_control():
		return # on its way to a button
	var hit := _under_mouse()
	_lock = {}
	if hit.is_empty():
		var facing := _camera.global_basis.z
		var at: Variant = Plane(facing, facing.dot(_depth)).intersects_ray(_camera.project_ray_origin(_screen), _camera.project_ray_normal(_screen))
		if at == null:
			return
		_pose.origin += at - _pose * _held
		if snap: # by whole steps from where it was made, so that it stays in line with the rest
			_pose.origin = _pose.origin.snappedf(STEP)
		_place()
		return
	for part in carried.parts:
		if Parts.locks_on(part.type, hit.part.type) and not carried.parts.any(func(p: Part) -> bool: return Parts.is_mounted(part, p)):
			_lock = {"part": hit.part, "at": part}
			var there: Variant = Panels.place(part.type, hit.part, hit.part.xform.affine_inverse() * hit.point, _quarter)
			_pose = (there if there != null else Parts.mounted(part.type, hit.part.xform, _quarter)) * part.xform.affine_inverse()
			_depth = _pose * _held
			_place()
			return
	var normal: Vector3 = hit.normal
	_pose.origin += hit.point - _foot(normal, hit.part.type in Parts.HULL) - normal * SINK
	if normal.dot(_aside.get("normal", Vector3.ZERO)) > 0.99:
		_pose.origin += _aside.by
	else:
		_aside = {}
	if snap:
		var turn: Basis = hit.part.xform.basis
		var local := turn.inverse() * _pose.origin
		var out := (turn.inverse() * normal).abs()
		for a in 3:
			if out[a] < 0.5:
				local[a] = snappedf(local[a], STEP)
		_pose.origin = turn * local
	_depth = _pose * _held
	_place()


## The middle of what touches the surface when the carried parts are put on it. A hard point
## goes into a hull up to its rim, as when it is placed by itself.
func _foot(normal: Vector3, on_hull: bool) -> Vector3:
	var low := INF
	var area := AABB()
	for i in _corners.size():
		var part := carried.parts[i]
		var sunk := on_hull and part.type == "hardpoint" and (_pose.basis * part.xform.basis.z).dot(normal) < -0.99
		var rim := normal.dot(_pose * part.xform.origin) + Parts.RIM - SINK if sunk else -INF
		for corner in _corners[i]:
			var p := _pose * corner
			var d := normal.dot(p)
			if d < rim:
				p += normal * (rim - d)
				d = rim
			if d < low - 0.01:
				low = d
				area = AABB(p, Vector3.ZERO)
			elif d < low + 0.01:
				area = area.expand(p)
	return area.get_center()


## Moves them along the arrow that is held.
func _slide() -> void:
	var by := _along(_axis) - _arrow_from
	_pose.origin = AXES[_axis] * (snappedf(by, STEP) if snap else by)
	_place()


## Puts the carried parts down where they are, if there is room.
func put_down() -> void:
	if carried == null:
		return
	_place(true)
	if not blocked.is_empty():
		message.emit("No room: %s" % Overlap.names(blocked[0][1]))
		return
	if moving and not _changed and _pose.is_equal_approx(Transform3D.IDENTITY):
		cancel()
		return
	starting.emit()
	var fresh := carried.parts.duplicate()
	for part: Part in fresh:
		_tint(part, null)
	var by_move := moving
	var parts := picked
	var now := carried
	now.transform = _pose
	now.process_mode = Node.PROCESS_MODE_INHERIT
	carried = null
	moving = false
	picked = []
	if by_move:
		ship.hide_parts({})
		PartGroup.move(ship, parts, now)
	else:
		ship.absorb(now)
	_down = NOTHING
	finished.emit(true)
	select(fresh)
	if not by_move:
		message.emit("%s placed. Weld them on, or press Weld all" % _count(fresh.size()))


static func _count(n: int) -> String:
	return "1 part" if n == 1 else "%d parts" % n


# --- What to do with them ------------------------------------------------------------------------------

## Hangs the selection on the mouse, until the next click.
func carry() -> void:
	if carried:
		return
	if picked.is_empty():
		message.emit("Select something first")
		return
	_pick_up(PartGroup.blueprint(ship, _set_of(picked)), true)


func copy() -> bool:
	if picked.is_empty() or carried:
		message.emit("Select something first")
		return false
	clip = PartGroup.emptied(PartGroup.blueprint(ship, _set_of(picked)))
	message.emit("Copied %s. Ctrl + V to paste" % _count(picked.size()))
	return true


func cut() -> void:
	var n := picked.size()
	if copy():
		delete()
		message.emit("Cut %s. Ctrl + V to paste" % _count(n))


func paste() -> void:
	if clip.is_empty():
		message.emit("Nothing to paste. Select something and copy it first")
		return
	_pick_up(clip.duplicate(true), false)


func delete() -> void:
	if carried and not moving:
		cancel()
		return
	cancel()
	if picked.is_empty():
		return
	starting.emit()
	var parts := picked
	picked = []
	for part in parts:
		ship.remove_part(part)
	ship.refresh()
	finished.emit(false)
	_draw_arrows()


## Turns the selection, or what is carried, around the middle.
func turn(axis: Vector3, degrees: float) -> void:
	if not _lock.is_empty():
		_quarter = (_quarter + 1) % 4 # it can only turn around its own axis there
		return
	_change(func() -> void:
		var about := _center()
		if snap:
			about = about.snappedf(STEP)
		var basis := Basis(axis, deg_to_rad(degrees))
		_pose = Transform3D(basis, about - basis * about) * _pose
		_pose.basis = _pose.basis.orthonormalized())


## Turns it into its mirror image, where it is.
func flip(axis: Vector3) -> void:
	_change(func() -> void:
		var about := _center()
		if snap:
			about = about.snappedf(STEP / 2.0)
		var back := _pose.affine_inverse()
		var normal := (back.basis * axis).normalized()
		var plane := Plane(normal, normal.dot(back * about))
		_data = PartGroup.reflected(_data, plane)
		_held = PartGroup.over(plane, _held)
		_make_carried())


func _change(how: Callable) -> void:
	var held := carried != null
	if not held:
		if picked.is_empty():
			message.emit("Select something first")
			return
		_pick_up(PartGroup.blueprint(ship, _set_of(picked)), true)
	how.call()
	_changed = true
	_place()
	if not held:
		put_down()
		cancel() # if there was no room for them


## Puts a mirror image of the selection on the other side of the ship.
func mirror_over() -> void:
	if carried:
		flip(Vector3.RIGHT)
		return
	if picked.is_empty():
		message.emit("Select something first")
		return
	var there: Array[Part] = []
	var made := PartGroup.images(ship, picked, there)
	var left_out := 0
	for pair: Array in Overlap.clashes(made.values(), ship):
		var part: Variant = made.find_key(pair[0])
		if part == null:
			continue
		for half in PartGroup.completed(ship, [part]):
			left_out += int(made.erase(half))
	if made.is_empty():
		message.emit("No room for it on the other side" if left_out > 0 else "It is on both sides already")
		return
	starting.emit()
	PartGroup.add_images(ship, made)
	ship.refresh()
	finished.emit(true)
	select(made.values())
	message.emit("Mirrored %s to the other side%s" % [_count(made.size()), "" if left_out == 0 else ", %d left out because something is in the way" % left_out])


## Whether it was a key of this tool.
func key(event: InputEventKey) -> bool:
	var once := not event.echo
	if event.ctrl_pressed:
		match event.physical_keycode:
			KEY_A when once: select_all()
			KEY_C when once: copy()
			KEY_X when once: cut()
			KEY_V when once: paste()
			KEY_A, KEY_C, KEY_X, KEY_V: pass
			_: return false
		return true
	var degrees := 15.0 if event.shift_pressed else 90.0
	match event.physical_keycode:
		KEY_R: turn(Vector3.UP, degrees)
		KEY_T: turn(Vector3.RIGHT, degrees)
		KEY_Y: turn(Vector3.BACK, degrees)
		KEY_X when once: mirror_over()
		KEY_F when once: carry()
		KEY_DELETE, KEY_BACKSPACE: delete()
		KEY_ESCAPE: return back()
		KEY_X, KEY_F, KEY_V: pass
		_: return false
	return true


## What is selected or in hand, for the line above the bar.
func status() -> String:
	if carried:
		var text := "%s in hand" % _count(carried.parts.size()) if not moving else "Moving %s" % _count(carried.parts.size())
		if _down == ARROW:
			var by: float = _pose.origin.dot(AXES[_axis])
			return "%s      %.2f m %s" % [text, absf(by), WAYS[_axis][int(by > 0.0)]]
		return text + "      %s" % ("no room there" if not blocked.is_empty() else "let go to put it down" if _down == DRAG else "click to put it down")
	if picked.is_empty():
		return "Drag a box around parts, or click one      Ctrl to add more"
	var kinds := {}
	for part in picked:
		var name: String = Parts.DEFS[part.type].name.to_lower()
		kinds[name] = kinds.get(name, 0) + 1
	var names := kinds.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return kinds[a] > kinds[b])
	var list: Array = names.slice(0, 4).map(func(n: String) -> String: return "%s × %d" % [n, kinds[n]])
	if names.size() > 4:
		list.append("…")
	return "%s selected      %s" % [_count(picked.size()), ", ".join(list)]


# --- The arrows -------------------------------------------------------------------------------------------

func _arrow(axis: int) -> Node3D:
	var node := Node3D.new()
	node.basis = Basis(Quaternion(Vector3.UP, AXES[axis]))
	node.visible = false
	for piece: Array in [[0.012, 0.012, 0.62, 0.49], [0.0, 0.05, 0.2, 0.9]]: # radii, length and place of the stick and the tip
		var shape := CylinderMesh.new()
		shape.top_radius = piece[0]
		shape.bottom_radius = piece[1]
		shape.height = piece[2]
		shape.radial_segments = 16
		var mesh := MeshInstance3D.new()
		mesh.mesh = shape
		mesh.position.y = piece[3]
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := Builder._ghost_material(AXIS_COLORS[axis])
		paint.no_depth_test = true
		paint.render_priority = 10
		mesh.material_override = paint
		node.add_child(mesh)
	return node


## Where the arrows begin.
func _origin() -> Vector3:
	return _pose * _middle if carried and _down == ARROW else _middle


func _arrow_size() -> float:
	return _camera.global_position.distance_to(_origin()) * ARROW_LENGTH


func _draw_arrows() -> void:
	var show := not picked.is_empty() and (carried == null or _down == ARROW) and _down != BOX
	for i in 3:
		_arrows[i].visible = show and (_down != ARROW or i == _axis)
		if not _arrows[i].visible:
			continue
		_arrows[i].position = _origin()
		_arrows[i].basis = Basis(Quaternion(Vector3.UP, AXES[i])).scaled(Vector3.ONE * _arrow_size())
		for mesh: MeshInstance3D in _arrows[i].get_children():
			mesh.material_override.albedo_color = UiLook.ACCENT.lightened(0.3) if i == _axis else AXIS_COLORS[i]


func _arrow_at(screen: Vector2) -> int:
	if picked.is_empty() or carried or _camera.is_position_behind(_middle) or get_viewport().gui_get_hovered_control():
		return -1
	var best := -1
	var least := CATCH
	for i in 3:
		var a := _camera.unproject_position(_middle + AXES[i] * _arrow_size() * 0.2)
		var b := _camera.unproject_position(_middle + AXES[i] * _arrow_size())
		if a.distance_to(b) < 14.0: # it points at the camera
			continue
		var d := Geometry2D.get_closest_point_to_segment(screen, a, b).distance_to(screen)
		if d < least:
			least = d
			best = i
	return best


## How far along an axis through the middle of the selection the mouse is, in metres.
func _along(axis: int) -> float:
	const FAR := 500.0
	var from := _camera.project_ray_origin(_screen)
	var two := Geometry3D.get_closest_points_between_segments(_middle - AXES[axis] * FAR, _middle + AXES[axis] * FAR, from, from + _camera.project_ray_normal(_screen) * FAR)
	return (two[0] - _middle).dot(AXES[axis])
