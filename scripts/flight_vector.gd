class_name FlightVector
extends Control
## Shows a pilot where the ship really drifts, in the belt compared with the rocks around it: a green mark in that direction with the
## speed, and a red mark the other way, which is where to point the engines to stop.
## The green one blinks red when something is in the way. Off screen, an arrow at the edge.

const GREEN := Color(0.33, 0.9, 0.55)
const RED := Color(1.0, 0.36, 0.3)
const DARK := Color(0.02, 0.03, 0.04, 0.75)
const SLOWEST := 5.0 # m/s; below that there is nothing to see
const FAR := 4000.0
const SOON := 6.0 # seconds before an impact to warn
const MARGIN := 70.0

var _v := Vector3.ZERO # drift
var _hit := -1.0 # metres to go, or -1
var _wait := 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func update(f: Flight) -> void:
	var ship := f.flown()
	visible = ship != null and (ship.linear_velocity - ship.still()).length() > SLOWEST
	if not visible:
		return
	_v = ship.linear_velocity - ship.still()
	_wait -= 1
	if _wait <= 0: # looking ahead is not needed for every picture
		_wait = 4
		var found := f.first_hit(ship.world_center(), _v.normalized(), FAR, ship.get_rid())
		_hit = maxf(found.t - ship.radius() * 0.7, 0.0) if not found.is_empty() else -1.0
	queue_redraw()


## How long until something is hit, or INF.
func time_left() -> float:
	return _hit / _v.length() if _hit >= 0.0 and _v.length() > 0.01 else INF


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	var speed := _v.length()
	if camera == null or speed < 0.01:
		return
	var way := _v / speed
	var warn := time_left() < SOON
	var color := RED if warn else GREEN
	color.a = clampf((speed - SLOWEST) / 0.5, 0.0, 1.0) # fades in
	_mark(camera, -way, Color(RED, color.a * 0.85), false, "")
	if warn and Time.get_ticks_msec() % 400 < 160:
		color.a *= 0.35
	_mark(camera, way, color, true, "%.0f m/s" % speed)


func _mark(camera: Camera3D, way: Vector3, color: Color, forward: bool, text: String) -> void:
	var dark := Color(DARK, DARK.a * color.a)
	var here := camera.global_basis.inverse() * way
	var at := camera.unproject_position(camera.global_position + way * 100.0) if here.z < -0.02 else Vector2.INF
	var inside := Rect2(Vector2.ZERO, size).grow(-MARGIN)
	if at.is_finite() and inside.has_point(at):
		for pass_index in 2: # a dark outline first
			var c := dark if pass_index == 0 else color
			var w := 5.0 if pass_index == 0 else 2.0
			draw_arc(at, 13.0, 0, TAU, 40, c, w, true)
			if forward:
				for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
					draw_line(at + d * 13.0, at + d * 24.0, c, w, true)
			else:
				for d: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
					draw_line(at - d * 9.0, at + d * 9.0, c, w, true)
		if forward:
			draw_circle(at, 2.0, color)
	else:
		# Out of view: an arrow at the edge, on the side to turn towards.
		var out := Vector2(here.x, -here.y)
		out = out.normalized() if out.length() > 0.001 else Vector2.DOWN
		var middle := size / 2.0
		var reach := inside.size / 2.0
		at = middle + out * minf(reach.x / maxf(absf(out.x), 0.001), reach.y / maxf(absf(out.y), 0.001))
		var side := out.orthogonal()
		var tip := PackedVector2Array([at + out * 14.0, at - out * 8.0 + side * 11.0, at - out * 3.0, at - out * 8.0 - side * 11.0])
		draw_colored_polygon(tip, color)
		tip.append(tip[0])
		draw_polyline(tip, dark, 1.5, true)
	if text:
		_text(at + Vector2(0, 42), text, color, dark)


func _text(at: Vector2, text: String, color: Color, dark: Color) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	at.x = clampf(at.x - wide / 2.0, 8.0, size.x - wide - 8.0)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, dark)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)
