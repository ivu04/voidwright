class_name Wreck
extends RefCounted
## How devices (engines, reactors, guns and so on) lose pieces. Their models are cut for real:
## each bit of damage takes a jagged bite out of the triangles, and what was in it flies off as
## shards in the colours of the part. When its hit points are gone, all that is left breaks up.
## Beams and plates have their own ways, see Part.
##
## The slow part, bite() and burst(), only touches numbers, so it runs on worker threads.
##
## A "skin" is one mesh as plain numbers, so that nothing has to come back from the graphics
## card twice: {"faces": [...], "spots": points all over its surface, "size"}.
## Its faces are {"paint", "tint", "points", "normals", "uvs", "area"}, three entries for
## each triangle. Triangles that lie close together share one, so that a bite can pass over the rest.

const HP_A_BITE := 25.0 # how much damage takes one bite, but:
const FEWEST := 5 # bites in the life of a part
const MOST := 28
const BITE := 0.55 # how large they are
const AT_ONCE := 6 # most bites for one hit
const SPOTS := 400
const CELLS := 5 # faces are sorted into this many boxes each way
const SHAPES := 14 # most solid shapes a part may end up with
const KEEP := 0.4 # share of its solid shape that a part keeps to the end
const SHELL := 0.022 # how thick the torn metal looks
const HOT := 1.5 # how hot a fresh edge is; it cools like a weld or a burn
const LEFT_OUT := ["cap", "lens", "flare", "text", "pilot", "picture"] # small things on a part that are not cut

static var _skins := {} # Mesh -> skin
static var _warming := {} # Mesh -> [job, task], see warm()
static var _torn: ShaderMaterial
static var _shard: ShaderMaterial


# --- What a part looks like ---------------------------------------------------------------

## The triangles of a mesh. On the main thread.
static func skin(mesh: Mesh) -> Dictionary:
	if not _skins.has(mesh):
		_collect_warm()
	if not _skins.has(mesh):
		_skins[mesh] = _sorted(_read(mesh))
	return _skins[mesh]


## Gets the models of all devices ready ahead, on worker threads, because the first hit is a bad moment for it.
static func warm() -> void:
	if not _skins.is_empty() or not _warming.is_empty():
		return
	var meshes := {}
	for type: String in Parts.DEFS: # also what only comes with a ship and is not for sale
		if not Parts.is_structure(type) and type != "station": # that one has no model
			meshes[Part.create(type, Transform3D()).mesh()] = true
	for type: String in Pdc.TYPES:
		for piece: Array in Pdc.pieces(type):
			meshes[Looks.mesh("devices", piece[0])] = true
	meshes[Looks.mesh("devices", "grinder_drum")] = true
	for type: String in Swivel.TYPES:
		meshes[Looks.mesh("devices", type + "_gun")] = true
	torn()
	for mesh: Mesh in meshes:
		var job := {"read": _read(mesh)}
		_warming[mesh] = [job, WorkerThreadPool.add_task(func() -> void: job["skin"] = _sorted(job.read))]


static func _collect_warm() -> void:
	for mesh: Mesh in _warming:
		WorkerThreadPool.wait_for_task_completion(_warming[mesh][1])
		_skins[mesh] = _warming[mesh][0].skin
	_warming.clear()


## [arrays, material] of each surface, back from the graphics card, and the box around it all.
static func _read(mesh: Mesh) -> Dictionary:
	var out := {"box": mesh.get_aabb(), "surfaces": []}
	for i in mesh.get_surface_count():
		out.surfaces.append([mesh.surface_get_arrays(i), mesh.surface_get_material(i)])
	return out


