shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The fine dust of one region of the belt, on a flat ring: what makes the belt show from far away.
// It is flat, so it fades where the eye is close to it, and from the side, where puffs.gdshader takes over.

uniform float from = 1000.0;
uniform float to = 2000.0;
uniform float thick = 100.0;
uniform vec4 color : source_color = vec4(0.62, 0.56, 0.48, 0.4);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

varying vec3 place;
varying vec3 eye;

void vertex() {
	place = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	float r = length(place.xz);
	float across = (r - from) / (to - from);
	float turn = atan(place.z, place.x) / TAU;
	float edge = smoothstep(0.0, 0.22, across) * smoothstep(1.0, 0.78, across);
	float bands = texture(noise, vec2(r / 13000.0, 0.37)).r;
	float clouds = texture(noise, vec2(turn * round(r > 0.0 ? TAU * to / 20000.0 : 1.0), r / 20000.0)).r;
	float dust = edge * mix(0.35, 1.0, bands) * mix(0.25, 1.0, smoothstep(0.25, 0.75, clouds));
	vec3 way = place - eye;
	float far = length(way);
	float above = abs(way.y) / far;
	float slant = clamp(0.22 / max(above, 0.02), 0.6, 1.5) * smoothstep(0.03, 0.3, above);
	float near = smoothstep(thick * 1.5, thick * 9.0 + 900.0, far);
	ALBEDO = color.rgb;
	ALPHA = clamp(color.a * dust * slant * near, 0.0, 0.6);
}
