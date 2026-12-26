extends SceneTree
## Holds every hand tool in turn and saves screenshots.
## Run with: godot --fixed-fps 60 --path . -s tests/play_tools.gd -- <output folder>

const Hinges := preload("res://tests/play_hinges.gd")

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	for i in 30:
		await process_frame
	var tab := InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	Input.parse_input_event(tab)
	for i in 10:
		await physics_frame
	var f: Flight = main.flight
	var a := f.astronaut
	a.boots = false
	var s := f.player
	var eye := s.to_global(Vector3(6.0, 3.0, 6.0) if OS.get_cmdline_user_args().size() > 1 else Vector3(-6.0, 3.0, -6.0))
	var way := (s.global_position - eye).normalized()
	a.enter_world(eye, eye + way, Vector3.UP)
	main.hud.visible = false
	for i in Items.TOOLS.size():
		a.tools.select(Items.tool(Items.TOOLS[i]))
		for k in 5:
			await physics_frame
		await shot("%d-%s" % [i, Items.TOOLS[i]])
	a.tools.select(Tools.HAMMER)
	a.tools._swing = Tools.STRIKE_AT * 0.95
	a.tools.set_physics_process(false)
	await shot("6-swing")
	a.tools._swing = -1.0
	var v := InputEventKey.new()
	v.physical_keycode = KEY_V
	v.pressed = true
	Input.parse_input_event(v)
	for i in [0, 1, 3]:
		a.tools.select(Items.tool(Items.TOOLS[i]))
		for k in 30:
			await physics_frame
		await shot("7-outside-%d" % i)
	main.hud.visible = true
	await shot("8-bar")
	quit()
