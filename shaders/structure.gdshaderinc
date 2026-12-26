// Draws beams, plates, armor, glass, walkways and rock.
//
// The meshes are plain cut shapes, because they are cracked and burned while the
// game runs. All detail is drawn here from the position inside the part, so it
// stays in place on whatever is left, and broken faces show what is inside.
// UV holds (heat, scorch), see Chunk. COLOR is only for beams, see BeamMesh.Shell.

#if defined(BEAM) || defined(ANGLED) || defined(CORNER)
#define BARS
#endif

#ifdef PRINT
#include "res://survival/print.gdshaderinc"
#endif

uniform float clock;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic; // soft stains, fine grain, brushing
uniform sampler2D foil : repeat_enable, filter_linear_mipmap_anisotropic; // normals of crinkled foil
instance uniform vec3 part_size = vec3(1.0);
instance uniform vec3 part_shift = vec3(0.0); // for loose shards, whose mesh is centred
instance uniform vec4 coat_up = vec4(0.0); // paint on the top and the edges: colour, and the finish + 1, see Coat
instance uniform vec4 coat_down = vec4(0.0); // paint on the side below
instance uniform float plating = 0.0; // what a plate is made of, in the order of Coat.MATERIALS
instance uniform float part_layer = 0.0; // higher ones are drawn a hair further back, see PartLayers

#ifndef ROCK
// How much light gets to each place in a ship, see RoomLight. Without a map, span is 0.
uniform sampler3D room_map : filter_linear, repeat_disable;
uniform vec3 room_from;
uniform vec3 room_span = vec3(0.0);
uniform float room_step = 0.5;
instance uniform vec3 room_at = vec3(0.0); // the part's place in its ship
instance uniform vec4 room_turn = vec4(0.0, 0.0, 0.0, 1.0);

vec3 turned(vec3 v, vec4 q) {
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}
#endif

varying vec3 spot; // position in the part
varying vec3 out_normal;
varying vec3 eye;
#ifdef BARS
varying vec4 bar; // which way it runs, and 1 in the core
#endif

const vec3 WHITE = vec3(0.70, 0.70, 0.68);
const vec3 ALU = vec3(0.60, 0.61, 0.63);
const vec3 STEEL = vec3(0.42, 0.42, 0.43);
const vec3 DARK = vec3(0.045, 0.047, 0.055);
const vec3 GOLD = vec3(0.95, 0.58, 0.17);

struct Look {
	vec3 color;
	float metal;
	float rough;
	float shade; // light kept in gaps and corners
	vec3 bend; // surface normal in the part
	float px; // size of a screen pixel on the surface
	float solid; // 0 where you can see through
	vec3 shine; // light of its own
};

// 1 inside a shape (d < 0), 0 outside, soft over one pixel.
#define inside(d) clamp(0.5 - (d) / s.px, 0.0, 1.0)

void vertex() {
	spot = VERTEX + part_shift;
	out_normal = NORMAL;
	eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz + part_shift;
#ifdef BARS
	bar = vec4(COLOR.rgb * 2.0 - 1.0, COLOR.a);
#endif
#ifdef PRINT
	PRINT_VERTEX
#endif
#ifndef ROCK
	// Two faces in the same plane flicker. So the part gets thinner by less than a millimetre
	// for each layer, and lies further off by a ten thousandth of the way.
#ifdef BARS
	VERTEX.xy *= 1.0 - part_layer * 0.0016 / part_size.xy;
#else
	VERTEX.y *= 1.0 - part_layer * 0.0016 / part_size.y;
#endif
	if (PROJECTION_MATRIX[3][3] == 0.0) {
		VERTEX += (VERTEX + part_shift - eye) * part_layer * 0.0001;
	}
#endif
}

void put(inout Look s, float k, vec3 color, float metallic, float rough) {
	s.color = mix(s.color, color, k);
	s.metal = mix(s.metal, metallic, k);
	s.rough = mix(s.rough, rough, k);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5);
}

