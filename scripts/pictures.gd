class_name Pictures
extends RefCounted
## Takes pictures of models and ships, away from the scene the player sees.
## Without a screen (in tests) there is nothing to draw, and the pictures are null.

const SHIP_SIZE := Vector2i(720, 450)
const ICON_SIZE := Vector2i(256, 160)
const ICON_COLUMNS := 5
const FRAMES := 4 # drawn before the picture is taken, so the reflections are ready
const LOOK := Vector3(-0.35, 2.5, 0) # at the bow and the sunny side, as in the shipyard
const ICON_LOOK := Vector3(-0.42, 0.95, 0)


static func can_draw() -> bool:
	return DisplayServer.get_name() != "headless"


## A picture of a saved ship on a see-through background.
static func ship(host: Node, blueprint: Array) -> Image:
	if not can_draw():
		return null
	var room := _room(host, SHIP_SIZE)
	var model := Ship.new()
	model.freeze = true
	model.load_blueprint(blueprint)
	var corners := PackedVector3Array()
	for part in model.parts:
		for solid in Parts.solids(part.type, part.size):
			for p in solid.corners():
				corners.append(part.xform * p)
	room.add_child(model)
	model.set_physics_process(false)
	var turn := Basis.from_euler(LOOK)
	var camera := _camera(room, turn)
	_frame(camera, turn, corners, Vector2(SHIP_SIZE), 1.08)
	return await _take(room)


## One icon for each list of meshes, turned by its basis first. All are drawn at once, side by side.
static func icons(host: Node, items: Array[Array], turns: Array[Basis]) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	if not can_draw():
		out.resize(items.size())
		return out
	var rows := ceili(float(items.size()) / ICON_COLUMNS)
	var room := _room(host, ICON_SIZE * Vector2i(ICON_COLUMNS, rows))
	var turn := Basis.from_euler(ICON_LOOK)
	var camera := _camera(room, turn)
	var wide := float(ICON_SIZE.x) / ICON_SIZE.y
	camera.size = rows
	for i in items.size():
		var seen := AABB()
		var points := PackedVector3Array()
		for mesh: Mesh in items[i]:
			for s in mesh.get_surface_count():
				points.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
		for k in points.size():
			var p := (turns[i] * points[k]) * turn # as the camera sees it
			seen = AABB(p, Vector3.ZERO) if k == 0 else seen.expand(p)
		var grow := 0.86 / maxf(maxf(seen.size.x / wide, seen.size.y), 0.01)
		var cell := Vector3((i % ICON_COLUMNS - (ICON_COLUMNS - 1) / 2.0) * wide, (rows - 1) / 2.0 - i / ICON_COLUMNS, 0)
		for mesh: Mesh in items[i]:
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.transform = Transform3D(turns[i].scaled(Vector3.ONE * grow), turn * (cell - seen.get_center() * grow))
			room.add_child(node)
	var image := await _take(room)
	image.generate_mipmaps()
	var sheet := ImageTexture.create_from_image(image)
	for i in items.size():
		var icon := AtlasTexture.new()
		icon.atlas = sheet
		icon.region = Rect2(Vector2(ICON_SIZE * Vector2i(i % ICON_COLUMNS, i / ICON_COLUMNS)), Vector2(ICON_SIZE))
		out.append(icon)
	return out


## Moves the camera so that everything just fits.
static func _frame(camera: Camera3D, turn: Basis, corners: PackedVector3Array, view: Vector2, spare: float) -> void:
	var seen := AABB()
	for i in corners.size():
		var p := corners[i] * turn
		seen = AABB(p, Vector3.ZERO) if i == 0 else seen.expand(p)
	camera.size = maxf(maxf(seen.size.y, seen.size.x * view.y / view.x) * spare, 0.5)
	camera.position = turn * (seen.get_center() + Vector3(0, 0, seen.size.z / 2.0 + 10.0))
	camera.far = seen.size.z + 20.0


static func _camera(room: SubViewport, turn: Basis) -> Camera3D:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.transform = Transform3D(turn, turn.z * 20.0)
	room.add_child(camera)
	camera.make_current()
	return camera


## A small studio of its own: a sun, a softer light from the other side, and something to mirror.
static func _room(host: Node, size: Vector2i) -> SubViewport:
	var room := SubViewport.new()
	room.size = size
	room.own_world_3d = true
	room.transparent_bg = true
	room.msaa_3d = Viewport.MSAA_4X
	room.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	room.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	host.add_child(room)
	for light: Array in [[Vector3(-0.7, 1.7, 0), 2.2, Color(1.0, 0.97, 0.92)], [Vector3(-0.2, 3.4, 0), 0.9, Color(0.75, 0.86, 1.0)], [Vector3(0.6, 0.6, 0), 0.6, Color(0.6, 0.75, 1.0)]]:
		var lamp := DirectionalLight3D.new()
		lamp.rotation = light[0]
		lamp.light_energy = light[1]
		lamp.light_color = light[2]
		lamp.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		room.add_child(lamp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	var walls := ProceduralSkyMaterial.new()
	walls.sky_top_color = Color(0.75, 0.8, 0.88)
	walls.sky_horizon_color = Color(0.3, 0.33, 0.38)
	walls.ground_horizon_color = Color(0.2, 0.22, 0.26)
	walls.ground_bottom_color = Color(0.08, 0.09, 0.11)
	env.sky = Sky.new()
	env.sky.sky_material = walls
	env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.92)
	env.ambient_light_energy = 0.35
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	var we := WorldEnvironment.new()
	we.environment = env
	room.add_child(we)
	return room


static func _take(room: SubViewport) -> Image:
	for i in FRAMES:
		await RenderingServer.frame_post_draw
	var image := room.get_texture().get_image()
	room.queue_free()
	return image
