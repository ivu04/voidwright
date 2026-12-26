extends SceneTree
## Builds a small ship with a console in front of the seat, sits down and uses it, and saves
## screenshots. Run with: godot --fixed-fps 60 --path . -s tests/play_panels.gd -- <output folder>

const Tests := preload("res://tests/panel_tests.gd")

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


func key(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	await process_frame


## A console: a panel on the seat, angled ones and another panel above it, and wings at the sides.
static func console(s: Ship, seat: Part, big := true) -> void:
	var button := func(on: Part, x: float, y: float, does: String, color: int, mode := "hold") -> void:
		var b := Tests.put(s, "button", on, Vector3(x, y, 0))
		b.setup = PushButton.clean({"does": does, "text": Commands.ALL[does][0], "color": color, "mode": mode})
	var low := Tests.put(s, "panel", seat, Vector3.ZERO)
	Tests.put(s, "screen", low, Vector3(0.4, 0, 0)).setup = PanelScreen.clean({"show": "chat"})
	Tests.put(s, "screen", low, Vector3(-0.4, 0, 0)).setup = PanelScreen.clean({"show": "ship"})
	button.call(low, 0.1, 0.1, "dampers", 3)
	button.call(low, -0.1, 0.1, "dock", 4)
	button.call(low, 0.1, -0.1, "full", 2)
	button.call(low, -0.1, -0.1, "cut", 0)
	if not big:
		return
	for m: float in [1.0, -1.0]:
		var bend := Tests.put(s, "panel_bend", low, Vector3(0.6 * m, 0, 0))
		var wing := Tests.put(s, "panel_bend", bend, Vector3(0, 0.1, 0))
		if m > 0.0: # the pilot's left
			button.call(bend, 0.1, 0, "left", 6)
			button.call(bend, -0.1, 0, "turn_left", 5)
			button.call(wing, 0.1, 0, "forward", 6)
			button.call(wing, -0.1, 0, "back", 6)
		else:
			button.call(bend, 0.1, 0, "turn_right", 5)
			button.call(bend, -0.1, 0, "right", 6)
			button.call(wing, 0.1, 0, "gun", 1)
			button.call(wing, -0.1, 0, "fire", 0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	folder = args[0] if args.size() > 0 else OS.get_user_data_dir()
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	root.add_child(main)
	await wait(5)
	var s := Tests.hull()
	var bare := s.to_blueprint()
	console(s, Tests.find(s, "seat"))
	var design := s.to_blueprint()
	s.free()
	var b: Builder = main.builder
	for look: Array in [["bare", bare], ["console", design]]:
		b.replace_all(look[1])
		b._focus = Vector3(0, 0.9, -0.2)
		b._distance = 3.0
		b._yaw = 2.6
		b._pitch = -0.35
		await shot("1-yard-" + look[0])
		b._yaw = 0.5
		await shot("1-yard-" + look[0] + "-back")
	main.toggle_mode()
	await wait(5)
	var f: Flight = main.flight
	f.astronaut.sit(f.player, Tests.find(f.player, "seat"))
	f.radio._write({"text": "Radio contact: Red patrol", "note": true})
	f.radio._write({"from": "Red patrol", "color": Color("ff7a6b"), "text": "You are in our space. Turn around, or we open fire."})
	f.radio._write({"from": "You to Red patrol", "color": Radio.COLORS.me, "mine": true, "text": "On my way out."})
	await wait(30)
	await shot("2-seated")
	await key(KEY_ALT)
	await wait(3)
	f.astronaut._free_turn = Vector2(0.09, -0.45)
	await wait(20)
	await shot("3-looking-down")
	await key(KEY_G)
	await wait(60)
	await shot("4-arm")
	if main.arm.page is ArmPages.ButtonPage:
		main.arm.page._choose()
		await wait(3)
		await shot("5-commands")
	quit()
