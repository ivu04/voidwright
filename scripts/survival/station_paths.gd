class_name StationPaths
extends RefCounted
## Where people can walk in a station, whatever its pieces are: a grid over all floors that are
## level with each other, with walls, railings and machines left out. Everything is in the space of the station.

const CELL := 0.5 # metres
const STEP := 0.35 # what people step over, and how far floors may be apart
const HEAD := 1.8 # what hangs higher is in nobody's way
const BODY := 0.27 # half the width of someone

var _grid := AStarGrid2D.new()
var _heights := {} # cell -> height of the floor


func _init(station: Station) -> void:
	var all := Rect2()
	for one in station.pieces:
		all = one.plan() if all.size == Vector2.ZERO else all.merge(one.plan())
	var low := Vector2i((all.position / CELL).floor()) - Vector2i.ONE
	_grid.region = Rect2i(low, Vector2i((all.size / CELL).ceil()) + Vector2i.ONE * 3)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	_grid.fill_solid_region(_grid.region)
	var walls: Array[Rect2] = []
	for one in station.pieces:
		for b in one.boxes:
			var plan := Rect2(b.position.x, b.position.z, b.size.x, b.size.z)
			if b.end.y > STEP:
				if b.position.y < HEAD:
					walls.append(plan)
			elif b.end.y > -STEP and minf(plan.size.x, plan.size.y) > CELL: # no curbs, they lie on a floor
				var cells := _cells(plan)
				_grid.fill_solid_region(cells, false)
				for x in range(cells.position.x, cells.end.x):
					for y in range(cells.position.y, cells.end.y):
						var c := Vector2i(x, y)
						_heights[c] = maxf(_heights.get(c, -INF), b.end.y)
	for w in walls:
		_grid.fill_solid_region(_cells(w.grow(BODY)))


## The cells whose middle is in a part of the plan.
func _cells(plan: Rect2) -> Rect2i:
	var low := Vector2i((plan.position / CELL - Vector2.ONE * 0.5).ceil())
	var high := Vector2i((plan.end / CELL - Vector2.ONE * 0.5).floor()) + Vector2i.ONE
	return Rect2i(low, (high - low).max(Vector2i.ZERO)).intersection(_grid.region)


static func _cell(at: Vector3) -> Vector2i:
	return Vector2i((Vector2(at.x, at.z) / CELL).floor())


func is_free(c: Vector2i) -> bool:
	return _grid.is_in_boundsv(c) and not _grid.is_point_solid(c)


## The height of the floor at a place.
func floor_at(at: Vector3) -> float:
	return _heights.get(_cell(at), 0.0)


## The way from one place to the nearest that can be walked to within `near` metres of another, or nothing.
## `ships` are parts of the plan where something is parked.
func way(from: Vector3, to: Vector3, near := 0.8, ships: Array[Rect2] = []) -> PackedVector3Array:
	var parked: Array[Vector2i] = []
	for s in ships:
		var cells := _cells(s.grow(BODY))
		for x in range(cells.position.x, cells.end.x):
			for y in range(cells.position.y, cells.end.y):
				if not _grid.is_point_solid(Vector2i(x, y)):
					parked.append(Vector2i(x, y))
					_grid.set_point_solid(Vector2i(x, y))
	var out := _find(from, to, near)
	for c in parked:
		_grid.set_point_solid(c, false)
	return out


func _find(from: Vector3, to: Vector3, near: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var starts := _around(from, 2.0)
	if starts.is_empty():
		return out
	for goal in _around(to, near).slice(0, 12):
		var cells := _grid.get_id_path(starts[0], goal)
		if cells.is_empty():
			continue
		var k := 0
		while k < cells.size() - 1: # straight on for as far as nothing is in the way
			var next := k + 1
			while next + 1 < cells.size() and next - k < 60 and _straight(cells[k], cells[next + 1]):
				next += 1
			k = next
			out.append(_place(cells[k]))
		if out.is_empty():
			out.append(_place(goal))
		break
	return out


func _place(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, _heights.get(c, 0.0), (c.y + 0.5) * CELL)


## Cells to stand on around a place, the nearest first.
func _around(at: Vector3, near: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var middle := _cell(at)
	var reach := ceili(near / CELL)
	for x in range(-reach, reach + 1):
		for y in range(-reach, reach + 1):
			var c := middle + Vector2i(x, y)
			if is_free(c) and Vector2(x, y).length() <= near / CELL:
				out.append(c)
	var far := func(c: Vector2i) -> float: return Vector2((c.x + 0.5) * CELL - at.x, (c.y + 0.5) * CELL - at.z).length_squared()
	out.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return far.call(a) < far.call(b))
	return out


func _straight(a: Vector2i, b: Vector2i) -> bool:
	var count := ceili(Vector2(b - a).length() * 2.5)
	for i in range(1, count):
		if not is_free(Vector2i((Vector2(a) + Vector2(b - a) * i / count + Vector2.ONE * 0.5).floor())):
			return false
	return true
