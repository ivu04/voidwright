extends SceneTree
## The white capital ship, its drones, and the fighters that ride on the frigates.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/capital_tests.gd (-- ship, drones or riders for one of them)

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
	seed(4)
	var folder := OS.get_cache_dir().path_join("voidwright-capital-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	await steps(3)
	main.toggle_mode()
	f.encounters.on = false
	await steps(3)
	var only := OS.get_cmdline_user_args()
	if only.is_empty() or "ship" in only:
		plan()
		await ship()
	if only.is_empty() or "drones" in only:
		await drones()
	if only.is_empty() or "riders" in only:
		for side: String in Factions.SIDES:
			await riders(side)
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func of(s: Ship, type: String) -> Array:
	return s.parts.filter(func(p: Part) -> bool: return p.type == type)


func plan() -> void:
	print("Meridian")
	var fresh := CapitalShip.build()
	check(fresh.to_blueprint().size() == Starters.blueprint(Starters.SMALL).size(), "what is in ships/ is up to date")
	fresh.free()
	for name: String in ["meridian", "drone"]:
		var s := Starters.make(Starters.SMALL) if name == "meridian" else CapitalShip.new_drone()
		check(s.groups().size() == 1 , "the %s is one piece (%d parts)" % [name, s.parts.size()])
		check(s.power_ratio >= 0.99, "it has power for everything")
		var clashes := Overlap.clashes(s.parts, s)
		check(clashes.is_empty(), "no part runs through another (%d)" % clashes.size())
		var test := LoadTest.new(s)
		test.wait()
		check(test.part_load.max() < 0.95, "it holds with full tanks and full crates (%.2f)" % test.part_load.max())
		s.free()


## The ship with its drones, at a place where nothing else is.
func meridian(at: Vector3, v := Vector3.ZERO) -> Ship:
	var s := Starters.make(Starters.SMALL)
	for t: Part in of(s, "tank"):
		t.fuel = Parts.stat("tank", "fuel")
	s.linear_velocity = v
	f.take_in(s, Transform3D(Basis(), at))
	f.carriers.outfit(s)
	return s


func carried(s: Ship) -> Array:
	return f.carriers.riders(s).map(func(r: Array) -> Ship: return r[0])


func look_ahead(all: Array, s: Ship) -> bool:
	return all.all(func(d: Ship) -> bool: return d.global_basis.z.dot(s.global_basis.z) > 0.99)


func gone(all: Array) -> void:
	for s: Variant in all:
		if is_instance_valid(s):
			s.queue_free()
	await steps(5)


func ship() -> void:
	var s := meridian(Vector3(0, 900, 0))
	await steps(5)
	check(of(s, "seat").all(func(p: Part) -> bool: return s.answers(p)), "every seat can fly it (%d)" % of(s, "seat").size())
	var all := carried(s)
	check(all.size() == 4 and look_ahead(all, s), "four drones ride on it and look ahead (%d)" % all.size())
	var into := s.global_transform.affine_inverse()
	var inside := 0
	for d: Ship in all:
		for q in d.parts:
			var at := into * d.to_global(q.center())
			inside += int(s.parts.any(func(p: Part) -> bool: return p.within(at, 0.0)))
	check(inside == 0, "nothing of a drone is inside the hull (%d)" % inside)
	var count := s.parts.size()
	var doors := s.hinges.all.filter(func(h: Hinge) -> bool: return h.leader == h and h.a.type == "barrel")
	var most := {}
	for h: Hinge in doors:
		s.hinges.press(h.buttons[0], true)
		s.hinges.press(h.buttons[0], false)
	for i in 60 * 6:
		await physics_frame
		for h: Hinge in doors:
			most[h] = maxf(most.get(h, 0.0), h.angle)
	check(doors.size() == 7 and doors.all(func(h: Hinge) -> bool: return h.buttons.size() >= 2 and most[h] > 80.0),
		"seven doors with a button on both sides open %s" % [most.values().map(func(a: float) -> int: return roundi(a))])
	await steps(60 * 10)
	check(doors.all(func(h: Hinge) -> bool: return h.angle < 1.0), "and close by themselves")
	s.snapped.connect(func(at: Vector3, _s: Ship) -> void: print("        breaks at ", s.to_local(at).snappedf(0.1), " ", snappedf(s.stress, 0.01)))
	s.dampers = false
	for turn: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0)]:
		for i in 150:
			s.manned = true
			s.move_input = Vector3(0, 0, -1) if i < 75 else Vector3(1, 1, 1)
			s.turn_input = turn
			await physics_frame
	check(s.parts.size() == count and carried(s).size() == 4, "it survives hard flying with its drones (%d of %d parts)" % [s.parts.size(), count])
	await gone([s] + all)


