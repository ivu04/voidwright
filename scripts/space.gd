class_name Space
extends Node3D
## What is outside: the real stars, the Milky Way, the Earth, the Moon and the sun.

const TO_SUN := Vector3(-0.5, -0.8, 0.1)
const TO_EARTH := Vector3(0.72, 0.35, -0.6)
const TO_MOON := Vector3(-0.35, 0.33, -0.88)
const EARTH_DISTANCE := 1.62 # from its centre, in Earth radii

const SKY := "
shader_type sky;
uniform sampler2D stars : filter_linear_mipmap, repeat_enable;
uniform sampler2D star_colors : source_color, filter_linear, repeat_enable;
uniform sampler2D milky_way : source_color, filter_linear, repeat_enable;
uniform sampler2D earth : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D earth_more : filter_linear_mipmap, repeat_enable; // sea, cloud, city lights
uniform vec3 to_sun;
uniform vec3 to_moon;
uniform vec3 to_earth; // direction times distance in Earth radii
uniform mat3 earth_turn;

const float AIR = 1.022; // top of the air we draw

vec2 around(vec3 d) {
	return vec2(atan(d.x, -d.z) / TAU + 0.5, acos(clamp(d.y, -1.0, 1.0)) / PI);
}

// Distance to the near side of a sphere at c, and half the chord through it.
vec2 ball(vec3 d, vec3 c, float r) {
	float b = dot(d, c);
	float gap = r * r - (dot(c, c) - b * b);
	return gap < 0.0 ? vec2(-1.0) : vec2(b - sqrt(gap), sqrt(gap));
}

vec3 planet(vec3 d, vec3 space) {
	vec3 c = to_earth;
	vec2 air = ball(d, c, AIR);
	if (air.x < 0.0) {
		return space;
	}
	vec2 ground = ball(d, c, 1.0);
	vec3 color = space;
	float path = air.y * 2.0;
	vec3 n;
	if (ground.x > 0.0) {
		path = ground.x - air.x;
		n = normalize(d * ground.x - c);
		vec3 m = earth_turn * n;
		vec2 uv = vec2(atan(m.x, -m.z) / TAU + 0.5, acos(clamp(m.y, -1.0, 1.0)) / PI);
		float size = 1.0 / max(dot(-d, n), 0.08);
		float lod = clamp(log2(size) + 0.3, 0.0, 4.0);
		vec3 land = textureLod(earth, uv, lod).rgb;
		vec3 more = textureLod(earth_more, uv, lod).rgb;
		// Clouds stand off the ground, so their shadow falls beside them.
		vec3 lit = normalize(to_sun - n * dot(to_sun, n));
		vec3 s = earth_turn * normalize(n + lit * 0.0035);
		float under = textureLod(earth_more, vec2(atan(s.x, -s.z) / TAU + 0.5, acos(clamp(s.y, -1.0, 1.0)) / PI), lod + 1.0).g;
		float sun = dot(n, to_sun);
		float day = smoothstep(-0.06, 0.22, sun);
		float sea = 1.0 - smoothstep(0.35, 0.65, more.r);
		vec3 low = mix(vec3(1.0, 0.42, 0.18), vec3(1.0), smoothstep(0.0, 0.28, sun)); // sunset colours near the shadow line
		float cloud = smoothstep(0.12, 0.85, more.g);
		vec3 half_way = normalize(to_sun - d);
		float shine = pow(max(dot(n, half_way), 0.0), 170.0) * 0.6 + pow(max(dot(n, half_way), 0.0), 18.0) * 0.04;
		vec3 g = land * 1.15 * (1.0 - 0.45 * smoothstep(0.2, 0.9, under)) + sea * shine * vec3(1.0, 0.9, 0.75) * (1.0 - cloud);
		g = mix(g, vec3(0.86, 0.88, 0.92), cloud);
		color = g * low * day * max(sun * 0.9 + 0.12, 0.0);
		color += vec3(1.0, 0.62, 0.28) * pow(more.b, 1.6) * (1.0 - smoothstep(-0.12, 0.04, sun)) * (1.0 - cloud * 0.8) * 0.55;
	} else {
		n = normalize(d * dot(d, c) - c);
	}
	// Air: thin looking straight down, thick at the edge.
	float sun = dot(n, to_sun);
	float height = ground.x > 0.0 ? 0.0 : (length(d * dot(d, c) - c) - 1.0) / (AIR - 1.0);
	float thick = ground.x > 0.0 ? 1.0 - exp(-path * 7.5) : exp(-height * 4.2) * (1.0 - height);
	vec3 glow = mix(vec3(0.9, 0.35, 0.12), vec3(0.24, 0.5, 1.0), smoothstep(-0.12, 0.16, sun)) * smoothstep(-0.2, 0.25, sun);
	color = color * (1.0 - thick * 0.75) + glow * thick * 0.95;
	return color;
}

