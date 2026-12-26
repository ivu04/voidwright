class_name ShipLight
extends RefCounted
## A light on a small hard point. It takes its power from the ship by itself. When a cable
## leads from its hard point to a button, the button switches it; otherwise it has a switch
## of its own. A new kind of light needs a line in Parts.DEFS, MOUNTS and MOUNT_ON, in TYPES
## here, and a shape in LightModels.

## What sets each kind apart: how strong it is at full brightness, how far it reaches in
## metres, and how it starts out.
const TYPES := {
	"light_bar": {"energy": 3.2, "reach": 11.0, "start": {"on": true, "color": 0, "bright": 0.6, "mode": "steady"}},
	"light_round": {"energy": 3.0, "reach": 9.0, "start": {"on": true, "color": 0, "bright": 0.6, "mode": "steady"}},
	"light_square": {"energy": 3.4, "reach": 9.0, "start": {"on": true, "color": 1, "bright": 0.6, "mode": "steady"}},
	"beacon": {"energy": 8.0, "reach": 14.0, "start": {"on": true, "color": 2, "bright": 0.8, "mode": "flash"}},
}
const COLORS := [Color("ffdcae"), Color("eef3ff"), Color("ff2417"), Color("ff9420"), Color("22f060"), Color("3b86ff"), Color("ae6bff")]
const COLOR_NAMES := ["Warm white", "White", "Red", "Amber", "Green", "Blue", "Violet"]
const RED := 2
const GREEN := 4
const MODES := {
	"steady": ["Steady", "Always the same"],
	"blink": ["Blink", "On and off, once a second"],
	"flash": ["Flash", "Two short flashes, then a pause"],
}
const FAINTEST := 0.05
const GAP := 0.14 # metres from the hard point to where its light starts
const APART := 1.3 # metres of a light bar that share one light

const FLARE := "
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
instance uniform vec4 glow : source_color = vec4(1.0);
varying float seen;
void vertex() {
	// Never smaller than a few pixels, so that the lights of a ship can be made out from afar.
	vec4 middle = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float away = length(middle.xyz);
	float wide = max(0.3, away * 0.014);
	middle.xyz *= max(away - 0.25, 0.05) / max(away, 0.05); // in front of the lens
	POSITION = PROJECTION_MATRIX * (middle + vec4(VERTEX.xy * wide, 0.0, 0.0));
	vec3 out_way = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
	seen = smoothstep(-0.25, 0.35, dot(out_way, normalize(-middle.xyz))) * smoothstep(0.6, 4.0, away) * (1.0 - smoothstep(500.0, 900.0, away));
}
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float k = pow(max(1.0 - d, 0.0), 3.0) * 0.8 + smoothstep(0.16, 0.04, d) * 0.9;
	ALBEDO = glow.rgb * k * glow.a * seen;
}
"

static var _paints := {}
static var _flare: ShaderMaterial
static var _quad: QuadMesh


static func is_light(type: String) -> bool:
	return TYPES.has(type)


static func clean(type: String, data: Variant) -> Dictionary:
	var out: Dictionary = TYPES[type].start.duplicate()
	if data is Dictionary:
		if data.get("on") is bool:
			out.on = data.on
		if data.get("color") is float or data.get("color") is int:
			out.color = clampi(int(data.color), 0, COLORS.size() - 1)
		if data.get("bright") is float or data.get("bright") is int:
			out.bright = clampf(float(data.bright), FAINTEST, 1.0)
		if MODES.has(data.get("mode")):
			out.mode = data.mode
	return out


## How much of its light a lamp gives at a moment, 0 or 1. All that blink the same way do so together.
static func beat(mode: String, now: float) -> float:
	match mode:
		"blink":
			return 1.0 if fposmod(now, 1.0) < 0.5 else 0.0
		"flash":
			var t := fposmod(now, 1.4)
			return 1.0 if t < 0.09 or (t > 0.2 and t < 0.29) else 0.0
	return 1.0


## Where the light of a part comes from, in the part.
static func spots(part: Part) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var count := maxi(roundi(part.size.x / APART), 1) if part.type == "light_bar" else 1
	for i in count:
		out.append(Vector3(((i + 0.5) / count - 0.5) * part.size.x, 0, -part.size.z / 2.0 - GAP))
	return out


## Makes the lens and the lights of a part, and shows it lit (1), dark (0) or in between.
static func dress(part: Part, level: float) -> void:
	if part.node == null:
		return
	var lens: MeshInstance3D = part.node.get_node_or_null("lens")
	if lens == null:
		lens = MeshInstance3D.new()
		lens.name = "lens"
		lens.mesh = LightModels.lens(part.type, part.size)
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.node.add_child(lens)
		var flare := MeshInstance3D.new()
		flare.name = "flare"
		flare.mesh = _flare_quad()
		flare.material_override = _flare
		flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flare.extra_cull_margin = 14.0 # it grows with the distance
		flare.position.z = -part.size.z / 2.0
		part.node.add_child(flare)
	lens.material_override = paint(part.setup.color, part.setup.bright if level > 0.0 else 0.0)
	var color: Color = COLORS[part.setup.color]
	var flare: MeshInstance3D = part.node.get_node("flare")
	flare.visible = level > 0.0 and part.type != "light_bar"
	flare.set_instance_shader_parameter("glow", Color(color, 0.3 + 0.7 * part.setup.bright))
	part.live["level"] = level


## The lights themselves. Only ships in the game world have them, and only while they are lit.
static func shine(part: Part, level: float) -> void:
	if part.node == null:
		return
	var old: Array = part.live.get("lamps", [])
	old = old.filter(func(l: Variant) -> bool: return is_instance_valid(l) and l.get_parent() == part.node)
	if level <= 0.0:
		for lamp: OmniLight3D in old:
			lamp.visible = false
		part.live["lamps"] = old
		return
	var places := spots(part)
	while old.size() < places.size():
		var lamp := OmniLight3D.new()
		lamp.position = places[old.size()]
		lamp.omni_range = TYPES[part.type].reach
		lamp.omni_attenuation = 1.3
		lamp.light_specular = 0.6
		lamp.light_size = 0.0
		lamp.shadow_bias = 0.06
		lamp.shadow_normal_bias = 1.2
		lamp.omni_shadow_mode = OmniLight3D.SHADOW_CUBE
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 90.0
		lamp.distance_fade_length = 30.0
		part.node.add_child(lamp)
		old.append(lamp)
	for lamp: OmniLight3D in old:
		lamp.light_color = COLORS[part.setup.color]
		lamp.light_energy = strength(part) * level / places.size() * (1.35 if places.size() > 1 else 1.0)
		lamp.visible = true
	part.live["lamps"] = old


## How bright a light is when it is lit.
static func strength(part: Part) -> float:
	var long := clampf(part.size.x / 1.2, 0.5, 2.5) if part.type == "light_bar" else 1.0
	return TYPES[part.type].energy * part.setup.bright * long


static func paint(color: int, bright: float) -> Material:
	var key := [color, snappedf(bright, 0.05)]
	if not _paints.has(key):
		var m := StandardMaterial3D.new()
		var c: Color = COLORS[color]
		m.albedo_color = c.lerp(Color.WHITE, 0.25).darkened(0.35) if bright <= 0.0 else c
		m.roughness = 0.25
		if bright > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 1.2 + 4.0 * bright
		_paints[key] = m
	return _paints[key]


static func _flare_quad() -> QuadMesh:
	if _quad == null:
		_quad = QuadMesh.new()
		_flare = ShaderMaterial.new()
		_flare.shader = Shader.new()
		_flare.shader.code = FLARE
	return _quad
