extends SceneTree
## Pictures of the hand, the welder's clock and building with holograms.
## Run with: godot --fixed-fps 60 --path . -s tests/play_build.gd -- <output folder>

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


func look(from: Vector3, at: Vector3, up: Vector3) -> void:
	a.velocity = Vector3.ZERO
	var view := Basis.looking_at(at - from, up)
	a.global_position = from - view.y * Astronaut.EYE
	a._view = view
	a._pitch = 0.0
	a._local = a.ship.to_local(a.global_position) if is_instance_valid(a.ship) else a.global_position
	a._previous = a._local


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	a = f.astronaut
	for i in 30:
		await process_frame
	RenderingServer.render_loop_enabled = false
	main.start_survival()
	await steps(20)
	var st: Station = main.survival.station
	a.boots = false
	a._airtime = 1e9
	var b := st.global_basis
	var here := st.to_global(Vector3(15, 6, -2))
	f.bag.add("ore_iron", 200)
	f.bag.add("ore_copper", 60)
	# A small frame, partly real and partly holograms.
	var site := f.field.site_for(null, Transform3D(b, here))
	var plans := [f.field.add_plan(site, "beam", Vector3.ZERO, Transform3D()),
		f.field.add_plan(site, "beam", Vector3.ZERO, Transform3D(Basis(), Vector3(2, 0, 0))),
		f.field.add_plan(site, "beam", Vector3(0.2, 0.2, 1.8), Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1, 0, -1.9))),
		f.field.add_plan(site, "beam", Vector3(0.2, 0.2, 1.8), Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1, 0, 1.9))),
		f.field.add_plan(site, "reactor", Vector3.ZERO, Transform3D(Basis(), Vector3(0, 0.6, 0.6)))]
	for i in [0, 2, 1]:
		f.field.work(site, plans[i], 5.0)
	f.field.work(site, plans[3], 1.1)
	var ship := site.host
	await steps(5)
	main.field.toggle()
	await shot("1-menu")
	main.field.menu.close()
	f.take_part("plate")
	look(here + b * Vector3(-1.6, 2.2, 4.2), here + b * Vector3(1, 0.1, -0.6), b.y)
	await steps(12)
	await shot("2-placing")
	f.take_part("welder")
	look(here + b * Vector3(1.0, 1.3, 4.2), here + b * Vector3(1, 0.08, 1.9), b.y)
	await steps(4)
	f.field.work(f.field.sites[0], plans[3], 0.1)
	await steps(3)
	await shot("3-half-built")
	f.field.work(f.field.sites[0], plans[3], 5.0)
	# Cut one free and carry it.
	f.choose(3)
	look(here + b * Vector3(3.4, 1.4, 1.0), here + b * Vector3(2, 0.1, 0.2), b.y)
	await steps(4)
	a.tools.right_click(f)
	f.choose(Inventory.QUICK)
	await steps(4)
	await shot("4-hand-aims")
	a.tools.hand._down = false
	a.tools.hand.step(0.016, f, true)
	look(here + b * Vector3(1.4, 2.2, 3.4), here + b * Vector3(0.6, 1.9, 0), b.y)
	await steps(80)
	await shot("5-carrying")
	look(here + b * Vector3(2.4, 1.2, 1.7), here + b * Vector3(0.1, 0.0, 0.6), b.y)
	await steps(120)
	await shot("6-snapping")
	a.tools.hand._down = false
	a.tools.hand.step(0.016, f, true)
	await steps(5)
	f.choose(3)
	look(a.eye(), f.ships().filter(func(s: Ship) -> bool: return s.has_meta("built") and s != ship)[0].world_center(), b.y)
	await steps(4)
	var found := f.first_hit(a.eye(), -a.head_basis().z, 6.0)
	if found.is_empty():
		print("nothing to weld under the crosshair")
		quit(1)
		return
	print("welding ", found.get("t"), " ", f.start_weld(found.ship, found.part, a.tools.auto))
	for i in 80:
		a.tools.auto.step(1.0 / 60.0)
	a.tools.welder.lend(true, 0.016, a.tools.auto.tip(a.eye()))
	a.tools.set_physics_process(false)
	f.set_physics_process(false)
	a.tools.clock = a.tools.auto.share()
	a.tools.tip = ""
	await shot("7-welding")
	quit()
