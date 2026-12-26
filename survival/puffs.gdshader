shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// Soft flat clouds of dust that always face the eye, spread through the height of a region of the belt. Each is as
// wide and as high as a flattened ball of dust would look from there, so the belt keeps its thickness from
// every side. See also dust.gdshader, which draws the bands that are seen from above.
// INSTANCE_CUSTOM: half the width in metres, half the height over half the width, where in the noise, how dense.

uniform vec4 color : source_color = vec4(0.62, 0.56, 0.48, 1.0);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D behind : hint_depth_texture, filter_nearest;

varying vec2 across;
varying float seed;
varying float dense;
varying float wide;

void vertex() {
	vec3 middle = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 plane = normalize((MODELVIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	float far = length(middle);
	vec3 to = middle / max(far, 1.0);
	wide = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.z;
	float above = abs(dot(plane, to));
	vec3 right = cross(plane, to);
	right = length(right) > 0.01 ? normalize(right) : vec3(1.0, 0.0, 0.0);
	vec3 up = cross(to, right);
	float high = wide * sqrt(above * above + INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.y * (1.0 - above * above));
	across = VERTEX.xy;
	// You never fly through one: it thins out before you get there.
	dense = INSTANCE_CUSTOM.w * smoothstep(wide * 1.1, wide * 3.5, far);
	// From the side the far ones would close up to a bright line, so there each is higher and fainter.
	float least = far * 0.075 * pow(1.0 - above, 4.0);
	if (high < least) {
		dense *= pow(high / least, 0.8);
		high = least;
	}
	VERTEX = dense > 0.0 ? middle + right * across.x * wide + up * across.y * high : vec3(0.0);
	NORMAL = -to;
}

void fragment() {
	float edge = max(1.0 - dot(across, across), 0.0);
	float wisps = texture(noise, across * 0.23 + vec2(seed, seed * 7.3)).r;
	float dust = edge * edge * mix(0.35, 1.3, smoothstep(0.25, 0.75, wisps));
	// Asteroids stand in it, without a line where they cut it.
	vec4 there = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(behind, SCREEN_UV).r, 1.0);
	float room = there.w <= 0.0000001 ? 1.0 : clamp((there.z / -there.w + VERTEX.z) / (wide * 0.5), 0.0, 1.0);
	ALBEDO = color.rgb;
	ALPHA = clamp(dense * dust * room, 0.0, 1.0);
}
