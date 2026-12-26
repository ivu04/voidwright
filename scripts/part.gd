class_name Part
extends RefCounted
## One beam, plate or device, placed freely in its ship's local space.
##
## Material is kept in two forms that work together:
## - solids: large convex pieces. Crashes and overloads crack these into jagged
##   shards by cutting them with planes (vertex destruction).
## - chunks: small cubes of fine voxels. Weapons turn just the spot they hit
##   into chunks and burn holes in them (voxel destruction).

const SECTION_STEP := 0.2 # distance between the slices checked for stress

static var clock := 0.0 # seconds, drives the cooling glow

var type := ""
var size := Vector3.ONE
var xform := Transform3D.IDENTITY
var hp := 0.0 # devices only
var worn := {} # devices only: what is left of their meshes, see Wreck.bite()
var bitten := 0 # how many bites are gone, or on their way
var solids: Array[Convex] = []
var chunks := {} # Vector3i -> Chunk
var bounds := AABB() # everything that is left, in part space
var whole := true
var _volume := 0.0
var _middle := Vector3.ZERO
var _fresh := {} # chunks made or copied since copy(), which are ours to change
var _dirty := {} # chunks changed since the last finish()
var _mesh: ArrayMesh # null when out of date
var _pieces: Array[Convex] = []
var _bars: BeamMesh
var ore: Ore # rock only: what is in it
var sides: Array[Plane] = [] # rock only: where it goes on in another part
var mined := {} # ore that the last burns freed, see Ore.tally()
var store: Inventory # what a storage part holds
var fuel := 0.0 # tanks only
var setup := {} # what the player set it to: hinges and buttons, see Parts.settings()
var live := {} # what a button is doing now
var coat := [] # paint on its two sides, see Coat
var plating := 0 # what a plate is made of, see Coat.MATERIALS
var foot := 0.0 # a magnetic landing foot: half its width in metres, see Feet. 0 for everything else
var ground := 0.0 # how far a grinder is with it, 0..1
var slot := -1 # which entry of the ship's blueprint this is, or a piece of, see RepairPlan
var pilot := "" # seats only: the faction of whoever sits in it, see Crew
var slain := false # and whether they are dead
# Owned by Ship:
var shape_owner := -1
var node: MeshInstance3D
var layer := 0 # which part is drawn in front where two share a plane, see PartLayers
var layer_at := Transform3D(Basis(), Vector3.INF) # where it was when it got that


static func create(part_type: String, part_xform: Transform3D, part_size := Vector3.ZERO) -> Part:
	var p := Part.new()
	p.type = part_type
	p.xform = part_xform
	p.size = Parts.exact_size(part_type, part_size) if part_size != Vector3.ZERO else Parts.DEFS[part_type].size
	p.hp = Parts.stat(part_type, "hp")
	p.solids = Parts.solids(part_type, p.size)
	p.measure()
	p.fuel = Parts.stat(part_type, "fuel")
	p.setup = Parts.settings(part_type)
	if Parts.DEFS[part_type].has("slots"):
		p.store = Inventory.new(Parts.DEFS[part_type].slots, Inventory.DEEP)
	return p


## A new part made of some of this one's material.
func piece(some_solids: Array[Convex], some_chunks: Dictionary) -> Part:
	var p := Part.new()
	p.type = type
	p.size = size
	p.xform = xform
	p.whole = false
	p.slot = slot
	p.solids = some_solids
	p.chunks = some_chunks
	p.ore = ore
	p.sides = sides
	p.coat = coat
	p.plating = plating
	p.foot = foot
	p.layer = layer
	p.layer_at = layer_at
	p._bars = bars()
	p.measure()
	return p


## A copy that can be burned on a worker thread while the game goes on with this one.
func copy() -> Part:
	var p := Part.new()
	p.type = type
	p.size = size
	p.xform = xform
	p.slot = slot
	p.solids = solids
	p.chunks = chunks.duplicate()
	p.bounds = bounds
	p.whole = whole
	p._volume = _volume
	p._middle = _middle
	p.ore = ore
	p.sides = sides
	p.coat = coat
	p.plating = plating
	p.foot = foot
	p.layer = layer
	p.layer_at = layer_at
	p._bars = bars()
	return p


