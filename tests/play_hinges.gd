extends SceneTree
## Builds a small ship with a ramp and a clamp, wires buttons to them, tries it all out and
## saves screenshots. Run with: godot --fixed-fps 60 --path . -s tests/play_hinges.gd -- <output folder>

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func key(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	await process_frame


func click(at: Vector2) -> void:
	var place: Vector2 = root.get_final_transform() * main.arm.in_window(at)
	var move := InputEventMouseMotion.new()
	move.position = place
	move.global_position = place
	Input.parse_input_event(move)
	await process_frame
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = place
		e.global_position = place
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame


static func design() -> Array:
	var s := Ship.new()
	s.wired = true
	var add := func(type: String, at: Transform3D, size := Vector3.ZERO) -> Part:
		var p := Part.create(type, at, size)
		s.add_part(p)
		return p
	var across := Basis(Vector3.UP, PI / 2.0)
	for x: float in [-1.0, 1.0]:
		add.call("beam", Transform3D(Basis(), Vector3(x, 0, 0)), Vector3(0.2, 0.2, 4.0))
	for z: float in [-1.9, 0.0, 1.9]:
		add.call("beam", Transform3D(across, Vector3(0, 0, z)), Vector3(0.2, 0.2, 1.8))
	add.call("plate", Transform3D(Basis(), Vector3(0, -0.15, 0)), Vector3(2.2, 0.1, 4.0))
	add.call("core", Transform3D(Basis(), Vector3(0, 0.5, 1.4)))
	# The ramp: two barrel hinges at the front.
	var hinges := []
	for x: float in [-1.0, 1.0]:
		var a: Part = add.call("barrel", Transform3D(Basis(), Vector3(x, 0, -2.1475)))
		var b: Part = add.call("barrel_b", Hinge.other_side("barrel", a.xform))
		add.call("beam", Transform3D(Basis(), Vector3(x, 0, -3.59)), Vector3(0.2, 0.2, 2.0))
		hinges.append(a)
	add.call("beam", Transform3D(across, Vector3(0, 0, -4.4)), Vector3(0.2, 0.2, 1.8))
	add.call("plate", Transform3D(Basis(), Vector3(0, -0.15, -3.6)), Vector3(2.2, 0.1, 2.0))
	# A post with the buttons, and a ram with an arm.
	add.call("beam", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(-1.0, 0.7, -0.6)), Vector3(0.2, 0.2, 1.2))
	add.call("beam", Transform3D(across, Vector3(-1.0, 1.2, -0.6)), Vector3(0.2, 0.2, 1.2))
	var points := []
	for x: float in [-1.3, -0.7]:
		var p: Part = add.call("point", Transform3D(Basis(), Vector3(x, 1.2, -0.715)))
		var button: Part = add.call("button", Parts.mounted("button", p.xform))
		button.setup = PushButton.clean({"text": "RAMP" if x < -1.0 else "ARM", "color": 0 if x < -1.0 else 3})
		points.append(p)
	var ram: Part = add.call("ram", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(1.445, 0, 0)))
	add.call("ram_b", Hinge.other_side("ram", ram.xform))
	add.call("beam", Transform3D(across, Vector3(3.48, 0, 0)), Vector3(0.2, 0.2, 2.0))
	s.refresh()
	var router := Router.new(s)
	for l: Array in [[points[0], 1, hinges[0], 0], [points[0], 2, hinges[1], 0], [points[1], 2, ram, 0]]:
		s.add_line(Lines.make("cable", l[0], l[1], l[2], l[3], router.between("cable", l[0], l[1], l[2], l[3])))
	s.refresh()
	var data := s.to_blueprint()
	s.free()
	return data


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	await process_frame
	var b: Builder = main.builder
	b.replace_all(design())
	print("warnings ", b.warnings(), " groups ", b.ship.groups().size(), " hinges ", b.ship.hinges.all.size())
	b._distance = 11.0
	for i in 30:
		await process_frame
	await shot("1-yard")
	await key(KEY_G)
	for i in 20:
		await process_frame
	await shot("2-parts")
	await key(KEY_G)
	b.select("barrel")
	for i in 5:
		await process_frame
	main._open_arm(b.ship.hinges.all[0].a, b.ship)
	for i in 90:
		await process_frame
	await shot("3-yard-screen")
	main.arm.close()
	for i in 60:
		await process_frame
	await key(KEY_TAB)
	var f: Flight = main.flight
	var a := f.astronaut
	var s := f.player
	a.boots = false
	var stand := func(eye: Vector3, at: Vector3) -> void:
		var way := s.global_basis * (at - eye)
		var tilt := Basis.looking_at(way, s.global_basis.y)
		var feet := s.to_global(eye) - tilt.y * Astronaut.EYE
		a.enter_world(feet, feet + way, s.global_basis.y)
	stand.call(Vector3(-1.2, 1.7, -1.9), Vector3(-1.3, 1.2, -0.8))
	for i in 20:
		await physics_frame
	await shot("4-buttons")
	if f.aimed_at_setup() == null:
		print("not looking at the button")
		quit(1)
		return
	print("aimed ", f.aimed_at_setup(), " prompt ", main.hud._prompt.text)
	await key(KEY_F)
	await key(KEY_F, false)
	await key(KEY_G)
	for t in [6, 6, 6, 5, 5]:
		for i in t:
			await process_frame
		await shot("5-rise-%.2f" % main.arm.time)
	for i in 60:
		await process_frame
	await shot("6-button-screen")
	await click(Vector2(304 + 297 + 100, 150))
	await click(Vector2(601 + 42 * 4 + 18, 320))
	print(main.arm.part.setup)
	await shot("7-changed")
	await key(KEY_ESCAPE)
	for i in 40:
		await process_frame
	stand.call(Vector3(-2.5, 0.3, -2.8), Vector3(-1.0, -0.1, -2.15))
	for i in 5:
		await physics_frame
	await key(KEY_G)
	for i in 80:
		await process_frame
	await shot("8-hinge-screen")
	await key(KEY_ESCAPE)
	for i in 40:
		await process_frame
	for h in s.hinges.all:
		print(h.title(), " ", h.angle, " ", s.hinges.trouble(h))
		h.a.setup.closed = 0.0
		h.test = h.a.setup.open
	stand.call(Vector3(-5.0, 0.8, -5.0), Vector3(0.6, 0.8, -1.0))
	for k in 3:
		await shot("9-moving-%d" % k)
		for i in 60:
			await physics_frame
	for h in s.hinges.all:
		print(h.title(), " ", h.angle, " ", s.hinges.trouble(h))
	quit()
