// A thing that is being printed: nothing above the layer the robots are at, white hot at that
// layer and cooling off below it. What prints it is Printer.
uniform vec4 print_plane; // in the world: which way is up, and how high the layer is
varying vec3 print_spot;

float print_noise(vec3 p) {
	return fract(sin(dot(floor(p), vec3(12.99, 78.23, 37.72))) * 43758.55);
}

vec3 print_heat(float under, vec3 p) {
	float bead = 0.75 + 0.25 * cos(under * 210.0); // the last few layers can still be told apart
	float uneven = 0.85 + 0.3 * print_noise(p * 14.0);
	return (vec3(1.0, 0.05, 0.002) * exp(-under * 4.0) * 0.22
		+ vec3(1.0, 0.16, 0.01) * exp(-under * 14.0) * 1.1
		+ vec3(1.0, 0.5, 0.14) * exp(-under * 50.0) * 6.0) * bead * uneven;
}

#define PRINT_VERTEX print_spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#define PRINT_CUT float print_under = print_plane.w - dot(print_spot, print_plane.xyz); if (print_under < 0.0) { discard; }
// The inside shows while it is still open on top.
#define PRINT_GLOW EMISSION += print_heat(print_under, print_spot); if (!FRONT_FACING) { ALBEDO *= 0.3; EMISSION += vec3(1.0, 0.13, 0.01) * exp(-print_under * 3.0) * 0.6; }
