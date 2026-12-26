// What the station's surfaces and the big asteroid share: maps pressed on from three sides.

vec3 sides(vec3 n) {
	vec3 k = pow(abs(n), vec3(6.0));
	return k / (k.x + k.y + k.z);
}

// size is how many metres one tile covers. Up is up on every wall.
vec4 press(sampler2D map, vec3 p, vec3 k, float size) {
	p /= size;
	return texture(map, vec2(p.z, -p.y)) * k.x + texture(map, p.xz) * k.y + texture(map, vec2(p.x, -p.y)) * k.z;
}

// Bends a normal by a normal map.
vec3 press_bend(sampler2D map, vec3 p, vec3 n, vec3 k, float size, float strength) {
	p /= size;
	vec2 x = (texture(map, vec2(p.z, -p.y)).xy * 2.0 - 1.0) * k.x;
	vec2 y = (texture(map, p.xz).xy * 2.0 - 1.0) * k.y;
	vec2 z = (texture(map, vec2(p.x, -p.y)).xy * 2.0 - 1.0) * k.z;
	return n + strength * vec3(y.x + z.x, x.y + z.y, x.x - y.y);
}

float ramp(float v, float lo, float hi, float a, float b) {
	return mix(a, b, clamp((v - lo) / (hi - lo), 0.0, 1.0));
}