func drones() -> void:
	print("Drones")
	var s := meridian(Vector3(0, 3000, 0), Vector3(3, 0, -18))
	var all := carried(s)
	var whole := s.parts.size()
	var drone_size: int = all[0].parts.size()
	await steps(5)
	s.manned = true
	s.dampers = false
	f.carriers.order(s)
	check(f.carriers.riders(s).is_empty() and f.carriers.wings.size() == 4, "all of them let go")
	await steps(60 * 12)
	var far := all.map(func(d: Ship) -> int: return roundi(d.world_center().distance_to(s.world_center())))
	check(far.min() > 15 and far.max() < 90, "they stay near while there is nobody to fight %s" % [far])
	check(s.parts.size() == whole and all.all(func(d: Ship) -> bool: return d.parts.size() == drone_size), "and touch nothing on the way out")
	# Somebody comes. Only the drones shoot at them.
	for part: Part in s.targeters:
		part.setup.who = "all"
	var foe := Factions.make("red", "miner")
	foe.set_meta("npc", true)
	foe.linear_velocity = s.linear_velocity
	f.take_in(foe, Transform3D(Basis(), s.world_center() + Vector3(0, 60, -330)))
	for part: Part in s.parts.filter(func(p: Part) -> bool: return p.type in Pdc.TYPES):
		s.remove_part(part)
	s.refresh()
	whole = s.parts.size()
	var shots := [0]
	for d: Ship in all:
		d.fired.connect(func(_from: Vector3, _way: Vector3, _by: Ship, _gun: String) -> void: shots[0] += 1)
	var had := foe.parts.size()
	await steps(60 * 25)
	check(shots[0] > 20, "they shoot at a target of the PDCs (%d shots)" % shots[0])
	check(not is_instance_valid(foe) or foe.parts.size() != had, "and hit (%d of %d parts left)" % [foe.parts.size() if is_instance_valid(foe) else 0, had])
	check(all.all(func(d: Variant) -> bool: return is_instance_valid(d) and d.has_type("core")), "and live")
	await gone([foe])
	# Back home, while the ship moves on.
	var sizes := all.map(func(d: Ship) -> int: return d.parts.size())
	f.carriers.order(s)
	check(f.carriers.wings.all(func(w: Carriers.Wing) -> bool: return w.back), "the same key calls them back")
	var time := 0
	while time < 60 * 120 and f.carriers.riders(s).size() < 4:
		await steps(30)
		time += 30
		if time % 600 == 0:
			print("        %d s: %d back, %s" % [time / 60, f.carriers.riders(s).size(), f.carriers.wings.map(func(w: Carriers.Wing) -> int: return roundi(w.ship.world_center().distance_to(w.home.world_center())))])
	await steps(10)
	check(carried(s).size() == 4 and f.carriers.wings.is_empty(), "all four are on their berths again (after %d s)" % (time / 60))
	check(look_ahead(carried(s), s), "and look ahead")
	check(s.parts.size() == whole and all.map(func(d: Ship) -> int: return d.parts.size()) == sizes, "nothing broke on the way in")
	# A game is loaded while they are out: nobody knows whose they are.
	f.carriers.order(s)
	await steps(60 * 4)
	f.carriers.clear()
	f.carriers.order(s)
	check(f.carriers.wings.size() == 4, "drones without orders are found again (%d)" % f.carriers.wings.size())
	await gone([s] + all)
	check(f.carriers.wings.is_empty(), "nothing is left of them")


func riders(side: String) -> void:
	print("Riders, ", side)
	f.encounters.clear()
	f.encounters.spawn("escort", side, {"fighter": 2})
	var g: Dictionary = f.encounters.groups[0]
	for i in 60 * 30:
		await physics_frame
		if g.coming == 0:
			break
	print("        ", g.crew.map(func(p: Pilot) -> String: return p.kind), " ", g.coming, " groups ", f.encounters.groups.size())
	await steps(120)
	var frigate: Pilot = f.encounters._frigate(g)
	var fighters: Array = g.crew.filter(func(p: Pilot) -> bool: return p.kind == "fighter")
	check(fighters.size() == 2 and fighters.all(func(p: Pilot) -> bool: return frigate.ship in f.docks.cluster(p.ship)), "the fighters ride on their frigate")
	check(look_ahead(fighters.map(func(p: Pilot) -> Ship: return p.ship), frigate.ship), "and look ahead")
	var count := func() -> Array: return g.crew.map(func(p: Pilot) -> int: return p.ship.parts.size())
	var before: Array = count.call()
	await steps(60 * 8)
	check(frigate.ship.linear_velocity.length() > 8.0 and count.call() == before, "they travel together (%.1f m/s)" % frigate.ship.linear_velocity.length())
	f.encounters.struck(frigate.ship)
	await steps(60 * 5)
	var far := fighters.map(func(p: Pilot) -> int: return roundi(p.at().distance_to(frigate.at())))
	check(fighters.all(func(p: Pilot) -> bool: return f.docks.cluster(p.ship).size() == 1) and far.min() > 20, "they let go when somebody shoots %s" % [far])
	check(count.call() == before, "without damage")
	f.encounters.clear()
	await steps(5)