vec2 on_face(vec3 v, vec3 n) {
	vec3 a = abs(n);
	return a.y >= max(a.x, a.z) ? v.xz : (a.x > a.z ? v.yz : v.xy);
}

vec3 off_face(vec2 v, vec3 n) {
	vec3 a = abs(n);
	return a.y >= max(a.x, a.z) ? vec3(v.x, 0.0, v.y) : (a.x > a.z ? vec3(0.0, v.x, v.y) : vec3(v.x, v.y, 0.0));
}

// Whether this face is the part's original skin, and not a break or a burn.
bool skin(vec3 p, vec3 n, vec3 size) {
	vec3 a = abs(n);
	vec3 gap = abs(abs(p) - size * 0.5);
	return (a.x > 0.99 && gap.x < 0.004) || (a.y > 0.99 && gap.y < 0.004) || (a.z > 0.99 && gap.z < 0.004);
}

void brushed(inout Look s, vec2 uv) {
	float b = texture(grain, uv.yx * vec2(0.6, 2.0)).b;
	s.rough = mix(s.rough, 0.2 + 0.3 * b, s.metal * 0.7);
	s.color *= mix(1.0, 0.88 + 0.2 * b, s.metal);
}

// A bolt head at the origin of q.
void bolt(inout Look s, vec2 q, vec3 n, float r) {
	float d = length(q);
	s.shade *= 1.0 - 0.5 * inside(d - r * 1.35) * (1.0 - inside(d - r));
	float k = inside(d - r);
	put(s, k, STEEL, 0.8, 0.3);
	s.bend += off_face(q / r, n) * k * 0.35 * smoothstep(0.55, 1.0, d / r) * step(d, r);
}

vec4 coat_on(vec3 n) {
	return n.y < -0.5 ? coat_down : coat_up;
}

// Paint at q on a face of the given size, instead of the bare tone. The finishes are in the
// order of Coat.FINISHES. pick is a random number for the tile, rim how far its edge is.
void paint(inout Look s, float k, vec4 coat, vec2 q, vec2 size, float pick, float rim) {
	int finish = int(coat.a + 0.5) - 1;
	vec3 tone = coat.rgb;
	float metal = 0.0;
	float stain = texture(grain, q * 0.31 + pick).r;
	float fine = texture(grain, q * 2.3).g;
	float rough = 0.34 + 0.2 * fine;
	vec3 other = dot(tone, vec3(0.4)) > 0.25 ? tone * 0.08 : mix(tone, vec3(0.75), 0.8); // a colour that shows on this one
	if (finish == 0) {
		tone *= (0.92 + 0.12 * pick) * (pick > 0.86 ? 0.45 : 1.0);
	} else if (finish == 1) {
		rough = 0.2 + 0.06 * fine;
		stain *= 0.3;
	} else if (finish == 2) {
		float b = texture(grain, q.yx * vec2(0.6, 2.0)).b;
		metal = 0.85;
		rough = 0.2 + 0.2 * b;
		tone = tone * (0.85 + 0.3 * b) + 0.02;
	} else if (finish == 3) {
		float chip = texture(grain, q * 0.9 + 0.37).r * 0.55 + fine * 0.3 + smoothstep(0.05, 0.0, rim) * 0.09;
		float off = smoothstep(0.60, 0.63, chip);
		tone = mix(tone * mix(1.05, 0.55, smoothstep(0.35, 0.8, stain)), ALU * (0.5 + 0.5 * fine), off);
		metal = off * 0.8;
		rough = mix(0.7, 0.4, off);
	} else if (finish == 4) {
		float d = (abs(fract((q.x + q.y) / 0.5) - 0.5) - 0.25) * 0.354;
		tone = mix(tone, vec3(0.018), inside(d));
	} else if (finish == 5) {
		float across = size.x < size.y ? q.x : q.y;
		float width = min(size.x, size.y);
		tone = mix(tone, other, inside(abs(across) - width * 0.13));
		tone = mix(tone, other, inside(abs(abs(across) - width * 0.19) - width * 0.018));
	} else if (finish == 6) {
		float a = texture(grain, q * 0.27).r;
		float b = texture(grain, q.yx * 0.33 + 0.4).r;
		tone = mix(tone, coat.rgb * 0.38, smoothstep(0.52, 0.53, a));
		tone = mix(tone, mix(coat.rgb, vec3(0.6), 0.45), smoothstep(0.50, 0.51, b));
	} else {
		vec2 cell = vec2(0.24, 0.24 * 1.7320508);
		vec2 a = mod(q, cell) - cell * 0.5;
		vec2 b = mod(q + cell * 0.5, cell) - cell * 0.5;
		bool first = dot(a, a) < dot(b, b);
		vec2 g = abs(first ? a : b);
		vec2 id = (first ? floor(q / cell) : floor(q / cell + 0.5) + 0.5);
		float edge = 0.12 - max(g.x, dot(g, vec2(0.5, 0.8660254)));
		tone *= 0.72 + 0.4 * hash(id * 2.0);
		tone = mix(tone, coat.rgb * 0.12, inside(edge - 0.006));
	}
	tone *= mix(1.0, 0.82, smoothstep(0.55, 0.95, stain) * 0.8);
	put(s, k, tone, metal, rough);
}

