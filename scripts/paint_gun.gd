class_name PaintGun
extends Node3D
## What the paint gun does in the astronaut's hand: it paints whatever plate or beam you point
## it at while you hold the button. What is in it is in Coat, and chosen in PaintMenu.

const REACH := 7.0
const EVERY := 0.09 # seconds between two pieces
const NOZZLE := Vector3(0, 0.066, -0.235)

const MIST := "
shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_disabled;
uniform vec4 paint : source_color = vec4(1.0);
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}
void fragment() {
	ALBEDO = paint.rgb;
	// Particles that are not out yet are there already, in black.
	ALPHA = COLOR.a * COLOR.r * smoothstep(0.5, 0.0, length(UV - 0.5));
}
"

var spraying := false
var tip := ""

var _mist := CPUParticles3D.new()
var _paint := ShaderMaterial.new()
var _bottle := StandardMaterial3D.new()
var _wait := 0.0
var _hiss := 0.0


func _ready() -> void:
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * 0.09
	_paint.shader = Shader.new()
	_paint.shader.code = MIST
	puff.material = _paint
	_mist.mesh = puff
	_mist.emitting = false
	_mist.local_coords = false
	_mist.amount = 60
	_mist.lifetime = 0.35
	_mist.direction = Vector3.FORWARD
	_mist.spread = 7.0
	_mist.gravity = Vector3.ZERO
	_mist.initial_velocity_min = 5.0
	_mist.initial_velocity_max = 8.0
	_mist.scale_amount_min = 0.4
	_mist.scale_amount_max = 1.6
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.25))
	grow.add_point(Vector2(1, 3.0))
	_mist.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.35))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	_mist.color_ramp = fade
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mist)


## Shows the colour that is in it: in the bottle, and in what comes out.
func fill(model: MeshInstance3D) -> void:
	var c: Color = Coat.FAR[Coat.material] if Coat.material >= 0 else Color(0.75, 0.78, 0.8, 0.25) if Coat.bare else Coat.color
	if _bottle.albedo_color != c or model.get_surface_override_material_count() > 0 and not model.has_meta("filled"):
		_bottle.albedo_color = c
		_bottle.roughness = 0.3
		_bottle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
		_paint.set_shader_parameter("paint", Color(c, 1.0))
		for i in model.mesh.get_surface_count():
			if model.mesh.surface_get_material(i).resource_name == "a_paint":
				model.set_surface_override_material(i, _bottle)
		model.set_meta("filled", true)


func step(delta: float, flight: Flight, eye: Vector3, dir: Vector3, trigger: bool, press: bool) -> void:
	_wait -= delta
	_hiss -= delta
	spraying = trigger
	tip = "Hold  %s%s      Right click  colours and materials" % ["paint" if Coat.material < 0 else "change to %s:" % Coat.title(), " the whole ship" if Coat.whole_ship else "" if Coat.material < 0 else " one piece"]
	if not trigger:
		return
	if _hiss <= 0.0:
		_hiss = 0.22
		flight.sound.play_close("spray", -6.0, randf_range(0.95, 1.05))
	var found := flight.first_hit(eye, dir, REACH)
	if found.is_empty() or _wait > 0.0:
		return
	var ship: Ship = found.ship
	var hit := ship.pick(eye, dir)
	if hit.is_empty() or not hit.part == found.part:
		return
	if press and Input.is_key_pressed(KEY_CTRL):
		if Coat.pick_up(hit.part, hit.normal):
			flight.message.emit("Took this %s into the paint gun" % ("colour" if Coat.material < 0 else "material"))
		return
	if press and not Coat.works_on(hit.part):
		flight.message.emit(Coat.refusal())
	if Coat.whole_ship and not press:
		return # one click does it all
	_wait = EVERY
	Coat.spray(ship, hit.part, hit.normal)


func rest() -> void:
	spraying = false


## `hand` is where the gun is drawn.
func draw(shown: bool, hand: Transform3D) -> void:
	_mist.emitting = shown and spraying
	if shown:
		global_transform = hand * Transform3D(Basis(), NOZZLE)
