class_name Welder
extends Node3D
## The weld gun, the same in the shipyard and in the astronaut's hand.
## A ball shows where the weld would go and how thick it would be: green on a beam,
## red where there is no beam to weld to. Hold and move to draw a weld. Click
## once and the ball turns yellow: the next click welds the straight line between
## the two points. All of a weld has to touch a beam.

signal message(text: String)
signal starting # just before a weld changes the ship
signal finished # after a stroke or a line

const GREEN := Color(0.2, 1.0, 0.35)
const YELLOW := Color(1.0, 0.82, 0.1)
const RED := Color(1.0, 0.16, 0.1)
const NOWHERE := Vector3.INF
const STRETCH := 0.3 # a drawn weld is made of pieces this long, so its start cools first

var radius := Weld.RADIUS
var ship: Ship
var spot := NOWHERE # where the ball is, in ship space
var ok := false # and whether it touches a beam
var first := NOWHERE # the point already clicked, while waiting for the other one

var _held := false
var _used := false # this press has already done its job
var _pressed := NOWHERE # where the press began, until it turns into a stroke or a point
var _drawing := false
var _changed := false # something was welded since the press
var _last := NOWHERE # end of the stroke so far
var _from := NOWHERE # start of its last straight stretch
var _born := 0.0
var _stretch: Array = [[], []] # the welds of that stretch, here and on the mirrored side
var _glow := 0.0 # seconds the arc stays lit
var _line_ends := [NOWHERE, NOWHERE, 0.0] # what the preview was last worked out for
var _line_ok := false
var _spark := NOWHERE # where the arc is, in the world, when a whole piece is welded at once

var _ball := MeshInstance3D.new()
var _halo := MeshInstance3D.new() # so the ball can be found from far away
var _start := MeshInstance3D.new()
var _tube := MeshInstance3D.new()


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var tube := CylinderMesh.new()
	tube.top_radius = 1.0
	tube.bottom_radius = 1.0
	tube.height = 1.0
	tube.radial_segments = 16
	for node: MeshInstance3D in [_ball, _halo, _start, _tube]:
		node.mesh = tube if node == _tube else sphere
		var paint := StandardMaterial3D.new()
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.no_depth_test = true
		node.material_override = paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	visible = false


## Call every frame. `point` is the aimed spot in ship space, or NOWHERE. `move_by` is
## how far the ball must travel for a press to count as drawing.
func step(on: Ship, point: Vector3, held: bool, delta: float, move_by := 0.04, mirror := false) -> void:
	if ship != on and (is_instance_valid(on) or point == NOWHERE):
		cancel()
		ship = on
	_glow -= delta
	spot = point if is_instance_valid(ship) else NOWHERE
	ok = false
	if spot != NOWHERE:
		spot = ship.snap_to_seam(spot, maxf(radius * 2.0, maxf(move_by, 0.07)))
		ok = not Weld.plan(ship.parts, spot, spot, radius).is_empty()
	if held and not _held:
		_press(mirror)
	elif not held and _held:
		_release()
	_held = held
	if held and not _used:
		_draw(move_by, mirror)


func _press(mirror: bool) -> void:
	_used = false
	_drawing = false
	_changed = false
	_pressed = NOWHERE
	if first == NOWHERE or spot == NOWHERE:
		return
	_used = true
	if not _weld(first, spot, mirror, Part.clock):
		message.emit("No beam, no weld: the whole line has to touch a beam")
		return
	first = NOWHERE
	_done()


func _draw(move_by: float, mirror: bool) -> void:
	if not ok:
		_pressed = NOWHERE # off the beam: the weld stops here
		_last = NOWHERE
		return
	if _drawing and _last == NOWHERE:
		_begin(spot)
	elif not _drawing:
		if _pressed == NOWHERE:
			_pressed = spot
		if spot.distance_to(_pressed) < move_by:
			return
		_drawing = true
		_begin(_pressed)
	if spot.distance_to(_last) < 0.004:
		return
	# Straight on makes the same piece longer. A bend starts a new one.
	var straight := Geometry3D.get_closest_point_to_segment(_last, _from, spot).distance_to(_last) < 0.006
	if not straight or _from.distance_to(spot) > STRETCH:
		_from = _last
		_born = Part.clock
		_stretch = [[], []]
	if _weld(_from, spot, mirror, _born):
		_last = spot
	else:
		_begin(spot) # the straight way there leaves the beam


