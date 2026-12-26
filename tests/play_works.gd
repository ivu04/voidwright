extends SceneTree
## Pictures of the refinery and the crafting table. Run with: godot --fixed-fps 60 --path . -s tests/play_works.gd -- <output folder>

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func look(from: Vector3, at: Vector3) -> void:
	var st: Station = main.survival.station
	main.flight.astronaut.enter_world(st.to_global(from), st.to_global(at), st.global_basis.y)
	await steps(3)


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit-pictures.json")
	main.survival.file = folder.path_join("survival-pictures.json")
	root.add_child(main)
	main.flight.encounters.on = false # nobody interferes
	for i in 20:
		await process_frame
	RenderingServer.render_loop_enabled = false
	main.start_survival()
	var s: Survival = main.survival
	var a: Astronaut = main.flight.astronaut
	await steps(10)
	a.boots = false
	a._airtime = 1e9
	for id: String in ["ore_iron", "ore_iron", "ore_copper", "ore_silicon", "ore_salt", "ore_ice"]:
		main.flight.bag.add(id, 100)
	s.station.works.tray.add("comp_nozzle", 2)
	s.station.works.tray.add("comp_motor", 6)
	s.station.works.tray.add("comp_steel", 34)
	s.station.works.tray.add("comp_tube", 12)
	s.station.works.tray.add("comp_bolts", 40)
	s.station.works.tray.add("part_gyro", 1)
	s.make({"comp_circuit": 6, "comp_coil": 4, "comp_sensor": 2})
	s.make({"part_crate": 1, "hammer": 1})
	await steps(140)
	main.hud.visible = false
	await look(Vector3(57.58, 1.5, -26.9), Vector3(57.58, 1.25, -32))
	await shot("works")
	await look(Vector3(55.18, 1.3, -28.9), Vector3(56.28, 1.2, -32))
	await shot("refinery")
	await look(Vector3(59.48, 1.5, -29.2), Vector3(58.78, 1.2, -32))
	await shot("crafting")
	await look(Vector3(74, 4, -16), Vector3(62, 3, -33))
	await shot("hangar")
	await look(Vector3(56.98, 0.95, -29.4), Vector3(57.04, 1.32, -31.35))
	main.hud.visible = true
	s.works_screen.show_kind("refinery")
	s.works_screen.amounts = {"comp_wire": 10, "comp_heat": 4}
	s.works_screen.refresh()
	await steps(2)
	await shot("screen-refinery")
	s.works_screen.show_kind("crafter")
	s.works_screen.amounts = {"part_thruster": 2}
	s.works_screen.refresh()
	await steps(2)
	await shot("screen-crafting")
	s.works_screen.close()
	s.hangar.open()
	s.hangar.way = "craft"
	s.hangar._show_ways()
	await steps(2)
	await shot("screen-hangar")
	s.hangar.close()
	s.trade.open()
	await steps(2)
	await shot("screen-trade")
	quit()