## Makes a skin of them.
static func _sorted(read: Dictionary) -> Dictionary:
	var out := {"faces": [], "spots": PackedVector3Array()}
	var box: AABB = read.box
	var step := (box.size / CELLS).max(Vector3.ONE * 0.001)
	for surface: Array in read.surfaces:
		var a: Array = surface[0]
		var paint: Material = surface[1]
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var order: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		var tint := _tint(paint)
		var cells := {}
		for k in range(0, order.size(), 3):
			var cell := Vector3i(((points[order[k]] + points[order[k + 1]] + points[order[k + 2]]) / 3.0 - box.position) / step)
			if not cells.has(cell):
				cells[cell] = [_faces(paint), _faces(torn())]
				cells[cell][0].tint = tint
			var f: Dictionary = cells[cell][0]
			for j in 3:
				var q := order[k + j]
				f.points.append(points[q])
				f.normals.append(normals[q] if not normals.is_empty() else Vector3.UP)
				f.uvs.append(uvs[q] if not uvs.is_empty() else Vector2.ZERO)
		for pair: Array in cells.values():
			_turned(pair[1], pair[0]) # what shows through a hole is the inside of the shell
			for f: Dictionary in pair:
				f.area = _area(f)
				out.faces.append(f)
	out.spots = _scatter(out.faces)
	out["size"] = 0.0 # square metres
	for f: Dictionary in out.faces:
		for i in range(0, f.points.size(), 3):
			out.size += (f.points[i + 1] - f.points[i]).cross(f.points[i + 2] - f.points[i]).length() * 0.25 # each is there twice
	return out


static func _faces(paint: Material) -> Dictionary:
	return {"paint": paint, "tint": Color(), "points": PackedVector3Array(), "normals": PackedVector3Array(), "uvs": PackedVector2Array(), "area": AABB()}


static func _area(f: Dictionary) -> AABB:
	var out := AABB(f.points[0], Vector3.ZERO) if not f.points.is_empty() else AABB()
	for p: Vector3 in f.points:
		out = out.expand(p)
	return out


## What a material looks like on a small shard: its colour, and how metallic it is as alpha.
static func _tint(paint: Material) -> Color:
	var look: Array = Looks.PAINTS.get(paint.resource_name if paint else "", [])
	if not look.is_empty():
		return Color(look[0], look[1])
	if paint is StandardMaterial3D and paint.albedo_texture == null:
		return Color(paint.albedo_color.srgb_to_linear(), paint.metallic)
	return Color(0.4, 0.4, 0.4, 0.3)


## Points spread evenly over the surface.
static func _scatter(faces: Array) -> PackedVector3Array:
	var sums := PackedFloat32Array()
	var places := PackedInt32Array()
	var total := 0.0
	for n in faces.size():
		if faces[n].paint == torn():
			continue
		var p: PackedVector3Array = faces[n].points
		for i in range(0, p.size(), 3):
			total += (p[i + 1] - p[i]).cross(p[i + 2] - p[i]).length()
			sums.append(total)
			places.append(n)
			places.append(i)
	var out := PackedVector3Array()
	if total <= 0.0:
		return out
	for k in SPOTS:
		var at := mini(sums.bsearch(randf() * total), sums.size() - 1)
		var p: PackedVector3Array = faces[places[at * 2]].points
		var i := places[at * 2 + 1]
		var u := randf()
		var v := randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		out.append(p[i] + (p[i + 1] - p[i]) * u + (p[i + 2] - p[i]) * v)
	return out


## Everything of a part that can be cut: {path of the node under its own: [skin, place in the part]}.
static func skins_of(part: Part) -> Dictionary:
	var out := {}
	if part.node:
		_collect(part, part.node, "", Transform3D(), out)
	return out


