extends SceneTree
## Pictures of the two grinders at work and of the cargo containers.
## Run with: godot --fixed-fps 60 --path . -s tests/play_grinder.gd -- <output folder>

const Tests := preload("res://tests/grinder_tests.gd")

var main: Node
var folder := ""
var f: Flight
var a: Astronaut


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func look(from: Vector3, at: Vector3, up := Vector3.UP) -> void:
	a.enter_world(from, at, up)
	await steps(2)


func hold(on: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	f._tool_held = on


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	var only := OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else ""
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival-pictures.json")
	root.add_child(main)
	f = main.flight
	a = f.astronaut
	for i in 20:
		await process_frame
	RenderingServer.render_loop_enabled = false
	a.boots = false
	a._airtime = 1e9
	if only == "station":
		await station()
		quit()
		return
	main.toggle_mode()
	await steps(5)
	a.boots = false
	if only != "ship":
		await by_hand()
	if only != "hand":
		await by_ship()
	quit()


## At an engine on a frame.
func by_hand() -> void:
	var s := Ship.new()
	s.add_part(Part.create("beam", Transform3D()))
	s.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1.1, 0, -1.0)), Vector3(0.2, 0.2, 2.0)))
	s.add_part(Part.create("plate", Transform3D(Basis(), Vector3(1.1, -0.15, 0.0))))
	s.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0.7, 0.6, 0.2))))
	s.refresh()
	f._enter(s, Vector3(0, 200, 0))
	f.choose(Items.TOOLS.find("grinder"))
	await look(Vector3(1.9, 200.9, 1.5), Vector3(0.8, 200.35, 0.2))
	await steps(20)
	await shot("grinder-in-hand")
	hold(true)
	await steps(70)
	await shot("grinder-at-work")
	hold(false)


func by_ship() -> void:
	# In front of a wreck.
	var test := Tests.new()
	var miner: Ship = test._miner()
	test.free()
	f._enter(miner, Vector3(0, 300, 0))
	var wreck := Ship.new()
	for k in 3:
		wreck.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, k * 0.5 - 0.5, -k * 0.7))))
	wreck.add_part(Part.create("plate", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.4, 0.0, -1.7))))
	wreck.refresh()
	var gun: Part = miner.parts.filter(func(p: Part) -> bool: return p.type == "grinder")[0]
	f._enter(wreck, miner.to_global(gun.xform * Vector3(0, 0, -1.0)))
	await look(Vector3(2.3, 301.1, -5.4), Vector3(0, 299.9, -3.3))
	main.hud.visible = false
	await shot("ship-grinder")
	f.choose(Items.TOOLS.size())
	miner.weapon = "grinder"
	miner.trigger = true
	await steps(16)
	await shot("ship-grinder-at-work")
	miner.trigger = false
	quit()


func station() -> void:
	main.start_survival()
	await steps(10)
	var home: Station = main.survival.station
	var here := home.global_transform
	var red: Inventory = home.containers["crate_red 2"]
	for stack: Array in [["ore_iron", 150], ["ore_copper", 60], ["part_thruster", 3], ["part_gyro", 1], ["whisky", 2]]:
		red.add(stack[0], stack[1])
	f.bag.add("ore_silicon", 40)
	var place := Station.spot(Station.PLACES.crate_red[2]).origin
	await look(here * (place + Vector3(0.3, 0.9, 2.1)), here * (place + Vector3(0.1, 0.9, 0)), here.basis.y)
	await steps(30)
	a._pitch = -0.35
	await steps(3)
	await shot("cargo-container")
	f.opened_chest.emit(a.target.part, f.stores_of(a.target.part, a.ship))
	await shot("cargo-container-open")