#ifdef BARS
// The bars are real, see BeamMesh: bare metal rods around a dark core.
void look(inout Look s, vec3 p, vec3 n, vec3 ray) {
	put(s, 1.0, ALU, 0.75, 0.45);
	put(s, bar.a, vec3(0.075, 0.078, 0.09), 0.6, 0.57);
	if (dot(bar.xyz, bar.xyz) > 0.5) {
		// Brushed lengthwise: uneven shine is what makes metal look handled.
		s.rough *= texture(grain, vec2(dot(p, bar.xyz), dot(p, cross(n, bar.xyz))) * 3.0).b;
		if (coat_up.a > 0.5 && bar.a < 0.5) {
			float along = dot(p, bar.xyz);
			paint(s, 1.0, coat_up, vec2(along, dot(p, cross(n, bar.xyz))), vec2(100.0), 0.5, 1.0);
		}
	} else {
		// Cut or broken off.
		s.color *= 0.7 + 0.3 * texture(grain, on_face(p, n) * 6.0).g;
	}
}
#endif

#if defined(PLATE) || defined(ARMOR) || defined(TRIANGLE)
// What the plate is made of, under its paint or bare. The kinds are in the order of
// Coat.MATERIALS; 0 is the standard plating, which is what is there already.
void dress(inout Look s, float k, vec2 q, vec3 n, float pick, float rim, bool painted) {
	int kind = int(plating + 0.5);
	vec3 tone = s.color;
	if (kind == 1) { // brushed steel
		float b = texture(grain, q.yx * vec2(0.6, 2.0)).b;
		tone = (painted ? tone : STEEL * 1.1) * (0.72 + 0.5 * b);
		put(s, k, tone, 0.88, 0.2 + 0.28 * b);
	} else if (kind == 2) { // ceramic: small tiles with dark joints
		vec2 cell = vec2(0.2);
		vec2 at = q / cell;
		vec2 id = floor(at);
		vec2 e = (0.5 - abs(fract(at) - 0.5)) * cell;
		float near = min(e.x, e.y);
		float own = hash(id + floor(part_size.xz * 10.0));
		tone = (painted ? tone : vec3(0.72, 0.69, 0.62)) * (0.86 + 0.16 * own) * (own > 0.93 ? 0.72 : 1.0);
		put(s, k, tone, 0.0, 0.5 + 0.2 * texture(grain, q * 2.3).g);
		float joint = inside(near - 0.003) * min(1.0, 0.012 / s.px);
		put(s, k * joint, DARK * 0.6, 0.0, 0.9);
		s.bend += off_face(e.x < e.y ? vec2(sign(fract(at.x) - 0.5), 0.0) : vec2(0.0, sign(fract(at.y) - 0.5)), n) * smoothstep(0.012, 0.003, near) * k * 0.4 * step(s.px, 0.02);
	} else if (kind == 3) { // carbon: a twill weave under clear resin
		vec2 at = q / 0.024;
		vec2 id = floor(at);
		vec2 f = fract(at) - 0.5;
		bool over = mod(id.x - id.y, 4.0) < 1.5;
		float sharp = clamp(1.6 - s.px / 0.008, 0.0, 1.0); // too fine to see from further off
		float strand = 1.0 - 2.0 * abs(over ? f.x : f.y);
		float weave = mix(0.5, (over ? 0.55 : 0.1) + 0.45 * strand, sharp);
		tone = painted ? tone * (0.45 + 0.6 * weave) : mix(vec3(0.012, 0.013, 0.015), vec3(0.075, 0.078, 0.085), weave);
		put(s, k, tone, 0.3, 0.24);
		s.bend += off_face(over ? vec2(f.x, 0.0) : vec2(0.0, f.y), n) * 0.5 * sharp * k;
	} else if (kind == 4) { // titanium, coloured by the heat of the welds along its edges
		float stain = texture(grain, q * 0.31 + pick).r;
		float fine = texture(grain, q * 2.3).g;
		if (!painted) {
			float heat = smoothstep(0.06, 0.0, rim + (stain - 0.5) * 0.03);
			tone = vec3(0.56, 0.52, 0.47) * (0.9 + 0.2 * pick);
			tone = mix(tone, vec3(0.50, 0.34, 0.13), smoothstep(0.1, 0.4, heat));
			tone = mix(tone, vec3(0.27, 0.13, 0.30), smoothstep(0.4, 0.7, heat));
			tone = mix(tone, vec3(0.10, 0.20, 0.42), smoothstep(0.7, 0.95, heat));
		}
		put(s, k, tone, 0.6, 0.32 + 0.18 * fine);
	}
}

