extends "res://tests/play_connect.gd"
## What the wire tool and the pipe tool show, in the hand and in the shipyard.
## Run with: godot --fixed-fps 60 --path . -s tests/play_lines.gd -- <output folder> lines


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	RenderingServer.render_loop_enabled = false
	main = load("res://main.tscn").instantiate()
	main.suit_file = folder.path_join("suit.json")
	main.menu_first = false
	root.add_child(main)
	await frames(3)
	var plan := Starters.make(2)
	# Some things are not connected: one engine, the drill, and a pipe that was shot through.
	var engine: Part = plan.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES)[0]
	for l: Dictionary in plan.lines.duplicate():
		if l.kind == "cable" and l.b.type == "hardpoint" and l.b.xform.origin.distance_to(engine.xform.origin) < 1.2 and plan._line_index(l) >= 0:
			plan.remove_line(l)
	var long: Dictionary = plan.lines.filter(func(l: Dictionary) -> bool: return l.kind == "cable" and Lines.length(l) > 3.0)[0]
	plan._cut_around(long, Lines.stretch(long, 0.0, 1.6)[-1], 0.15)
	plan.refresh()
	main.builder.replace_all(plan.to_blueprint())
	plan.free()
	await frames(3)
	var b: Builder = main.builder
	b.set_laying("cable")
	await frames(5)
	await shot("1-yard-cable")
	b.set_laying("pipe")
	await frames(5)
	await shot("2-yard-pipe")
	b.set_laying("")
	main.toggle_mode()
	await frames(4)
	var f: Flight = main.flight
	var s := f.player
	f.choose(4)
	look(s, Vector3(3.5, 2.5, 5.5), Vector3(0, 0, 0))
	await frames(20)
	await shot("3-hand-cable")
	var loose := []
	for l in s.lines:
		loose.append_array(Lines.loose_ends(l))
	if not loose.is_empty():
		var at: Vector3 = loose[0][3]
		look(s, at + Vector3(0.8, 0.7, 0.8), at)
		await frames(20)
		await shot("4-loose-end")
		# From the loose end to the middle of another cable.
		var tool := f.astronaut.tools.lines
		tool.start = loose[0]
		tool.ship = s
		var other: Dictionary = s.lines.filter(func(l: Dictionary) -> bool: return l.kind == "cable" and not is_same(l, loose[0][2]) and Lines.length(l) > 1.5)[0]
		var spot := Lines.stretch(other, 0.0, Lines.length(other) * 0.5)[-1]
		look(s, spot + Vector3(0.9, 0.9, 1.0), spot)
		await frames(10)
		await shot("5-connecting")
		tool.cancel()
	f.choose(5)
	var pipe: Dictionary = s.lines.filter(func(l: Dictionary) -> bool: return l.kind == "pipe" and Lines.length(l) > 2.0)[0]
	var mid := Lines.stretch(pipe, 0.0, Lines.length(pipe) * 0.5)[-1]
	look(s, mid + Vector3(1.0, 0.8, 0.9), mid)
	await frames(20)
	await shot("6-hand-pipe")
	quit()
