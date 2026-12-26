extends SceneTree
## Connectors between ships, the extra large engine and the cold gas thruster.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/dock_tests.gd

const Ships := preload("res://tests/dock_ships.gd")
const FAR := Vector3(0, 600, 0)
var failures := 0
var errors := preload("res://tests/survival_tests.gd").Errors.new()
var main: Node
var f: Flight
var said: Array[String] = []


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
	var folder := OS.get_cache_dir().path_join("voidwright-docks-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	Options.mouse_aim = false # these move the stick
	f = main.flight
	f.docks.message.connect(func(t: String) -> void: said.append(t))
	await steps(3)
	engines()
	lists()
	main.toggle_mode()
	f.encounters.on = false
	await steps(3)
	await meet()
	await fly()
	await cargo()
	await let_go()
	await breaking()
	await balance()
	await saved()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


static func all(s: Ship, type: String) -> Array:
	return s.parts.filter(func(p: Part) -> bool: return p.type == type)


func sit(s: Ship) -> void:
	f.astronaut.sit(s, all(s, "seat")[0])


func press(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		f._unhandled_input(e)
		await steps(1)


## How far two locked ships are from where they should be: [metres, degrees].
func slip(l: Docks.Link) -> Array:
	var goal := l.goal()
	return [(goal * l.pb.xform.origin).distance_to(l.b.to_global(l.pb.xform.origin)), rad_to_deg(Quaternion(goal.basis.orthonormalized()).angle_to(Quaternion(l.b.global_basis.orthonormalized())))]


func engines() -> void:
	print("Engines")
	var big := Ships.mother()
	check(big.groups().size() == 1, "the mother ship is one piece")
	check(big.power_ratio == 1.0 and big.thrust_along(Vector3.FORWARD) > 20000.0 - 1.0, "the extra large engine pushes with 20000 N")
	check(big.latches.filter(func(l: Dictionary) -> bool: return l.b.type == "huge").size() == 18, "it stands on all nine hard points below it")
	var t := LoadTest.new(big)
	t.wait()
	print("        highest load with full tanks: %d%%, %s" % [t.worst().load * 100.0, t.worst().case])
	var joints := 0.0
	for c in t.cases:
		for j in c.joint_load.size():
			if t.parts[c.joint_a[j]].type == "huge" or t.parts[c.joint_b[j]].type == "huge":
				joints = maxf(joints, c.joint_load[j])
	check(joints < 1.0 / LoadTest.SAFETY, "its hard points hold it at full thrust (%d%%)" % (joints * 100.0))
	big.free()
	var s := Ships.miner()
	check(s.groups().size() == 1, "the miner is one piece")
	var cold: Part = all(s, "cold")[0]
	check(s.linked(cold) and not s.tanks_for(cold).is_empty(), "a cold gas thruster needs a pipe and no cable")
	check(all(s, "cold").all(func(p: Part) -> bool: return not s.tanks_for(p).is_empty()), "and a pipe can branch to many")
	t = LoadTest.new(s)
	t.wait()
	joints = 0.0
	for c in t.cases:
		for j in c.joint_load.size():
			if "nozzle_point" in [t.parts[c.joint_a[j]].type, t.parts[c.joint_b[j]].type]:
				joints = maxf(joints, c.joint_load[j])
	check(joints < 0.25, "the pipe hard point holds it easily (%.1f%%)" % (joints * 100.0))
	print("        highest load of the miner: %d%%, %s" % [t.worst().load * 100.0, t.worst().case])
	var up := s.thrust_along(Vector3.UP)
	for r in all(s, "reactor"):
		s.remove_part(r)
	s.refresh()
	check(s.power_ratio < 1.0 and is_equal_approx(s.thrust_along(Vector3.UP), up) and is_equal_approx(up, 4.0 * Parts.stat("cold", "thrust")), "it does not care about power")
	check(s.lines.all(func(l: Dictionary) -> bool: return l.kind != "cable" or not l.b.type == "nozzle_point"), "no cable goes to it")
	var copy := Ship.new()
	copy.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	check(copy.tanks_for(all(copy, "cold")[3]).size() == 1 and all(copy, "dock")[0].setup == Docks.DEFAULTS, "all of it is saved with the ship")
	copy.free()
	s.free()
	check(not Parts.takes("nozzle_point", 0, "cable") and Parts.takes("nozzle_point", 0, "pipe") and not Parts.locks_on("cold", "hardpoint") and not Parts.locks_on("button", "nozzle_point"), "the pipe hard point is only for that")


func lists() -> void:
	print("Lists")
	for type: String in ["huge", "cold", "nozzle_point", "dock"]:
		check(type in Parts.PALETTE and Market.DEVICES.has(type) and Items.DEFS.has(Market.item(type)) and PartsMenu.CATEGORIES.any(func(c: Array) -> bool: return type in c[1]), "%s can be chosen, bought and stored" % Parts.DEFS[type].name)
	check(not "jet" in Parts.PALETTE and Parts.DEFS.has("jet") and Market.DEVICES.has("jet"), "the old maneuvering engine only lives on in ships that have it")
	var s := Ships.miner()
	var rows := Market.bill(s).map(func(r: Dictionary) -> String: return r.type)
	check("cold" in rows and "dock" in rows and "nozzle_point" in rows, "they are on the bill")
	s.free()
	check(Docks.clean({"ore": false, "fuel": 3}) == {"ore": false, "fuel": true, "drone": false}, "bad settings are put right")


var big: Ship
var small: Ship


## Puts both out in the open, with the miner beside the connector: off by a few metres and degrees.
func afresh(off := Vector3(1.2, 0.5, 0.4), tilt := Vector3(0.2, 0.25, 0.15)) -> void:
	if f.astronaut.seated():
		f.astronaut.stand()
	for s: Variant in [big, small]:
		if is_instance_valid(s):
			s.queue_free()
	await steps(3)
	said.clear()
	big = Ships.mother()
	small = Ships.miner()
	f.take_in(big, Transform3D(Basis.from_euler(Vector3(0.3, 0.5, 0.1)), FAR))
	var pa: Part = all(big, "dock")[0]
	var pb: Part = all(small, "dock")[0]
	var goal := big.global_transform * pa.xform * Docks.mate(0) * pb.xform.affine_inverse()
	f.take_in(small, Transform3D(goal.basis * Basis.from_euler(tilt), goal.origin + big.global_basis * off))
	await steps(3)


func meet() -> void:
	print("Meeting")
	await afresh(Vector3(9, 0, 0))
	sit(small)
	await steps(2)
	var near := f.docks.nearest(small)
	check(not near.is_empty() and near.ship == big and near.gap > 8.0 and not near.ready, "a connector further off is only told of")
	check(f.docks.prompt(small).begins_with("Connector of Carrack"), "with its distance: " + f.docks.prompt(small))
	await press(KEY_P)
	check(f.docks.links.is_empty() and said.size() == 1, "too far to connect")
	await afresh()
	sit(small)
	await steps(20)
	check(f.docks.prompt(small) == "P  connect to Carrack", "close enough: " + f.docks.prompt(small))
	await press(KEY_P)
	check(f.docks.links.size() == 1 and f.docks.links[0].b == small, "the small ship is the one that is drawn in")
	var took := 0
	while took < 600 and not f.docks.links.is_empty() and not f.docks.links[0].locked:
		await steps(1)
		took += 1
	check(f.docks.links.size() == 1 and f.docks.links[0].locked, "it locks after %.1f s" % (took / 60.0))
	await steps(60)
	var off := slip(f.docks.links[0])
	check(off[0] < 0.01 and off[1] < 0.2, "face to face (%.1f mm, %.2f°)" % [off[0] * 1000.0, off[1]])
	check(small.parts.size() > 60 and big.stress < 0.5, "nothing breaks")
	await steps(20)
	var lit: Part = f.docks.links[0].pa
	check(lit.node.get_meta("lamps") == "a_green", "and the lamps are green")


func fly() -> void:
	print("Flying together")
	var l := f.docks.links[0]
	check(big.led and not small.led and small.train.mass > big.mass, "the pilot of the small ship has the controls")
	f.astronaut.stand()
	sit(big)
	await steps(3)
	check(small.led and not big.led, "and of the big one, once somebody sits there")
	var from := big.world_center()
	Input.action_press("forward")
	var worst := [0.0, 0.0]
	for i in 240:
		await steps(1)
		var now := slip(l)
		worst = [maxf(worst[0], now[0]), maxf(worst[1], now[1])]
	Input.action_release("forward")
	var speed := big.linear_velocity.length()
	check(speed > 20.0 and absf(small.linear_velocity.length() - speed) < 0.5, "they go at the same speed (%.0f and %.0f m/s)" % [small.linear_velocity.length(), speed])
	check(worst[0] < 0.05 and worst[1] < 1.0, "and the connector does not give (%.1f mm, %.2f°)" % [worst[0] * 1000.0, worst[1]])
	check(rad_to_deg(big.angular_velocity.length()) < 5.0, "the flight computer keeps it straight with the weight on one side (%.2f°/s)" % rad_to_deg(big.angular_velocity.length()))
	check(small.throttles().max() == 0.0 and big.parts.size() > 100 and big.world_center().distance_to(from) > 30.0, "the engines of the other one are off")
	worst = [0.0, 0.0]
	Input.action_press("roll_left")
	f.stick = Vector2(0.8, 0.5)
	for i in 240:
		await steps(1)
		var now := slip(l)
		worst = [maxf(worst[0], now[0]), maxf(worst[1], now[1])]
	Input.action_release("roll_left")
	f.stick = Vector2.ZERO
	check(big.angular_velocity.length() > 0.05 and worst[0] < 0.05 and worst[1] < 1.0, "it holds in a turn too (%.1f mm, %.2f°)" % [worst[0] * 1000.0, worst[1]])
	var fast := big.linear_velocity.length()
	await steps(600)
	check(big.linear_velocity.length() < fast - 12.0 and big.angular_velocity.length() < 0.02, "the dampers stop the turn and slow them both down (%.0f to %.0f m/s, %.3f rad/s)" % [fast, big.linear_velocity.length(), big.angular_velocity.length()])
	f.pause(true)
	await steps(5)
	f.pause(false)
	await steps(30)
	check(slip(l)[0] < 0.02, "a pause changes nothing (%.1f mm)" % (slip(l)[0] * 1000.0))
	var shift := f.astronaut.global_position
	f.astronaut.global_position += Vector3.ZERO
	print("        %.0f m from the origin" % shift.length())


func cargo() -> void:
	print("Cargo")
	await afresh()
	var mine: Part = all(small, "crate")[0]
	mine.store.add("ore_iron", 330)
	mine.store.add("part_gyro", 1)
	all(small, "tank")[0].fuel = 0.0
	small.balance()
	var had: float = big.propellant()[0]
	var core_before := small.thrust_along(Vector3.FORWARD)
	sit(big)
	f.docks.connect_to(small, f.docks.nearest(small))
	await steps(60 * 25)
	check(f.docks.links.size() == 1 and f.docks.links[0].locked, "connected")
	check(mine.store.count("ore_iron") == 0 and big.cargo()[2] == 330, "the ore went to the mother ship")
	check(mine.store.count("part_gyro") == 1, "other things stay where they are")
	check(all(small, "tank")[0].fuel > 1999.0 and absf(had - big.propellant()[0] - 2000.0) < 60.0, "the miner was filled up from its tanks")
	check(core_before == 0.0 and small.thrust_along(Vector3.FORWARD) > 1000.0, "and its engines answer again")
	check(said.any(func(t: String) -> bool: return t == "330 kg of ore went to Carrack") and said.any(func(t: String) -> bool: return t.begins_with("Mite got 2,000 L")), "you are told: " + ", ".join(said))
	check(f.stores_of(all(big, "seat")[0], big).size() == 5 and f.stores_of(all(small, "seat")[0], small).size() == 5, "from either seat you reach the storage of both")
	mine.store.add("ore_ice", 100)
	f.docks.links[0].pa.setup.ore = false
	await steps(60)
	check(mine.store.count("ore_ice") == 100, "one that is set not to pass on ore does not")
	var fuel := Docks._move_fuel([Part.create("tank", Transform3D())], [])
	check(fuel == 0.0, "no tank, no fuel")
	var page := ShipPages.page_for(f.docks.links[0].pa, f.docks.links[0].a, true)
	page.flight = f
	root.add_child(page)
	await steps(2)
	check(page._dock.hold.visible and page._dock.hold.text == "Disconnect" and page._dock.ore.text.ends_with("no"), "the arm screen shows it")
	page._dock.ore.pressed.emit()
	check(f.docks.links[0].pa.setup.ore, "and sets it")
	page._dock.hold.pressed.emit()
	check(f.docks.links.is_empty(), "and lets go")
	page.queue_free()
	await steps(2)


func let_go() -> void:
	print("Letting go")
	await afresh()
	sit(small)
	await press(KEY_P)
	await steps(400)
	check(f.docks.links.size() == 1 and f.docks.links[0].locked, "connected")
	await press(KEY_P)
	check(f.docks.links.is_empty() and not big.led and not small.led and small.train.is_empty() and big.train.is_empty(), "the same key lets go, and each flies itself again")
	small.dampers = false
	await steps(120)
	check(small.docks[0].xform.origin != Vector3.ZERO and f.docks.nearest(small).gap > 0.5, "they drift apart (%.1f m)" % f.docks.nearest(small).gap)
	check(f.docks.nearest(small).ready, "and can connect again")
	await afresh(Vector3(1.0, 0, 0), Vector3(0, 0, 0))
	big.set_meta("npc", true)
	check(f.docks.nearest(small).is_empty(), "other people's ships do not let you connect")
	big.remove_meta("npc")
	small.linear_velocity = big.global_basis.x * 5.0
	check(not f.docks.nearest(small).ready, "nor does one that goes by too fast")


func breaking() -> void:
	print("Breaking")
	await afresh()
	sit(big)
	f.docks.connect_to(small, f.docks.nearest(small))
	await steps(400)
	var l: Docks.Link = f.docks.links[0]
	check(l.locked, "connected")
	big.shatter(big.to_global(Vector3(-2.4, 1.6, -7.5)), 1.0, 5.0)
	small.shatter(small.to_global(Vector3(-0.9, 0.9, 1.9)), 0.4, 2.0)
	await steps(90)
	check(f.docks.links == [l] and slip(l)[0] < 0.03 and slip(l)[1] < 0.5, "damage elsewhere does not open the connector (%.1f mm, %.2f°)" % [slip(l)[0] * 1000.0, slip(l)[1]])
	var part: Part = l.part_of(small)
	small._hurt_device(part, part.center(), 1e6, 1.0)
	small._after_loss()
	await steps(20)
	check(f.docks.links.is_empty() and not small.led and big.train.is_empty(), "a connector that is destroyed lets go")
	await afresh()
	sit(big)
	f.docks.connect_to(small, f.docks.nearest(small))
	await steps(400)
	small.queue_free()
	await steps(20)
	check(f.docks.links.is_empty() and big.train.is_empty(), "so does a ship that is gone")
	await afresh()
	f.docks.connect_to(small, f.docks.nearest(small))
	await steps(400)
	f.join(big, small)
	await steps(20)
	check(f.docks.links.is_empty() and not big.led, "two that are welded together need no connector")
	small = null


## The numbers behind the cold gas thruster, flown.
func balance() -> void:
	print("Balance")
	await afresh(Vector3(200, 0, 0))
	sit(small)
	small.dampers = true
	for axis: Array in [["up", "up"], ["right", "sideways"]]:
		await steps(400)
		var fuel: float = small.propellant()[0]
		var from := small.linear_velocity.length()
		Input.action_press(axis[0])
		await steps(120)
		Input.action_release(axis[0])
		print("        2 s %s on four or two cold gas thrusters: %.1f m/s, %.1f L" % [axis[1], small.linear_velocity.length() - from, fuel - small.propellant()[0]])
	await steps(300)
	var fuel: float = small.propellant()[0]
	f.stick = Vector2(1, 0)
	await steps(120)
	print("        turning: %.2f rad/s after 2 s, wants %.2f, mass %.0f, %.1f L" % [small.angular_velocity.length(), small.turn_rate(), small.mass, fuel - small.propellant()[0]])
	f.stick = Vector2.ZERO
	check(small.angular_velocity.length() > 0.3, "cold gas and a gyro turn a small ship")
	await steps(300)
	check(small.angular_velocity.length() < 0.05, "and stop it")


func saved() -> void:
	print("Saving")
	f.astronaut.stand()
	big.queue_free()
	small.queue_free()
	main.toggle_mode()
	await steps(3)
	main.start_survival()
	await steps(5)
	f.encounters.on = false
	big = Ships.mother()
	small = Ships.miner()
	var s: Survival = main.survival
	var out := s.station.global_transform * Transform3D(Basis(), Vector3(0, 160, 0))
	f.take_in(big, out)
	var pa: Part = all(big, "dock")[1]
	var pb: Part = all(small, "dock")[0]
	f.take_in(small, big.global_transform * pa.xform * Docks.mate(1) * pb.xform.affine_inverse())
	await steps(3)
	f.docks.connect_to(small, f.docks.nearest(small))
	await steps(200)
	check(f.docks.links.size() == 1 and f.docks.links[0].locked and f.docks.links[0].quarter == 1, "connected a quarter turn round")
	sit(big)
	await steps(5)
	s.save()
	main.toggle_mode()
	await steps(5)
	check(f.docks.links.is_empty(), "nothing is left when the game is closed")
	main.start_survival()
	f.encounters.on = false
	await steps(60)
	check(f.docks.links.size() == 1 and f.docks.links[0].locked and slip(f.docks.links[0])[0] < 0.02, "they are still connected in a saved game")
	check(f.flown() != null and f.flown().get_meta("name") == "Carrack" and f.docks.cluster(f.flown()).size() == 2, "with you at the controls")
	check(errors.count == 0, "without errors")
	f.docks.from_data([[0, 1], "x", [0, 0, 0, 0, 9, 0, 0, 0, 0], null], [] as Array[Ship])
	main.toggle_mode()
	await steps(3)
