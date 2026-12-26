extends SceneTree
## Pictures of the red and blue ships and of the paint gun in the game.
## Run with: godot --fixed-fps 60 --path . -s tests/play_factions.gd -- <output folder> <paint or ships>

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.9)


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	for i in 3:
		await process_frame
	RenderingServer.render_loop_enabled = false
	main.toggle_mode()
	main.flight.encounters.on = false
	await steps(5)
	main.flight.astronaut.boots = false
	if "paint" in OS.get_cmdline_user_args():
		await paint()
	else:
		await ships()
	OS.kill(OS.get_process_id()) # some drivers hang at the end


func paint() -> void:
	var f: Flight = main.flight
	var a := f.astronaut
	var ship := Factions.make("blue", "fighter")
	f.take_in(ship, Transform3D(Basis(), Vector3(0, 300, 0)))
	await steps(3)
	Coat.color = Coat.COLORS[6]
	Coat.finish = 4
	var eye := ship.global_transform * Vector3(4.5, 2.5, 1.5)
	a.enter_world(eye, ship.global_transform * Vector3(0.5, 0.6, 1.0), Vector3.UP)
	a.tools.select(Items.tool("paintgun"))
	await steps(40)
	await shot("paint-before")
	var way := -a.head_basis().z
	a.tools.gun.step(0.1, f, eye, way, true, true)
	await steps(2)
	await shot("paint-after")
	f.asked_paint.emit()
	await steps(5)
	await shot("paint-menu")


func ships() -> void:
	var f: Flight = main.flight
	var places := {"red frigate": Vector3(-26, 8, -50), "red miner": Vector3(-34, -9, -18), "red fighter": Vector3(-13, -5, -4),
		"blue frigate": Vector3(26, 8, -50), "blue miner": Vector3(32, -9, -18), "blue fighter": Vector3(13, -5, -4)}
	for key: String in places:
		var ship := Factions.make(key.get_slice(" ", 0), key.get_slice(" ", 1))
		f.take_in(ship, Transform3D(Basis(Vector3.UP, PI + (0.5 if places[key].x < 0.0 else -0.5)), Vector3(0, 400, 0) + places[key]))
		ship.freeze = true
	await steps(3)
	main.hud.visible = false
	f.astronaut.enter_world(Vector3(0, 407, 34), Vector3(0, 398, -20), Vector3.UP)
	await steps(3)
	await shot("ships")
