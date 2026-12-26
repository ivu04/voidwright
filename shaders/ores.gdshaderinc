// What each kind of ore looks like, in the order of Ore.KINDS: dull is the crust, bright the flecks in it.
// The metal is in alpha of bright, how rough it is between the flecks in alpha of dull.
const int ORES = 10;
const vec4 ORE_DULL[ORES] = vec4[ORES](
	vec4(0.20, 0.055, 0.025, 0.75), // iron
	vec4(0.06, 0.22, 0.15, 0.70), // copper
	vec4(0.30, 0.48, 0.60, 0.25), // ice
	vec4(0.05, 0.07, 0.02, 0.50), // uranium
	vec4(0.035, 0.040, 0.055, 0.45), // silicon
	vec4(0.46, 0.27, 0.23, 0.55), // salt
	vec4(0.16, 0.15, 0.075, 0.70), // nickel
	vec4(0.030, 0.028, 0.034, 0.55), // titanium
	vec4(0.34, 0.31, 0.27, 0.60), // gold, in quartz
	vec4(0.055, 0.060, 0.075, 0.65)); // platinum
const vec4 ORE_BRIGHT[ORES] = vec4[ORES](
	vec4(0.42, 0.30, 0.26, 0.75),
	vec4(0.75, 0.30, 0.11, 0.85),
	vec4(0.75, 0.88, 0.95, 0.0),
	vec4(0.30, 0.42, 0.04, 0.0),
	vec4(0.33, 0.37, 0.46, 0.80),
	vec4(0.88, 0.74, 0.68, 0.0),
	vec4(0.60, 0.56, 0.38, 0.90),
	vec4(0.34, 0.29, 0.52, 0.90),
	vec4(1.00, 0.62, 0.13, 1.0),
	vec4(0.86, 0.88, 0.93, 1.0));
const vec3 ORE_SHINE = vec3(0.30, 0.60, 0.03); // of uranium
