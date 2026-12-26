class_name LightModels
extends RefCounted
## The shapes of the ship lights and the antenna. They are made here and not in Blender,
## because a light bar can have any length. They look along -Z, and their back is at +Z.

static var _cache := {}


## The housing of a light or the whole antenna.
static func body(type: String, size: Vector3) -> Mesh:
	return _made(type, size, false)


## The part that glows. It has no material of its own.
static func lens(type: String, size: Vector3) -> Mesh:
	return _made(type, size, true)


## Both, lit, for pictures and for placing it.
static func whole(type: String, size: Vector3) -> Mesh:
	var out := ArrayMesh.new()
	for mesh: Mesh in [body(type, size), lens(type, size)]:
		for i in mesh.get_surface_count():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh.surface_get_arrays(i))
			var paint := mesh.surface_get_material(i)
			out.surface_set_material(out.get_surface_count() - 1, paint if paint else ShipLight.paint(ShipLight.TYPES[type].start.color, 0.3))
	return out


static func _made(type: String, size: Vector3, glows: bool) -> Mesh:
	var key := [type, size.snappedf(0.01), glows]
	if not _cache.has(key):
		var kit := Kit.new()
		var back := size.z / 2.0
		match type:
			"light_bar": _bar(kit, size, back, glows)
			"light_round": _round(kit, back, glows)
			"light_square": _square(kit, back, glows)
			"beacon": _beacon(kit, back, glows)
			"antenna" when not glows: _antenna(kit, size, back)
		_cache[key] = kit.mesh()
	return _cache[key]


static func _bar(kit: Kit, size: Vector3, back: float, glows: bool) -> void:
	var long := size.x
	if glows:
		kit.block("", Vector3(0, 0, back - 0.052), Vector3(long - 0.09, 0.078, 0.05), 0.016)
		return
	kit.block("a_dark", Vector3(0, 0, back - 0.008), Vector3(long - 0.03, 0.1, 0.016), 0.004)
	kit.block("a_white", Vector3(0, 0, back - 0.026), Vector3(long - 0.02, 0.14, 0.024), 0.008)
	for side: float in [-1.0, 1.0]:
		kit.block("a_alu", Vector3(side * (long / 2.0 - 0.0225), 0, back - 0.04), Vector3(0.045, 0.14, 0.078), 0.012)
		kit.block("a_dark", Vector3(0, side * 0.049, back - 0.043), Vector3(long - 0.09, 0.012, 0.022), 0.003)
	var clips := maxi(roundi(long / 0.6), 1)
	for i in range(1, clips): # what holds a long lens
		kit.block("a_alu", Vector3((float(i) / clips - 0.5) * long, 0, back - 0.052), Vector3(0.018, 0.104, 0.056), 0.004)


static func _round(kit: Kit, back: float, glows: bool) -> void:
	if glows:
		var dome := []
		for i in 9:
			var a := i * PI / 16.0
			dome.append(Vector2(cos(a) * 0.066, back - 0.044 - sin(a) * 0.066))
		kit.lathe("", dome)
		return
	kit.lathe("a_white", [Vector2(0.095, back), Vector2(0.095, back - 0.016), Vector2(0.086, back - 0.027), Vector2(0.0, back - 0.027)])
	kit.lathe("a_alu", [Vector2(0.081, back - 0.025), Vector2(0.081, back - 0.046), Vector2(0.076, back - 0.051), Vector2(0.066, back - 0.051), Vector2(0.066, back - 0.03)])
	for i in 4:
		var a := (i + 0.5) * PI / 2.0
		kit.lathe("a_steel", [Vector2(0.006, back - 0.02), Vector2(0.006, back - 0.031), Vector2(0.0, back - 0.031)], Vector2(cos(a), sin(a)) * 0.0885, 8)


