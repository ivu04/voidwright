class_name Specks
extends Node3D
## The particles of the belt around the eye, so that you see how you move: grit that streams past close by, and
## haze, soft clouds that you fly through. Each is one box of them that goes on for ever: what leaves
## it on one side comes in on the other. The shaders move them all, see survival/specks.gdshader and
## survival/haze.gdshader. They hit nothing. Both can be switched off, see Options.

const GRIT := 3000
const GRIT_BOX := 300.0 # metres along a side
const HAZE := 70
const HAZE_BOX := 5000.0
const BLUR := 1.0 / 50.0 # seconds: a speck is drawn as long as the way it goes in this time

var belt: Belt
var grit := MultiMeshInstance3D.new()
var haze := MultiMeshInstance3D.new()
var _was := Vector3.ZERO # where the eye was
var _drift := [Vector3.ZERO, Vector3.ZERO] # where the eye is in the box of grit, and in that of haze
var _dense := 0.0
var _rush := Vector3.ZERO # m/s among them


func _init() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var stone := SphereMesh.new()
	stone.radial_segments = 4
	stone.rings = 1
	stone.radius = 1.0
	stone.height = 1.5
	_fill(grit, stone, GRIT, preload("res://survival/specks.gdshader"), GRIT_BOX)
	for i in GRIT:
		var turn := Basis(Quaternion(dice.randfn(), dice.randfn(), dice.randfn(), dice.randfn()).normalized())
		var size := 0.04 + 0.22 * pow(dice.randf(), 4.0)
		grit.multimesh.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * size), Vector3(dice.randf(), dice.randf(), dice.randf()) * GRIT_BOX))
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_fill(haze, quad, HAZE, preload("res://survival/haze.gdshader"), HAZE_BOX)
	for i in HAZE:
		haze.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * dice.randf_range(500.0, 1300.0)), Vector3(dice.randf(), dice.randf(), dice.randf()) * HAZE_BOX))
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100 # once the camera is where it will be
	visible = false


func _fill(node: MultiMeshInstance3D, mesh: Mesh, many: int, shader: Shader, box: float) -> void:
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = many
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("box", box)
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(-Vector3.ONE * box * 0.7, Vector3.ONE * box * 1.4)
	add_child(node)


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or not belt.flight.active or not (Options.grit or Options.haze):
		visible = false
		return
	var eye := camera.global_position
	_dense = lerpf(_dense, belt.dust_at(eye), minf(delta * 1.5, 1.0))
	visible = _dense > 0.01
	var moved := eye - _was
	_was = eye
	if not visible:
		return
	if moved.length() < GRIT_BOX: # and not the whole world, back to its origin
		moved -= Orbits.flow(eye) * delta
		_drift[0] = (_drift[0] + moved).posmod(GRIT_BOX)
		_drift[1] = (_drift[1] + moved).posmod(HAZE_BOX)
		_rush = _rush.lerp(moved / maxf(delta, 0.001), minf(delta * 12.0, 1.0))
	global_transform = Transform3D(Basis(), eye)
	grit.visible = Options.grit
	haze.visible = Options.haze
	var me := belt.flight.astronaut
	var inside: Ship = me.seat_ship if me.seated() else me.ship
	var paint: ShaderMaterial = grit.material_override
	paint.set_shader_parameter("eye", eye)
	paint.set_shader_parameter("drift", _drift[0])
	paint.set_shader_parameter("dense", _dense)
	paint.set_shader_parameter("rush", (_rush * BLUR).limit_length(5.0))
	paint.set_shader_parameter("clear", inside.radius() + 3.0 if is_instance_valid(inside) and not inside is BigRock else 2.0) # none in the rooms of a ship
	paint = haze.material_override
	paint.set_shader_parameter("eye", eye)
	paint.set_shader_parameter("drift", _drift[1])
	paint.set_shader_parameter("dense", _dense)
	paint.set_shader_parameter("noise", Belt._clouds)
