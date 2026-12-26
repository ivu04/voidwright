class_name SnapMarks
extends Control
## Small markers over the shipyard view: square = corner, diamond = middle of an edge,
## circle = middle of a face. Always the same size on screen, however far you look from.

const BLUE := Color(0.37, 0.76, 1.0)
const YELLOW := Color(1.0, 0.85, 0.29)
const GREEN := Color(0.33, 0.88, 0.54)
const DARK := Color(0.05, 0.07, 0.09, 0.9)

var _marks: Array = [] # [screen position, kind, and a colour if it is not blue]
var _chosen := Vector2.INF
var _chosen_color := GREEN


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func show_marks(marks: Array, chosen := Vector2.INF, color := GREEN) -> void:
	if marks.is_empty() and _marks.is_empty() and chosen == _chosen and color == _chosen_color:
		return
	_marks = marks
	_chosen = chosen
	_chosen_color = color
	queue_redraw()


func _draw() -> void:
	for m: Array in _marks:
		var at: Vector2 = m[0]
		if at.distance_to(_chosen) < 1.0:
			continue
		match m[1]:
			Parts.CORNER: _outline([Vector2(-4, -4), Vector2(4, -4), Vector2(4, 4), Vector2(-4, 4)], at)
			Parts.EDGE: _outline([Vector2(0, -5.5), Vector2(5.5, 0), Vector2(0, 5.5), Vector2(-5.5, 0)], at)
			Parts.FACE:
				draw_circle(at, 4.5, DARK)
				draw_arc(at, 4.5, 0, TAU, 20, m[2] if m.size() > 2 else BLUE, 2.0, true)
	if _chosen.is_finite():
		draw_circle(_chosen, 6.5, DARK)
		draw_circle(_chosen, 5.0, _chosen_color)
		draw_arc(_chosen, 11.0, 0, TAU, 32, DARK, 5.0, true)
		draw_arc(_chosen, 11.0, 0, TAU, 32, _chosen_color, 2.5, true)


func _outline(shape: Array[Vector2], at: Vector2) -> void:
	var points := PackedVector2Array()
	for p in shape:
		points.append(at + p)
	draw_colored_polygon(points, DARK)
	points.append(points[0])
	draw_polyline(points, BLUE, 2.0, true)
