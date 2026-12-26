class_name PartLayers
extends RefCounted
## Beams and plates may run through each other, also in ships that players build, and then some
## of their faces lie in the same plane. Two such faces flicker, for the graphics card draws now
## one and now the other. So each part gets a layer, other than those of the parts it shares a
## plane with, and structure.gdshaderinc draws a higher layer a hair further back. Nothing moves:
## collisions, welds and saved ships know nothing of it. Devices are in front of all, in layer 0.

const MOST := 12
const CLOSE := 0.005 # metres between two planes that count as one
const LEAST := 0.004 # metres that two faces have to overlap


## Gives a layer to every part that has none yet, or that has moved since.
static func sort(parts: Array[Part]) -> void:
	put(plan(parts))


## Finds those layers: {part: layer}. It changes nothing, so a worker can do it.
static func plan(parts: Array[Part]) -> Dictionary:
	var out := {}
	var fresh := parts.filter(func(p: Part) -> bool: return Parts.is_structure(p.type) and p.type != "rock" and not p.layer_at.is_equal_approx(p.xform))
	if fresh.is_empty():
		return out
	var planes := {} # plane -> what lies in it, as [layer, box around the face]
	for part: Part in fresh:
		out[part] = 0
		for face in _faces(part):
			for key: Vector4i in face[0]:
				planes[key] = []
	for part in parts:
		if part.layer > 0 and not out.has(part):
			for face in _faces(part):
				for key: Vector4i in face[0]:
					if planes.has(key):
						planes[key].append([part.layer, face[1]])
	for part: Part in fresh:
		var taken := {}
		var faces := _faces(part)
		for face in faces:
			var box: AABB = face[1]
			for key: Vector4i in face[0]:
				for other: Array in planes[key]:
					if not taken.has(other[0]) and box.intersects(other[1]):
						taken[other[0]] = true
		var layer := 1
		while taken.has(layer) and layer < MOST:
			layer += 1
		out[part] = layer
		for face in faces:
			for key: Vector4i in face[0]:
				planes[key].append([layer, face[1]])
	return out


static func put(layers: Dictionary) -> void:
	for part: Part in layers:
		part.layer = layers[part]
		part.layer_at = part.xform
		show(part)


static func show(part: Part) -> void:
	if part.node:
		part.node.set_instance_shader_parameter("part_layer", float(part.layer))


## The six sides of the box around a part, as [names of the plane, box around it in the ship].
static func _faces(part: Part) -> Array:
	var out := []
	var half := part.size / 2.0
	for axis in 3:
		var normal := part.xform.basis[axis]
		var a := part.xform.basis[(axis + 1) % 3] * maxf(half[(axis + 1) % 3] - LEAST / 2.0, 0.001)
		var b := part.xform.basis[(axis + 2) % 3] * maxf(half[(axis + 2) % 3] - LEAST / 2.0, 0.001)
		var reach := a.abs() + b.abs() + normal.abs() * CLOSE
		for side: float in [-1.0, 1.0]:
			var middle := part.xform.origin + normal * half[axis] * side
			var way := Vector3i((normal * side * 50.0).round())
			var far := middle.dot(normal * side) / (CLOSE * 4.0)
			var keys := [Vector4i(way.x, way.y, way.z, floori(far - 0.125))]
			if floori(far + 0.125) != keys[0].w:
				keys.append(Vector4i(way.x, way.y, way.z, floori(far + 0.125)))
			out.append([keys, AABB(middle - reach, reach * 2.0)])
	return out