## Takes over the material of a copy.
func adopt(other: Part) -> void:
	solids = other.solids
	chunks = other.chunks
	bounds = other.bounds
	whole = other.whole
	_volume = other._volume
	_middle = other._middle
	_pieces = other._pieces
	_mesh = other._mesh


func measure() -> void:
	_mesh = null
	_pieces = []
	_volume = 0.0
	_middle = Vector3.ZERO
	var first := true
	for s in solids:
		_volume += s.volume
		_middle += s.center * s.volume
		bounds = s.bounds if first else bounds.merge(s.bounds)
		first = false
	for key in chunks:
		var c: Chunk = chunks[key]
		_volume += c.volume
		_middle += c.center * c.volume
		for body in c.bodies:
			for b: Convex in body.boxes:
				bounds = b.bounds if first else bounds.merge(b.bounds)
				first = false
	if _volume > 0.0:
		_middle /= _volume


func empty() -> bool:
	return _volume <= 0.0


func mass() -> float:
	if not Parts.is_structure(type):
		return Parts.stat(type, "mass")
	return maxf(_volume * Parts.stat(type, "density"), 0.01)


## How large it is as a body. Pieces of the big asteroid count for what is left of them.
func extent() -> Vector3:
	return bounds.size if type == "rock" else size


func center() -> Vector3:
	return xform * _middle


## Every solid piece, with the voxels joined into boxes. Shared: do not change the list.
func pieces() -> Array[Convex]:
	if chunks.is_empty():
		return solids
	if _pieces.is_empty():
		var all := solids.duplicate()
		for key in chunks:
			for body in chunks[key].bodies:
				all.append_array(body.boxes)
		_pieces = all
	return _pieces


## Whether any material is closer to a ship-space point than `limit`.
func within(point: Vector3, limit: float) -> bool:
	var local := xform.affine_inverse() * point
	if _bounds_gap(local) >= limit:
		return false
	for s in solids:
		if s.distance_to(local) < limit:
			return true
	for key in chunks:
		var c: Chunk = chunks[key]
		var gap := ((local - c.box().get_center()).abs() - c.box().size * 0.5).max(Vector3.ZERO)
		if gap.length() >= limit:
			continue
		for body in c.bodies:
			for b: Convex in body.boxes:
				if b.distance_to(local) < limit:
					return true
	return false


## Whether a burn at a ship-space point could reach this part.
func in_reach(point: Vector3, spread: float) -> bool:
	return _bounds_gap(xform.affine_inverse() * point) < spread * Chunk.GLOW


func _bounds_gap(local: Vector3) -> float:
	return ((local - bounds.get_center()).abs() - bounds.size * 0.5).max(Vector3.ZERO).length()


## Distance from a ship-space point to the nearest remaining material.
func distance_to(point: Vector3) -> float:
	var local := xform.affine_inverse() * point
	var best := INF
	for s in solids:
		best = minf(best, s.distance_to(local))
	for key in chunks:
		for body in chunks[key].bodies:
			for b: Convex in body.boxes:
				best = minf(best, b.distance_to(local))
	return maxf(best, 0.0)


## Nearest spot on the remaining material: {"gap", "point", "normal"} in ship space.
## Inside the material the gap is negative and the normal shows the way out.
## Material farther than `limit` is not searched for.
func closest(point: Vector3, limit := INF) -> Dictionary:
	var local := xform.affine_inverse() * point
	var best := {"gap": INF, "point": Vector3.ZERO, "normal": Vector3.UP}
	if _bounds_gap(local) > limit:
		return best
	for s in solids:
		var c := s.closest(local)
		if c.gap < best.gap:
			best = c
	for key in chunks:
		for body in chunks[key].bodies:
			for b: Convex in body.boxes:
				var c := b.closest(local)
				if c.gap < best.gap:
					best = c
	best.point = xform * best.point
	best.normal = (xform.basis * best.normal).normalized()
	return best


