extends SceneTree
## Uses the select tool in the shipyard and saves screenshots.
## Run with: godot --fixed-fps 60 --path . -s tests/play_select.gd -- <output folder>

var main: Node
var b: Builder
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func to(at: Vector2) -> void:
	Input.warp_mouse(at)
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	for i in 2:
		await process_frame


func button(at: Vector2, down: bool, ctrl := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = at
	e.global_position = at
	e.pressed = down
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func key(code: Key, ctrl := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		Input.parse_input_event(e)
		await process_frame


func on_screen(p: Vector3) -> Vector2:
	return b._camera.unproject_position(p)


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	RenderingServer.render_loop_enabled = false
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	for i in 3:
		await process_frame
	b = main.builder
	# The Kestrel without what is on the right, apart from the inside.
	var ship := Ship.new()
	ship.load_blueprint(Starters.blueprint(0))
	var keep := {}
	for part in ship.parts:
		if part.xform.origin.x > -2.2 and part.xform.origin.x < 2.2 or part.xform.origin.x < 0.0:
			keep[part] = true
	b.replace_all(PartGroup.blueprint(ship, keep))
	b._yaw = PI
	b._pitch = -0.5
	b._yaw = 0.35
	b._distance = 17.0
	await to(Vector2(800, 200))
	await key(KEY_Q)
	await shot("1-tool")
	var area := Rect2()
	var first := true
	for part in b.ship.parts:
		if part.xform.origin.x < -2.2:
			for p in Selector._corners_of(part, part.xform):
				area = Rect2(on_screen(p), Vector2.ZERO) if first else area.expand(on_screen(p))
				first = false
	area = area.grow(12)
	await to(area.position)
	await button(area.position, true)
	await to(area.position + area.size * 0.6)
	await to(area.end)
	await shot("2-box")
	await button(area.end, false)
	await to(Vector2(800, 120))
	await shot("3-selected")
	print(b.selector.status())
	await key(KEY_C, true)
	await key(KEY_V, true)
	await to(on_screen(Vector3(1.5, 1.0, 0.5)))
	await shot("4-carrying")
	print(b.selector.status())
	await key(KEY_ESCAPE)
	await to(area.end)
	await button(area.position, true)
	await to(area.position + Vector2(20, 20))
	await to(area.end)
	await button(area.end, false)
	b.selector.select(b.ship.parts.filter(func(p: Part) -> bool: return p.xform.origin.x < -2.2))
	await key(KEY_X)
	await to(Vector2(800, 120))
	await shot("5-mirrored")
	main.hud.guide_open = true
	var tip := on_screen(b.selector._middle + Vector3.UP * b.selector._arrow_size() * 0.8)
	await to(tip)
	await button(tip, true)
	await to(tip + Vector2(0, -30))
	await to(tip + Vector2(0, -70))
	await shot("6-arrow")
	print(b.selector.status())
	await button(tip, false)
	await key(KEY_I)
	for i in 5:
		await process_frame
	await shot("7-parts-list")
	quit()
