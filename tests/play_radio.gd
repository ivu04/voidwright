extends SceneTree
## Pictures of the radio: a warning on the screen, and the page on the arm screen.
## Run with: godot --path . --resolution 1600x900 -s tests/play_radio.gd -- <folder>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(4)
	var folder: String = OS.get_cmdline_user_args()[0]
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = "user://nowhere.json"
	root.add_child(main)
	var f: Flight = main.flight
	for i in 10:
		await process_frame
	print("begun")
	main.toggle_mode()
	RenderingServer.render_loop_enabled = false # only the pictures are drawn, which is much quicker without a graphics card
	f.encounters.on = false
	var mine := Starters.make(0)
	f.take_in(mine, Transform3D(Basis(), Vector3(0, 900, 0)))
	f.astronaut.sit(mine, mine.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	while not f.encounters.spawn("patrol", "red", {"fighter": 2}):
		pass
	while not f.encounters.spawn("convoy", "blue", {"fighter": 1, "miner": 1}):
		pass
	while f.encounters.groups.any(func(g: Dictionary) -> bool: return g.coming > 0):
		await physics_frame
	for i in 60 * 6:
		await physics_frame
	var g: Dictionary = f.encounters.groups[0]
	var p: Pilot = g.crew[0]
	mine.global_position += p.at() - p.ship.global_basis.z * 160.0 - mine.world_center()
	mine.look_at(p.at())
	mine.linear_velocity = p.ship.linear_velocity
	for i in 60 * 3:
		await physics_frame
	await _shoot(folder.path_join("radio-warning.png"))
	main.show_radio()
	for i in 90:
		await physics_frame
	f.radio.send(f.radio.contact(g), "Hello, who are you?")
	for i in 170:
		await physics_frame
	f.radio.send(f.radio.contact(g), "I'm leaving.")
	for i in 170:
		await physics_frame
	await _shoot(folder.path_join("radio-page.png"))
	quit()


func _shoot(path: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print(path)
	RenderingServer.render_loop_enabled = false
