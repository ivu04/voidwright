class_name Looks
extends RefCounted
## Models made in Blender and the materials they wear.
##
## The .glb files only carry shapes and material names. The game gives every name
## its look here, so all parts, the suit and the tools match.

const GRAIN := preload("res://textures/grain.png")
const FOIL := preload("res://textures/foil.png")
const FABRIC := preload("res://textures/fabric.png")
const CLOTH := preload("res://textures/cloth.png")

## name: [colour (linear), metallic, roughness, optional: kind, or glow strength]
const PAINTS := {
	"a_white": [Color(0.70, 0.70, 0.68), 0.0, 0.45],
	"a_alu": [Color(0.60, 0.61, 0.63), 0.75, 0.33],
	"a_dark": [Color(0.075, 0.078, 0.09), 0.6, 0.42],
	"a_steel": [Color(0.46, 0.46, 0.47), 0.8, 0.27],
	"a_copper": [Color(0.72, 0.33, 0.17), 0.8, 0.3],
	"a_gold": [Color(0.95, 0.58, 0.17), 0.88, 0.24, "foil"],
	"a_bell": [Color(0.5, 0.46, 0.42), 0.85, 0.3, "bell"],
	"a_bell_big": [Color(0.5, 0.46, 0.42), 0.85, 0.3, "bell"],
	"a_bell_huge": [Color(0.5, 0.46, 0.42), 0.85, 0.3, "bell"],
	"a_paint": [Color(0.8, 0.8, 0.8), 0.0, 0.3], # in the paint gun; it shows the colour that is in it
	"a_black": [Color(0.025, 0.025, 0.028), 0.0, 0.5],
	"a_orange": [Color(0.72, 0.17, 0.02), 0.0, 0.5],
	"a_red": [Color(0.55, 0.04, 0.02), 0.0, 0.6],
	"a_navy": [Color(0.03, 0.08, 0.3), 0.0, 0.5],
	"a_cloth": [Color(0.13, 0.17, 0.23), 0.0, 0.9, "cloth"],
	"a_strap": [Color(0.65, 0.18, 0.03), 0.0, 0.85, "cloth"],
	"a_suit": [Color(0.60, 0.585, 0.55), 0.0, 0.9, "cloth"],
	"a_suit2": [Color(0.47, 0.465, 0.445), 0.0, 0.9, "cloth"],
	"a_grey": [Color(0.15, 0.155, 0.165), 0.0, 0.6],
	"a_webbing": [Color(0.075, 0.075, 0.08), 0.0, 0.9, "cloth"],
	"a_glove": [Color(0.30, 0.31, 0.33), 0.0, 0.8, "cloth"],
	"a_sole": [Color(0.04, 0.04, 0.045), 0.1, 0.8],
	"a_visor": [Color(0.95, 0.56, 0.17), 1.0, 0.09],
	"a_green": [Color(0.15, 1.0, 0.45), 0.0, 0.5, 1.6],
	"a_blue": [Color(0.2, 0.55, 1.0), 0.0, 0.5, 2.0],
	"a_lamp": [Color(1.0, 0.95, 0.85), 0.0, 0.5, 2.0],
	"a_gun": [Color(0.10, 0.105, 0.115), 0.9, 0.36],
	"a_gun2": [Color(0.24, 0.25, 0.265), 0.9, 0.32],
	"a_rubber": [Color(0.02, 0.021, 0.023), 0.0, 0.7],
	"a_pad": [Color(0.10, 0.13, 0.17), 0.0, 0.9, "cloth"],
	"a_panel": [Color(0.33, 0.35, 0.37), 0.1, 0.42],
	"a_yellow": [Color(0.72, 0.42, 0.02), 0.0, 0.5],
	"a_screen": [Color(0.008, 0.012, 0.014), 0.0, 0.12],
	"a_led": [Color(0.25, 0.8, 1.0), 0.0, 0.5, 1.6],
	"a_ui": [Color(0.75, 0.95, 1.0), 0.0, 0.5, 1.1],
	"a_ui2": [Color(0.12, 0.42, 0.55), 0.0, 0.5, 0.9],
	"a_ore1": [Color(0.45, 0.2, 0.08), 0.0, 0.7],
	"a_ore2": [Color(0.3, 0.32, 0.35), 0.3, 0.6],
	"a_cap": [Color(1.0, 0.10, 0.035), 0.0, 0.45, 0.9], # a button; each wears its own colour in the game
	"a_captext": [Color(0.02, 0.02, 0.022), 0.0, 0.5],
	"a_amber": [Color(1.0, 0.5, 0.05), 0.0, 0.5, 2.2],
	"a_hot": [Color(1.0, 0.25, 0.08), 0.0, 0.5, 3.0],
}

## Nozzle metal tinted by heat: soot at the open end, then blue, purple and straw.
const BELL := "
shader_type spatial;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform float mouth = 0.5; // where the open end is, and how long the bell is
uniform float deep = 0.65;
varying vec3 spot;
void vertex() { spot = VERTEX; }
void fragment() {
	float t = clamp((mouth - spot.z) / deep + texture(grain, vec2(atan(spot.x, spot.y) * 0.32, spot.z)).r * 0.2 - 0.1, 0.0, 1.0);
	vec3 c = mix(vec3(0.05, 0.045, 0.045), vec3(0.12, 0.15, 0.27), smoothstep(0.0, 0.22, t));
	c = mix(c, vec3(0.26, 0.14, 0.23), smoothstep(0.22, 0.38, t));
	c = mix(c, vec3(0.5, 0.32, 0.15), smoothstep(0.38, 0.55, t));
	c = mix(c, vec3(0.52, 0.45, 0.36), smoothstep(0.55, 0.8, t));
	ALBEDO = c;
	METALLIC = 0.8;
	ROUGHNESS = 0.3;
}
"

