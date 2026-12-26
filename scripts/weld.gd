class_name Weld
extends RefCounted
## Beads of weld metal. No beam, no weld: every bead lies on a beam along its whole
## length and holds other parts to that beam. Two plates are only ever joined
## through a beam. A weld is a dictionary:
##   "a": the beam.
##   "b": the part it holds. The beam again when the bead holds nothing.
##   "from", "to": the ends of the bead, in ship space.
##   "r": how thick it is.
##   "born", "done": when each end was laid, for the glow.
## A bead that touches several parts is one weld for each of them.
## Its strength depends only on how much metal there is, see amount().

const RADIUS := 0.02
const THINNEST := 0.01
const THICKEST := 0.05
const UNIT := 0.15 # metres of normal bead that carry Structure.UNIT_STRENGTH
const HOLD := 0.12 # a weld holds while both parts have material this close
const STEP := 0.08 # how finely welds are checked for damage
const CLOSE := 0.05 # how finely a new weld is checked for touching a beam
const TOUCH := 0.04 # parts closer than this meet in a seam
const PIECE := 0.5 # longest stretch drawn with one mesh

static var _mesh: ArrayMesh
static var _paint: ShaderMaterial


static func make(a: Part, b: Part, from: Vector3, to: Vector3, r := RADIUS, born := -100.0) -> Dictionary:
	return {"a": a, "b": b, "from": from, "to": to, "r": r, "born": born, "done": born}


static func length(w: Dictionary) -> float:
	return w.from.distance_to(w.to)


## How much weld there is, in units of UNIT metres of normal bead.
static func amount(w: Dictionary) -> float:
	return maxf(length(w), w.r) * w.r / RADIUS / UNIT


static func gap(w: Dictionary, p: Vector3) -> float:
	return Geometry3D.get_closest_point_to_segment(p, w.from, w.to).distance_to(p)


static func _samples(w: Dictionary) -> int:
	return maxi(ceili(length(w) / STEP), 1)


## Splits a weld into the runs where `test` gives the same answer; null drops a stretch.
## Returns [answer, from, to] for each run.
static func runs(w: Dictionary, test: Callable) -> Array:
	var count := _samples(w)
	var out := []
	var last: Variant = null
	for i in count:
		var now: Variant = test.call(w.from.lerp(w.to, (i + 0.5) / count))
		if now != null:
			var end: Vector3 = w.from.lerp(w.to, float(i + 1) / count)
			if last != null and is_same(last, now):
				out[-1][2] = end
			else:
				out.append([now, w.from.lerp(w.to, float(i) / count), end])
		last = now
	return out


static func is_beam(part: Part) -> bool:
	return part.type in Structure.BEAMS


## The welds that a bead between two points would make, or nothing if any of it
## would miss the beams or lie buried inside one.
static func plan(parts: Array[Part], from: Vector3, to: Vector3, r: float) -> Array[Dictionary]:
	var reach := r + 0.008
	var out: Array[Dictionary] = []
	var area := AABB(from, Vector3.ZERO).expand(to).grow(reach)
	var near: Array[Part] = []
	for part in parts:
		if not Panels.light(part.type) and area.intersects(part.xform * part.bounds):
			near.append(part)
	if not near.any(is_beam):
		return out
	var count := maxi(ceili(from.distance_to(to) / CLOSE), 1)
	var beam: Part = null
	var open := {} # part held -> index in `out` of the weld that is getting longer
	for i in count + 1:
		var p := from.lerp(to, float(i) / count)
		var touched: Array[Part] = []
		for part in near:
			if part.within(p, reach):
				touched.append(part)
		if beam == null or not beam in touched:
			beam = null
			open.clear()
			for part in touched:
				if is_beam(part):
					beam = part
					break
			if beam == null:
				return []
		for part in touched:
			if is_beam(part) and part.closest(p, 0.2).gap < -reach:
				return []
		# Each stretch runs from halfway to the point before to halfway to the next.
		var start := from.lerp(to, maxf(i - 0.5, 0.0) / count)
		var end := from.lerp(to, minf(i + 0.5, count) / count)
		if touched.size() == 1:
			touched.append(beam)
		var still := {}
		for k in touched.size():
			var part := touched[k]
			if part == beam and (touched.size() > 2 or k == 0):
				continue
			if open.has(part):
				out[open[part]].to = end
				still[part] = open[part]
			else:
				still[part] = out.size()
				out.append(make(beam, part, start, end, r))
		open = still
	return out