static func _collect(part: Part, node: Node3D, path: String, at: Transform3D, out: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh:
		out[path] = [part.worn[path].skin if part.worn.has(path) else skin(node.mesh), at]
	for child in node.get_children():
		if child is MeshInstance3D and not String(child.name) in LEFT_OUT:
			_collect(part, child, String(child.name) if path.is_empty() else path + "/" + String(child.name), at * child.transform, out)


## Puts what is left of the pieces that turn onto the nodes of a part. Its own mesh comes from Part.mesh().
static func dress(part: Part) -> void:
	for path: String in part.worn:
		var node: MeshInstance3D = part.node if path.is_empty() else part.node.get_node_or_null(path)
		if node:
			node.mesh = part.worn[path].mesh


# --- How much -----------------------------------------------------------------------------

## How many bites a part takes until it breaks.
static func bites(type: String) -> int:
	return clampi(roundi(Parts.stat(type, "hp") / HP_A_BITE), FEWEST, MOST)


static func bite_size(part: Part) -> float:
	return pow(part.size.x * part.size.y * part.size.z / bites(part.type), 1.0 / 3.0) * BITE


## How many bites it should have lost with the hit points it has.
static func due(part: Part) -> int:
	var full := Parts.stat(part.type, "hp")
	return clampi(ceili((1.0 - part.hp / full) * bites(part.type) - 0.25), 0, bites(part.type))


# --- Cutting (worker threads) ---------------------------------------------------------------

## Takes bites out of a part. `job` has "skins" from skins_of(), "at" (where it was hit, in the
## part), "count", "size", "solids", "mount" (a plane that stays) and "now". Adds "worn",
## "shards" [mesh, middle, way out], "solids".
static func bite(job: Dictionary) -> void:
	var worn := {}
	var shards := []
	var full := 0.0
	for s: Convex in job.solids:
		full += s.volume
	job["marks"] = PackedVector3Array()
	for n: int in job.count:
		var radius: float = job.size * randf_range(0.75, 1.25)
		var found := _choose(job, radius)
		if found.is_empty():
			break
		var mid: Vector3 = found[0]
		job.marks.append(mid)
		var region := _region(mid, radius)
		var loose := []
		for path: String in job.skins:
			var place: Transform3D = job.skins[path][1]
			var back := place.affine_inverse()
			var here: Array[Plane] = []
			for plane in region:
				here.append(back * plane)
			var cut := _cut(job.skins[path][0], here, AABB(back * mid, Vector3.ZERO).grow(radius), job.now)
			if cut.is_empty():
				continue
			job.skins[path] = [cut[0], place]
			worn[path] = {"skin": cut[0]}
			for f: Dictionary in cut[1]:
				loose.append(_moved(f, place))
		var seeds := PackedVector3Array()
		for i in 2 if radius < 0.12 else 3:
			seeds.append(mid + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * radius * 0.5)
		shards.append_array(_shards(loose, seeds, job.now))
		job.solids = _hollow(job.solids, mid, radius, job.box, full * KEEP)
	_drop_islands(job, worn, shards)
	for path: String in worn:
		worn[path]["mesh"] = _mesh(worn[path].skin.faces)
	job["worn"] = worn
	job["shards"] = shards


## What the bites cut off from the rest, like the end of a barrel, comes loose as well. Goes by
## the spots on the surface: those that lie close together hang together.
static func _drop_islands(job: Dictionary, worn: Dictionary, shards: Array) -> void:
	var all := PackedVector3Array()
	var total := 0.0
	for path: String in job.skins:
		all.append_array(job.skins[path][1] * job.skins[path][0].spots)
		total += job.skins[path][0].size
	if all.is_empty() or worn.is_empty():
		return
	var link: float = maxf(job.size * 0.9, sqrt(total / (SPOTS * job.skins.size())) * 2.5)
	var island := PackedInt32Array()
	island.resize(all.size())
	island.fill(-1)
	var sizes := []
	var held := 0 # the largest, but rather one that is mounted
	var nearest := 0.0
	for start in all.size():
		if island[start] >= 0:
			continue
		var some := PackedInt32Array([start])
		island[start] = sizes.size()
		var done := 0
		while done < some.size():
			var p := all[some[done]]
			done += 1
			for k in all.size():
				if island[k] < 0 and p.distance_squared_to(all[k]) < link * link:
					island[k] = sizes.size()
					some.append(k)
		var score := float(some.size())
		if job.has("mount"):
			for k in some:
				if job.mount.distance_to(all[k]) > -link * 0.5:
					score *= 3.0
					break
		if score > nearest:
			nearest = score
			held = sizes.size()
		sizes.append(some.size())
	if sizes.size() == 1:
		return
	var loose := []
	var first := 0
	for path: String in job.skins:
		var from: Dictionary = job.skins[path][0]
		var place: Transform3D = job.skins[path][1]
		var kept := []
		var gone := false
		for f: Dictionary in from.faces:
			var near := all.slice(first, first + from.spots.size())
			var stay := _faces(f.paint)
			var out := _faces(f.paint)
			stay.tint = f.tint
			out.tint = f.tint
			var middle: Vector3 = place * f.area.get_center()
			var reach: float = f.area.size.length() * 0.5
			var least := INF
			for p in near:
				least = minf(least, p.distance_to(middle))
			var close := PackedInt32Array() # only these can be nearest to anything in this box
			var mixed := {}
			for k in near.size():
				if near[k].distance_to(middle) <= least + reach * 2.0:
					close.append(k)
					mixed[island[first + k]] = true
			if mixed.is_empty() or mixed.keys() == [held]:
				kept.append(f)
				continue
			for i in range(0, f.points.size(), 3):
				var mid: Vector3 = place * ((f.points[i] + f.points[i + 1] + f.points[i + 2]) / 3.0)
				_copy(f, stay if island[first + close[_nearest_of(near, close, mid)]] == held else out, i, i + 3)
			if out.points.is_empty():
				kept.append(f)
				continue
			gone = true
			if not stay.points.is_empty():
				stay.area = _area(stay)
				kept.append(stay)
			if f.paint != torn():
				out.area = _area(out)
				loose.append(_moved(out, place))
		if gone:
			var spots := PackedVector3Array()
			for k in from.spots.size():
				if island[first + k] == held:
					spots.append(from.spots[k])
			var left := {"faces": kept, "spots": spots, "size": from.size}
			job.skins[path] = [left, place]
			worn[path] = {"skin": left}
		first += from.spots.size()
	if loose.is_empty():
		return
	var seeds := PackedVector3Array()
	for n in sizes.size():
		if n != held:
			var sum := Vector3.ZERO
			for k in all.size():
				if island[k] == n:
					sum += all[k]
			seeds.append(sum / sizes[n])
			if seeds.size() == 6:
				break
	shards.append_array(_shards(loose, seeds, job.now))


static func _nearest_of(points: PackedVector3Array, some: PackedInt32Array, p: Vector3) -> int:
	var best := 0
	var least := INF
	for n in some.size():
		var d := p.distance_squared_to(points[some[n]])
		if d < least:
			least = d
			best = n
	return best


## Breaks all of it into about `count` shards: [mesh, middle] each.
static func burst(job: Dictionary) -> void:
	var all := []
	var spots := PackedVector3Array()
	for path: String in job.skins:
		var place: Transform3D = job.skins[path][1]
		for f: Dictionary in job.skins[path][0].faces:
			all.append(_moved(f, place))
		spots.append_array(place * job.skins[path][0].spots)
	var seeds := PackedVector3Array()
	for i in job.count: # each as far from the others as a few tries can find
		var best := Vector3.ZERO
		var far := -1.0
		for t in 6 if not spots.is_empty() else 0:
			var p := spots[randi() % spots.size()] * randf_range(0.6, 1.0)
			var gap := INF
			for s in seeds:
				gap = minf(gap, s.distance_to(p))
			if gap > far:
				far = gap
				best = p
		if far > 0.0:
			seeds.append(best)
	job["shards"] = _shards(all, seeds, job.now)


## A spot to bite: near the hit, on what is still there, and not where the part is held.
static func _choose(job: Dictionary, radius: float) -> Array:
	var best := INF
	var out := []
	for path: String in job.skins:
		var place: Transform3D = job.skins[path][1]
		for p: Vector3 in job.skins[path][0].spots:
			var at := place * p
			var score := at.distance_to(job.at)
			if job.count > 1:
				score += randf() * radius * 2.0
			for m: Vector3 in job.marks:
				score += maxf(0.0, radius * 1.2 - m.distance_to(at)) * 2.0
			if job.has("mount"):
				score += maxf(0.0, radius * 0.9 + job.mount.distance_to(at)) * 20.0
			if score < best:
				best = score
				out = [at]
	return out


## A jagged lump of space.
static func _region(mid: Vector3, radius: float) -> Array[Plane]:
	var out: Array[Plane] = []
	var turn := Basis(Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1) + 0.001).normalized(), randf() * TAU)
	for i in 10: # evenly around, then shaken
		var y := 1.0 - (i + 0.5) / 5.0
		var a := i * 2.39996
		var n := turn * Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		n = (n + Vector3(randf_range(-0.35, 0.35), randf_range(-0.35, 0.35), randf_range(-0.35, 0.35))).normalized()
		out.append(Plane(n, n.dot(mid) + radius * randf_range(0.5, 1.0)))
	return out


