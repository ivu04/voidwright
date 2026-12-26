class_name Chunk
extends RefCounted
## A small cube of a part that has been hit by a weapon, divided into fine voxels.
## Only the spot that was hit pays for this detail.

const GLOW := 1.5 # how much wider than the damage the heat reaches
const COOLING := 1.5 # seconds from white hot to cold
const COLD := -100.0
const CELLS := 8 # most voxels along each side; thin plates use fewer across

var origin := Vector3.ZERO # corner, in part space
var cell := 0.05
var nx := CELLS
var ny := CELLS
var nz := CELLS
var hp := PackedFloat32Array() # 0 = empty
# Both at the voxels' corners, (nx + 1) × (ny + 1) × (nz + 1) of them:
var heat := PackedFloat32Array() # temperature 0..1, plus the time it was heated / COOLING
var scorch := PackedFloat32Array() # how dark it stays, 0..1
var bodies: Array = [] # connected lumps: each {"cells", "boxes": Array[Convex], "hull": Convex or null}. Never changed, only replaced.
var volume := 0.0
var center := Vector3.ZERO
var points := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var dug := false # material came or went since the last refresh()
var heated := false
# Beams show what is left of their bars instead:
var beam: BeamMesh
var shell: BeamMesh.Shell
# Rock has a surface of facets instead of cubes, see Ground:
var depths := PackedFloat32Array() # at the voxels' corners, empty for anything but rock
var sides: Array[Plane] = [] # where another part goes on, see Part.sides
var ends := PackedVector3Array() # for each point: the two corners it lies between and how far along
var ore: Ore
var mined := {} # see Ore.tally()
var _corners := PackedInt32Array() # which voxel corner each surface point is


static func make(at: Vector3, cell_size: float, cells: Vector3i) -> Chunk:
	var c := Chunk.new()
	c.origin = at
	c.cell = cell_size
	c.nx = cells.x
	c.ny = cells.y
	c.nz = cells.z
	c.hp.resize(cells.x * cells.y * cells.z)
	c.heat.resize((cells.x + 1) * (cells.y + 1) * (cells.z + 1))
	c.heat.fill(COLD)
	c.scorch.resize(c.heat.size())
	return c


func box() -> AABB:
	return AABB(origin, Vector3(nx, ny, nz) * cell)


func cell_center(i: int) -> Vector3:
	return origin + Vector3(i % nx + 0.5, (i / nx) % ny + 0.5, i / (nx * ny) + 0.5) * cell


## Fills in the voxels that a solid covers.
func fill(solid: Convex, value: float) -> void:
	var low := Vector3i(((solid.bounds.position - origin) / cell + Vector3.ONE * 0.01).floor()).max(Vector3i.ZERO)
	var high := Vector3i(((solid.bounds.end - origin) / cell - Vector3.ONE * 0.01).floor()).min(Vector3i(nx - 1, ny - 1, nz - 1))
	for z in range(low.z, high.z + 1):
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				if solid.is_box or solid.distance_to(origin + Vector3(x + 0.5, y + 0.5, z + 0.5) * cell) <= 0.0:
					hp[x + nx * (y + ny * z)] = value
					dug = true


## Starts rock off with the depths of what was there. Voxels are full or empty after that.
## What lies past one of the walls counts as part of the rock there.
func settle(some: PackedFloat32Array, walls: Array[Plane]) -> void:
	depths = some
	sides = walls
	for i in hp.size():
		var at := cell_center(i)
		var ours := sides.all(func(w: Plane) -> bool: return w.distance_to(at) <= 0.0)
		hp[i] = 1.0 if ours and Ground.full(depths, i, self) else 0.0
	dug = true