float border_of(vec2 size, vec2 q, float cut) {
	vec2 f = size * 0.5 - abs(q);
	return min(min(f.x, f.y), cut);
}

// Panels on a flat face of the given size. cut is how far the slanted edge of a
// triangle is, or a large number.
void tiles(inout Look s, vec2 q, vec2 size, float cut, vec3 n) {
#ifdef ARMOR
	float frame = 0.0;
	float gap = 0.011;
	float head = 0.017;
	float inset = 0.075;
	vec2 tile = vec2(0.66);
#else
	float frame = 0.045;
	float gap = 0.006;
	float head = 0.009;
	float inset = 0.04;
	vec2 tile = vec2(0.5, 0.75);
#endif
	vec2 room = max(size - frame * 2.0, vec2(0.1));
	vec2 cells = max(vec2(1.0), round(room / tile));
	vec2 w = room / cells;
	vec2 id = clamp(floor((q + room * 0.5) / w), vec2(0.0), cells - 1.0);
	vec2 c = q + room * 0.5 - (id + 0.5) * w;
	vec2 e = w * 0.5 - gap - abs(c); // distance in from the tile's edges
	float rim = min(min(e.x, e.y), cut - frame - gap);
	float pick = hash(id + floor(size * 10.0) + step(0.0, n.y) * 7.0);
	float stain = texture(grain, q * 0.31 + pick).r;
	float fine = texture(grain, q * 2.3).g;
	// In the gaps.
#ifdef ARMOR
	put(s, 1.0, GOLD * 0.7, 0.85, 0.3);
	s.shade *= 0.45;
#else
	put(s, 1.0, DARK, 0.4, 0.6);
	s.shade *= 0.6;
#endif
	float k = inside(-rim);
	vec3 tone = WHITE * (0.93 + 0.1 * pick);
#ifndef ARMOR
	if (pick > 0.86) {
		tone = vec3(0.30, 0.31, 0.33);
	}
#endif
	tone *= mix(1.0, 0.80, smoothstep(0.55, 0.95, stain) * 0.8) * (0.96 + 0.06 * fine);
	tone *= 1.0 - 0.12 * smoothstep(0.03, 0.0, rim) * stain;
	put(s, k, tone, 0.0, 0.42 + 0.2 * fine);
	vec4 coat = coat_on(n);
	int kind = int(plating + 0.5);
	if (kind == 2) { // its own small tiles, right up to the edge
		if (coat.a > 0.5) {
			paint(s, 1.0, coat, q, size, 0.5, 1.0);
		}
		dress(s, 1.0, q, n, pick, 1.0, coat.a > 0.5);
		s.shade = 1.0;
		return;
	}
	if (coat.a > 0.5) {
		paint(s, k, coat, q, size, pick, rim);
		if (coat.a > 1.5 && coat.a < 2.5) { // smooth: filled and rubbed down
			paint(s, 1.0, coat, q, size, pick, rim);
			dress(s, 1.0, q, n, pick, 1.0, true);
			s.shade = mix(0.8, 1.0, inside(border_of(size, q, cut) * -1.0 + 0.004));
			return;
		}
	}
	dress(s, k, q, n, pick, rim, coat.a > 0.5);
	s.shade = mix(s.shade, 1.0, k);
	float lip = smoothstep(0.012, 0.0, rim) * k * step(s.px, 0.02);
	s.bend += off_face((e.x < e.y ? vec2(sign(c.x), 0.0) : vec2(0.0, sign(c.y))) * lip * 0.7, n);
	vec2 corner = abs(c) - (w * 0.5 - inset);
	if (kind != 3) { // carbon is glued
		bolt(s, corner, n, head);
	}
	// Small fittings on some of the tiles.
	float extra = kind == 3 || cut < length(w) * 0.6 ? 1.0 : hash(id * 3.1 + size.yx + n.y);
	if (extra < 0.16) {
		vec2 b = abs(c) - vec2(min(w.x, 0.5) * 0.24, min(w.y, 0.7) * 0.2);
		float hatch = max(b.x, b.y);
		s.shade *= 1.0 - 0.75 * inside(abs(hatch) - 0.003);
		bolt(s, abs(c) - vec2(min(w.x, 0.5) * 0.24, min(w.y, 0.7) * 0.2) + 0.02, n, 0.006);
	} else if (extra < 0.27) {
		float slot = max(abs(c.x) - w.x * 0.27, abs(c.y) - w.y * 0.2);
		float line = abs(fract(c.y / 0.032) - 0.5) - 0.24;
		put(s, inside(slot) * inside(line * 0.032), DARK, 0.2, 0.7);
	} else if (extra < 0.36) {
		float mark = max(abs(c.x + w.x * 0.2) - 0.045, abs(c.y - w.y * 0.32) - 0.006);
		put(s, inside(mark), vec3(0.03), 0.0, 0.5);
		mark = max(abs(c.x + w.x * 0.2 + 0.018) - 0.027, abs(c.y - w.y * 0.32 + 0.018) - 0.004);
		put(s, inside(mark), vec3(0.55, 0.06, 0.02), 0.0, 0.5);
	}
	// Metal frame around the plate.
	vec2 f = size * 0.5 - abs(q);
	float border = min(min(f.x, f.y), cut);
	k = inside(border - frame) * step(0.001, frame);
	put(s, k, ALU, 0.7, 0.33);
	if (coat.a > 0.5) {
		paint(s, k, coat, q, size, 0.3, border);
		s.color *= 1.0 - 0.3 * k;
	}
	dress(s, k, q, n, 0.5, 1.0, coat.a > 0.5);
	s.shade = mix(s.shade, 1.0, k);
	s.bend = mix(s.bend, n, k);
	if (frame > 0.0) {
		float seam = border == cut ? (q.x + q.y) * 0.707 : (f.x < f.y ? q.y : q.x);
		bolt(s, vec2(mod(seam, 0.25) - 0.125, border - 0.024), n, 0.007);
	}
}

