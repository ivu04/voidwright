shader_type spatial;
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
// What is still to be printed: only light, above the layer the robots are at.
uniform vec4 print_plane;
uniform float strength = 1.0;
uniform vec3 color : source_color = vec3(0.25, 0.72, 1.0);

varying vec3 world_spot;

void vertex() {
	world_spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float over = dot(world_spot, print_plane.xyz) - print_plane.w;
	if (over < 0.0) {
		discard;
	}
	float height = dot(world_spot, print_plane.xyz);
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.2);
	float lines = 0.55 + 0.45 * smoothstep(0.35, 0.65, abs(fract(height * 14.0 - TIME * 0.25) - 0.5) * 2.0);
	float sweep = smoothstep(0.35, 0.0, abs(fract(height * 0.11 - TIME * 0.22) - 0.5) * 9.0);
	float flicker = 0.93 + 0.07 * sin(TIME * 41.0) * sin(TIME * 13.0);
	ALBEDO = color * (0.05 + edge * 0.55 + sweep * 0.12) * lines * flicker * strength;
	ALPHA = 1.0;
}
