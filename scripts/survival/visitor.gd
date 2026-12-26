class_name Visitor
extends Node3D
## Somebody who walks around in a station. A child of the station, with the origin where that of
## an astronaut is. What they are here for is in `errands`, see Visitors.

const SPEED := 1.5 # m/s
const SOLES := 0.83 # from the floor to the origin
const VISIBLE := 220.0
const ROOM := 1.1 # metres they stay away from you
const PATIENCE := 4.0 # seconds they wait for you to step aside

var title := ""
var suit := "orange"
var errands: Array[Dictionary] = [] # {"to": place, "look": place, "time": seconds there, "do": Callable or not, "lost": what to call if there is no way}
var talking := false
var carrying := false:
	set(on):
		carrying = on
		if _box:
			_box.visible = on
var goods := {} # {"id", "count", "price"}: what they sell to you
var wish := {} # and what they would buy from you

var _way := PackedVector3Array()
var _going := false # there is a way for the first errand
var _time := 0.0
var _blocked := 0.0
var _stride := 0.0
var _pace := 0.0
var _limbs := {}
var _box: MeshInstance3D

static var _paints := {}


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for limb: Array in [["body", "body"], ["left_upper", "upper"], ["right_upper", "upper"], ["left_fore", "fore"], ["right_fore", "fore"], ["left_hand", "hand_l"], ["right_hand", "hand_r"],
			["left_thigh", "thigh"], ["right_thigh", "thigh"], ["left_shin", "shin"], ["right_shin", "shin"]]:
		var m := MeshInstance3D.new()
		m.mesh = Looks.mesh("astronaut", limb[1])
		m.visibility_range_end = VISIBLE
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i, _paint(suit, m.mesh.surface_get_material(i)))
		add_child(m)
		_limbs[limb[0]] = m
	_box = MeshInstance3D.new()
	_box.mesh = Station.piece(["crate_teal", "crate_red", "crate_grey"].pick_random())
	_box.transform = Transform3D(Basis().scaled(Vector3.ONE * 0.36), Vector3(0, -0.12, -0.42))
	_box.set_instance_shader_parameter("turn", Vector4(0, 0, 0, 1))
	_box.visible = carrying
	add_child(_box)
	_pose()


## The suit and the cloth in the colours of whoever wears it.
static func _paint(suit_name: String, look: Material) -> Material:
	var name := look.resource_name
	if name != "tex_suit" and not name.begins_with("tex_cloth"):
		return look
	var key := suit_name + name
	if not _paints.has(key):
		_paints[key] = look.duplicate()
		_paints[key].albedo_color = Crew.SUITS[suit_name][0 if name == "tex_suit" else 1]
	return _paints[key]


## Finds the way again, because the station has changed.
func lose_way() -> void:
	_going = false


## `me`: where the player is, in the space of the station.
func step(delta: float, paths: StationPaths, me: Vector3, parked: Callable) -> void:
	var wanted := 0.0
	if talking:
		_face(me, delta)
	elif not errands.is_empty():
		var errand := errands[0]
		if not _going:
			_way = paths.way(position, errand.to, errand.get("near", 0.8), parked.call())
			_going = true
			_time = errand.get("time", 0.0)
			if _way.is_empty():
				errands.pop_front()
				_going = false
				if errand.has("lost"):
					errand.lost.call()
				_animate(0.0, delta)
				return
		if not _way.is_empty():
			var to := _way[0] - position
			to.y = 0.0
			var gap := Vector3(me.x - position.x, 0, me.z - position.z)
			if gap.length() < ROOM and absf(me.y - position.y) < 1.5 and gap.dot(to) > 0.0 and _blocked < PATIENCE:
				_blocked += delta
				_face(me, delta)
			else:
				_blocked = maxf(_blocked - delta * 0.3, 0.0)
				var far := SPEED * delta
				if to.length() <= far:
					position.x = _way[0].x
					position.z = _way[0].z
					_way.remove_at(0)
				else:
					position += to.normalized() * far
					_face(position + to, delta)
				wanted = 1.0
		else:
			_time -= delta
			if errand.has("look"):
				_face(errand.look, delta)
			if _time <= 0.0:
				errands.pop_front()
				_going = false
				if errand.has("do"):
					errand.do.call()
	position.y = lerpf(position.y, paths.floor_at(position) + SOLES, 1.0 - exp(-10.0 * delta))
	_animate(wanted, delta)


func _face(at: Vector3, delta: float) -> void:
	var to := Vector3(at.x - position.x, 0, at.z - position.z)
	if to.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), 1.0 - exp(-7.0 * delta))


func _animate(wanted: float, delta: float) -> void:
	var before := _pace
	_pace = move_toward(_pace, wanted, delta * 4.0)
	_stride += SPEED * delta * 3.6 * _pace
	if _pace > 0.0 or before > 0.0 or carrying:
		_pose()


## As Astronaut._pose() does it.
func _pose() -> void:
	var swing := sin(_stride) * _pace
	for side: float in [-1.0, 1.0]:
		var name := "right" if side > 0.0 else "left"
		var step_now := swing * side
		var thigh := Transform3D(Basis(Vector3.RIGHT, step_now * 0.45), Astronaut.HIP * Vector3(side, 1, 1))
		_limbs[name + "_thigh"].transform = thigh
		_limbs[name + "_shin"].transform = thigh * Transform3D(Basis(Vector3.RIGHT, -maxf(-step_now, 0.0) * 0.7 - 0.06), Vector3(0, -Astronaut.THIGH, 0))
		var shoulder := Astronaut.SHOULDER * Vector3(side, 1, 1)
		var hand := shoulder + Vector3(side * 0.07, -0.48, -0.08 - step_now * 0.2)
		if carrying:
			hand = Vector3(side * 0.25, -0.02, -0.40)
		var bones := Astronaut.arm(shoulder, hand, side)
		_limbs[name + "_upper"].transform = bones[0]
		_limbs[name + "_fore"].transform = bones[1]
		_limbs[name + "_hand"].transform = bones[2]
