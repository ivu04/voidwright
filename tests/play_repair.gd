extends SceneTree
## Pictures of repairs: the holograms, the ship page, the desk and the robots. Run with: godot --fixed-fps 60 --path . -s tests/play_repair.gd -- <output folder>

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await process_frame
	print(name, " ", Time.get_ticks_msec())
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func settle(ship: Ship) -> void:
	await steps(5)
	while ship._working() or not ship._burns.is_empty():
		await physics_frame
	await steps(5)


func look(from: Vector3, at: Vector3) -> void:
	var st: Station = main.survival.station
	main.flight.astronaut.enter_world(st.to_global(from), st.to_global(at), st.global_basis.y)
	await steps(3)


func broken(at: Vector3) -> Ship:
	var ship := Starters.make(0)
	ship.set_meta("name", "Kestrel")
	ship.plan = RepairPlan.of(ship)
	main.flight.take_in(ship, main.survival.station.global_transform * Transform3D(Basis(), at))
	await steps(10)
	seed(5)
	Shelter.stations = []
	ship.shatter(ship.to_global(Vector3(1.5, 1, -1)), 2.2, 9.0)
	ship.shatter(ship.to_global(Vector3(-1, 1, 3)), 1.5, 9.0)
	await settle(ship)
	Shelter.stations = main.survival.stations()
	ship.global_transform = main.survival.station.global_transform * Transform3D(Basis(), at)
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	for s: Ship in main.flight.ships().duplicate():
		if s != ship and is_instance_valid(s) and not s is Fixed and s.parts.size() < 60: # the wreckage
			s.queue_free()
	return ship


func _initialize() -> void:
	print("start")
	RenderingServer.render_loop_enabled = false # drawing is slow without a graphics card
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit-pictures.json")
	main.survival.file = folder.path_join("survival-pictures.json")
	root.add_child(main)
	main.flight.encounters.on = false
	for i in 20:
		await process_frame
	print("frames ", Time.get_ticks_msec())
	main.start_survival()
	print("began ", Time.get_ticks_msec())
	var s: Survival = main.survival
	var f: Flight = main.flight
	await steps(10)
	f.astronaut.boots = false
	f.astronaut._airtime = 1e9
	var ship := await broken(Vector3(76, 6, -20))
	ship.freeze = true
	print("parts ", ship.parts.size(), " needs ", ship.plan.needs(ship).size())
	f.bag.load_data([])
	f.bag.add("welder", 1)
	f.bag.add("ore_iron", 100)
	f.choose(0)
	await look(Vector3(87, 12, -12), Vector3(76, 5, -20))
	await steps(20)
	await shot("1-holograms")
	await look(Vector3(83, 9, -26), Vector3(76, 6, -21))
	await steps(20)
	await shot("2-close")
	main._open_arm(ship.parts.filter(func(p: Part) -> bool: return p.type == "core" or p.type == "cockpit")[0], ship)
	main.arm.show_tab("ship")
	for i in 90:
		await process_frame
	await shot("3-ship-page")
	main.arm.close()
	await steps(60)
	ship.freeze = false
	await look(Vector3(61.9, 0.9, -11.6), Vector3(60, 1.5, -11.6))
	await steps(20)
	s.money = 50000
	s.hangar.open()
	s.hangar.way = "buy"
	s.hangar._show_ways()
	await steps(3)
	await shot("4-desk")
	s.hangar._order()
	await look(Vector3(86, 9, -11), Vector3(76, 5, -20))
	f.choose(1)
	await steps(60 * 5)
	await shot("5-robots")
	var n := 0
	while s.station.printer.busy() and n < 5400:
		await physics_frame
		n += 1
	await steps(10)
	await shot("6-whole")
	quit()