## Lowers the ground around a point. Returns true if anything changed.
func _lower(point: Vector3, share: float, spread: float) -> bool:
	var q := (point - origin) / cell
	var reach := Vector3.ONE * spread / cell
	var low := Vector3i((q - reach).ceil()).max(Vector3i.ZERO)
	var high := Vector3i((q + reach).floor()).min(Vector3i(nx, ny, nz))
	var most := cell * Ground.DEPTH
	var changed := false
	for z in range(low.z, high.z + 1):
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var u := 1.0 - q.distance_to(Vector3(x, y, z)) * cell / spread
				if u > 0.0:
					var i := x + (nx + 1) * (y + (ny + 1) * z)
					depths[i] = maxf(depths[i] - most * share * u * Ground.grain((origin / cell + Vector3(x, y, z)).round()), -most * 4.0)
					changed = true
	if not changed:
		return false
	dug = true
	low = (low - Vector3i.ONE).max(Vector3i.ZERO)
	high = high.min(Vector3i(nx - 1, ny - 1, nz - 1))
	for z in range(low.z, high.z + 1):
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				var i := x + nx * (y + ny * z)
				if hp[i] > 0.0 and not Ground.full(depths, i, self):
					hp[i] = 0.0
					var kind := ore.at(cell_center(i)) if ore else -1
					if kind >= 0:
						Ore.tally(mined, kind, cell * cell * cell * Ore.KG, cell_center(i))
	return true


## Whether a place in part space is in a voxel with any rock in it.
func holds(p: Vector3) -> bool:
	if not box().has_point(p):
		return false
	var at := Vector3i(((p - origin) / cell).floor()).min(Vector3i(nx - 1, ny - 1, nz - 1))
	for k in 8:
		if depths[at.x + (k & 1) + (nx + 1) * (at.y + (k >> 1 & 1) + (ny + 1) * (at.z + (k >> 2)))] > 0.0:
			return true
	return false


## Copies the depths where this chunk touches another one, so that both have the same.
func lend(other: Chunk, into: PackedFloat32Array) -> void:
	var shift := Vector3i(((other.origin - origin) / cell).round())
	var low := (-shift).max(Vector3i.ZERO)
	var high := (Vector3i(nx, ny, nz) - shift).min(Vector3i(other.nx, other.ny, other.nz))
	for z in range(low.z, high.z + 1):
		for y in range(low.y, high.y + 1):
			for x in range(low.x, high.x + 1):
				into[x + (other.nx + 1) * (y + (other.ny + 1) * z)] = depths[x + shift.x + (nx + 1) * (y + shift.y + (ny + 1) * (z + shift.z))]


## Whether there is still something to see. Rock can leave less than a voxel.
func bare() -> bool:
	return volume <= 0.0 and points.is_empty()


## Burns away voxels around a point and heats what is left. Returns true if anything changed.
## `full` is how much damage a voxel takes.
func burn(point: Vector3, damage: float, spread: float, now: float, full := 1.0) -> bool:
	var changed := not depths.is_empty() and _lower(point, damage / full, spread)
	var glow := spread * GLOW
	var q := (point - origin) / cell # in voxels, from the corner
	var p := q - Vector3.ONE * 0.5 # from the first voxel's centre
	var reach := Vector3.ONE * glow / cell
	var low := Vector3i((p - reach).ceil()).max(Vector3i.ZERO)
	var high := Vector3i((p + reach).floor()).min(Vector3i(nx - 1, ny - 1, nz - 1))
	for z in range(low.z, high.z + 1):
		var dz := (z - p.z) * (z - p.z)
		for y in range(low.y, high.y + 1):
			var dy := dz + (y - p.y) * (y - p.y)
			for x in range(low.x, high.x + 1):
				var i := x + nx * (y + ny * z)
				if hp[i] <= 0.0:
					continue
				var d := sqrt(dy + (x - p.x) * (x - p.x)) * cell
				if d >= glow:
					continue
				if d < spread and depths.is_empty():
					hp[i] = maxf(0.0, hp[i] - damage * (1.0 - d / spread))
					if hp[i] <= 0.0:
						dug = true
				changed = true
	if not changed:
		return false
	heated = true
	# Heat is kept at the voxels' corners and drawn blended between them, so it fades
	# out evenly. A new hit only ever adds heat: marks of older ones stay.
	var base := now / COOLING
	if heat[0] == COLD:
		heat.fill(base)
	low = Vector3i((q - reach).ceil()).max(Vector3i.ZERO)
	high = Vector3i((q + reach).floor()).min(Vector3i(nx, ny, nz))
	for z in range(low.z, high.z + 1):
		var dz := (z - q.z) * (z - q.z)
		for y in range(low.y, high.y + 1):
			var dy := dz + (y - q.y) * (y - q.y)
			for x in range(low.x, high.x + 1):
				var u := 1.0 - sqrt(dy + (x - q.x) * (x - q.x)) * cell / glow
				if u <= 0.0:
					continue
				var strength := u * u * (3.0 - 2.0 * u)
				var i := x + (nx + 1) * (y + (ny + 1) * z)
				heat[i] = maxf(heat[i], base + strength)
				scorch[i] = maxf(scorch[i], strength)
	return true