## Cuts a lump out of a skin. Returns [the skin without it, faces that were in it], or [] if it misses.
static func _cut(from: Dictionary, region: Array[Plane], area: AABB, now: float) -> Array:
	var kept := []
	var loose := []
	var rim := _faces(torn())
	var low := area.position
	var high := area.end
	for f: Dictionary in from.faces:
		if not area.intersects(f.area.grow(0.001)):
			kept.append(f)
			continue
		var p: PackedVector3Array = f.points
		var n: PackedVector3Array = f.normals
		var t: PackedVector2Array = f.uvs
		var stay := _faces(f.paint)
		var out := _faces(f.paint)
		stay.tint = f.tint
		out.tint = f.tint
		var begun := 0 # triangles from here on are untouched and not copied yet
		for i in range(0, p.size(), 3):
			var a := p[i]
			var b := p[i + 1]
			var c := p[i + 2]
			var least := a.min(b).min(c)
			var most := a.max(b).max(c)
			if least.x > high.x or least.y > high.y or least.z > high.z or most.x < low.x or most.y < low.y or most.z < low.z:
				continue
			var inside := [PackedVector3Array([a, b, c]), PackedVector3Array([n[i], n[i + 1], n[i + 2]]), PackedVector2Array([t[i], t[i + 1], t[i + 2]])]
			var beyond := []
			var edges := PackedVector3Array()
			for plane in region:
				var two := _split(inside, plane)
				if two[1]:
					beyond.append(two[1])
				if two.size() > 2:
					edges.append(two[2])
					edges.append(two[3])
					edges.append(plane.normal)
				if not two[0]:
					inside = []
					break
				inside = two[0]
			if inside.is_empty():
				continue # it stays whole
			_copy(f, stay, begun, i)
			begun = i + 3
			for poly: Array in beyond:
				_fan(stay, poly)
			_fan(out, inside)
			if f.paint != rim.paint:
				var deep := (n[i] + n[i + 1] + n[i + 2]).normalized() * minf(SHELL, area.size.x * 0.12)
				for e in range(0, edges.size(), 3):
					_edge(rim, edges[e], edges[e + 1], deep, edges[e + 2], region, now)
		if out.points.is_empty():
			kept.append(f)
			continue
		_copy(f, stay, begun, p.size())
		if not stay.points.is_empty():
			stay.area = f.area
			kept.append(stay)
		if f.paint != rim.paint:
			out.area = area
			loose.append(out)
	if loose.is_empty():
		return []
	if not rim.points.is_empty():
		rim.area = _area(rim)
		kept.append(rim)
	var spots := PackedVector3Array()
	for s: Vector3 in from.spots:
		if not region.all(func(plane: Plane) -> bool: return plane.distance_to(s) <= 0.0):
			spots.append(s)
	return [{"faces": kept, "spots": spots, "size": from.size}, loose]