static func _square(kit: Kit, back: float, glows: bool) -> void:
	if glows:
		kit.block("", Vector3(0, 0, back - 0.055), Vector3(0.13, 0.13, 0.06), 0.014)
		return
	kit.block("a_white", Vector3(0, 0, back - 0.012), Vector3(0.19, 0.19, 0.024), 0.008)
	for side: float in [-1.0, 1.0]:
		kit.block("a_alu", Vector3(side * 0.073, 0, back - 0.036), Vector3(0.014, 0.16, 0.03), 0.004)
		kit.block("a_alu", Vector3(0, side * 0.073, back - 0.036), Vector3(0.132, 0.014, 0.03), 0.004)
		for up: float in [-1.0, 1.0]:
			kit.lathe("a_steel", [Vector2(0.006, back - 0.02), Vector2(0.006, back - 0.029), Vector2(0.0, back - 0.029)], Vector2(side, up) * 0.0855, 8)


static func _beacon(kit: Kit, back: float, glows: bool) -> void:
	if glows: # ribbed glass, like that on an aircraft
		var glass := []
		for i in 13:
			glass.append(Vector2(0.056 + 0.004 * (i % 2), back - 0.07 - i * 0.007))
		for i in range(1, 7):
			var a := i * PI / 14.0
			glass.append(Vector2(cos(a) * 0.058, back - 0.154 - sin(a) * 0.03))
		kit.lathe("", glass)
		return
	kit.lathe("a_white", [Vector2(0.095, back), Vector2(0.095, back - 0.018), Vector2(0.07, back - 0.045), Vector2(0.0, back - 0.045)])
	kit.lathe("a_dark", [Vector2(0.066, back - 0.04), Vector2(0.066, back - 0.06), Vector2(0.0, back - 0.06)])
	kit.lathe("a_alu", [Vector2(0.07, back - 0.058), Vector2(0.07, back - 0.07), Vector2(0.056, back - 0.074)])
	for i in 4: # a guard around the glass
		var a := (i + 0.5) * PI / 2.0
		var way := Vector2(cos(a), sin(a))
		kit.rod("a_dark", [Vector3(way.x * 0.074, way.y * 0.074, back - 0.03), Vector3(way.x * 0.074, way.y * 0.074, back - 0.165), Vector3(way.x * 0.045, way.y * 0.045, back - 0.2), Vector3(0, 0, back - 0.205)], 0.004)
	kit.lathe("a_dark", [Vector2(0.014, back - 0.196), Vector2(0.014, back - 0.212), Vector2(0.0, back - 0.214)], Vector2.ZERO, 12)


static func _antenna(kit: Kit, size: Vector3, back: float) -> void:
	var top := -size.z / 2.0
	kit.lathe("a_white", [Vector2(0.095, back), Vector2(0.095, back - 0.02), Vector2(0.06, back - 0.06), Vector2(0.05, back - 0.16), Vector2(0.0, back - 0.16)])
	var rings := [Vector2(0.032, back - 0.15)] # the insulator
	for i in 5:
		rings.append_array([Vector2(0.032, back - 0.17 - i * 0.035), Vector2(0.046, back - 0.18 - i * 0.035), Vector2(0.046, back - 0.187 - i * 0.035), Vector2(0.032, back - 0.197 - i * 0.035)])
	kit.lathe("a_black", rings)
	# The mast gets thinner in steps, with a collar at each.
	var from := back - 0.33
	var steps := [[0.026, 0.36], [0.018, 0.68], [0.011, 0.93]]
	for step: Array in steps:
		var to := lerpf(back - 0.33, top, step[1])
		kit.lathe("a_alu", [Vector2(step[0], from), Vector2(step[0], to), Vector2(0.0, to)], Vector2.ZERO, 14)
		kit.lathe("a_dark", [Vector2(step[0], from - 0.02), Vector2(step[0] + 0.01, from - 0.025), Vector2(step[0] + 0.01, from - 0.075), Vector2(step[0], from - 0.08)], Vector2.ZERO, 14)
		from = to
	kit.lathe("a_steel", [Vector2(0.005, from), Vector2(0.004, top + 0.03)], Vector2.ZERO, 8)
	kit.lathe("a_orange", [Vector2(0.0, top + 0.04), Vector2(0.012, top + 0.032), Vector2(0.016, top + 0.018), Vector2(0.012, top + 0.005), Vector2(0.0, top)], Vector2.ZERO, 12)
	# Short rods across it, longest first.
	for i in 6:
		var z := lerpf(back - 0.33, top, 0.42 + i * 0.045)
		var half := 0.095 - i * 0.008
		kit.rod("a_steel", [Vector3(-half, 0, z), Vector3(half, 0, z)], 0.005)
	for i in 3:
		var z := lerpf(back - 0.33, top, 0.72 + i * 0.05)
		kit.rod("a_steel", [Vector3(0, -0.08, z), Vector3(0, 0.08, z)], 0.004)
	# The feed line runs up the lowest stretch.
	kit.rod("a_orange", [Vector3(0.05, 0.03, back - 0.05), Vector3(0.05, 0.02, back - 0.3), Vector3(0.033, 0.0, back - 0.45), Vector3(0.033, 0.0, lerpf(back, top, 0.34))], 0.006)


