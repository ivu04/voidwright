extends SceneTree
## Sits down in the Mole, looks at its console from the seat and from the cab, and saves
## screenshots. Run with: godot --fixed-fps 60 --path . -s tests/play_mole.gd -- <output folder>

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func wait(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else OS.get_user_data_dir()
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	root.add_child(main)
	await wait(5)
	var b: Builder = main.builder
	b.replace_all(Starters.blueprint(2))
	main.toggle_mode()
	await wait(5)
	var f: Flight = main.flight
	var seat: Part = f.player.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0]
	f.astronaut.sit(f.player, seat)
	f.radio._write({"from": "Red patrol", "color": Color("ff7a6b"), "text": "You are in our space. Turn around, or we open fire."})
	await wait(60)
	await shot("seated")
	var alt := InputEventKey.new()
	alt.physical_keycode = KEY_ALT
	alt.keycode = KEY_ALT
	alt.pressed = true
	Input.parse_input_event(alt)
	await wait(3)
	for look: Array in [["down", Vector2(0.0, -0.4)], ["left", Vector2(0.6, -0.4)], ["right", Vector2(-0.6, -0.4)]]:
		f.astronaut._free_turn = look[1]
		await wait(20)
		await shot(look[0])
	quit()
