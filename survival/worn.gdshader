shader_type spatial;
// Paint on steel that has seen a lot: chipped, scratched, sooty and streaked with dirt. No rust, there is no air.
// The same sum as worn() in the Blender source of the outpost.
#include "res://survival/ground.gdshaderinc"

uniform sampler2D wear_map : repeat_enable, filter_linear_mipmap_anisotropic; // chips, soot, blotches
uniform sampler2D marks_map : repeat_enable, filter_linear_mipmap_anisotropic; // streaks, scratches, smudges
uniform sampler2D dents_map : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform sampler2D tread_map : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D tread_bend : repeat_enable, filter_linear_mipmap_anisotropic, hint_normal;
uniform vec3 paint;
uniform float wear;
uniform float rough;
uniform float grime;
uniform float streak;
uniform float bare;
uniform float tread;
// Where this piece stands in the station, so that no two look the same.
instance uniform vec4 turn = vec4(0.0, 0.0, 0.0, 1.0); // a quaternion
instance uniform vec3 place = vec3(0.0);

varying vec3 spot;
varying vec3 out_normal;

vec3 turned(vec3 v, vec4 q) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

void vertex() {
	spot = turned(VERTEX, turn) + place;
	out_normal = turned(NORMAL, turn);
}

void fragment() {
	vec3 n = normalize(out_normal);
	vec3 k = sides(n);
	vec3 a = press(wear_map, spot, k, 3.1).rgb;
	vec3 far = press(wear_map, spot + vec3(7.0, 2.1, 4.4), k, 19.0).rgb;
	vec3 m = press(marks_map, spot, k, 5.3).rgb;
	float over = ramp(far.b, 0.2, 0.8, 0.12, 1.0) * wear * 1.75 - a.r; // above 0 the paint is off
	float soft = max(fwidth(over), 0.004);
	float off = max(smoothstep(-soft, 0.012 + soft, over), bare);
	float near_chip = ramp(over, -0.07, 0.0, 0.0, 1.0);
	float soot = ramp(a.g, 0.45, 0.95, 0.0, 1.0);
	vec3 steel = mix(vec3(0.27, 0.262, 0.25), vec3(0.12, 0.115, 0.108), m.b * 0.8);
	steel = mix(steel, vec3(0.46, 0.45, 0.43), m.g * 0.6);
	steel = mix(steel, vec3(0.075, 0.074, 0.072), soot * 0.7);
	vec3 c = mix(paint, paint * 0.72 + 0.062, ramp(far.g, 0.35, 0.75, 0.0, 0.38));
	c = mix(c, paint * 0.42 + 0.004, ramp(a.b, 0.35, 0.85, 0.0, 1.0) * grime);
	c = mix(c, paint * 0.6 + 0.12, m.g * 0.6);
	c = mix(c, paint * 0.3 + 0.006, near_chip * 0.45);
	c = mix(c, steel, off);
	float dirt = ramp(m.r, 0.12, 0.9, 0.0, 1.0) * ramp(far.b, 0.25, 0.7, 0.35, 1.0) * streak * (1.0 - 0.7 * k.y);
	c = mix(c, vec3(0.024, 0.023, 0.022), dirt);
	vec3 bend = press_bend(dents_map, spot, n, k, 4.7, 0.55);
	if (tread > 0.0) {
		float t = press(tread_map, spot, k, 0.9).r;
		c = mix(c, vec3(0.30, 0.29, 0.275), t * ramp(m.b, 0.2, 0.8, 0.25, 1.0) * tread);
		bend = press_bend(tread_bend, spot, bend, k, 0.9, 0.55);
	}
	float metal = off * (1.0 - soot * 0.45) * (1.0 - dirt);
	float r = mix(ramp(m.b, 0.15, 0.85, rough - 0.13, rough + 0.2), ramp(m.b, 0.1, 0.9, 0.30, 0.58), metal);
	ALBEDO = c;
	METALLIC = metal;
	ROUGHNESS = clamp(r + off * soot * 0.18 + dirt * 0.2, 0.05, 1.0);
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(turned(normalize(bend), vec4(-turn.xyz, turn.w)), 0.0)).xyz);
}