## Collects triangles by material.
class Kit extends RefCounted:
	var _tools := {}

	func _tool(material: String) -> SurfaceTool:
		if not _tools.has(material):
			_tools[material] = SurfaceTool.new()
			_tools[material].begin(Mesh.PRIMITIVE_TRIANGLES)
		return _tools[material]

	## A box with all its edges cut off by `cut`.
	func block(material: String, at: Vector3, size: Vector3, cut: float) -> void:
		var solid := Convex.from_box(AABB(-size / 2.0, size))
		for a in 3:
			for b in range(a + 1, 3):
				for i in 4:
					var n := Vector3.ZERO
					n[a] = 1.0 if i & 1 else -1.0
					n[b] = 1.0 if i & 2 else -1.0
					solid = solid.clip(Plane(n.normalized(), ((size[a] + size[b]) / 2.0 - cut) / sqrt(2.0)))
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		solid.add_triangles(points, normals)
		var tool := _tool(material)
		for i in points.size():
			tool.set_normal(normals[i])
			tool.add_vertex(points[i] + at)

	## Turns a line of [radius, z] around the axis, from the back to the front.
	func lathe(material: String, line: Array, at := Vector2.ZERO, sides := 28) -> void:
		var tool := _tool(material)
		for i in line.size() - 1:
			var p: Vector2 = line[i]
			var q: Vector2 = line[i + 1]
			if p.distance_to(q) < 0.0001:
				continue
			var normals := []
			var own := _across(p, q)
			for k: int in [i - 1, i + 1]: # smooth where the line bends only a little
				var n := own
				if k >= 0 and k < line.size() - 1:
					var other := _across(line[k], line[k + 1])
					if other.dot(own) > 0.8:
						n = (own + other).normalized()
				normals.append(n)
			for s in sides:
				var a := s * TAU / sides
				var b := (s + 1) * TAU / sides
				for corner: Array in [[p, a, 0], [q, b, 1], [q, a, 1], [p, a, 0], [p, b, 0], [q, b, 1]]:
					var way := Vector2(cos(corner[1]), sin(corner[1]))
					var n: Vector2 = normals[corner[2]]
					tool.set_normal(Vector3(way.x * n.x, way.y * n.x, n.y))
					tool.add_vertex(Vector3(at.x + way.x * corner[0].x, at.y + way.y * corner[0].x, corner[0].y))

	static func _across(p: Vector2, q: Vector2) -> Vector2:
		var d := (q - p).normalized()
		return Vector2(-d.y, d.x)

	## A thin round bar through some points.
	func rod(material: String, points: Array, radius: float, sides := 8) -> void:
		var tool := _tool(material)
		for i in points.size() - 1:
			var way: Vector3 = (points[i + 1] - points[i]).normalized()
			var u := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
			var v := way.cross(u)
			for s in sides:
				var a := u * cos(s * TAU / sides) + v * sin(s * TAU / sides)
				var b := u * cos((s + 1) * TAU / sides) + v * sin((s + 1) * TAU / sides)
				for corner: Array in [[a, i], [b, i + 1], [b, i], [a, i], [a, i + 1], [b, i + 1]]:
					tool.set_normal(corner[0])
					tool.add_vertex(points[corner[1]] + corner[0] * radius)

	func mesh() -> ArrayMesh:
		var out := ArrayMesh.new()
		for material: String in _tools:
			_tools[material].commit(out)
			if material:
				out.surface_set_material(out.get_surface_count() - 1, Looks.paint(material))
		return out