const MORE := {"devices": ["factions", "engines", "grinder_ship", "defense", "panels", "swivels"], "tools": ["factions", "grinder"]} # files that add to another

static var _scenes := {} # file -> {name: Mesh}
static var _paints := {}


## A named mesh from res://models/<file>.glb, wearing the game's materials.
static func mesh(file: String, name: String) -> Mesh:
	_load(file)
	return _scenes[file][name]


static func has_mesh(file: String, name: String) -> bool:
	_load(file)
	return _scenes[file].has(name)


static func _load(file: String) -> void:
	if not _scenes.has(file):
		var found := {}
		for name: String in [file] + MORE.get(file, []):
			var scene: Node = load("res://models/%s.glb" % name).instantiate()
			for node in scene.find_children("*", "MeshInstance3D", true, false):
				var m: Mesh = node.mesh
				for i in m.get_surface_count():
					if not m.surface_get_material(i).resource_name.begins_with("tex_"): # baked textures keep their own look
						m.surface_set_material(i, paint(m.surface_get_material(i).resource_name))
				found[String(node.name)] = m
			scene.free()
		if found.has("seat"):
			found.seat = _with_socket(found.seat, Parts.PORTS.seat[1][0])
		_scenes[file] = found


## A mesh with one more socket for a pipe on it, which looks along +Z.
static func _with_socket(old: Mesh, at: Vector3) -> Mesh:
	var out := ArrayMesh.new()
	for i in old.get_surface_count():
		var tool := SurfaceTool.new()
		tool.append_from(old, i, Transform3D())
		tool.commit(out)
		out.surface_set_material(i, old.surface_get_material(i))
	for ring: Array in [["a_alu", 0.034, 0.047, 0.262], ["a_orange", 0.030, 0.037, 0.274], ["a_black", 0.0, 0.034, 0.262]]:
		var shape: PrimitiveMesh
		if ring[1] > 0.0:
			shape = TorusMesh.new()
			shape.inner_radius = ring[1]
			shape.outer_radius = ring[2]
			shape.ring_segments = 10
			shape.rings = 24
		else:
			shape = CylinderMesh.new()
			shape.top_radius = ring[2]
			shape.bottom_radius = ring[2]
			shape.height = 0.012
		var tool := SurfaceTool.new()
		tool.append_from(shape, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(at.x, at.y, ring[3])))
		tool.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, paint(ring[0]))
	return out


static func paint(name: String) -> Material:
	if not _paints.has(name):
		_paints[name] = _mix(name)
		_paints[name].resource_name = name # a mesh can come by here twice
	return _paints[name]


## The hand tools have their own pictures: colour, shape, and how rough and metallic each spot is.
static func _skin(name: String) -> Material:
	var m := ORMMaterial3D.new()
	m.resource_name = name
	var file := "res://textures/tools/%s_%%s.png" % name.trim_suffix("_skin")
	m.albedo_texture = load(file % "color")
	m.orm_texture = load(file % "orm")
	m.metallic = 0.65 # there is little but black space to mirror
	m.normal_enabled = true
	m.normal_texture = load(file % "normal")
	m.emission_enabled = true
	m.emission = Color.BLACK
	m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	m.emission_texture = load(file % "glow")
	m.emission_energy_multiplier = 2.0
	return m


static func _mix(name: String) -> Material:
	if name.ends_with("_skin"):
		return _skin(name)
	var look: Array = PAINTS[name]
	var kind: Variant = look[3] if look.size() > 3 else ""
	if kind is String and kind == "bell":
		var shader := Shader.new()
		shader.code = BELL
		var bell := ShaderMaterial.new()
		bell.shader = shader
		bell.set_shader_parameter("grain", GRAIN)
		if name == "a_bell_big":
			bell.set_shader_parameter("mouth", 0.93)
			bell.set_shader_parameter("deep", 1.05)
		elif name == "a_bell_huge":
			bell.set_shader_parameter("mouth", 1.67)
			bell.set_shader_parameter("deep", 2.0)
		return bell
	var m := StandardMaterial3D.new()
	m.resource_name = name
	m.albedo_color = look[0].linear_to_srgb()
	m.metallic = look[1]
	m.roughness = look[2]
	if kind is float:
		m.emission_enabled = true
		m.emission = look[0].linear_to_srgb()
		m.emission_energy_multiplier = kind
		return m
	m.uv1_triplanar = true
	if kind == "foil" or kind == "cloth":
		m.normal_enabled = true
		m.normal_texture = FOIL if kind == "foil" else CLOTH
		m.normal_scale = 0.9 if kind == "foil" else 1.0
		if kind == "cloth":
			m.albedo_texture = FABRIC
		m.uv1_scale = Vector3.ONE * (1.7 if kind == "foil" else 4.0)
	else:
		# Uneven shine is what makes paint and metal look handled.
		m.roughness_texture = GRAIN
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN if look[1] < 0.5 else BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		m.roughness = minf(look[2] * (1.7 if look[1] < 0.5 else 1.35), 1.0)
		m.uv1_scale = Vector3.ONE * (1.3 if look[1] < 0.5 else 3.0)
	return m
