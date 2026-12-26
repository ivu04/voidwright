extends SceneTree
## Plays the real game with simulated input and saves screenshots.
## Run with: godot --path . -s tests/play.gd -- <output folder> [number of the starter ship]

var main: Node
var folder := ""


func shot(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func key(code: Key, pressed := true, shift := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = pressed
	e.shift_pressed = shift
	Input.parse_input_event(e)
	await process_frame


func mouse(button: MouseButton, at: Vector2, pressed: bool, ctrl := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.position = at
	e.global_position = at
	e.pressed = pressed
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)
	await process_frame


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	Options.mouse_aim = false # these move the stick
	await process_frame
	await process_frame
	var b: Builder = main.builder
	if OS.get_cmdline_user_args().size() > 1:
		main.builder.replace_all(Starters.blueprint(int(OS.get_cmdline_user_args()[1])))
	await shot("1-shipyard")
	# Put an angled, lengthened beam on the deck.
	var before := b.ship.parts.size()
	await mouse(MOUSE_BUTTON_WHEEL_DOWN, Vector2(800, 450), true, true)
	await key(KEY_R, true, true)
	await key(KEY_T, true, true)
	var spot: Vector2 = b._camera.unproject_position(Vector3(1.8, 0.5, 1.2))
	Input.warp_mouse(spot)
	var move := InputEventMouseMotion.new()
	move.position = spot
	move.global_position = spot
	Input.parse_input_event(move)
	await process_frame
	await process_frame
	await shot("2-placing")
	await mouse(MOUSE_BUTTON_LEFT, spot, true)
	print("parts placed by click: ", b.ship.parts.size() - before, "  beam length ", b.size.z, "  warnings ", b.warnings())
	b.undo()
	print("after undo: ", b.ship.parts.size() - before)
	await key(KEY_4)
	await shot("2b-triangle")
	await key(KEY_1)
	await key(KEY_B)
	for i in 40:
		await process_frame
	b._target = {}
	await shot("3-stress-test")
	print("strength ", b.strength, " warnings ", b.warnings())
	await key(KEY_B)
	await key(KEY_TAB)
	var f: Flight = main.flight
	var a := f.astronaut
	for i in 10:
		await physics_frame
	await shot("4-outside")
	await key(KEY_V)
	await shot("5-outside-third-person")
	await key(KEY_V)
	await key(KEY_W)
	for i in 100:
		await physics_frame
		if a._local.y > -0.6:
			break
	await key(KEY_W, false)
	f.player.cruise = 0.6
	for i in 90:
		await physics_frame
	print("inside at ", a._local, " grounded ", a.grounded, " weight ", a.weight.length())
	await shot("6-inside")
	# Look at the seat and sit down with the real key.
	for p in f.player.parts:
		if p.type == "seat":
			var eye := a.global_position + a._view.y * Astronaut.EYE
			var to: Vector3 = f.player.global_transform * p.xform.origin - eye
			var flat := (to - a._view.y * to.dot(a._view.y)).normalized()
			a._view = Basis.looking_at(flat, a._view.y)
			a._pitch = asin(to.normalized().dot(a._view.y))
	for i in 3:
		await physics_frame
	await shot("7-seat-prompt")
	await key(KEY_F)
	for i in 5:
		await physics_frame
	print("flying ", f.flown() == f.player)
	await key(KEY_L, true, true)
	for i in 30:
		await physics_frame
	await shot("8-seated")
	await key(KEY_V)
	await shot("9-ship-third-person")
	await key(KEY_L, true, true)
	# Turn with the mouse stick and look at which thrusters fire.
	f.player.cruise = 0.0
	f.stick = Vector2(0.8, 0)
	for i in 20:
		await physics_frame
	await shot("10-turning")
	print("turning at ", f.player.angular_velocity, " firing ", f.player._throttles.filter(func(t: float) -> bool: return t > 0.0).size(), " thrusters")
	f.stick = Vector2.ZERO
	# Shoot the frigate from close by, filmed by a separate camera.
	var wreck := f.frigate
	wreck.angular_velocity = Vector3.ZERO
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	f.add_child(cam)
	cam.global_transform = wreck.global_transform * Transform3D(Basis(), Vector3(5.6, 1.2, -3.4)).looking_at(Vector3(2.1, 0.1, -4.8))
	cam.make_current()
	var slow := 0
	for k in 7:
		f._on_fired(wreck.to_global(Vector3(22, 0.9 - 0.3 * k, -5.8 + 0.35 * k)), -wreck.global_basis.x, f.player)
		for i in 9:
			var t := Time.get_ticks_usec()
			f._physics_process(0.0001)
			slow = maxi(slow, Time.get_ticks_usec() - t)
			await physics_frame
	await shot("11-weapon-hot")
	print("slowest game step while shooting ", slow / 1000.0, " ms")
	for i in 100:
		await physics_frame
	await shot("12-weapon-cooled")
	# Ram it.
	f.player.global_transform = Transform3D(wreck.global_basis * Basis(Vector3.UP, PI / 2.0), wreck.to_global(Vector3(24, 0, 2)))
	f.player.dampers = false
	f.player.angular_velocity = Vector3.ZERO
	f.player.linear_velocity = -wreck.global_basis.x * 35.0
	cam.global_transform = wreck.global_transform * Transform3D(Basis(), Vector3(14, 8, 14)).looking_at(Vector3(3, 0, 2))
	for i in 50:
		await physics_frame
	await shot("13-crash")
	for i in 45:
		await physics_frame
	await shot("14-crash-later")
	print("after ramming at 35 m/s: ship parts ", f.player.parts.size() if is_instance_valid(f.player) else 0, " wrecks ", f._wrecks.size(), " debris ", f._effects._pieces.size(), " seated ", a.seated())
	cam.queue_free()
	await key(KEY_H)
	var worst := 0
	for i in 200:
		var t := Time.get_ticks_usec()
		await physics_frame
		worst = maxi(worst, Time.get_ticks_usec() - t)
	print("drone alive ", f.enemies.size(), " slowest frame ms ", worst / 1000.0)
	await key(KEY_TAB)
	for i in 5:
		await process_frame
	print("back in shipyard: ", b.active, " parts ", b.ship.parts.size())
	quit()
