extends SceneTree
## Pictures of the PDCs and their page on the arm screen.
## Run with: godot --fixed-fps 60 --path . -s tests/play_pdcs.gd -- <output folder>

const Yard := preload("res://tests/pdc_yard.gd")

var main: Node
var folder := ""
var camera := Camera3D.new()


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false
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
	var f: Flight = main.flight
	var a := f.astronaut
	f.encounters.on = false
	await steps(5)
	var s: Ship = Yard.make(1, 4)
	f.take_in(s, Transform3D(Basis(), Vector3(0, 300, 0)))
	a.stand()
	a.enter_world(s.to_global(Vector3(4, 3.2, 0.5)), s.to_global(Vector3(0, 0.6, -2)))
	await steps(20)
	await shot("yard")
	a.enter_world(s.to_global(Vector3(2.6, 1.6, 2.6)), s.to_global(Vector3(0.6, 0.6, 2.0)))
	await steps(20)
	await shot("pdcs")
	main.show_arm()
	await steps(40)
	main.arm.turn_to(s.parts.filter(func(p: Part) -> bool: return p.type == "pdc")[0])
	await steps(5)
	await shot("arm-screen")
	OS.kill(OS.get_process_id())
