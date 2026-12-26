extends SceneTree
## Shoots at parts of a real ship, looks at the pieces that come off, and saves pictures.
## Run with: godot --fixed-fps 60 --path . -s tests/play_wreck.gd -- <output folder> [types of parts]

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.92)


func steps(n: int) -> void:
	for i in n:
		await physics_frame
		OS.delay_msec(6) # for the workers


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	await process_frame
	await process_frame
	main.builder.replace_all(Starters.blueprint(0))
	for i in 5:
		await process_frame
	var e := InputEventKey.new()
	e.physical_keycode = KEY_TAB
	e.pressed = true
	Input.parse_input_event(e)
	for i in 20:
		await physics_frame
	var s: Ship = main.flight.player
	print("types ", s.parts.map(func(p: Part) -> String: return p.type).filter(func(t: String) -> bool: return not Parts.is_structure(t)))
	main.hud.visible = false
	var camera := Camera3D.new()
	camera.fov = 45.0
	s.add_child(camera)
	var types := OS.get_cmdline_user_args().slice(1)
	for type in types if not types.is_empty() else PackedStringArray(["thruster"]):
		var some := s.parts.filter(func(p: Part) -> bool: return p.type == type)
		if some.is_empty():
			print("no ", type)
			continue
		var part: Part = some[0]
		var mid := part.center()
		var out := Vector3(signf(mid.x) if absf(mid.x) > 0.1 else 1.0, 0.9, 0.0)
		var eye := mid + (out + part.xform.basis.z * 1.3).normalized() * (part.size.length() * 1.9 + 0.3)
		camera.look_at_from_position(s.to_global(eye), s.to_global(mid), s.global_basis.y)
		camera.make_current()
		await shot(type + "-0")
		var full := Parts.stat(type, "hp")
		for n in 4:
			# as bullets do
			for k in 2:
				var way := (mid + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * part.size * 0.2 - eye).normalized()
				var hit := part.raycast(eye, way)
				s._hurt_device(part, hit.point if not hit.is_empty() else mid, full * 0.115, 100.0)
				await steps(4)
			while s._bite_task >= 0 or not s._hurt.is_empty():
				await steps(1)
			await steps(2)
			print(type, " hp ", part.hp / full, " bites ", part.bitten)
			if n % 2 == 1:
				await shot("%s-%d" % [type, n + 1])
			await steps(60)
		await steps(120)
		s._hurt_device(part, mid + (eye - mid).normalized() * 0.3, full, 100.0)
		s._after_loss()
		while not main.flight._effects._breaking.is_empty():
			await steps(1)
		await steps(10)
		await shot(type + "-5-gone")
	quit()