func _begin(at: Vector3) -> void:
	_last = at
	_from = at
	_born = Part.clock
	_stretch = [[], []]


func _release() -> void:
	if _changed:
		_done()
	elif not _used and not _drawing and _pressed != NOWHERE:
		first = _pressed
	_drawing = false
	_pressed = NOWHERE


func _weld(from: Vector3, to: Vector3, mirror: bool, born: float) -> bool:
	var plan := Weld.plan(ship.parts, from, to, radius)
	if plan.is_empty():
		return false
	if not _changed:
		_changed = true
		starting.emit()
	_stretch[0] = ship.put_welds(plan, _stretch[0], born)
	if mirror and maxf(absf(from.x), absf(to.x)) > 0.02:
		var flip := Vector3(-1, 1, 1)
		plan = Weld.plan(ship.parts, from * flip, to * flip, radius)
		if not plan.is_empty():
			_stretch[1] = ship.put_welds(plan, _stretch[1], born)
	ship.draw_welds()
	_glow = 0.25
	return true


func _done() -> void:
	_changed = false
	_stretch = [[], []]
	finished.emit()


## One step in which something else welds: the arc burns there, or nowhere, and the ball is gone.
## A button that is held goes on to do nothing else.
func lend(held: bool, delta: float, arc_at := NOWHERE) -> void:
	step(ship if is_instance_valid(ship) else null, NOWHERE, held, delta)
	_used = true
	_spark = arc_at
	if arc_at != NOWHERE:
		_glow = 0.1


## Forgets the first point and ends any stroke.
func cancel() -> void:
	first = NOWHERE
	_pressed = NOWHERE
	_last = NOWHERE
	_drawing = false
	_used = true # until the button is pressed again
	if _changed:
		_done()


## Keeps working when the ship has become part of another one.
func move_over(other: Ship) -> void:
	var shift := other.global_transform.affine_inverse() * ship.global_transform
	ship = other
	if first != NOWHERE:
		first = shift * first
	if _pressed != NOWHERE:
		_pressed = shift * _pressed
	_last = NOWHERE
	_stretch = [[], []]


func thicken(way: float) -> void:
	radius = clampf(snappedf(radius + way * 0.005, 0.005), Weld.THINNEST, Weld.THICKEST)


func burning() -> bool:
	return visible and _glow > 0.0


func arc() -> Vector3:
	return to_global(spot) if spot != NOWHERE else _spark if _spark != NOWHERE else global_position


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(ship):
		_show(false)
		return
	global_transform = ship.get_global_transform_interpolated()
	_show(spot != NOWHERE)
	if spot == NOWHERE:
		return
	var camera := get_viewport().get_camera_3d()
	var far := camera.global_position.distance_to(to_global(spot)) if camera else 1.0
	var color := RED
	_start.visible = first != NOWHERE
	_tube.visible = first != NOWHERE and spot.distance_to(first) > 0.01
	if first != NOWHERE:
		if _line_ends != [first, spot, radius]:
			_line_ends = [first, spot, radius]
			_line_ok = not Weld.plan(ship.parts, first, spot, radius).is_empty()
		if _line_ok:
			color = YELLOW
		_place(_start, first, maxf(radius * 1.1, far * 0.005), YELLOW, 0.8)
		if _tube.visible:
			var line := spot - first
			var way := line.normalized()
			var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
			_tube.transform = Transform3D(Basis(side * radius, line, side.cross(way) * radius), (first + spot) / 2.0)
			_tube.material_override.albedo_color = Color(color, 0.45)
	elif ok:
		color = GREEN
	_place(_ball, spot, radius * 1.1, color, 0.8)
	_halo.visible = far * 0.008 > radius * 1.2
	_place(_halo, spot, far * 0.008, color, 0.5)


func _show(on: bool) -> void:
	for node: Node3D in [_ball, _halo, _start, _tube]:
		node.visible = on


static func _place(node: MeshInstance3D, at: Vector3, size: float, color: Color, alpha: float) -> void:
	node.transform = Transform3D(Basis.from_scale(Vector3.ONE * size), at)
	node.material_override.albedo_color = Color(color, alpha)
