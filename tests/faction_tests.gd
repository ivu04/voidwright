extends SceneTree
## The ships of the red and the blue faction, the people in them, and paint.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/faction_tests.gd
## With "-- red" or "-- blue" behind it, only the ships of one side.

var failures := 0
var errors := preload("res://tests/survival_tests.gd").Errors.new()
var main: Node
var f: Flight


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	seed(3)
	var folder := OS.get_cache_dir().path_join("voidwright-factions-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	await steps(5)
	main.toggle_mode()
	f.encounters.on = false
	await steps(5)
	var only := OS.get_cmdline_user_args()
	paint()
	await gun()
	walkway()
	for side: String in Factions.SIDES:
		if only.is_empty() or side in only:
			for kind: String in Factions.KINDS:
				await ship(side, kind)
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func seats(s: Ship) -> Array:
	return s.parts.filter(func(p: Part) -> bool: return p.type == "seat")


func ship(side: String, kind: String) -> void:
	var s := Factions.make(side, kind)
	print("%s %s: %s" % [side.capitalize(), kind, s.get_meta("name")])
	check(s.groups().size() == 1, "nothing is loose (%d parts)" % s.parts.size())
	check(s.to_blueprint().size() == Factions.build(side, kind).to_blueprint().size(), "what is in ships/ is up to date")
	check(seats(s).size() >= (3 if kind == "frigate" else 1) and seats(s).all(func(p: Part) -> bool: return p.pilot == side and s.answers(p)), "someone sits in every seat and can fly it (%d)" % seats(s).size())
	var least := INF
	for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
		least = minf(least, s.thrust_along(way) / s.mass)
	check(least > 0.4, "it can speed up and brake every way (%.1f m/s² at least)" % least)
	check(s.has_type("drill" if kind == "miner" else "cannon"), "it has its tools")
	var crates := s.parts.filter(func(p: Part) -> bool: return p.type == "crate").size()
	check(crates >= {"fighter": 0, "miner": 30, "frigate": 12}[kind], "it has room for cargo (%d crates)" % crates)
	var test := LoadTest.new(s)
	test.wait()
	check(test.part_load.max() < 1.05, "it holds with full tanks and full crates (%.2f)" % test.part_load.max())
	f.take_in(s, Transform3D(Basis(), Vector3(0, 600, 0)))
	await steps(5)
	check(seats(s).all(func(p: Part) -> bool: return p.node.has_node("pilot")), "you can see them")
	var count := s.parts.size()
	# Doors.
	var doors := s.hinges.all.filter(func(h: Hinge) -> bool: return h.leader == h and h.a.type == "barrel")
	if kind != "fighter":
		check(doors.size() >= 2, "it has doors (%d)" % doors.size())
		var open := 0
		for h: Hinge in doors:
			if h.buttons.size() < 2:
				continue
			s.hinges.press(h.buttons[0], true)
			s.hinges.press(h.buttons[0], false)
			var most := 0.0
			for i in 60 * 6:
				await physics_frame
				most = maxf(most, h.angle)
				if most > 80.0:
					break
			open += int(most > 80.0)
			if most <= 80.0:
				print("        stuck at %.0f degrees: %s, by %s" % [most, h.a.center(), h.blocked.type if h.blocked else "nothing"])
		check(open == doors.size(), "every door opens at the press of a button (%d)" % open)
		await steps(60 * 10)
		for h: Hinge in doors:
			if h.angle >= 1.0:
				print("        still at %.0f degrees: %s, by %s" % [h.angle, h.a.center(), str(h.blocked.type, h.blocked.center()) if h.blocked else "nothing"])
		check(doors.all(func(h: Hinge) -> bool: return h.angle < 1.0), "and closes by itself")
	# Hard flying.
	s.dampers = false
	for turn: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)]:
		for i in 150:
			s.manned = true
			s.move_input = Vector3(0, 0, -1) if i < 75 else Vector3(1, 1, 1)
			s.turn_input = turn
			await physics_frame
	if s.parts.size() != count:
		print("        now ", s.parts.filter(func(p: Part) -> bool: return not p.whole).map(func(p: Part) -> String: return "%s %s" % [p.type, p.center().snappedf(0.1)]))
	check(s.parts.size() == count, "it survives hard flying (%d of %d parts left)" % [s.parts.size(), count])
	# The end of it.
	for part in s.parts.filter(func(p: Part) -> bool: return p.type == "core"):
		s.remove_part(part)
	s.refresh()
	check(not s.has_pilot() and seats(s).all(func(p: Part) -> bool: return p.pilot == side and p.node.get_node("pilot").mesh == Crew.mesh(side, false)), "when it is dead they stay in their seats")
	s.queue_free()
	await steps(3)


