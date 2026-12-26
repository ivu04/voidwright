class_name DeepCaves
extends Node3D
## The great caves under the home station: two systems of halls and tunnels with a passage between them, 30 to 140 m
## down, and three shafts that lead there, see BigRock._dig_shafts(). Their walls are one net of triangles
## made by survival/make_caves.py, too hard to dig. The ore on them is in Deposits.

const CELL := Fixed.CELL
const PIECE := 48.0 # metres: what is drawn together
const THICK := 1.2 # metres of rock behind a wall that count for boots and hands

static var _made := {} # what the files hold

var shafts: Array[Vector3] = [] # where they are on the ground
var ore: Array = [] # [x, y, z, which way it grows, number in Ore.KINDS, size]
var ways: Array[Vector3] = [] # places along the middle of the tunnels
var halls: Array = [] # [middle, half the width, number in Ore.KINDS]
var body := StaticBody3D.new()
var _points: PackedVector3Array
var _normals: PackedVector3Array
var _corners: PackedInt32Array
var _grid := {} # Vector3i -> PackedInt32Array: the triangles close to that cell
var _parts := {} # the same -> Array[Part]


func _init() -> void:
	if _made.is_empty():
		_read()
	_points = _made.points
	_normals = _made.normals
	_corners = _made.corners
	_grid = _made.grid
	for p: Array in _made.list.shafts:
		shafts.append(Vector3(p[0], p[1], p[2]))
	for p: Array in _made.list.ways:
		ways.append(Vector3(p[0], p[1], p[2]))
	for h: Array in _made.list.halls:
		halls.append([Vector3(h[0], h[1], h[2]), float(h[3]), int(h[4])])
	ore = _made.list.ore


static func _read() -> void:
	var raw := FileAccess.get_file_as_bytes("res://survival/ceres_caves.bin")
	var many := raw.decode_u32(0)
	var end := 8 + many * 12
	var points := raw.slice(8, end).to_vector3_array()
	var normals := raw.slice(end, end + many * 12).to_vector3_array()
	var corners := raw.slice(end + many * 12).to_int32_array()
	var grid := {}
	for t in range(0, corners.size(), 3):
		var area := AABB(points[corners[t]], Vector3.ZERO).expand(points[corners[t + 1]]).expand(points[corners[t + 2]]).grow(Ship.CLOSE)
		var low := Vector3i((area.position / CELL).floor())
		var high := Vector3i((area.end / CELL).floor())
		for x in range(low.x, high.x + 1):
			for y in range(low.y, high.y + 1):
				for z in range(low.z, high.z + 1):
					var key := Vector3i(x, y, z)
					if not grid.has(key):
						grid[key] = PackedInt32Array()
					grid[key].append(t)
	_made = {"points": points, "normals": normals, "corners": corners, "grid": grid,
		"list": JSON.parse_string(FileAccess.get_file_as_string("res://survival/ceres_caves.json"))}


## Puts them on screen and into the hands of the physics engine.
func show_with(paint: Material) -> void:
	var pieces := {}
	var faces := PackedVector3Array()
	for t in range(0, _corners.size(), 3):
		var key := Vector3i((_points[_corners[t]] / PIECE).floor())
		if not pieces.has(key):
			pieces[key] = [PackedVector3Array(), PackedVector3Array()]
		for k in 3:
			pieces[key][0].append(_points[_corners[t + k]])
			pieces[key][1].append(_normals[_corners[t + k]])
			faces.append(_points[_corners[t + k]])
	for key: Vector3i in pieces:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pieces[key][0]
		arrays[Mesh.ARRAY_NORMAL] = pieces[key][1]
		var uvs := PackedVector2Array()
		uvs.resize(pieces[key][0].size())
		uvs.fill(Vector2(Chunk.COLD, 0.0))
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, paint)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		add_child(node)
	var shape := CollisionShape3D.new()
	shape.shape = ConcavePolygonShape3D.new()
	(shape.shape as ConcavePolygonShape3D).set_faces(faces)
	body.collision_layer = 1 | BigRock.GROUND_LAYER
	body.add_child(shape)
	add_child(body)


## The walls close to a cell of the grid, as parts for boots, hands and tools.
func near(key: Vector3i) -> Array[Part]:
	if not _parts.has(key):
		if _parts.size() > 300:
			_parts.clear()
		var found: Array[Part] = []
		if _grid.has(key):
			var part := Part.new()
			part.type = "station"
			part.size = Vector3.ONE * BigRock.SPAN
			for t: int in _grid[key]:
				part.solids.append(_slab(_points[_corners[t]], _points[_corners[t + 1]], _points[_corners[t + 2]]))
			part.measure()
			found.append(part)
		_parts[key] = found
	return _parts[key]


## The part that a place on a wall belongs to.
func part_at(point: Vector3) -> Part:
	var found := near(Vector3i((point / CELL).floor()))
	return found[0] if not found.is_empty() else null


## Whether a place is inside the caves.
func open_at(point: Vector3) -> bool:
	return halls.any(func(h: Array) -> bool: return point.distance_to(h[0]) < h[1]) or ways.any(func(p: Vector3) -> bool: return point.distance_to(p) < 8.0)


## A triangle of wall, given to the right as seen from the hollow, with some rock behind it.
static func _slab(a: Vector3, b: Vector3, c: Vector3) -> Convex:
	var back := (b - a).cross(c - a).normalized() * THICK
	var out := Convex.new()
	for face: Array in [[a, c, b], [a + back, b + back, c + back], [a, b, b + back, a + back], [b, c, c + back, b + back], [c, a, a + back, c + back]]:
		var n: Vector3 = (face[1] - face[0]).cross(face[2] - face[0]).normalized()
		out.faces.append(PackedVector3Array(face))
		out.planes.append(Plane(n, n.dot(face[0])))
	out._measure()
	return out