static func _copy(from: Dictionary, to: Dictionary, first: int, end: int) -> void:
	if end > first:
		to.points.append_array(from.points.slice(first, end))
		to.normals.append_array(from.normals.slice(first, end))
		to.uvs.append_array(from.uvs.slice(first, end))


## Cuts a flat polygon in two: [behind the plane or null, in front or null, and the ends of the cut].
static func _split(poly: Array, plane: Plane) -> Array:
	var p: PackedVector3Array = poly[0]
	var count := p.size()
	var far := PackedFloat32Array()
	var front := 0
	for q in p:
		far.append(plane.distance_to(q))
		if far[-1] > 0.0:
			front += 1
	if front == 0:
		return [poly, null]
	if front == count:
		return [null, poly]
	var n: PackedVector3Array = poly[1]
	var t: PackedVector2Array = poly[2]
	var a := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
	var b := [PackedVector3Array(), PackedVector3Array(), PackedVector2Array()]
	var ends := []
	for i in count:
		var k := (i + 1) % count
		var to: Array = b if far[i] > 0.0 else a
		to[0].append(p[i])
		to[1].append(n[i])
		to[2].append(t[i])
		if (far[i] > 0.0) != (far[k] > 0.0):
			var w := far[i] / (far[i] - far[k])
			var at := p[i].lerp(p[k], w)
			ends.append(at)
			for side: Array in [a, b]:
				side[0].append(at)
				side[1].append(n[i].lerp(n[k], w))
				side[2].append(t[i].lerp(t[k], w))
	return [a, b] + ends.slice(0, 2)


static func _fan(to: Dictionary, poly: Array) -> void:
	for i in range(1, poly[0].size() - 1):
		for k: int in [0, i, i + 1]:
			to.points.append(poly[0][k])
			to.normals.append(poly[1][k])
			to.uvs.append(poly[2][k])


