class_name Tether
extends Node3D
## The yellow energy tether. It comes out of the post on the landing pad. Somebody takes its
## plug to the access port of a ship, and from then on the station can reach what that port
## has a pipe to: storage and fuel tanks. It is a child of the station and works in its space.

signal lost(why: String)

const OUTLET := Vector3(27.5, 0.8, -21.6) # the nozzle of the hose post
const WAY := Vector3.LEFT # it looks over the pad
const LONGEST := 48.0 # metres. Further than that it comes loose
const TAKES := ["access", "chest"] # parts it can be plugged into
const SLOT := Vector3(0, -0.235, -0.11) # of an access port: the slot below its screen
const RETURN := 0.7 # seconds to be reeled in
const HELD := Vector3(0.0, 0.03, -0.12) # in the hand, from the palm

var carried := false
var ship: Ship # what it is plugged into, or null
var port: Part

var _astronaut: Astronaut
var _back := 1.0 # how far it is reeled in
var _from := Transform3D() # where it was let go of
var _live := 0.0
var _plug := Node3D.new()
var _tube := MeshInstance3D.new()
var _paint := ShaderMaterial.new()


func _init(astronaut: Astronaut) -> void:
	_astronaut = astronaut


func _ready() -> void:
	process_priority = 50 # after the astronaut and the ships are where they are drawn
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_paint.shader = preload("res://survival/tether.gdshader")
	_tube.mesh = _pipe()
	_tube.material_override = _paint
	_tube.custom_aabb = AABB(Vector3.ONE * -120.0, Vector3.ONE * 240.0)
	add_child(_tube)
	for piece: Array in [["a_yellow", 0.05, 0.13, 0.065], ["a_dark", 0.056, 0.03, 0.0], ["a_dark", 0.04, 0.05, 0.15], ["a_steel", 0.034, 0.05, -0.02]]:
		var m := MeshInstance3D.new()
		var rod := CylinderMesh.new()
		rod.top_radius = piece[1]
		rod.bottom_radius = piece[1]
		rod.height = piece[2]
		m.mesh = rod
		m.material_override = Looks.paint(piece[0])
		m.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0, piece[3]))
		_plug.add_child(m)
	add_child(_plug)


static func _pipe() -> Mesh:
	const LONG := 72
	const AROUND := 10
	var points := PackedVector3Array()
	var spots := PackedVector2Array()
	var faces := PackedInt32Array()
	for n in LONG + 1:
		for s in AROUND + 1:
			points.append(Vector3(s, n, 0))
			spots.append(Vector2(float(s) / AROUND, float(n) / LONG))
			if n < LONG and s < AROUND:
				var k := n * (AROUND + 1) + s
				faces.append_array([k, k + 1, k + AROUND + 1, k + 1, k + AROUND + 2, k + AROUND + 1])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = points
	data[Mesh.ARRAY_TEX_UV] = spots
	data[Mesh.ARRAY_INDEX] = faces
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return out


# --- What is done with it --------------------------------------------------------------

func at_home() -> bool:
	return not carried and ship == null


func take() -> void:
	carried = true
	_astronaut.tools.carrying = true


## Whether it goes into this part.
static func fits(part: Part) -> bool:
	return part.type in TAKES


func plug(into: Ship, part: Part) -> void:
	_drop()
	ship = into
	port = part


## Lets go of it, or pulls it out: the post reels it in.
func release() -> void:
	if at_home():
		return
	_from = _plug.transform
	_back = 0.0
	_drop()
	ship = null
	port = null


func _drop() -> void:
	carried = false
	_astronaut.tools.carrying = false


func _exit_tree() -> void:
	_astronaut.tools.carrying = false


## Every physics step: lets go when it can't hold on any longer.
func step(ships: Array) -> void:
	if carried:
		if _astronaut.seated():
			release()
		elif to_local(_astronaut.global_position).distance_to(OUTLET) > LONGEST:
			release()
			lost.emit("The tether is not that long: it slipped out of your hand")
	elif port:
		if not is_instance_valid(ship) or not ship.parts.has(port): # the ship broke, or became part of another
			var now := ships.filter(func(s: Ship) -> bool: return s.parts.has(port))
			if now.is_empty():
				release()
				lost.emit("The tether lost its access port")
				return
			ship = now[0]
		if to_local(ship.to_global(port.xform.origin)).distance_to(OUTLET) > LONGEST:
			release()
			lost.emit("The ship pulled the tether out")


# --- Looks -----------------------------------------------------------------------------

func _process(delta: float) -> void:
	var home := Transform3D(Basis.looking_at(WAY, Vector3.UP), OUTLET + WAY * 0.12)
	var tail := Vector3.ZERO # which way the tether leaves the plug
	if carried:
		var hand := _astronaut.hand_transform() if _astronaut.outside() else _astronaut.eye_transform() * Transform3D(Basis(), Tools.HOLD)
		_plug.global_transform = hand * Transform3D(Basis(), Tools.PALM + HELD)
		tail = _plug.basis.z * 0.5 + Vector3(0, -0.8, 0) + _plug.basis.x * 0.5
	elif port and is_instance_valid(ship):
		_plug.global_transform = (ship.get_global_transform_interpolated() * port.xform * Transform3D(Basis(Vector3.UP, PI), SLOT)).orthonormalized()
		tail = _plug.basis.z
	else:
		_back = minf(_back + delta / RETURN, 1.0)
		_plug.transform = _from.interpolate_with(home, smoothstep(0.0, 1.0, _back)) if _back < 1.0 else home
		tail = -WAY
	for m: MeshInstance3D in _plug.get_children():
		m.layers = Tools.ONLY_TOOLS if carried and not _astronaut.outside() else 1
	_live = move_toward(_live, 1.0 if port else 0.0, delta * 1.5)
	var end := _plug.transform * Vector3(0, 0, 0.17)
	var far := OUTLET.distance_to(end)
	_tube.visible = far > 0.35
	if not _tube.visible:
		return
	var reach := clampf(far * 0.35, 0.05, 5.0)
	var slack := Vector3(0, -minf(far * 0.1, 1.6), 0)
	_paint.set_shader_parameter("a", OUTLET - WAY * 0.1)
	_paint.set_shader_parameter("b", OUTLET + WAY * reach + slack)
	_paint.set_shader_parameter("c", end + tail.normalized() * minf(reach, 1.6) + slack * 0.6)
	_paint.set_shader_parameter("d", end)
	_paint.set_shader_parameter("far", far)
	_paint.set_shader_parameter("live", _live)