## Ray test in ship space. Returns {"t", "point", "normal"} or {}.
func raycast(from: Vector3, dir: Vector3) -> Dictionary:
	var inv := xform.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	if not bounds.grow(0.01).intersects_ray(o, d):
		return {}
	var best := {}
	for s in solids:
		var h := s.raycast(o, d)
		if not h.is_empty() and h.t < best.get("t", INF):
			best = h
	for key in chunks:
		var c: Chunk = chunks[key]
		if not c.box().grow(0.01).intersects_ray(o, d):
			continue
		for body in c.bodies:
			for b: Convex in body.boxes:
				var h := b.raycast(o, d)
				if not h.is_empty() and h.t < best.get("t", INF):
					best = h
	if best.is_empty():
		return best
	return {"t": best.t, "point": from + dir * best.t, "normal": (xform.basis * best.normal).normalized()}


# --- Weapons: voxels --------------------------------------------------------------

## Burns a hole around a ship-space point. Returns true if the part changed.
## Call finish() after the last of a series of burns.
func burn(point: Vector3, damage: float, spread: float) -> bool:
	var local := xform.affine_inverse() * point
	var glow := spread * Chunk.GLOW
	if _bounds_gap(local) >= glow:
		return false
	var cell := Parts.stat(type, "voxel")
	var side := cell * Chunk.CELLS
	var corner := -size / 2.0
	var low := Vector3i(((local - Vector3.ONE * glow - corner) / side).floor())
	var high := Vector3i(((local + Vector3.ONE * glow - corner) / side).floor())
	var full := Parts.stat(type, "hp")
	var cells := Vector3i((size / cell).round()).max(Vector3i.ONE)
	low = low.max(Vector3i.ZERO)
	high = high.min((cells - Vector3i.ONE) / Chunk.CELLS)
	var changed := false
	var hit := {} # Vector3i -> Chunk
	var fresh := {} # those of them that have just been made
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			for z in range(low.z, high.z + 1):
				var key := Vector3i(x, y, z)
				var area := AABB(corner + Vector3(key) * side, Vector3.ONE * side)
				if area.get_center().distance_to(local) > glow + side * 0.87:
					continue
				var chunk: Chunk = chunks.get(key)
				var left: Array[Convex] = []
				var opened := false
				var solid := false
				for s in solids:
					if s.bounds.grow(-0.001).intersects(area):
						solid = true
						break
				if chunk == null and not solid:
					continue
				var depths := _survey(key, area, cell, cells) if chunk == null and type == "rock" else PackedFloat32Array()
				if chunk and not _fresh.has(key):
					chunk = chunk.copy()
					chunks[key] = chunk
					_fresh[key] = true
				for s in solids:
					if not solid:
						break
					if not s.bounds.grow(-0.001).intersects(area):
						left.append(s)
						continue
					var cut := s.carve_box(area)
					left.append_array(cut[0])
					if cut[1]:
						if chunk == null:
							chunk = Chunk.make(area.position, cell, (cells - key * Chunk.CELLS).min(Vector3i.ONE * Chunk.CELLS))
							chunk.beam = bars()
							chunk.ore = ore
							_fresh[key] = true
						if depths.is_empty():
							chunk.fill(cut[1], full)
						opened = true
				if opened:
					solids = left
					chunks[key] = chunk
					fresh[key] = true
					if not depths.is_empty():
						chunk.settle(depths, sides)
				if chunk:
					hit[key] = chunk
	# Only burned once all are there, so that chunks of rock can look at each other.
	for key: Vector3i in hit:
		if hit[key].burn(local, damage, spread, clock, full) or fresh.has(key):
			_dirty[key] = true
			changed = true
	return changed


## How deep the rock is around where a chunk is about to be, see Ground.
func _survey(key: Vector3i, area: AABB, cell: float, cells: Vector3i) -> PackedFloat32Array:
	var chunk := Chunk.make(area.position, cell, (cells - key * Chunk.CELLS).min(Vector3i.ONE * Chunk.CELLS))
	var beside: Array[Chunk] = []
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var other: Chunk = chunks.get(key + Vector3i(x, y, z))
				if other:
					beside.append(other)
	var out := Ground.survey(chunk, solids, sides, func(p: Vector3) -> bool:
		return beside.any(func(c: Chunk) -> bool: return c.holds(p)))
	for c in beside:
		c.lend(chunk, out)
	return out


