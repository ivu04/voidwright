shader_type spatial;
// The big asteroid. UV holds (heat, scorch) where it was cut, see Chunk.
#include "res://survival/ground.gdshaderinc"
#include "res://shaders/ores.gdshaderinc"

const int VEINS = 12;
uniform float clock;
uniform vec4 veins[VEINS]; // place and radius, see Ore
uniform int vein_kinds[VEINS];
uniform sampler2D rock_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rock_bend : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform samplerCube shape : filter_linear_mipmap; // which way the ground faces, and its height
uniform samplerCube tone : filter_linear; // how bright it is; the white salt of Ceres is above 0.6
uniform float low; // the height where the map is 0
uniform float span;
uniform float dusty;
instance uniform vec3 part_size = vec3(1.0);
instance uniform vec3 part_shift = vec3(0.0); // for loose shards, whose mesh is centred

varying vec3 spot;
varying vec3 out_normal;

void vertex() {
	spot = VERTEX + part_shift;
	out_normal = NORMAL;
}

void fragment() {
	vec3 flat_n = normalize(out_normal);
	vec4 s = textureLod(shape, spot, 0.0);
	vec3 ground = normalize(s.xyz * 2.0 - 1.0);
	float level = s.a * span + low;
	// Untouched ground is rounded off; cuts and broken faces stay as they are.
	float skin = smoothstep(3.5, 2.0, abs(length(spot) - level)) * smoothstep(0.72, 0.86, dot(flat_n, ground)) * step(UV.y, 0.01);
	vec3 n = normalize(mix(flat_n, ground, skin));
	vec3 k = sides(n);
	vec3 close = press(rock_map, spot, k, 9.0).rgb;
	vec3 fine = press(rock_map, spot + 3.7, k, 2.3).rgb;
	vec3 wide = press(rock_map, spot + 11.0, k, 47.0).rgb;
	vec3 region = press(rock_map, spot + 31.0, k, 173.0).rgb;
	float light = textureLod(tone, spot, 0.0).r;
	float dust = clamp(wide.g * 2.6 + region.g * 2.6 - 0.62, 0.0, 1.0) * dusty;
	vec3 c = mix(vec3(0.050, 0.047, 0.045), vec3(0.135, 0.124, 0.112), dust) * (0.35 + close.g * 2.6) * (0.7 + fine.g * 1.5);
	c *= mix(1.0, light / 0.42, 0.8);
	float salt = smoothstep(0.62, 0.95, light + (fine.g - 0.2) * 0.5) * skin;
	c = mix(c, vec3(0.62, 0.61, 0.57) * (0.7 + close.g * 1.2), salt);
	c = mix(c * 0.7, c, skin); // fresh rock is darker
	float cave = smoothstep(1.5, 6.0, level - length(spot)) * step(UV.y, 0.01); // frost deep down, so that a lamp finds the walls
	c = mix(c, vec3(0.20, 0.215, 0.23) * (0.35 + close.g * 2.0 + fine.g * 0.8), cave * (0.35 + 0.65 * smoothstep(0.12, 0.30, wide.g + region.g * 0.5)));
	vec3 bend = press_bend(rock_bend, spot, n, k, 9.0, 0.75);
	bend = press_bend(rock_bend, spot + 3.7, bend, k, 2.3, 0.35);
	bend = press_bend(rock_bend, spot + 11.0, bend, k, 47.0, 0.45);
	float metal = 0.0;
	float rough = 0.94;
	vec3 shine = vec3(0.0);
	// Ore. The warp is the same as in Ore.at().
	vec3 p = spot;
	float warp = sin(p.x * 4.1 + p.y * 1.7) * sin(p.y * 3.3 - p.z * 2.1) * sin(p.z * 3.7 + p.x * 1.3) * 0.35;
	float best = 1.15;
	int kind = -1;
	for (int i = 0; i < VEINS; i++) {
		float d = distance(p, veins[i].xyz) / max(veins[i].w, 0.001) + warp;
		if (d < best) {
			best = d;
			kind = vein_kinds[i];
		}
	}
	if (kind >= 0) {
		float g = press(grain, spot, k, 3.0).r;
		float g2 = press(grain, spot, k, 0.6).r;
		float broken = press(grain, spot + 5.0, k, 11.0).r;
		float stone = clamp(close.g * 0.45 + fine.g * 0.55 + (g2 - 0.5) * 0.10, 0.0, 1.0); // the ore follows the cracks and lumps of the stone
		// Untouched, it only shows through the dust in patches; where the rock is cut open it is all there.
		float rich = smoothstep(1.12, 0.82, best + (0.21 - stone) * 1.6 + (g - 0.5) * 0.12) * mix(1.0, 0.15 + 0.75 * smoothstep(0.14, 0.26, stone + (broken - 0.5) * 0.12), skin);
		float fleck = smoothstep(0.17, 0.27, stone);
		vec4 dull = ORE_DULL[kind];
		vec4 bright = ORE_BRIGHT[kind];
		if (kind == 3) {
			shine = ORE_SHINE * rich * fleck * 0.5;
		}
		c = mix(c, mix(dull.rgb, bright.rgb, fleck) * mix(0.35, 1.0, clamp(close.g * 3.0 + fine.g * 1.5, 0.0, 1.0)) * mix(1.0, 0.6, skin), rich);
		metal = bright.a * fleck * rich;
		rough = mix(rough, dull.a * (1.0 - 0.5 * fleck), rich);
	}
	float h = clamp(UV.x - clock, 0.0, 1.0);
	ALBEDO = c * mix(1.0, 0.16, UV.y);
	METALLIC = metal * (1.0 - 0.7 * UV.y);
	ROUGHNESS = mix(rough, 0.85, UV.y);
	SPECULAR = 0.3;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(bend), 0.0)).xyz);
	EMISSION = shine * (1.0 - UV.y) + vec3(1.0, 0.13, 0.015) * h * sqrt(h) * 3.0
		+ vec3(1.0, 0.45, 0.08) * smoothstep(0.25, 0.95, h) * 3.0
		+ vec3(1.0, 0.85, 0.6) * smoothstep(0.6, 1.0, h) * 4.0;
}
