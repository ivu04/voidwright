shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// The holographic doors: only light, with a slow shimmer running up them.
uniform vec3 color : source_color = vec3(1.0, 0.42, 0.05);
uniform float cover = 0.1;

varying vec3 spot;

void vertex() {
	spot = VERTEX;
}

void fragment() {
	float band = 0.5 + 0.5 * sin(spot.y * 2.2 - TIME * 1.4);
	float lines = 0.85 + 0.15 * sin(spot.y * 60.0);
	float flicker = 0.96 + 0.04 * sin(TIME * 37.0) * sin(TIME * 11.0);
	ALBEDO = color * lines * flicker * (0.8 + 0.35 * band);
	ALPHA = cover;
}
