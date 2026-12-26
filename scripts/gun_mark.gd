class_name GunMark
extends Control
## Where the swivel guns of a pilot aim: a ring where the mouse points, and a dot for each
## gun where it points now. The ring is bright once one of them is there.

const COLOR := Color(1.0, 0.72, 0.25)
const DARK := Color(0.02, 0.03, 0.04, 0.75)
const THERE := 0.02 # radians

var _place := Vector3.INF
var _guns: Array[Vector3] = [] # where each one points
var _ready_now := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func update(f: Flight) -> void:
	var ship := f.flown()
	visible = ship != null and ship.weapon in Swivel.TYPES and not f.astronaut.roaming
	if not visible:
		return
	var place := Swivel.pointed(f, ship)
	var smooth := ship.get_global_transform_interpolated() * ship.global_transform.affine_inverse() # to where the picture shows the ship
	_place = smooth * place
	_guns.clear()
	_ready_now = false
	for gun in ship.swivels(ship.weapon):
		var from := ship.global_transform * Swivel.muzzle(gun)
		var way := ship.global_basis * Swivel.aim(gun)
		_guns.append(smooth * (from + way * from.distance_to(place)))
		_ready_now = _ready_now or way.angle_to(place - from) < THERE
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not _place.is_finite() or camera.is_position_behind(_place):
		return
	var at := camera.unproject_position(_place)
	var color := Color(COLOR, 1.0 if _ready_now else 0.5)
	draw_arc(at, 15.0, 0, TAU, 40, DARK, 5.0, true)
	draw_arc(at, 15.0, 0, TAU, 40, color, 2.0, true)
	for place in _guns:
		if not camera.is_position_behind(place):
			var dot := camera.unproject_position(place)
			draw_circle(dot, 4.0, DARK)
			draw_circle(dot, 2.5, COLOR)