void look(inout Look s, vec3 p, vec3 n, vec3 ray) {
	vec3 h = part_size * 0.5;
	vec2 q = on_face(p, n);
	bool outer = skin(p, n, part_size);
	float cut = 1000.0;
#ifdef TRIANGLE
	vec3 slant = normalize(vec3(part_size.z, 0.0, -part_size.x));
	float off = dot(p, slant);
	if (dot(n, slant) > 0.999 && abs(off) < 0.004) {
		outer = true;
		q = vec2(p.y, dot(p, normalize(vec3(part_size.x, 0.0, part_size.z))));
		if (part_size.y > 0.3) {
			tiles(s, q, vec2(part_size.y, length(part_size.xz)), 1000.0, n);
			return;
		}
	}
	cut = -off;
#endif
	if (outer && abs(n.y) > 0.5) {
		tiles(s, q, part_size.xz, cut, n);
		return;
	}
	if (outer) {
#ifdef ARMOR
		put(s, 1.0, GOLD, 0.9, 0.25);
		s.bend += off_face((texture(foil, q * 1.6).xy * 2.0 - 1.0) * 0.8, n);
		put(s, inside(0.076 - abs(p.y)), WHITE, 0.0, 0.5);
		s.shade *= 1.0 - 0.5 * inside(abs(abs(p.y) - 0.074) - 0.004);
#else
		if (part_size.y > 0.3) {
			tiles(s, q, abs(n.x) > 0.5 ? part_size.yz : part_size.xy, 1000.0, n);
			return;
		}
		put(s, 1.0, ALU, 0.75, 0.33);
		brushed(s, q);
		if (coat_up.a > 0.5) {
			paint(s, 1.0, coat_up, q, vec2(100.0), 0.5, 1.0);
		}
		dress(s, 1.0, q, n, 0.5, 1.0, coat_up.a > 0.5);
#endif
		return;
	}
	// Broken open: thin skins around the filling.
	float run = dot(p.xz, normalize(vec2(-n.z, n.x) + vec2(1e-4)));
#ifdef ARMOR
	float layer = abs(fract(p.y / 0.03) - 0.5) - 0.2;
	put(s, 1.0, vec3(0.16, 0.13, 0.10), 0.1, 0.8);
	put(s, inside(layer * 0.03), GOLD * 0.6, 0.7, 0.45);
	put(s, inside(0.076 - abs(p.y)), WHITE * 0.8, 0.0, 0.8);
#else
	float comb = abs(fract(run / 0.03) - 0.5) - 0.12;
	put(s, 1.0, DARK * 1.6, 0.3, 0.7);
	put(s, mix(0.35, inside(comb * 0.03), clamp(1.5 - s.px / 0.012, 0.0, 1.0)), ALU * 0.6, 0.6, 0.45);
	put(s, inside(part_size.y * 0.5 - 0.012 - abs(p.y)), ALU * 0.8, 0.7, 0.4);
#endif
	if (abs(n.y) > 0.7) {
		put(s, 0.7, DARK * 2.5, 0.4, 0.7);
	}
}
#endif