## Brings everything up to date after burning. Returns true if material is gone.
func finish() -> bool:
	var dug := false
	for key in _dirty:
		var chunk: Chunk = chunks[key]
		dug = dug or chunk.dug
		for kind: int in chunk.mined:
			var found: Array = chunk.mined[kind]
			Ore.tally(mined, kind, found[0], found[1] / found[0])
		chunk.mined = {}
		chunk.refresh()
		if chunk.bare():
			chunks.erase(key)
	_dirty.clear()
	_fresh.clear()
	whole = false
	measure()
	return dug


# --- Crashes and overloads: shards ----------------------------------------------------

## Cracks the material within `radius` of a ship-space point into about `count`
## jagged shards. The rest of the part stays, with a broken edge.
func shatter(point: Vector3, radius: float, count: int) -> Array[Part]:
	var out: Array[Part] = []
	var local := xform.affine_inverse() * point
	if _bounds_gap(local) >= radius:
		return out
	# An irregular region around the point, reaching out only along the part's long sides.
	var thin := size[size.min_axis_index()]
	var long: Array[int] = []
	for axis in 3:
		if size[axis] > thin * 3.0 or type == "rock":
			long.append(axis)
	var ways: Array[Vector3] = []
	var tilt := 0.45
	if long.size() == 1:
		for side in [-1.0, 1.0]:
			var n := Vector3(randf_range(-tilt, tilt), randf_range(-tilt, tilt), randf_range(-tilt, tilt))
			n[long[0]] = side
			ways.append(n.normalized())
	elif long.size() == 2:
		var start := randf() * TAU
		for i in 6:
			var angle := start + (i + randf_range(-0.3, 0.3)) * TAU / 6.0
			var n := Vector3.ONE * randf_range(-0.2, 0.2)
			n[long[0]] = cos(angle)
			n[long[1]] = sin(angle)
			ways.append(n.normalized())
	else:
		for i in 9:
			ways.append(Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized())
	var region: Array[Plane] = []
	for n in ways:
		region.append(Plane(n, n.dot(local) + radius * randf_range(0.6, 1.0)))
	var kept: Array[Convex] = []
	var broken: Array[Convex] = []
	for s in solids:
		if s.distance_to(local) >= radius:
			kept.append(s)
			continue
		var rest := s
		for plane in region:
			var beyond := rest.clip(-plane)
			if beyond:
				kept.append(beyond)
			rest = rest.clip(plane) if beyond != rest else null
			if rest == null:
				break
		if rest:
			broken.append(rest)
	# Shard centres, crowded near the point of impact.
	var seeds := PackedVector3Array()
	var room := bounds.intersection(AABB(local - Vector3.ONE * radius, Vector3.ONE * radius * 2.0))
	for i in count:
		var p := room.position + room.size * Vector3(randf(), randf(), randf())
		var near := local.clamp(room.position, room.end)
		seeds.append(near + (p - near) * sqrt(randf()))
	var groups := Convex.voronoi(broken, seeds) if not broken.is_empty() else []
	var changed := not groups.is_empty()
	for g: Array[Convex] in groups:
		out.append(piece(g, {}))
	# Voxels inside the region come loose along with it.
	for key in chunks.keys():
		var c: Chunk = chunks[key]
		var stay := PackedInt32Array()
		var loose := PackedInt32Array()
		for i in c.hp.size():
			if c.hp[i] <= 0.0:
				continue
			var at := c.cell_center(i)
			var inside := at.distance_to(local) < radius * 1.5
			for plane in region:
				inside = inside and plane.distance_to(at) <= 0.0
			if inside:
				loose.append(i)
			else:
				stay.append(i)
		if loose.is_empty():
			continue
		changed = true
		out.append(piece([] as Array[Convex], {key: c.subset(loose, true)}))
		if stay.is_empty():
			chunks.erase(key)
		else:
			chunks[key] = c.subset(stay)
	if changed:
		solids = kept
		whole = false
		measure()
	return out


