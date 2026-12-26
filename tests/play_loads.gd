extends SceneTree
## Takes pictures of the shipyard's structure test.
## Run with: godot --path . -s tests/play_loads.gd -- <output folder> [number of the starter ship]

var main: Node
var folder := ""


func shot(name: String) -> void:
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	await process_frame
	var b: Builder = main.builder
	var ship := int(OS.get_cmdline_user_args()[1]) if OS.get_cmdline_user_args().size() > 1 else 0
	b.replace_all(Starters.blueprint(ship))
	while b.result == null:
		await process_frame
	await shot("%d-before" % ship)
	b.set_testing(true)
	await shot("%d-safety" % ship)
	b.view.case = 8
	b.view.kind = 4
	b.repaint()
	await shot("%d-twist-in-yaw" % ship)
	b.set_testing(false)
	await shot("%d-after" % ship)
	quit()
