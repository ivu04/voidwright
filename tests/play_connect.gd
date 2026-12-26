extends SceneTree
## Takes the tether to a ship, looks into it with the arm screen, lays a branch, and saves screenshots.
## Run with: godot --fixed-fps 60 --path . -s tests/play_connect.gd -- <output folder> [tether | screen | pipes]

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


## Puts the eyes at a place on a body, looking at another.
func look(body: Node3D, eye: Vector3, at: Vector3) -> void:
	var up := body.global_basis.y
	var tilt := Basis.looking_at(body.global_basis * (at - eye), up)
	var feet := body.to_global(eye) - tilt.y * Astronaut.EYE
	main.flight.astronaut.enter_world(feet, feet - tilt.z, up)


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	RenderingServer.render_loop_enabled = false
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival-%d.json" % OS.get_process_id())
	root.add_child(main)
	await frames(3)
	match OS.get_cmdline_user_args()[1]:
		"tether": await tether()
		"screen": await screen()
		"pipes": await pipes()
	if FileAccess.file_exists(main.survival.file):
		DirAccess.remove_absolute(main.survival.file)
	quit()


func tether() -> void:
	main.start_survival()
	await frames(3)
	var s: Survival = main.survival
	var f: Flight = main.flight
	var a := f.astronaut
	var ship := Starters.make(2)
	ship.set_meta("name", "Mole")
	f.take_in(ship, s.station.global_transform * Transform3D(Basis(Vector3.UP, 2.6), Station.PAD + Vector3(4, 1.35, 1)))
	for p in ship.parts:
		if p.type == "tank":
			p.fuel = 700.0
	await frames(2)
	look(s.station, Vector3(26.9, 1.75, -19.6), Vector3(27.9, 1.2, -21.6))
	await frames(5)
	await shot("1-post")
	await key(KEY_F)
	look(s.station, Vector3(23.0, 1.6, -18.0), Vector3(18, 1.2, -16))
	await frames(5)
	await shot("2-carried")
	a.third_person = true
	await frames(5)
	await shot("3-carried-outside")
	a.third_person = false
	var port: Part = ship.parts.filter(func(p: Part) -> bool: return p.type == "access")[0]
	a.boots = false
	look(ship, port.xform * Vector3(0.1, 0.1, -1.3), port.xform.origin)
	await frames(5)
	await shot("4-at-the-port")
	await key(KEY_F)
	await frames(60)
	await shot("5-plugged-in")
	look(s.station, Vector3(27.5, 3.2, -10.5), Vector3(20.5, 0.9, -17))
	await frames(30)
	await shot("6-connected")
	look(s.station, Vector3(26.9, 1.75, -19.6), Vector3(27.9, 1.2, -21.6))
	await frames(5)
	await shot("7-refuel")


func screen() -> void:
	main.builder.replace_all(Starters.blueprint(0))
	main.toggle_mode()
	await frames(3)
	var f: Flight = main.flight
	var s := f.player
	s.set_meta("name", "Kestrel")
	var crate: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "crate")[0]
	crate.store.add("ore_iron", 120)
	crate.store.add("ore_copper", 35)
	crate.store.add("part_thruster", 1)
	f.astronaut.sit(s, s.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	await frames(5)
	await key(KEY_G)
	await frames(80)
	await shot("s1-seat")
	for type: String in ["thruster", "reactor", "crate"]:
		main.arm.turn_to(s.parts.filter(func(p: Part) -> bool: return p.type == type)[0])
		await frames(20)
		await shot("s2-" + type)


func pipes() -> void:
	main.builder.replace_all(Starters.blueprint(2))
	main.toggle_mode()
	await frames(3)
	var s: Ship = main.flight.player
	var seat: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0]
	main.hud.visible = false
	main.flight.astronaut.visible = false
	var camera := Camera3D.new()
	camera.near = 0.02
	s.add_child(camera)
	camera.make_current()
	for l: Dictionary in s.lines.duplicate():
		if l.kind == "pipe" and l.b == seat:
			s.remove_line(l)
	var host: Dictionary = s.lines.filter(func(l: Dictionary) -> bool: return l.kind == "pipe" and l.path.size() > 4)[0]
	var end := Lines.branch(host, host.path[1], host.path[1])
	var longest := 0.0
	for n in host.path.size() - 1:
		if host.path[n].distance_to(host.path[n + 1]) > longest:
			longest = host.path[n].distance_to(host.path[n + 1])
			var at: Vector3 = host.path[n].lerp(host.path[n + 1], 0.5)
			end = Lines.branch(host, at, at + Vector3.UP * 0.01)
	s.add_line(Lines.between("pipe", [seat, 1], end, Router.new(s).leg("pipe", Lines.port(seat, 1), Lines.place(end), [seat])))
	s.refresh()
	for view: Array in [["p1-seat-ports", seat.xform * Vector3(0.45, -0.25, 0.75), seat.xform * Vector3(0.06, -0.55, 0.25)], ["p2-branch", end[3] + Vector3(-0.5, 0.45, -0.35), end[3]]]:
		camera.look_at_from_position(s.to_global(view[1]), s.to_global(view[2]), s.global_basis.y)
		camera.reset_physics_interpolation()
		await frames(3)
		await shot(view[0])