## If the material is no longer connected, returns it as separate parts.
func fragments() -> Array[Part]:
	var out: Array[Part] = []
	if empty():
		return out
	if whole:
		out.append(self)
		return out
	# Lumps: each solid, and each connected body of voxels.
	var lumps := [] # [boxes, bounds, chunk key or null, body]
	for s in solids:
		lumps.append([[s], s.bounds, null, null])
	for key in chunks:
		for body in chunks[key].bodies:
			var area: AABB = body.boxes[0].bounds
			for b: Convex in body.boxes:
				area = area.merge(b.bounds)
			lumps.append([body.boxes, area, key, body])
	var group := PackedInt32Array()
	group.resize(lumps.size())
	group.fill(-1)
	var total := 0
	for start in lumps.size():
		if group[start] >= 0:
			continue
		group[start] = total
		var stack := [start]
		while not stack.is_empty():
			var i: int = stack.pop_back()
			var reach: AABB = lumps[i][1].grow(0.004)
			for j in lumps.size():
				if group[j] < 0 and reach.intersects(lumps[j][1]) and _joined(lumps[i][0], lumps[j][0]):
					group[j] = total
					stack.append(j)
		total += 1
	if total == 1:
		out.append(self)
		return out
	for id in total:
		var some: Array[Convex] = []
		var cells := {}
		for i in lumps.size():
			if group[i] != id:
				continue
			if lumps[i][2] == null:
				some.append(lumps[i][0][0])
			else:
				var list: PackedInt32Array = cells.get(lumps[i][2], PackedInt32Array())
				list.append_array(lumps[i][3].cells)
				cells[lumps[i][2]] = list
		var parts := {}
		for key in cells:
			parts[key] = chunks[key].subset(cells[key], some.is_empty())
		out.append(piece(some, parts))
	return out


static func _joined(a: Array, b: Array) -> bool:
	for p: Convex in a:
		for q: Convex in b:
			if p.touches(q):
				return true
	return false


# --- Mesh and collision ------------------------------------------------------------------

## The bars a beam is made of, or null for other parts.
func bars() -> BeamMesh:
	if _bars == null and type in Structure.BEAMS:
		_bars = BeamMesh.of(type, size)
	return _bars


func mesh() -> Mesh:
	if worn.has(""):
		return worn[""].mesh
	if ShipLight.is_light(type) or type == "antenna":
		return LightModels.body(type, size)
	if type in Pdc.TYPES:
		return Pdc.base(type)
	if not Parts.is_structure(type):
		return Looks.mesh("controls" if Looks.has_mesh("controls", type) else "devices", type)
	if whole and type in Structure.BEAMS:
		return bars().mesh(Parts.structure_material(type))
	if _mesh == null:
		build()
	if _mesh.get_surface_count() > 0 and _mesh.surface_get_material(0) == null:
		_mesh.surface_set_material(0, paint())
	return _mesh


## Makes the mesh, all but its material. Can be done ahead on a worker thread.
func build() -> void:
	_mesh = ArrayMesh.new()
	var arrays := surface()
	if not arrays[Mesh.ARRAY_VERTEX].is_empty():
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## Whether there is anything to see: a lump from between the bars of a beam shows nothing.
func visible() -> bool:
	return mesh().get_surface_count() > 0


func paint() -> Material:
	return ore.material() if ore else Parts.structure_material(type)


## The ore in a piece of rock, judged by a few points inside it.
func ore_inside() -> Dictionary:
	var found := {}
	if ore == null:
		return found
	for s in pieces():
		var corners := s.corners()
		for c in corners:
			var p := s.center.lerp(c, 0.5)
			var kind := ore.at(p)
			if kind >= 0:
				Ore.tally(found, kind, s.volume / corners.size() * Ore.KG, p)
	return found


## All there is to see of this part, as mesh arrays.
func surface() -> Array:
	var beam := bars()
	if beam:
		var shells: Array[BeamMesh.Shell] = []
		for s in solids:
			if s.shell == null:
				s.shell = beam.cut(s)
			shells.append(s.shell)
		for key in chunks:
			shells.append(chunks[key].shell)
		return beam.join(shells).arrays()
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for s in solids:
		s.add_triangles(points, normals)
	var uvs := PackedVector2Array()
	uvs.resize(points.size())
	uvs.fill(Vector2(Chunk.COLD, 0.0))
	for key in chunks:
		points.append_array(chunks[key].points)
		normals.append_array(chunks[key].normals)
		uvs.append_array(chunks[key].uvs)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	return arrays