## Brings lumps, boxes and the visible surface up to date after a change.
func refresh() -> void:
	if dug:
		rebuild()
	elif heated:
		_paint()
	dug = false
	heated = false


func _paint() -> void:
	if beam:
		shell = beam.burned(self)
		return
	if not depths.is_empty():
		uvs.resize(ends.size())
		for i in ends.size():
			var e := ends[i]
			uvs[i] = Vector2(lerpf(heat[int(e.x)], heat[int(e.y)], e.z), lerpf(scorch[int(e.x)], scorch[int(e.y)], e.z))
		return
	uvs.resize(_corners.size())
	for i in _corners.size():
		uvs[i] = Vector2(heat[_corners[i]], scorch[_corners[i]])


## Works out lumps, boxes and the visible surface again.
func rebuild() -> void:
	bodies = []
	points = PackedVector3Array()
	normals = PackedVector3Array()
	_corners = PackedInt32Array()
	ends = PackedVector3Array()
	var layer := nx * ny
	var faces := [PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	var label := PackedByteArray() # 1 = already in a lump
	label.resize(hp.size())
	var mid := Vector3.ZERO
	var count := 0
	for start in hp.size():
		if hp[start] <= 0.0 or label[start]:
			continue
		# `cells` doubles as the list of voxels still to look around.
		var cells := PackedInt32Array([start])
		label[start] = 1
		var done := 0
		while done < cells.size():
			var i := cells[done]
			done += 1
			var x := i % nx
			var y := (i / nx) % ny
			var z := i / layer
			mid += Vector3(x, y, z)
			if x < nx - 1 and hp[i + 1] > 0.0:
				if not label[i + 1]:
					label[i + 1] = 1
					cells.append(i + 1)
			else:
				faces[0].append(i)
			if x > 0 and hp[i - 1] > 0.0:
				if not label[i - 1]:
					label[i - 1] = 1
					cells.append(i - 1)
			else:
				faces[1].append(i)
			if y < ny - 1 and hp[i + nx] > 0.0:
				if not label[i + nx]:
					label[i + nx] = 1
					cells.append(i + nx)
			else:
				faces[2].append(i)
			if y > 0 and hp[i - nx] > 0.0:
				if not label[i - nx]:
					label[i - nx] = 1
					cells.append(i - nx)
			else:
				faces[3].append(i)
			if z < nz - 1 and hp[i + layer] > 0.0:
				if not label[i + layer]:
					label[i + layer] = 1
					cells.append(i + layer)
			else:
				faces[4].append(i)
			if z > 0 and hp[i - layer] > 0.0:
				if not label[i - layer]:
					label[i - layer] = 1
					cells.append(i - layer)
			else:
				faces[5].append(i)
		count += cells.size()
		# Ships collide with one simple box for each lump that is solid enough.
		var boxes := _merge(cells)
		var area := boxes[0].bounds
		for b in boxes:
			area = area.merge(b.bounds)
		var solid := cells.size() * cell * cell * cell > area.get_volume() * 0.35
		bodies.append({"cells": cells, "boxes": boxes, "hull": Convex.from_box(area) if solid else null})
	if not depths.is_empty():
		Ground.mesh(self)
	elif not beam:
		for side in 6:
			_add_faces(faces[side], side)
	_paint()
	volume = count * cell * cell * cell
	center = origin + (mid / maxi(count, 1) + Vector3.ONE * 0.5) * cell


## Two triangles for each voxel that is open on one side.
func _add_faces(cells: PackedInt32Array, side: int) -> void:
	var axis := side / 2
	var strides := [1, nx + 1, (nx + 1) * (ny + 1)]
	var n := Vector3.ZERO
	n[axis] = 1.0 if side % 2 == 0 else -1.0
	var a := Vector3.ZERO
	var u := Vector3.ZERO
	u[(axis + 1) % 3] = cell
	var v := Vector3.ZERO
	v[(axis + 2) % 3] = cell
	var first := 0
	var du: int = strides[(axis + 1) % 3]
	var dv: int = strides[(axis + 2) % 3]
	var offsets: PackedVector3Array
	var steps: PackedInt32Array
	if side % 2 == 0:
		a[axis] = cell
		first = strides[axis]
		offsets = [a, a + u + v, a + u, a, a + v, a + u + v]
		steps = [first, first + du + dv, first + du, first, first + dv, first + du + dv]
	else:
		offsets = [a, a + u, a + u + v, a, a + u + v, a + v]
		steps = [0, du, du + dv, 0, du + dv, dv]
	for i in cells:
		var x := i % nx
		var y := (i / nx) % ny
		var z := i / (nx * ny)
		var at := origin + Vector3(x, y, z) * cell
		var corner := x + (nx + 1) * (y + (ny + 1) * z)
		for k in 6:
			points.append(at + offsets[k])
			normals.append(n)
			_corners.append(corner + steps[k])


## Joins the voxels of one lump into a few boxes.
func _merge(cells: PackedInt32Array) -> Array[Convex]:
	var limit := [nx, ny, nz]
	var free := PackedByteArray()
	free.resize(hp.size())
	for i in cells:
		free[i] = 1
	var out: Array[Convex] = []
	var strides := [1, nx, nx * ny]
	for i in hp.size():
		if free[i] == 0:
			continue
		var at := [i % nx, (i / nx) % ny, i / (nx * ny)]
		var span := [1, 1, 1]
		for axis in 3:
			while at[axis] + span[axis] < limit[axis] and _layer_free(free, i, span, strides, axis):
				span[axis] += 1
		for a in span[0]:
			for b in span[1]:
				for c in span[2]:
					free[i + a + b * nx + c * nx * ny] = 0
		out.append(Convex.from_box(AABB(origin + Vector3(at[0], at[1], at[2]) * cell, Vector3(span[0], span[1], span[2]) * cell)))
	return out


func _layer_free(free: PackedByteArray, start: int, span: Array, strides: Array, axis: int) -> bool:
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	var base: int = start + span[axis] * strides[axis]
	for a in span[u]:
		for b in span[v]:
			if free[base + a * strides[u] + b * strides[v]] == 0:
				return false
	return true


## A copy to change while others still read this one.
func copy() -> Chunk:
	var c := Chunk.new()
	c.origin = origin
	c.cell = cell
	c.nx = nx
	c.ny = ny
	c.nz = nz
	c.hp = hp
	c.heat = heat
	c.scorch = scorch
	c.bodies = bodies
	c.volume = volume
	c.center = center
	c.points = points
	c.normals = normals
	c.uvs = uvs
	c._corners = _corners
	c.beam = beam
	c.shell = shell
	c.ore = ore
	c.depths = depths
	c.sides = sides
	c.ends = ends
	return c


## A copy holding only the listed voxels. `alone` if it floats off with nothing beside it.
func subset(cells: PackedInt32Array, alone := false) -> Chunk:
	alone = alone and not depths.is_empty()
	if not alone and cells.size() == roundi(volume / (cell * cell * cell)):
		return self # all of them
	var c := Chunk.make(origin, cell, Vector3i(nx, ny, nz))
	c.beam = beam
	c.ore = ore
	for i in cells:
		c.hp[i] = hp[i]
	if not depths.is_empty():
		# Ground that none of these voxels touches is gone.
		var row := nx + 1
		var layer := row * (ny + 1)
		var touched := PackedByteArray()
		touched.resize(depths.size())
		for i in cells:
			var first := i % nx + row * ((i / nx) % ny) + layer * (i / (nx * ny))
			for k in 8:
				touched[first + (k & 1) + (k >> 1 & 1) * row + (k >> 2) * layer] = 1
		c.depths = depths.duplicate()
		c.sides = sides
		for i in touched.size():
			if not touched[i]:
				c.depths[i] = minf(c.depths[i], -cell * 0.1)
		if alone:
			Ground.close(c.depths, c)
	c.heat = heat.duplicate()
	c.scorch = scorch.duplicate()
	c.rebuild()
	return c
