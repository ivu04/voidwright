extends SceneTree
## PDCs and the targeting computers that aim them.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/pdc_tests.gd

const Yard := preload("res://tests/pdc_yard.gd")

var failures := 0
var errors := preload("res://tests/survival_tests.gd").Errors.new()
var main: Node
var f: Flight
var fired := {} # type -> shots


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
	seed(5)
	var folder := OS.get_cache_dir().path_join("voidwright-pdcs-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	await steps(5)
	settings()
	main.toggle_mode()
	f.encounters.on = false
	await steps(5)
	turning()
	await tracking()
	await choosing()
	await hidden()
	await several()
	await page()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func of(ship: Ship, type: String) -> Array:
	return ship.parts.filter(func(p: Part) -> bool: return p.type == type)


## Puts a ship of ours in empty space, and counts its shots.
func ours(at: Vector3, computers := 1, pdcs := 2) -> Ship:
	var s: Ship = Yard.make(computers, pdcs)
	f.take_in(s, Transform3D(Basis(), at))
	s.targeters.all(func(p: Part) -> bool:
		p.setup.who = "all"
		return true)
	fired.clear()
	s.fired.connect(func(_from: Vector3, _way: Vector3, _by: Ship, gun: String) -> void: fired[gun] = fired.get(gun, 0) + 1)
	return s


func foe(at: Vector3) -> Ship:
	var s := Factions.make("red", "fighter")
	for p: Part in of(s, "seat"): # it only floats there
		p.pilot = ""
	f.take_in(s, Transform3D(Basis(Vector3.UP, 0.8), at))
	s.set_meta("npc", true)
	return s


func gone(some: Array) -> void:
	for s: Variant in some:
		if is_instance_valid(s):
			f.enemies.erase(s)
			s.queue_free()
	await steps(3)


func settings() -> void:
	print("Settings")
	var s: Dictionary = Gunnery.clean({"kinds": ["reactors", "bananas"], "who": "me", "on": false})
	check(s.kinds == ["reactors"] and s.who == "attackers" and s.on == false, "what makes no sense is left out")
	var ship: Ship = Yard.make(2)
	check(ship.targeters.size() == 2 and ship.pdcs.size() == 2, "guns and computers are found by their cables")
	check(is_same(ship.targeters[0].setup, ship.targeters[1].setup), "computers share their settings")
	ship.targeters[0].setup.kinds = ["engines"]
	var again := Ship.new()
	again.load_blueprint(JSON.parse_string(JSON.stringify(ship.to_blueprint())))
	check(again.targeters.size() == 2 and again.targeters[1].setup.kinds == ["engines"], "they are saved with the ship")
	if ship.groups().size() > 1:
		print(ship.groups().map(func(g: Array) -> Array: return g.map(func(p: Part) -> String: return p.type)))
	check(ship.groups().size() == 1 and ship.has_pilot() == false, "nothing is loose")
	ship.free()
	again.free()


func turning() -> void:
	print("Turning")
	var ship: Ship = Yard.make()
	var gun: Part = of(ship, "pdc")[0]
	check(Pdc.aim(gun).z < -0.9, "guns rest towards the front")
	check(Pdc.angles(gun, Vector3.DOWN).is_empty(), "they do not shoot through what they stand on")
	var to := Pdc.angles(gun, Vector3(1, 1, 0))
	for i in 240:
		Pdc.begin_step(gun)
		Pdc.turn(gun, to[0], to[1], 1.0 / 60.0)
	check(Pdc.aim(gun).angle_to(Vector3(1, 1, 0)) < 0.01, "they turn to where they are told")
	ship.free()


func tracking() -> void:
	print("PDCs")
	f.astronaut.enter_world(Vector3(40, 1200, 0), Vector3(0, 1200, 0))
	for way: Vector3 in [Vector3.ZERO, Vector3(25, 0, 0), Vector3(0, 0, -40)]:
		var ship := ours(Vector3(0, 1200, 0), 1, 4)
		ship.linear_velocity = Vector3(-10, 0, 0)
		ship.dampers = false
		var enemy := foe(Vector3(0, 1260, -150))
		enemy.linear_velocity = way
		enemy.dampers = false
		var hits := [0]
		var count := enemy.parts.size()
		var before := enemy.parts.reduce(func(sum: float, p: Part) -> float: return sum + p.hp, 0.0) as float
		var weight := enemy.mass
		await steps(60 * 12)
		var since := Time.get_ticks_msec() # the test runs faster than real time, and the threads that work out the damage do not
		while is_instance_valid(enemy) and (enemy._working() or not enemy._burns.is_empty()) and Time.get_ticks_msec() - since < 15000:
			await physics_frame
		var after := enemy.parts.reduce(func(sum: float, p: Part) -> float: return sum + p.hp, 0.0) as float if is_instance_valid(enemy) else 0.0
		print("        moving %s: %s shots, %.0f%% of it left" % [way, fired, 100.0 * after / before])
		check(fired.get("pdc", 0) > 10 and fired.get("pdc_rail", 0) >= 1, "both kinds shoot by themselves")
		check(after < before - 30.0 or enemy.mass < weight - 0.5, "and hit a ship that moves at %d m/s" % way.length())
		await gone([enemy, ship])
	var none := ours(Vector3(0, 1200, 0), 0)
	var enemy := foe(Vector3(0, 1240, -120))
	await steps(180)
	check(fired.is_empty(), "without a targeting computer they do nothing")
	await gone([enemy, none])


func choosing() -> void:
	print("What to shoot at")
	var ship := ours(Vector3(0, 1200, 0), 1, 4)
	var npc := Factions.make("blue", "miner")
	npc.set_meta("npc", true)
	f.take_in(npc, Transform3D(Basis(Vector3.UP, 0.5), Vector3(0, 1240, -120)))
	var s: Dictionary = ship.targeters[0].setup
	s.who = "attackers"
	fired.clear()
	await steps(120)
	check(fired.is_empty(), "they leave a peaceful ship alone")
	s.who = "all"
	for kind: String in ["engines", "weapons", "reactors", "structure"]:
		s.kinds = [kind]
		for gun: Part in ship.pdcs:
			gun.live.erase("goal")
		var seen := {}
		for i in 150:
			await physics_frame
			for gun: Part in ship.pdcs:
				if gun.live.has("goal") and gun.live.goal.part:
					seen[gun.live.goal.part.type] = true
		print("        %s: %s" % [kind, seen.keys()])
		check(seen.keys().all(func(t: String) -> bool: return t in Gunnery.KINDS[kind][1]), "%s only" % kind)
		if kind in ["engines", "structure"]:
			check(not seen.is_empty(), "and it finds some")
	s.kinds = []
	fired.clear()
	await steps(60)
	fired.clear()
	await steps(120)
	check(fired.is_empty(), "nothing chosen, nothing shot at")
	await gone([npc, ship])


## A reactor inside a closed box, and then in the open.
func hidden() -> void:
	print("What cannot be seen")
	for open: bool in [false, true]:
		var ship := ours(Vector3(0, 1200, 0), 1, 4)
		var y := FrameYard.new()
		var core := y.put("core", Vector3(0, 0, 0))
		y.cable(core, y.put("reactor", Vector3(0, 0, 1.6)))
		for way: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			if open and way == Vector3.BACK:
				continue
			var side := Vector3.UP if absf(way.y) < 0.5 else Vector3.RIGHT
			var along := way.cross(side)
			y.sheet("armor", way * 3.0 - along * 3.2, way * 3.0 + along * 3.2, side * 6.4, way)
		var box := y.finish()
		f.take_in(box, Transform3D(Basis(), Vector3(0, 1202, -100)))
		box.set_meta("npc", true)
		ship.targeters[0].setup.kinds = ["reactors"]
		await steps(240)
		if open:
			check(not fired.is_empty(), "with one side open they shoot at it (%s)" % fired)
		else:
			check(fired.is_empty(), "a reactor behind armor is left alone")
		await gone([box, ship])


func several() -> void:
	print("Several at once")
	for computers: int in [1, 2]:
		var ship := ours(Vector3(0, 1200, 0), computers, 4)
		var some := []
		for i in 5:
			some.append(foe(Vector3(-80 + 40 * i, 1240, -120)))
		await steps(60)
		check(f.gunnery.tracked(ship).size() == computers * 2, "%d computer(s) follow %d ships" % [computers, f.gunnery.tracked(ship).size()])
		var aimed := {}
		for gun: Part in ship.pdcs:
			if gun.live.has("goal"):
				aimed[gun.live.goal.track.ship] = true
		check(aimed.size() == computers * 2, "and the guns share them out (%d)" % aimed.size())
		await gone(some + [ship])


func page() -> void:
	print("Arm screen")
	var ship := ours(Vector3(0, 1200, 0), 2)
	var gun: Part = of(ship, "pdc")[0]
	var page := ShipPages.page_for(gun, ship, true)
	check(page is TargetPage, "a PDC shows what it shoots at")
	page.flight = f
	root.add_child(page)
	page._any.pressed.emit()
	check(ship.targeters[1].setup.kinds.is_empty() and page._note.text.contains("Nothing"), "Anything, off")
	page._kinds.weapons.pressed.emit()
	check(ship.targeters[0].setup.kinds == ["weapons"], "only weapons")
	page._fire[false].pressed.emit()
	check(not ship.targeters[1].setup.on, "hold fire")
	page.queue_free()
	await gone([ship])