## The thickness of torn metal along a cut, glowing. `way` leads out of the lump that is gone.
static func _edge(to: Dictionary, a: Vector3, b: Vector3, deep: Vector3, way: Vector3, region: Array[Plane], now: float) -> void:
	var mid := (a + b) * 0.5
	for plane in region: # later planes may have cut this one off
		if plane.distance_to(mid) > 0.001:
			return
	var face := -way
	var c := b - deep
	var d := a - deep
	var corners := [a, b, c, a, c, d]
	if (b - a).cross(c - a).dot(face) > 0.0: # front faces are clockwise
		corners = [a, c, b, a, d, c]
	for q: Vector3 in corners:
		to.points.append(q)
		to.normals.append(face)
		to.uvs.append(Vector2(now / Chunk.COOLING + HOT * randf_range(0.6, 1.0), 1.0))


## The same triangles from behind, bare and dark.
static func _turned(to: Dictionary, f: Dictionary) -> void:
	for i in range(0, f.points.size(), 3):
		for k: int in [i, i + 2, i + 1]:
			to.points.append(f.points[k])
			to.normals.append(-f.normals[k])
			to.uvs.append(Vector2(Chunk.COLD, 0.0))


static func _moved(f: Dictionary, place: Transform3D) -> Dictionary:
	return {"paint": f.paint, "tint": f.tint, "points": place * f.points, "normals": Transform3D(place.basis) * f.normals, "uvs": f.uvs, "area": place * f.area}


## Sorts faces by the nearest of some points and cuts those on a border: [mesh, middle] for each point.
static func _shards(faces: Array, seeds: PackedVector3Array, now: float) -> Array:
	var cells := []
	var walls := []
	for i in seeds.size():
		cells.append([])
		var some: Array[Plane] = []
		for j in seeds.size():
			if j != i:
				var n := (seeds[j] - seeds[i]).normalized()
				some.append(Plane(n, n.dot((seeds[i] + seeds[j]) * 0.5)))
		walls.append(some)
	for f: Dictionary in faces:
		if f.paint == torn():
			continue
		var into := []
		for i in seeds.size():
			into.append(_faces(f.paint))
			into[-1].tint = f.tint
		var p: PackedVector3Array = f.points
		var some := _near(seeds, f.area) # the only ones whose cells reach into this box
		if some.size() == 1:
			_copy(f, into[some[0]], 0, p.size())
			cells[some[0]].append(into[some[0]])
			continue
		for i in range(0, p.size(), 3):
			var a := _nearest(seeds, some, p[i])
			if a == _nearest(seeds, some, p[i + 1]) and a == _nearest(seeds, some, p[i + 2]):
				_copy(f, into[a], i, i + 3)
				continue
			for cell in some:
				var rest: Variant = [p.slice(i, i + 3), f.normals.slice(i, i + 3), f.uvs.slice(i, i + 3)]
				for plane: Plane in walls[cell]:
					rest = _split(rest, plane)[0]
					if rest == null:
						break
				if rest:
					_fan(into[cell], rest)
		for i in seeds.size():
			if not into[i].points.is_empty():
				cells[i].append(into[i])
	var out := []
	for some: Array in cells:
		if some.is_empty():
			continue
		var area := AABB(some[0].points[0], Vector3.ZERO)
		for f: Dictionary in some:
			for q: Vector3 in f.points:
				area = area.expand(q)
		var mid := area.get_center()
		# All in one surface, whatever it is made of, because there can be very many of these.
		var all := _faces(shard_paint())
		var colors := PackedColorArray()
		for turn in 2:
			for f: Dictionary in some:
				var from: int = all.points.size()
				if turn == 0:
					_copy(_moved(f, Transform3D(Basis(), -mid)), all, 0, f.points.size())
				else:
					_turned(all, _moved(f, Transform3D(Basis(), -mid)))
				var tints := PackedColorArray()
				tints.resize(all.points.size() - from)
				tints.fill(f.tint if turn == 0 else Color(0.06, 0.056, 0.053, 0.6))
				colors.append_array(tints)
		all.uvs.fill(Vector2(now / Chunk.COOLING + HOT * 0.35, 0.0)) # torn off just now
		out.append([_mesh([all], colors), mid])
	return out


static func _near(seeds: PackedVector3Array, area: AABB) -> PackedInt32Array:
	var mid := area.get_center()
	var half := area.size * 0.5
	var reach := INF # some seed is at least this near to every point of the box
	for s in seeds:
		reach = minf(reach, ((s - mid).abs() + half).length())
	var out := PackedInt32Array()
	for i in seeds.size():
		if ((seeds[i] - mid).abs() - half).max(Vector3.ZERO).length() <= reach:
			out.append(i)
	return out


