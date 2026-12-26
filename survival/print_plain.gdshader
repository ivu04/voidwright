shader_type spatial;
render_mode cull_disabled;
// Stands in for the plain materials in Looks while a part is being printed.
#include "res://survival/print.gdshaderinc"
#include "res://survival/ground.gdshaderinc"

uniform vec3 color : source_color;
uniform vec3 own_light : source_color; // times its strength
uniform float own_strength;
uniform float metal;
uniform float rough;
uniform sampler2D rough_map : repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 rough_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float size = 1.0;

varying vec3 spot;
varying vec3 out_normal;

void vertex() {
	spot = VERTEX;
	out_normal = NORMAL;
	PRINT_VERTEX
}

void fragment() {
	PRINT_CUT
	vec3 k = sides(normalize(out_normal));
	ALBEDO = color;
	METALLIC = metal;
	ROUGHNESS = rough * dot(press(rough_map, spot, k, size), rough_channel);
	EMISSION = own_light * own_strength;
	PRINT_GLOW
}