void sky() {
	vec3 d = EYEDIR;
	vec2 uv = around(d);
	if (AT_CUBEMAP_PASS) {
		// What shiny things mirror. A soft white room is mixed in, or bare metal would be black.
		vec3 room = vec3(0.10, 0.11, 0.13) * (0.5 + 0.5 * dot(d, to_sun)) + vec3(0.02);
		room += vec3(0.5, 0.48, 0.44) * smoothstep(0.80, 0.97, dot(d, normalize(to_sun + vec3(0.5, 0.2, -0.5))));
		room += vec3(0.16, 0.2, 0.27) * smoothstep(0.7, 0.95, dot(d, normalize(vec3(-0.3, 0.8, 0.5))));
		vec3 all = textureLod(milky_way, uv, 0.0).rgb * 0.4 + room;
		COLOR = planet(d, all) + vec3(6.0) * smoothstep(0.985, 0.995, dot(d, to_sun));
	} else {
		float bright = textureLod(stars, uv, 0.4).r;
		vec3 space = textureLod(milky_way, uv, 0.0).rgb * 0.36;
		space += textureLod(star_colors, uv, 0.0).rgb * pow(bright, 1.7) * 2.4;
		vec2 moon = ball(d, to_moon * 60.0, 0.42);
		if (moon.x > 0.0) {
			vec3 n = normalize(d * moon.x - to_moon * 60.0);
			float spots = textureLod(milky_way, n.xy * 0.13 + 0.3, 0.0).g;
			space = vec3(0.5, 0.49, 0.47) * (0.75 + spots * 2.0) * max(dot(n, to_sun), 0.0) * 1.2;
		}
		float s = dot(d, to_sun);
		float off = acos(clamp(s, -1.0, 1.0));
		space += vec3(1.0, 0.95, 0.88) * (smoothstep(0.0052, 0.0044, off) * 40.0 + 0.012 / (off * off * 90.0 + 0.012) * 0.7 + exp(-off * 16.0) * 0.10);
		COLOR = planet(d, space);
	}
}
"


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-TO_SUN)
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	# Fine enough for the bars of the beams. An angular distance would make their shadows ragged, and costs as many samples again.
	sun.shadow_normal_bias = 1.5
	sun.shadow_bias = 0.04
	sun.directional_shadow_split_1 = 0.02
	sun.directional_shadow_split_2 = 0.08
	sun.directional_shadow_split_3 = 0.3
	sun.directional_shadow_max_distance = 170.0
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	add_child(sun)
	# The Earth is big and bright from here, and lights the night side of things blue.
	var shine := DirectionalLight3D.new()
	shine.basis = Basis.looking_at(-TO_EARTH)
	shine.light_color = Color(0.55, 0.72, 1.0)
	shine.light_energy = 0.32
	shine.light_specular = 0.2
	shine.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	shine.shadow_enabled = true # or it would shine into closed ships
	shine.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	shine.directional_shadow_split_1 = 0.15
	shine.directional_shadow_max_distance = 130.0
	shine.shadow_normal_bias = 1.5
	shine.shadow_bias = 0.06
	add_child(shine)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = _sky()
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.76, 0.88)
	env.ambient_light_energy = 0.16
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		# The full renderer comes out brighter and flatter than the simple one.
		env.tonemap_exposure = 0.62
		env.tonemap_agx_contrast = 1.55
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.18
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.3
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 2.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _sky() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = SKY
	var m := ShaderMaterial.new()
	m.shader = shader
	for map: String in ["stars", "star_colors", "milky_way", "earth_more"]:
		m.set_shader_parameter(map, load("res://sky/%s.png" % map))
	m.set_shader_parameter("earth", load("res://sky/earth.jpg"))
	m.set_shader_parameter("to_sun", TO_SUN.normalized())
	m.set_shader_parameter("to_moon", TO_MOON.normalized())
	m.set_shader_parameter("to_earth", TO_EARTH.normalized() * EARTH_DISTANCE)
	m.set_shader_parameter("earth_turn", _earth_turn(-24.0, -52.0))
	return m


## Turns the globe so that this place on Earth faces us, with north up.
static func _earth_turn(latitude: float, longitude: float) -> Basis:
	var lat := deg_to_rad(latitude)
	var lon := deg_to_rad(longitude)
	var place := Vector3(cos(lat) * sin(lon), sin(lat), -cos(lat) * cos(lon))
	return Basis.looking_at(place) * Basis.looking_at(-TO_EARTH).inverse()
