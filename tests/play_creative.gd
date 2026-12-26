extends SceneTree
## Pictures of the start screen, the F10 menu and ships that were spawned.
## Run with: godot --fixed-fps 60 --path . -s tests/play_creative.gd -- <output folder> [start] [ships] [menu]

var main: Node
var folder := ""


func shot(name: String) -> void:
	print(name)
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	Engine.max_physics_steps_per_frame = 60 # frames are slow without a graphics card, so run with --fixed-fps 2 there
	main = load("res://main.tscn").instantiate()
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival-pictures.json")
	Options.file = folder.path_join("options.cfg")
	root.add_child(main)
	main.flight.encounters.on = false
	RenderingServer.render_loop_enabled = false
	for i in 5:
		await process_frame
	if "start" in OS.get_cmdline_user_args():
		await shot("start-screen")
	main.start_survival(true)
	var s: Survival = main.survival
	var a: Astronaut = main.flight.astronaut
	await steps(60)
	if "menu" in OS.get_cmdline_user_args():
		main._open_pause()
		await shot("esc-menu")
		main.pause_menu._show(true)
		await shot("esc-options")
		OS.kill(OS.get_process_id())
	if not "ships" in OS.get_cmdline_user_args():
		await shot("creative-begins")
		s.spawn.open()
		await steps(2)
		await shot("f10-menu")
		s.spawn._all.get_parent().scroll_vertical = 10000
		await steps(2)
		await shot("f10-menu-enemies")
		s.spawn.close()
	for enemy: Array in [["red", "frigate"], ["blue", "fighter"]]:
		s.spawner.add_enemy(enemy[0], enemy[1])
		while s.spawner.busy():
			await physics_frame
		await steps(120)
		await shot("spawned-" + enemy[1])
		a.look(Vector2(-900, 0))
		await steps(5)
	OS.kill(OS.get_process_id()) # some drivers hang at the end
