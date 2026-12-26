shader_type spatial;
// The energy tether: a tube along a curve through four points, in the station's space.
// UV.y runs along it and UV.x around it.
uniform vec3 a;
uniform vec3 b;
uniform vec3 c;
uniform vec3 d;
uniform float far = 1.0; // its length, about
uniform float live = 0.0; // 1 while something runs through it
const float RADIUS = 0.032;
varying float along;

vec3 at(float t) {
	float s = 1.0 - t;
	vec3 p = a * s * s * s + b * 3.0 * s * s * t + c * 3.0 * s * t * t + d * t * t * t;
	if (p.x > 0.0 && p.x < 30.0 && p.z < 0.0 && p.z > -33.0) { // it lies on the landing pad, not in it
		p.y = max(p.y, RADIUS + 0.01);
	}
	return p;
}

void vertex() {
	vec3 way = normalize(at(UV.y + 0.004) - at(UV.y - 0.004) + vec3(1e-5));
	vec3 side = normalize(cross(way, abs(way.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 out_way = side * cos(UV.x * TAU) + cross(way, side) * sin(UV.x * TAU);
	VERTEX = at(UV.y) + out_way * RADIUS;
	NORMAL = out_way;
	along = UV.y * far;
}

void fragment() {
	vec3 yellow = vec3(1.0, 0.6, 0.03);
	float ring = smoothstep(0.42, 0.46, abs(fract(along * 2.0) - 0.5)); // dark bands
	float pulse = pow(0.5 + 0.5 * sin((along * 0.6 - TIME * 1.4) * TAU), 6.0);
	ALBEDO = mix(yellow * 0.8, vec3(0.03), ring);
	ROUGHNESS = 0.45;
	EMISSION = yellow * (1.0 - ring) * (0.35 + live * (0.6 + 5.0 * pulse));
}