static func _nearest(seeds: PackedVector3Array, some: PackedInt32Array, p: Vector3) -> int:
	var best := 0
	var least := INF
	for i in some:
		var d := p.distance_squared_to(seeds[i])
		if d < least:
			least = d
			best = i
	return best


static func _mesh(faces: Array, colors := PackedColorArray()) -> ArrayMesh:
	var out := ArrayMesh.new()
	# One surface for each material, so that a part does not take longer to draw with every bite.
	var merged := {}
	for f: Dictionary in faces:
		if not merged.has(f.paint):
			merged[f.paint] = _faces(f.paint)
		merged[f.paint].points.append_array(f.points)
		merged[f.paint].normals.append_array(f.normals)
		merged[f.paint].uvs.append_array(f.uvs)
	for f: Dictionary in merged.values():
		if f.points.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = f.points
		arrays[Mesh.ARRAY_NORMAL] = f.normals
		arrays[Mesh.ARRAY_TEX_UV] = f.uvs
		if not colors.is_empty():
			arrays[Mesh.ARRAY_COLOR] = colors
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, f.paint)
	return out


## Shots go through the hole as well: takes a box out of the solid shape, open to the nearest side.
static func _hollow(solids: Array[Convex], mid: Vector3, radius: float, box: AABB, least: float) -> Array[Convex]:
	var hole := AABB(mid, Vector3.ZERO).grow(radius * 0.6)
	var side := 0
	var gap := INF
	for i in 6:
		var d := box.end[i / 2] - mid[i / 2] if i % 2 else mid[i / 2] - box.position[i / 2]
		if d < gap:
			gap = d
			side = i
	var out_to := mid
	out_to[side / 2] = box.end[side / 2] + 0.01 if side % 2 else box.position[side / 2] - 0.01
	hole = hole.expand(out_to)
	var left: Array[Convex] = []
	var sum := 0.0
	for s in solids:
		for piece: Convex in s.carve_box(hole)[0]:
			if piece.bounds.size[piece.bounds.size.min_axis_index()] > 0.03: # no slivers
				left.append(piece)
				sum += piece.volume
	return left if sum >= least and left.size() <= SHAPES else solids


# --- Torn metal -------------------------------------------------------------------------------

## The inside of a shell and its torn edges. UV.x is when it was hot, UV.y is 1 on an edge.
static func torn() -> ShaderMaterial:
	if _torn == null:
		var shader := Shader.new()
		shader.code = "
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float clock = 0.0;
varying vec3 spot;
void vertex() { spot = VERTEX; }
void fragment() {
	float g = texture(grain, spot.xy * 1.7 + spot.zz).r;
	float h = clamp(UV.x - clock, 0.0, 1.0);
	ALBEDO = mix(vec3(0.045, 0.042, 0.04), vec3(0.32, 0.31, 0.3), UV.y) * (0.6 + 0.8 * g);
	METALLIC = 0.7;
	ROUGHNESS = 0.55;
	EMISSION = (vec3(1.0, 0.16, 0.02) * h + vec3(1.0, 0.6, 0.2) * h * h * h) * 2.0 * mix(0.12, 1.0, UV.y);
}
"
		_torn = ShaderMaterial.new()
		_torn.shader = shader
		_torn.resource_name = "torn"
		_torn.set_shader_parameter("grain", Looks.GRAIN)
	return _torn


## Shards: the colour of each spot is in the mesh, and UV.x is when it was hot.
static func shard_paint() -> ShaderMaterial:
	if _shard == null:
		var shader := Shader.new()
		shader.code = "
shader_type spatial;
uniform float clock = 0.0;
void fragment() {
	float h = clamp(UV.x - clock, 0.0, 1.0);
	ALBEDO = COLOR.rgb * 0.8;
	METALLIC = COLOR.a * 0.8;
	ROUGHNESS = 0.45;
	EMISSION = vec3(1.0, 0.2, 0.03) * h * 0.15;
}
"
		_shard = ShaderMaterial.new()
		_shard.shader = shader
	return _shard


static func set_clock(now: float) -> void:
	torn().set_shader_parameter("clock", now / Chunk.COOLING)
	shard_paint().set_shader_parameter("clock", now / Chunk.COOLING)
