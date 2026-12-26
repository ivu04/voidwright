shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// The haze of the belt: soft clouds around the eye, in a box that goes with it, see specks.gd. Each faces the
// eye, and thins out before you are in it. See puffs.gdshader for the dust that is seen from further off.

uniform float box = 5000.0;
uniform vec3 eye;
uniform vec3 drift; // where the eye is among them
uniform float dense = 1.0;
uniform vec4 color : source_color = vec4(0.62, 0.56, 0.48, 1.0);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D behind : hint_depth_texture, filter_nearest;

varying vec2 across;
varying float seed;
varying float much;
varying float wide;

void vertex() {
	vec3 at = mod(MODEL_MATRIX[3].xyz - eye - drift, box) - box * 0.5;
	float far = length(at);
	wide = length(MODEL_MATRIX[0].xyz);
	seed = fract(float(INSTANCE_ID) * 0.61803399);
	much = 0.13 * dense * smoothstep(wide * 0.1, wide * 1.2, far) * smoothstep(box * 0.5, box * 0.3, far);
	vec3 middle = mat3(VIEW_MATRIX) * at;
	vec3 to = middle / max(far, 1.0);
	vec3 right = cross(vec3(0.0, 1.0, 0.0), to);
	right = length(right) > 0.01 ? normalize(right) : vec3(1.0, 0.0, 0.0);
	across = VERTEX.xy;
	VERTEX = much > 0.0005 ? middle + (right * across.x + cross(to, right) * across.y) * wide : vec3(0.0);
	NORMAL = -to;
}

void fragment() {
	float edge = max(1.0 - dot(across, across), 0.0);
	float wisps = texture(noise, across * 0.21 + vec2(seed, seed * 7.3)).r;
	float dust = edge * edge * mix(0.55, 1.15, smoothstep(0.25, 0.75, wisps));
	// Asteroids and ships stand in it, without a line where they cut it.
	vec4 there = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(behind, SCREEN_UV).r, 1.0);
	float room = there.w <= 0.0000001 ? 1.0 : clamp((there.z / -there.w + VERTEX.z) / (wide * 0.5), 0.0, 1.0);
	ALBEDO = color.rgb;
	ALPHA = clamp(much * dust * room, 0.0, 1.0);
}