## Collision shapes. Voxels get one simple hull per lump: weapons and people use
## the exact shape, so only ship-to-ship contact sees the simplification.
func shapes() -> Array[Shape3D]:
	var out: Array[Shape3D] = []
	for s in solids:
		out.append(s.shape())
	for key in chunks:
		for body in chunks[key].bodies:
			if body.hull:
				out.append(body.hull.shape())
	return out


## Where two parts touch, going by their sizes if they are damaged: up to `limit` well-spread bolt positions in ship space.
static func contact_points(a: Part, b: Part, limit := 6) -> Array[Vector3]:
	const TOUCH := 0.04
	if a.size.x * a.size.y * a.size.z > b.size.x * b.size.y * b.size.z:
		var swap := a
		a = b
		b = swap
	var to_b := b.xform.affine_inverse() * a.xform
	var half := a.size / 2.0
	var overlap := (to_b.affine_inverse() * AABB(-b.size / 2.0, b.size)).grow(TOUCH).intersection(AABB(-half, a.size).grow(0.001))
	var found: Array[Vector3] = []
	if overlap.size == Vector3.ZERO:
		return found
	var targets: Array[Convex] = []
	if b.whole:
		targets = Parts.solids(b.type, b.size)
	else:
		targets.append(Convex.from_box(AABB(-b.size / 2.0, b.size)))
	var touches := func(p: Vector3) -> bool:
		for t: Convex in targets:
			if t.distance_to(to_b * p) <= TOUCH:
				return true
		return false
	if a.type in ["triangle", "angled", "corner"]:
		_sample_faces(a, overlap, touches, found)
	for axis in 3 if found.is_empty() and not a.type in ["triangle", "angled", "corner"] else 0:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var steps_u := clampi(ceili(overlap.size[u] / 0.15), 1, 40)
		var steps_v := clampi(ceili(overlap.size[v] / 0.15), 1, 40)
		for side in [-half[axis], half[axis]]:
			if side < overlap.position[axis] - 0.001 or side > overlap.end[axis] + 0.001:
				continue
			for i in steps_u + 1:
				for j in steps_v + 1:
					var p := Vector3.ZERO
					p[axis] = side
					p[u] = overlap.position[u] + overlap.size[u] * i / steps_u
					p[v] = overlap.position[v] + overlap.size[v] * j / steps_v
					p = p.clamp(-half, half)
					if touches.call(p):
						found.append(a.xform * p)
	return _spread(found, limit)


## The same for shapes that are not boxes: tries points all over their faces.
static func _sample_faces(a: Part, area: AABB, touches: Callable, found: Array[Vector3]) -> void:
	for s in a.solids:
		for i in s.faces.size():
			var f := s.faces[i]
			var u := (f[1] - f[0]).normalized()
			var v := s.planes[i].normal.cross(u)
			var low := Vector2.INF
			var high := -Vector2.INF
			for p in f:
				var q := Vector2((p - f[0]).dot(u), (p - f[0]).dot(v))
				low = low.min(q)
				high = high.max(q)
			var steps := Vector2i(((high - low) / 0.15).ceil()).clamp(Vector2i.ONE, Vector2i(80, 80))
			for x in steps.x + 1:
				for y in steps.y + 1:
					var p := f[0] + u * lerpf(low.x, high.x, float(x) / steps.x) + v * lerpf(low.y, high.y, float(y) / steps.y)
					if area.has_point(p) and s.distance_to(p) < 0.002 and touches.call(p):
						found.append(a.xform * p)


## Keeps a spread-out subset: repeatedly takes the point farthest from those chosen.
static func _spread(found: Array[Vector3], limit: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if found.is_empty():
		return out
	out.append(found[0])
	var nearest: Array[float] = []
	for p in found:
		nearest.append(p.distance_to(out[0]))
	while out.size() < limit:
		var pick := 0
		for i in found.size():
			if nearest[i] > nearest[pick]:
				pick = i
		if nearest[pick] < 0.12:
			break
		out.append(found[pick])
		for i in found.size():
			nearest[i] = minf(nearest[i], found[i].distance_to(found[pick]))
	return out
