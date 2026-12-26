extends SceneTree
## Looks at the lights in the shipyard, on the arm screen and inside a ship, and saves screenshots.
## Run with: godot --fixed-fps 60 --path . -s tests/play_lights.gd -- <output folder>

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.92)


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame


## All lights in a row on a beam, and the antenna at its end.
static func design() -> Array:
	var s := Ship.new()
	s.wired = true
	s.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO), Vector3(0.2, 0.2, 6.0)))
	s.add_part(Part.create("beam", Transform3D(Basis(), Vector3(0, -0.2, 1.1)), Vector3(0.2, 0.2, 2.4)))
	s.add_part(Part.create("plate", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, -0.8, 0.15)), Vector3(6.0, 0.1, 1.4)))
	s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, 0.25, 1.4))))
	var x := -2.4
	for type: String in ["light_round", "light_square", "beacon", "light_bar"]:
		var point := Part.create("point", Transform3D(Basis(), Vector3(x, 0, -0.115)))
		s.add_part(point)
		var light := Part.create(type, Parts.mounted(type, point.xform), Vector3(2.0, 0, 0) if type == "light_bar" else Vector3.ZERO)
		if type == "light_square":
			light.setup.color = 5
		if type == "beacon":
			light.setup.mode = "steady"
		s.add_part(light)
		x += 0.9 if type != "beacon" else 1.6
	var foot := Part.create("point", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(2.8, 0.115, 0)))
	s.add_part(foot)
	s.add_part(Part.create("antenna", Parts.mounted("antenna", foot.xform)))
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
	print("warnings ", b.warnings(), " groups ", b.ship.groups().size(), " lights ", b.ship.lights.all.size())
	b._distance = 7.0
	for i in 30:
		await process_frame
	await shot("1-yard")
	await key(KEY_I)
	for i in 40:
		await process_frame
	await shot("2-parts")
	await key(KEY_I)
	main._open_arm(b.ship.lights.all[1], b.ship)
	for i in 90:
		await process_frame
	await shot("3-screen")
	main.arm.close()
	for i in 60:
		await process_frame
	b.replace_all(JSON.parse_string(FileAccess.get_file_as_string("res://ships/blue-miner.json")))
	for i in 5:
		await process_frame
	await key(KEY_TAB)
	var f: Flight = main.flight
	var a := f.astronaut
	var s := f.player
	a.boots = false
	a.enter_world(s.to_global(Vector3(0, 0, 5)), s.to_global(Vector3(0, 0, 4)), s.global_basis.y)
	for i in 90:
		await physics_frame
	var lamp: Part = s.lights.all.filter(func(p: Part) -> bool: return p.type in ["light_round", "light_bar"] and s.rooms.room_with(p) > 0 and (-p.xform.basis.z).y < -0.6 and p.xform.origin.y > 0.5)[0]
	var middle := Vector3.ZERO
	for p in s.parts:
		if p.type == "crate":
			middle = p.xform.origin
	print("lamp ", lamp.xform.origin, " crate ", middle)
	var stand := func(eye: Vector3, at: Vector3) -> void:
		var way := s.global_basis * (at - eye)
		var tilt := Basis.looking_at(way, s.global_basis.y)
		var feet := s.to_global(eye) - tilt.y * Astronaut.EYE
		a.enter_world(feet, feet + way, s.global_basis.y)
	stand.call(lamp.xform.origin + Vector3(-0.2, -0.6, 0.7), lamp.xform.origin)
	for i in 60:
		await physics_frame
	var c := root.get_camera_3d()
	var gap := s.to_local(c.global_position).distance_to(lamp.xform.origin)
	var miss := lamp.xform.origin - s.to_local(c.global_position - c.global_basis.z * gap)
	stand.call(lamp.xform.origin + Vector3(-0.2, -0.6, 0.7), lamp.xform.origin + miss)
	for i in 10:
		await physics_frame
	await shot("4-lamp")
	print("target ", a.target.get("part"), " ship ", a.ship == s)
	print("aimed ", f.aimed_at_setup(), " prompt ", main.hud._prompt.text, " indoors ", s.rooms.room_of(s.to_local(a.to_global(Vector3.UP))))
	await key(KEY_F)
	for i in 60:
		await physics_frame
	print("lit after F ", s.lights.is_lit(lamp))
	await shot("5-lamp-off")
	for l in s.lights.all:
		l.setup.on = false
	for i in 60:
		await physics_frame
	await shot("6-dark")
	var job := s.rooms.find_now()
	var at := Vector3i(((s.to_local(c.global_position) - job.from) / job.cell).floor())
	print("light from space here ", job.level[at.x + at.y * job.count.x + at.z * job.count.x * job.count.y])
	await key(KEY_K)
	for i in 5:
		await physics_frame
	await shot("7-dark-without-helmet-lamp")
	quit()