#ifdef GLASS
void look(inout Look s, vec3 p, vec3 n, vec3 ray) {
	vec2 f = part_size.xz * 0.5 - abs(p.xz);
	float border = min(f.x, f.y);
	s.solid = inside(border - 0.07);
	float gusset = (f.x + f.y) * 0.707 - 0.15;
	s.solid = max(s.solid, inside(gusset));
	put(s, 1.0, vec3(0.5, 0.75, 0.85), 0.0, 0.04);
	put(s, s.solid, ALU, 0.75, 0.32);
	if (abs(n.y) > 0.5) {
		float seam = f.x < f.y ? p.z : p.x;
		bolt(s, vec2(mod(seam, 0.2) - 0.1, border - 0.034), n, 0.009);
		s.shade *= 1.0 - 0.6 * inside(abs(border - 0.066) - 0.004) * s.solid;
	}
	brushed(s, on_face(p, n));
}
#endif

#ifdef GRATE
// A walkway: upright bars with rods across them in a frame, and air between. How much a bar
// covers is found by following the view down through the thickness.
float grid(float at, float run, float gap, float half_width, float px, out float deep) {
	float sharp = clamp(1.6 - px / (gap * 0.22), 0.0, 1.0);
	float near = abs(fract(at / gap + 0.5) - 0.5) * gap; // to the closest bar
	float top = clamp(0.5 - (near - half_width) / px, 0.0, 1.0);
	float ahead = fract(at / gap * sign(run)); // since the last bar, along the view
	float left = (1.0 - ahead) * gap - half_width; // until the next one
	float wall = clamp(0.5 + (abs(run) - left) / px, 0.0, 1.0);
	deep = clamp(left / max(abs(run), 1e-4), 0.0, 1.0) * (1.0 - top) * sharp;
	return mix(min(1.0, (half_width * 2.0 + abs(run)) / gap), max(top, wall), sharp);
}

