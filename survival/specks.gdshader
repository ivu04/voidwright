shader_type spatial;
render_mode shadows_disabled, specular_disabled;
// The grit of the belt: small stones close to the eye, in a box that goes with it, see specks.gd. They grow
// in at its edge, turn slowly, and are drawn out along the way you go when you are fast.

uniform float box = 300.0;
uniform vec3 eye;
uniform vec3 drift; // where the eye is among them
uniform vec3 rush; // how far you go among them while one is seen
uniform float dense = 1.0; // the share of them that is there
uniform float clear = 2.0; // none closer than this
uniform vec3 color : source_color = vec3(0.95, 0.84, 0.68);

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz - eye;
	vec3 at = mod(start - drift, box) - box * 0.5;
	float far = length(at);
	float mine = fract(float(INSTANCE_ID) * 0.61803399);
	float size = smoothstep(mine, mine + 0.1, dense) * smoothstep(box * 0.5, box * 0.35, far) * smoothstep(clear, clear + 4.0, far);
	float turn = TIME * (mine - 0.5) * 2.0;
	vec3 p = VERTEX;
	p.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p.xz;
	p = mat3(MODEL_MATRIX) * p;
	p *= max(1.0, far * 0.0017 / length(MODEL_MATRIX[1].xyz)); // never too small to see
	p += rush * 0.5 * sign(dot(p, rush));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(eye + at + p * size, 1.0)).xyz;
}

void fragment() {
	NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL *= sign(dot(NORMAL, VIEW));
	ALBEDO = color;
	EMISSION = color * 0.04;
	ROUGHNESS = 1.0;
}