func paint() -> void:
	print("Paint")
	var s := Starters.make(0)
	for part in s.parts:
		part.coat = []
	var plate: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "plate")[0]
	var core: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "core")[0]
	var up := plate.xform.basis.y
	Coat.bare = false
	Coat.whole_ship = false
	Coat.color = Coat.COLORS[14]
	Coat.finish = 3
	check(Coat.spray(s, plate, up) == 1 and Coat.spray(s, plate, up) == 0, "a plate is painted once")
	check(plate.coat[0][1] == 3 and plate.coat[1] == null, "on the side that you aim at")
	Coat.finish = 1
	check(Coat.spray(s, plate, -up) == 1 and plate.coat[0][1] == 3 and plate.coat[1][1] == 1, "the other side can look different")
	check(Coat.spray(s, core, up) == 0, "devices cannot be painted")
	var again := Ship.new()
	again.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	var same := again.parts[s.parts.find(plate)]
	check(same.coat.size() == 2 and same.coat[0][1] == 3 and (same.coat[0][0] as Color).is_equal_approx(Coat.COLORS[14]), "it is saved with the ship")
	Coat.whole_ship = true
	check(Coat.spray(s, plate, up) > 5, "a whole ship at once")
	Coat.bare = true
	Coat.spray(s, plate, up)
	check(s.parts.all(func(p: Part) -> bool: return p.coat.is_empty() or p.coat[0] == null), "and the paint comes off again")
	Coat.bare = false
	Coat.whole_ship = false
	Coat.spray(s, plate, up)
	var coat := plate.coat.duplicate(true)
	Coat.material = 3
	check(Coat.spray(s, plate, up) == 1 and Coat.spray(s, plate, up) == 0 and plate.plating == 3, "a plate can be made of something else")
	check(plate.coat == coat, "and keeps its paint")
	var beam: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "beam")[0]
	check(Coat.spray(s, beam, up) == 0 and Coat.spray(s, core, up) == 0, "beams and devices cannot")
	var third := Ship.new()
	third.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	check(third.parts[s.parts.find(plate)].plating == 3, "the material is saved with the ship")
	third.free()
	Coat.whole_ship = true
	Coat.spray(s, plate, up)
	Coat.material = 2
	check(Coat.spray(s, plate, up) > 5 and s.parts.all(func(p: Part) -> bool: return p.plating == (2 if p.type in Coat.PLATES else 0)), "all the plates of a ship at once")
	Coat.material = -1
	Coat.whole_ship = false
	s.free()
	again.free()


## The gun in the hand of the player, at a plate a few metres away.
func gun() -> void:
	print("Paint gun")
	check(Items.TOOLS.has("paintgun"), "it is a tool")
	var s := Ship.new()
	s.add_part(Part.create("plate", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), Vector3(4, 0.1, 4)))
	s.refresh()
	f.take_in(s, Transform3D(Basis(), Vector3(300, 300, 0)))
	await steps(3)
	f.astronaut.tools.gun.step(0.1, f, s.global_transform * Vector3(0, 0, 3), Vector3(0, 0, -1), true, true)
	check(not s.parts[0].coat.is_empty(), "a shot paints what it hits")
	s.queue_free()
	await steps(2)


func walkway() -> void:
	print("Walkway")
	var size := Vector3(3, 0.05, 2)
	var grate := Part.create("grate", Transform3D(), size)
	var plate := Part.create("plate", Transform3D(), Vector3(3, 0.1, 2))
	check(grate.mass() < plate.mass() * 0.6, "it is lighter than a plate (%.1f and %.1f)" % [grate.mass(), plate.mass()])
	check(Parts.DEFS.grate.hp < Parts.DEFS.plate.hp and Parts.DEFS.grate.strength < Parts.DEFS.plate.strength, "and weaker")