void look(inout Look s, vec3 p, vec3 n, vec3 ray) {
	vec4 coat = coat_on(n);
	put(s, 1.0, ALU * 0.85, 0.75, 0.4);
	s.solid = 1.0;
	if (abs(n.y) > 0.5) {
		vec2 f = part_size.xz * 0.5 - abs(p.xz);
		float border = min(f.x, f.y);
		float frame = inside(border - 0.04);
		vec2 run = ray.xz / max(abs(ray.y), 0.05) * 0.028;
		float deep;
		float deep2;
		float bars = grid(p.x, run.x, 0.07, 0.0035, s.px, deep);
		float rods = grid(p.z, run.y * 0.3, 0.1, 0.004, s.px, deep2);
		vec2 out_at = part_size.xz * 0.5 - abs(p.xz + run);
		float rail = inside(min(out_at.x, out_at.y) - 0.036); // the inside of the frame
		s.solid = max(max(frame, rail), max(bars, rods));
		s.shade *= mix(1.0 - 0.6 * max(deep * bars, rail * 0.6), 1.0, frame);
		float seam = f.x < f.y ? p.z : p.x;
		bolt(s, vec2(mod(seam, 0.5) - 0.25, border - 0.02), n, 0.008);
	}
	brushed(s, on_face(p, n));
	if (coat.a > 0.5) {
		paint(s, 1.0, coat, on_face(p, n), part_size.xz, 0.5, 1.0);
	}
}
#endif

#ifdef ROCK
#include "res://shaders/ores.gdshaderinc"
const int VEINS = 12;
uniform vec4 veins[VEINS]; // place and radius, see Ore
uniform int vein_kinds[VEINS];

