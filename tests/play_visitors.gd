extends SceneTree
## Pictures of a visit to the station. Run with: godot --fixed-fps 60 --path . -s tests/play_visitors.gd -- <output folder> [the numbers of the pictures, like 135]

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
	var v := s.visitors
	s.money = 5000
	v.on = false
	main.flight.encounters.on = false
	await steps(10)
	var stand := func(at: Vector3, look: Vector3) -> void:
		a.enter_world(st.to_global(at), st.to_global(look), st.global_basis.y)
	stand.call(Vector3(27.0, 0.9, -4), Vector3(8.5, 14, -16.5))
	v.invite()
	var one: Dictionary = v.visits[0]
	while one.stage != "down" or one.time < 9.0:
		await physics_frame
	await shot("1-landing")
	while one.stage != "here" or one.time < 4.0:
		await physics_frame
	var who: Visitor = one.people[0]
	var side: Vector3 = who.position + Vector3(3.5, 0.1, 3.5)
	stand.call(side, who.position)
	await steps(2)
	await shot("2-out")
	while who.errands.size() > 0 and not (who._way.is_empty() and who._going):
		await physics_frame
	stand.call(who.position + Vector3(1.6, 0.05, 1.6), who.position)
	await steps(20)
	await shot("3-terminal")
	while not who.carrying and one.people.has(who):
		await physics_frame
	var ship_at: Vector3 = st.to_local(one.ship.global_position)
	while not (who.carrying and Vector2(who.position.x - ship_at.x, who.position.z - ship_at.z).length() < 11.0):
		await physics_frame
	stand.call(who.position - who.transform.basis.z * 2.4 + who.transform.basis.x * 0.8, who.position + Vector3(0, 0.1, 0))
	await steps(2)
	await shot("4-crate")
	stand.call(who.position - who.transform.basis.z * 1.6, who.position + Vector3(0, 0.45, 0))
	await steps(2)
	print(s.prompt(), " ", s.greet())
	await steps(30)
	await shot("5-talk")
	quit()
