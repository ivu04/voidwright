class_name LoadView
extends Node3D
## What the shipyard shows during a structure test: solid beams and hard points, beams
## in the colour of their load, and everything else as faint as glass.

const COLORS := [Color(0.12, 0.85, 0.30), Color(1.0, 0.80, 0.05), Color(1.0, 0.13, 0.08)] # by LoadTest grade
const SOLID := ["hardpoint", "point", "nozzle_point"]
const SCALE := [Color(0.10, 0.16, 0.30), Color(0.15, 0.55, 0.95), Color(0.95, 0.97, 1.0)] # for one kind of force, from none to the most
const STEPS := 20
const REPLACED := &"load_view_before" # what a node looked like, kept on the node itself

var case := -1 # of LoadTest, or -1 for the worst of all
var kind := -1 # of Structure.FORCES, or -1 for the margin of safety
var most := 0.0 # the load that the brightest colour stands for

var _spots := _instances(SphereMesh.new(), true) # welds that are too weak
var _arrows := _instances(_arrow(), false) # engines that fire
static var _faint: ShaderMaterial


func _init() -> void:
	add_child(_spots)
	add_child(_arrows)
	visible = false


## Paints the ship. `test` is null while the sums are still running.
func paint(ship: Ship, test: LoadTest) -> void:
	visible = true
	if test and case >= test.cases.size():
		case = -1
	var index := {}
	if test:
		for i in test.parts.size():
			index[test.parts[i]] = i
	most = 0.0
	if test and kind >= 0:
		for i in test.parts.size():
			if LoadTest.is_beam(test.parts[i]):
				most = maxf(most, test.most(case)[i][kind])
	for part in ship.parts:
		if part.node == null:
			continue
		if part.type in SOLID:
			restore(part.node)
		elif not LoadTest.is_beam(part):
			_replace(part.node, faint())
		elif not index.has(part):
			_replace(part.node, _paint(Color(0.45, 0.48, 0.52)))
		else:
			_replace(part.node, _paint(color(test, index[part])))
	for node: GeometryInstance3D in [ship._tubes] + (ship._beads.blocks() if ship._beads else []):
		if node:
			_replace(node, faint())
	_mark_welds(test)
	_mark_engines(test)


## Gives the ship its own looks back.
func clear(ship: Ship) -> void:
	visible = false
	if ship == null:
		return
	for node in ship.get_children():
		if node is GeometryInstance3D:
			restore(node)
	if ship._beads:
		for node: GeometryInstance3D in ship._beads.blocks():
			restore(node)


func color(test: LoadTest, i: int) -> Color:
	if kind < 0:
		return COLORS[LoadTest.grade(test.loads(case)[i])]
	return scale_color(test.most(case)[i][kind] / maxf(most, 1e-6))


static func scale_color(level: float) -> Color:
	var at := roundf(clampf(level, 0.0, 1.0) * STEPS) / STEPS * 2.0
	return (SCALE[0] as Color).lerp(SCALE[1], at) if at < 1.0 else (SCALE[1] as Color).lerp(SCALE[2], at - 1.0)


## Dots on the welds of beams and hard points that have less than the margin.
func _mark_welds(test: LoadTest) -> void:
	var at: Array[Transform3D] = []
	var colors: Array[Color] = []
	if test and kind < 0:
		var load := test.welds(case)
		var s := test.cases[0]
		for j in load.size():
			var level := LoadTest.grade(load[j])
			if level != LoadTest.GOOD:
				at.append(Transform3D(Basis(), s.joint_pos[j]))
				colors.append(COLORS[level])
	_fill(_spots, at, colors)


## An arrow into every engine that fires, as long as it pushes hard.
func _mark_engines(test: LoadTest) -> void:
	var at: Array[Transform3D] = []
	if test and case >= 0:
		for fire: Array in test.burning[case]:
			var part: Part = fire[0]
			var long: float = 0.3 + 1.2 * fire[1]
			at.append(part.xform * Transform3D(Basis.from_scale(Vector3(1, 1, long)), Vector3(0, 0, part.size.z / 2.0 + 0.05)))
	_fill(_arrows, at, [])


static func _fill(node: MultiMeshInstance3D, at: Array[Transform3D], colors: Array[Color]) -> void:
	node.visible = not at.is_empty()
	if at.is_empty():
		return # and never zero instances, see Ship._update_flames()
	node.multimesh.instance_count = at.size()
	for i in at.size():
		node.multimesh.set_instance_transform(i, at[i])
		if node.multimesh.use_colors:
			node.multimesh.set_instance_color(i, colors[i])


static func _instances(mesh: Mesh, colored: bool) -> MultiMeshInstance3D:
	if mesh is SphereMesh:
		mesh.radius = 0.12
		mesh.height = 0.24
		mesh.radial_segments = 16
		mesh.rings = 8
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_colors = colored
	node.multimesh.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = colored
	paint.albedo_color = Color.WHITE if colored else Color(0.45, 0.85, 1.0)
	if colored: # seen through the beams around them
		paint.no_depth_test = true
		paint.render_priority = 10
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	node.material_override = paint
	return node


## One metre long, with its point at the middle and pointing along -Z.
static func _arrow() -> Mesh:
	var tool := SurfaceTool.new()
	for piece: Array in [[0.0, 0.13, 0.3, 0.15], [0.045, 0.045, 0.7, 0.65]]: # radius in front and behind, length, middle
		var cone := CylinderMesh.new()
		cone.top_radius = piece[0]
		cone.bottom_radius = piece[1]
		cone.height = piece[2]
		cone.radial_segments = 16
		tool.append_from(cone, 0, Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(0, 0, piece[3])))
	return tool.commit()


static func _paint(c: Color) -> StandardMaterial3D:
	return Parts.material(c, 0.0, 0.55, 0.6)


## Many of these lie behind each other. Together they come to about 95% see-through, a
## little less at the rims so that shapes can be made out.
static func faint() -> ShaderMaterial:
	if _faint == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;
			render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_back;
			void fragment() {
				float rim = 1.0 - abs(dot(normalize(NORMAL), VIEW));
				ALBEDO = vec3(0.62, 0.78, 0.95);
				ALPHA = 0.005 + 0.03 * rim * rim * rim;
			}"
		_faint = ShaderMaterial.new()
		_faint.shader = shader
	return _faint


static func _replace(node: Node, look: Material) -> void:
	if node is Label3D:
		if not node.has_meta(REPLACED):
			node.set_meta(REPLACED, node.visible)
		node.visible = false
	elif node is GeometryInstance3D:
		if not node.has_meta(REPLACED):
			node.set_meta(REPLACED, [node.material_override, node.cast_shadow])
		node.material_override = look
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_replace(child, look)


static func restore(node: Node) -> void:
	if node.has_meta(REPLACED):
		var before: Variant = node.get_meta(REPLACED)
		if node is Label3D:
			node.visible = before
		else:
			node.material_override = before[0]
			node.cast_shadow = before[1]
		node.remove_meta(REPLACED)
	for child in node.get_children():
		restore(child)
