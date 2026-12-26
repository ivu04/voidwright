class_name AimMarks
extends Control
## What a pilot steers with: a circle where the mouse points and a cross where the nose does, see
## Flight.look. And corners around what the speed is matched to, for people in a suit too.

const CIRCLE := Color(0.4, 0.84, 1.0)
const NOSE := Color(1.0, 0.72, 0.25)
const MATCH := Color(0.33, 0.9, 0.55)
const DARK := Color(0.02, 0.03, 0.04, 0.75)

var _nose := Vector3.ZERO # which way it points, or zero for no marks
var _match: SpeedMatch


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func update(f: Flight) -> void:
	var ship := f.flown()
	_nose = Vector3.ZERO
	if ship and f.aiming() and not f.astronaut.roaming:
		_nose = -(ship.get_global_transform_interpolated().basis * f.astronaut.seat.xform.basis).z
	_match = f.matched()
	visible = _nose != Vector3.ZERO or _match != null
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _match and _match.alive():
		_corners(camera)
	if _nose == Vector3.ZERO:
		return
	var middle := size / 2.0
	draw_arc(middle, 17.0, 0, TAU, 40, DARK, 5.0, true)
	draw_arc(middle, 17.0, 0, TAU, 40, CIRCLE, 2.5, true)
	var here := camera.global_basis.inverse() * _nose
	var at := camera.unproject_position(camera.global_position + _nose * 100.0) if here.z < -0.02 else Vector2.INF
	if not at.is_finite() or not Rect2(Vector2.ZERO, size).grow(-60.0).has_point(at): # at the edge, on the side where it is
		var out := Vector2(here.x, -here.y)
		out = out.normalized() if out.length() > 0.001 else Vector2.DOWN
		var reach := middle - Vector2(60, 60)
		at = middle + out * minf(reach.x / maxf(absf(out.x), 0.001), reach.y / maxf(absf(out.y), 0.001))
	for line: Array in [[DARK, 6.0], [NOSE, 2.5]]:
		draw_line(at - Vector2(11, 0), at + Vector2(11, 0), line[0], line[1], true)
		draw_line(at - Vector2(0, 11), at + Vector2(0, 11), line[0], line[1], true)


func _corners(camera: Camera3D) -> void:
	var place := _match.place()
	if camera.is_position_behind(place):
		return
	var at := camera.unproject_position(place)
	var far := camera.global_position.distance_to(place)
	var half := clampf(_match.size() / maxf(far, 0.1) / tan(deg_to_rad(camera.fov / 2.0)) * size.y / 2.0, 16.0, size.y * 0.36)
	var arm := clampf(half * 0.3, 7.0, 30.0)
	for line: Array in [[DARK, 5.0], [MATCH, 2.0]]:
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				var corner := at + Vector2(x, y) * half
				draw_polyline(PackedVector2Array([corner - Vector2(x * arm, 0), corner, corner - Vector2(0, y * arm)]), line[0], line[1], true)
	var gap := maxf(far - _match.size(), 0.0)
	var text := "MATCHED: %s   %s" % [_match.title, "%.0f m" % gap if gap < 1000.0 else "%.1f km" % (gap / 1000.0)]
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var spot := at + Vector2(-wide / 2.0, half + 26.0)
	draw_string_outline(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 5, DARK)
	draw_string(font, spot, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MATCH)
