extends SceneTree
## Pictures of the station desk. Run with: godot --fixed-fps 60 --path . -s tests/play_planner.gd -- <output folder> [the numbers of the pictures, like 135]

var main: Node
var folder := ""


func shot(name: String) -> void:
	print(name, " ", Time.get_ticks_msec())
	if OS.get_cmdline_user_args().size() > 1 and not name.left(1) in OS.get_cmdline_user_args()[1]:
		return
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
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival-pictures.json")
	root.add_child(main)
	for i in 10:
		await process_frame
	RenderingServer.render_loop_enabled = false
	main.start_survival()
	var s: Survival = main.survival
	var a: Astronaut = main.flight.astronaut
	var st := s.station
	s.money = 60000
	await steps(10)
	a.enter_world(st.to_global(Vector3(24.5, 0.95, -7.2)), st.to_global(Vector3(28.6, 1.2, -8.6)), st.global_basis.y)
	await steps(5)
	await shot("1-desk")
	var p := s.planner
	p.open()
	await steps(3)
	await shot("2-outside")
	var aim := func(at: Vector3) -> void:
		p._on_map = true
		p._mouse = p.camera.unproject_position(st.to_global(at))
	p.take_new("pad")
	aim.call(Vector3(-16, 0, -16))
	await steps(6)
	for i in 6:
		await process_frame
	await shot("3-new-pad")
	print("pad down: ", p.put_down(), " ", p._what.text)
	p.drop()
	aim.call(Vector3(43, 0, -14))
	p.take(st.first_piece("shop"))
	aim.call(Vector3(62, 0, -14))
	for i in 8:
		await process_frame
	await shot("4-in-the-way")
	p.drop()
	for x: float in [40, 46, 52]:
		s.buy_piece("walkway", StationPiece.place(x, 0, -45, 0))
	s.move_pieces(st.group(st.first_piece("silo")), Transform3D(Basis(), Vector3(6, 0, -20)))
	p.look(true)
	p._focus = Vector2(52, -18)
	p._height = 42
	p._place_camera()
	aim.call(Vector3(45.2, 0.5, -22.2))
	p._point_at(p.piece_at(p._mouse))
	await shot("5-inside")
	s.close_screens()
	a.enter_world(st.to_global(Vector3(-34, 9, 14)), st.to_global(Vector3(10, 0, -20)), st.global_basis.y)
	await steps(2)
	await shot("6-changed")
	quit()