void look(inout Look s, vec3 p, vec3 n, vec3 ray) {
	vec3 k = pow(abs(n), vec3(4.0));
	k /= k.x + k.y + k.z;
	vec4 far = texture(grain, p.yz * 0.045) * k.x + texture(grain, p.xz * 0.045) * k.y + texture(grain, p.xy * 0.045) * k.z;
	vec4 near = texture(grain, p.yz * 0.33) * k.x + texture(grain, p.xz * 0.33) * k.y + texture(grain, p.xy * 0.33) * k.z;
	vec3 tone = mix(vec3(0.075, 0.066, 0.058), vec3(0.21, 0.185, 0.16), far.r * 0.6 + near.r * 0.4);
	tone = mix(tone, vec3(0.23, 0.13, 0.075), smoothstep(0.6, 0.95, far.g * 0.5 + near.r * 0.5) * 0.35);
	put(s, 1.0, tone * (0.8 + 0.4 * near.g), 0.0, 0.95);
	// Lumps, from the slope of the stain map.
	vec2 e = vec2(0.006, 0.0);
	vec2 q = on_face(p, n) * 0.12;
	float c = texture(grain, q).r;
	vec2 g = vec2(texture(grain, q + e.xy).r - c, texture(grain, q + e.yx).r - c);
	vec2 r = q * 5.0;
	float c2 = texture(grain, r).r;
	g += 0.6 * vec2(texture(grain, r + e.xy).r - c2, texture(grain, r + e.yx).r - c2);
	s.bend -= off_face(g, n) * 1.6;
	s.shade *= 0.75 + 0.25 * near.r;
	// Ore. The warp is the same as in Ore.at().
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
	if (kind < 0) {
		return;
	}
	vec4 fine = texture(grain, p.yz * 1.7) * k.x + texture(grain, p.xz * 1.7) * k.y + texture(grain, p.xy * 1.7) * k.z;
	float rich = smoothstep(1.12, 0.86, best + (near.g - 0.5) * 0.25);
	float fleck = smoothstep(0.42, 0.62, near.r * 0.5 + fine.r * 0.5); // the metal shows in patches
	vec4 dull = ORE_DULL[kind];
	vec4 bright = ORE_BRIGHT[kind];
	put(s, rich, mix(dull.rgb, bright.rgb, fleck), bright.a * fleck, dull.a * (1.0 - 0.52 * fleck));
	if (kind == 3) {
		s.shine = ORE_SHINE * rich * fleck * 0.5;
	}
}
#endif

void fragment() {
#ifdef PRINT
	PRINT_CUT
#endif
	Look s;
	s.solid = 1.0;
	s.shine = vec3(0.0);
	s.px = max(length(fwidth(spot)) * 0.6, 0.0004);
	s.color = WHITE;
	s.metal = 0.0;
	s.rough = 0.5;
	s.shade = 1.0;
	vec3 n = normalize(out_normal);
	s.bend = n;
	look(s, spot, n, normalize(spot - eye));
	float h = clamp(UV.x - clock, 0.0, 1.0);
	ALBEDO = s.color * s.shade * mix(1.0, 0.16, UV.y);
	METALLIC = s.metal * (1.0 - 0.7 * UV.y);
	ROUGHNESS = mix(s.rough, 0.85, UV.y);
	AO = s.shade;
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(s.bend), 0.0)).xyz);
#ifndef ROCK
	if (room_span.x > 0.0) {
		// Looked up in the cell in front of the surface, so that a wall can be dark inside and lit outside.
		vec3 way = n;
#ifdef GLASS
		way = FRONT_FACING ? n : -n;
#endif
		vec3 cell = (room_at + turned(spot + way * room_step, room_turn) - room_from) / room_span;
		if (all(greaterThan(cell, vec3(0.0))) && all(lessThan(cell, vec3(1.0)))) {
			vec4 room = textureLod(room_map, cell, 0.0);
			float dim = 1.0 - room.a;
			IRRADIANCE = vec4(room.rgb / max(dim, 0.001), dim);
			RADIANCE = vec4(room.rgb * 0.8 / max(dim, 0.001), dim);
		}
	}
#endif
	EMISSION = s.shine * (1.0 - UV.y) + vec3(1.0, 0.13, 0.015) * h * sqrt(h) * 3.0
		+ vec3(1.0, 0.45, 0.08) * smoothstep(0.25, 0.95, h) * 3.0
		+ vec3(1.0, 0.85, 0.6) * smoothstep(0.6, 1.0, h) * 4.0;
#ifdef GLASS
	float glare = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0) * 0.3;
	ALPHA = max(max(0.05 + glare, s.solid), max(h, UV.y * 0.8));
#endif
#ifdef GRATE
	ALPHA = max(s.solid, h);
#endif
#ifdef PRINT
	PRINT_GLOW
#endif
}