## A weld without the stretch that another weld covers.
static func without(w: Dictionary, other: Dictionary, close: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for run: Array in runs(w, func(p: Vector3) -> Variant: return null if gap(other, p) < close else true):
		out.append(make(w.a, w.b, run[1], run[2], w.r, w.born))
	return out


## What is left of a weld after damage. Each spot is [point, radius melted or torn
## away, radius in which the parts may have lost material].
static func trim(w: Dictionary, spots: Array) -> Array[Dictionary]:
	var near := []
	for s: Array in spots:
		if gap(w, s[0]) <= s[2]:
			near.append(s)
	if near.is_empty():
		return [w]
	var left := runs(w, func(p: Vector3) -> Variant:
		var checked := false
		for s: Array in near:
			var d := p.distance_to(s[0])
			if d <= s[1]:
				return null
			checked = checked or d <= s[2]
		return true if not checked or (_has(w.a, p) and (w.a == w.b or _has(w.b, p))) else null)
	if left.size() == 1 and left[0][1].is_equal_approx(w.from) and left[0][2].is_equal_approx(w.to):
		return [w]
	var out: Array[Dictionary] = []
	for run: Array in left:
		out.append(make(w.a, w.b, run[1], run[2], w.r, w.born))
	return out


static func _has(part: Part, p: Vector3) -> bool:
	return part.whole or part.within(p, HOLD)


## Hands a weld on `part` to the pieces the part broke into.
static func hand_over(w: Dictionary, part: Part, pieces: Array[Part]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for run: Array in runs(w, func(p: Vector3) -> Variant:
			for piece in pieces:
				if piece.within(p, HOLD):
					return piece
			return null):
		out.append(make(run[0] if w.a == part else w.a, run[0] if w.b == part else w.b, run[1], run[2], w.r, w.born))
	return out


# --- Seams ------------------------------------------------------------------------

## Where a shipwright would weld a part to a beam: the long sides of the contact.
static func main_seams(beam: Part, part: Part) -> Array:
	var all := seams(beam, part)
	var longest := 0.0
	for e: Array in all:
		longest = maxf(longest, e[0].distance_to(e[1]))
	return all.filter(func(e: Array) -> bool: return e[0].distance_to(e[1]) >= longest * 0.6)


## The outline of every spot where two parts touch: where
## their faces lie on each other. Each is [from, to] in ship space,
## with a third entry where they have no flat contact and the line is a guess.
static func seams(a: Part, b: Part) -> Array:
	var out := []
	var area := (a.xform * a.bounds).grow(TOUCH)
	if a == b or not area.intersects(b.xform * b.bounds):
		return out
	var to_a := a.xform.affine_inverse() * b.xform
	for s in a.solids:
		var box := s.bounds.grow(TOUCH)
		for t in b.solids:
			if not box.intersects(to_a * t.bounds):
				continue
			for i in s.faces.size():
				var face := s.planes[i]
				for k in t.faces.size():
					var normal := to_a.basis * t.planes[k].normal
					if normal.dot(face.normal) > -0.999 or absf(face.distance_to(to_a * t.faces[k][0])) > TOUCH:
						continue
					var ring := _overlap(s.faces[i], face.normal, to_a * t.faces[k])
					for e in ring.size():
						var from := ring[e]
						var to := ring[(e + 1) % ring.size()]
						if from.distance_to(to) > 0.04:
							out.append([a.xform * from, a.xform * to])
	if out.is_empty():
		# They meet along an edge or at a corner, or stick into each other.
		var points := Part.contact_points(a, b)
		var far := 0.0
		var ends := []
		for p in points:
			for q in points:
				if p.distance_to(q) > far:
					far = p.distance_to(q)
					ends = [p, q]
		if far > 0.1:
			out.append(ends + [true])
			for p in points:
				if Geometry3D.get_closest_point_to_segment(p, ends[0], ends[1]).distance_to(p) > 0.1:
					out.append([p, p, true])
		elif not points.is_empty():
			out.append([points[0], points[0], true])
	return out


## The shape two flat faces share.
static func _overlap(face: PackedVector3Array, normal: Vector3, other: PackedVector3Array) -> PackedVector3Array:
	var ring := other
	var mid := Vector3.ZERO
	for p in face:
		mid += p
	mid /= face.size()
	for i in face.size():
		var from := face[i]
		var out_of := (face[(i + 1) % face.size()] - from).cross(normal).normalized()
		if out_of.dot(mid - from) > 0.0:
			out_of = -out_of
		var next := PackedVector3Array()
		for k in ring.size():
			var p := ring[k]
			var q := ring[(k + 1) % ring.size()]
			var dp := out_of.dot(p - from)
			var dq := out_of.dot(q - from)
			if dp <= 0.0:
				next.append(p)
			if (dp > 0.0) != (dq > 0.0):
				next.append(p.lerp(q, dp / (dp - dq)))
		ring = next
		if ring.size() < 3:
			return PackedVector3Array()
	# A sliver has no surface to speak of.
	var size := Vector3.ZERO
	for k in range(1, ring.size() - 1):
		size += (ring[k] - ring[0]).cross(ring[k + 1] - ring[0])
	return ring if size.length() > 0.0008 else PackedVector3Array()


# --- Looks ------------------------------------------------------------------------

## A straight bead one unit long; the shader stretches it and makes it uneven.
## UV.x says how far a corner sticks out past the end, in radii.
static func mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	const SIDES := 12
	const RINGS := 13
	var rows := [[0.0, -1.0, 0.02], [0.0, -0.87, 0.5], [0.0, -0.5, 0.87]] # [along, past the end, radius]
	for i in RINGS:
		rows.append([float(i) / (RINGS - 1), 0.0, 1.0])
	rows.append([1.0, 0.5, 0.87])
	rows.append([1.0, 0.87, 0.5])
	rows.append([1.0, 1.0, 0.02])
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for row: Array in rows:
		for s in SIDES + 1:
			var way := Vector3(cos(TAU * s / SIDES), sin(TAU * s / SIDES), 0)
			points.append(way * row[2] + Vector3(0, 0, row[0]))
			normals.append((way * row[2] + Vector3(0, 0, row[1])).normalized())
			uvs.append(Vector2(row[1], float(s) / SIDES))
	for r in rows.size() - 1:
		for s in SIDES:
			var i := r * (SIDES + 1) + s
			index.append_array([i, i + SIDES + 1, i + 1, i + 1, i + SIDES + 1, i + SIDES + 2])
	# From further away it takes fewer: how far off they are, in metres, and which rows and
	# how many sides they keep.
	var lods := {}
	for less: Array in [[0.006, [0, 1, 3, 6, 9, 12, 15, 17], 2], [0.014, [0, 3, 9, 15, 17], 3], [0.03, [0, 3, 15, 17], 4]]:
		var few := PackedInt32Array()
		for r: int in less[1].size() - 1:
			for s in range(0, SIDES, less[2]):
				var i: int = less[1][r] * (SIDES + 1) + s
				var k: int = less[1][r + 1] * (SIDES + 1) + s
				few.append_array([i, k, i + less[2], i + less[2], k, k + less[2]])
		lods[less[0]] = few
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods)
	_mesh.surface_set_material(0, paint())
	return _mesh


static func paint() -> ShaderMaterial:
	if _paint == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;
			uniform float clock;
			varying float along;
			varying float around;
			varying float heat;
			varying vec3 axis; // which way the bead runs
			float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
			float noise(vec2 p) {
				vec2 i = floor(p);
				vec2 f = smoothstep(0.0, 1.0, fract(p));
				return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
			}
			void vertex() {
				// INSTANCE_CUSTOM: length, radius, where this stretch starts along the bead, time it was laid
				axis = MODEL_NORMAL_MATRIX * vec3(0.0, 0.0, 1.0);
				float len = INSTANCE_CUSTOM.x;
				float r = INSTANCE_CUSTOM.y;
				along = INSTANCE_CUSTOM.z + VERTEX.z * len + UV.x * r;
				around = UV.y;
				heat = clamp(1.0 - (clock - mix(INSTANCE_CUSTOM.w, COLOR.r, VERTEX.z)) / 2.5, 0.0, 1.0);
				// A machine-laid bead: very nearly even, with small swells along it.
				float swell = noise(vec2(along * 9.0, 2.0)) * 0.7 + noise(vec2(along * 27.0, 5.0)) * 0.3;
				VERTEX.xy *= r * (0.95 + 0.12 * swell);
				VERTEX.z = VERTEX.z * len + UV.x * r;
			}
			void fragment() {
				// The fine, regular ripples of a good weld, like a row of tipped coins.
				float bend = (around - 0.5) * (around - 0.5) * 0.05;
				float at = (along + bend) * 95.0 + noise(vec2(along * 20.0, 1.0)) * 0.3;
				float wave = fract(at);
				float sharp = clamp(1.2 - fwidth(at) * 2.0, 0.0, 1.0); // gone where it would only shimmer
				float grit = noise(vec2(along * 200.0, around * 20.0));
				NORMAL = normalize(NORMAL + (wave - 0.5) * 0.4 * sharp * normalize((VIEW_MATRIX * vec4(axis, 0.0)).xyz));
				ALBEDO = vec3(0.50, 0.505, 0.515) * (0.94 + 0.08 * grit) * mix(1.0, 0.82 + 0.18 * smoothstep(0.0, 0.2, wave), sharp);
				METALLIC = 0.65;
				ROUGHNESS = 0.38 + 0.1 * grit;
				float hot = heat * heat;
				EMISSION = (vec3(2.6, 0.55, 0.08) * hot + vec3(1.5, 1.4, 0.9) * hot * hot * hot) * 2.2 * heat;
			}"
		_paint = ShaderMaterial.new()
		_paint.shader = shader
	return _paint


const FLOATS := 20 # for each stretch: where it is, then color and custom data for the shader


## The stretches of these welds for a MultiMesh, and the space they take up.
static func buffer(welds: Array) -> Array:
	var out := PackedFloat32Array()
	var area := AABB(welds[0].from, Vector3.ZERO)
	var i := 0
	for w: Dictionary in welds:
		var from: Vector3 = w.from
		var line: Vector3 = w.to - from
		var whole := line.length()
		var way := line / whole if whole > 0.001 else Vector3.BACK
		var frame := Basis.looking_at(-way, Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT)
		var pieces := maxi(ceili(whole / PIECE), 1)
		# Pieces of one line continue each other's lumps, and no two lines look the same.
		var start := frame.z.dot(from)
		start += (from - frame.z * start).dot(Vector3(7, 3, 5))
		area = area.merge(AABB(from, Vector3.ZERO).expand(w.to).grow(w.r * 2.0))
		out.resize(out.size() + pieces * FLOATS)
		for k in pieces:
			var at := from + line * k / pieces
			out[i] = frame.x.x
			out[i + 1] = frame.y.x
			out[i + 2] = frame.z.x
			out[i + 3] = at.x
			out[i + 4] = frame.x.y
			out[i + 5] = frame.y.y
			out[i + 6] = frame.z.y
			out[i + 7] = at.y
			out[i + 8] = frame.x.z
			out[i + 9] = frame.y.z
			out[i + 10] = frame.z.z
			out[i + 11] = at.z
			out[i + 12] = lerpf(w.born, w.done, float(k + 1) / pieces)
			out[i + 16] = whole / pieces
			out[i + 17] = w.r
			out[i + 18] = start + whole * k / pieces
			out[i + 19] = lerpf(w.born, w.done, float(k) / pieces)
			i += FLOATS
	return [out, area]
