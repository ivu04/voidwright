extends SceneTree
## Control panels: how they lock on, what buttons on them do, and the screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/panel_tests.gd

var failures := 0
var errors := Errors.new()
var world := Node3D.new()


class Errors extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	OS.add_logger(errors)
	root.add_child(world)
	_run.call_deferred()


func _run() -> void:
	locking()
	holding()
	strength()
	await commands()
	await yard()
	await flying()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	quit(1 if failures else 0)


static func put(s: Ship, type: String, base: Part, point: Vector3, quarter := 0) -> Part:
	var p := Part.create(type, Panels.place(type, base, point, quarter))
	s.add_part(p, false)
	return p


## A small ship that flies: two beams, a seat with a cable to the core, thrusters each way.
static func hull() -> Ship:
	var s := Ship.new()
	s.wired = true
	s.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 4.0)))
	s.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1.1, 0, 0)), Vector3(0.2, 0.2, 2.0)))
	var core := Part.create("core", Transform3D(Basis(), Vector3(0, -0.5, 1.0)))
	s.add_part(core)
	var seat := Part.create("seat", Transform3D(Basis(), Vector3(0, 0.79, 0.4)))
	s.add_part(seat)
	s.add_line(Lines.between("cable", [seat, 0], [core, 1], [] as Array[Vector3]))
	s.refresh()
	return s


static func find(s: Ship, type: String) -> Part:
	for p in s.parts:
		if p.type == type:
			return p
	return null


func locking() -> void:
	print("Locking on")
	var s := hull()
	var seat := find(s, "seat")
	var first := put(s, "panel", seat, Vector3.ZERO)
	var front := seat.xform.basis.inverse() * (first.xform.basis * Vector3.FORWARD)
	check(front.is_equal_approx(Vector3(0, sqrt(0.5), sqrt(0.5))), "a panel on the seat leans 45 degrees towards the pilot")
	check(absf(first.xform.origin.x - seat.xform.origin.x) < 0.001 and Panels.hold(seat, first), "in the middle, and held")
	# The angled one goes on its upper edge, and another panel on that: 15 degrees steeper.
	var bend := put(s, "panel_bend", first, Vector3(0.35, 0.2, -0.015))
	var turned := rad_to_deg((first.xform.basis * Vector3.FORWARD).angle_to(bend.xform.basis * Vector3.FORWARD))
	check(absf(turned - 15.0) < 0.01 and Panels.hold(first, bend), "an angled one stands 15 degrees off it (%.2f)" % turned)
	check((bend.xform.basis * Vector3.FORWARD).y < (first.xform.basis * Vector3.FORWARD).y, "towards the pilot")
	check(absf(first.xform.affine_inverse().basis.x.x) > 0.99 and is_equal_approx((first.xform.affine_inverse() * bend.xform.origin).x, 0.4), "in line with the cells it was pointed at")
	var second := put(s, "panel", bend, Vector3(0.0, 0.1, -0.015))
	check(absf(rad_to_deg((second.xform.basis * Vector3.FORWARD).angle_to(first.xform.basis * Vector3.FORWARD)) - 15.0) < 0.01, "the next one goes on in that direction")
	# Turned, the straight edge is below, and the fold comes at its other end.
	var other := put(s, "panel_bend", first, Vector3(-0.35, 0.2, -0.015), 2)
	check(is_equal_approx((other.xform.basis * Vector3.FORWARD).dot(first.xform.basis * Vector3.FORWARD), 1.0) and Panels.hold(first, other), "turned half way round it lies flat beside it")
	# On the short side.
	var side := put(s, "panel_bend", first, Vector3(0.6, 0.0, -0.015))
	check(Panels.hold(first, side) and absf((side.xform.basis * Vector3.FORWARD).angle_to(first.xform.basis * Vector3.FORWARD) - Panels.BEND) < 0.001, "an angled one fits the short side whole")
	var wing := put(s, "panel", side, Vector3(0.0, 0.1, -0.015))
	check(Panels.hold(side, wing), "and a panel goes on that")
	for a: Part in [first, bend, side, wing]:
		for b: Part in s.parts:
			if a != b and b != other and b != second and not (a == bend and b == wing) and Overlap.share(a, a.xform, b, b.xform):
				check(false, "%s and %s share space" % [a.type, b.type])
	# Buttons and screens.
	var screen := put(s, "screen", first, Vector3(-0.35, 0.05, -0.015))
	check(is_equal_approx((first.xform.affine_inverse() * screen.xform.origin).x, -0.4) and Panels.hold(first, screen), "a screen takes two by two cells")
	var button := put(s, "button", first, Vector3(0.31, -0.13, -0.015))
	check((first.xform.affine_inverse() * button.xform.origin).is_equal_approx(Vector3(0.3, -0.1, -0.0525)) and Panels.hold(first, button), "a button takes one")
	var aside := Part.create("button", Panels.place("button", side, Vector3(0.1, 0, 0)))
	check((aside.xform.basis * Vector3.UP).dot(Vector3(0, 1, -1).normalized()) > 0.85, "on a panel that is turned it still stands upright")
	check(Overlap.first(button, button.xform, s) == null and Overlap.first(screen, screen.xform, s) == null, "with room for both")
	check(Overlap.first(Part.create("button", Transform3D()), Panels.place("button", first, Vector3(-0.31, -0.13, 0)), s) == screen, "but not in the same place")
	check(Panels.place("screen", bend, Vector3.ZERO) == null and not Parts.locks_on("screen", "panel_bend"), "a screen is too big for an angled one")
	check(Parts.locks_on("button", "point") and not Parts.locks_on("screen", "point") and not Parts.locks_on("panel", "beam"), "the small hard point is as before")
	for quarter in 4:
		for type: String in ["panel", "panel_bend"]:
			var p := Part.create(type, Panels.place(type, first, Vector3(0.1, -0.2, 0), quarter))
			check(Panels.hold(first, p), "%s locks on with turn %d" % [type, quarter])
	for type: String in ["panel", "panel_bend", "screen"]:
		check(Parts.model(type).get_surface_count() > 4 and Market.DEVICES.has(type) and Items.DEFS.has("part_" + type), "%s has a model, a price and a place in the store" % type)
	s.refresh()
	check(s.groups().size() == 1, "all of it hangs together")
	check(s.linked(button) and s.linked(screen) and s.linked(wing), "and orders go through from the seat")
	var twin := Ship.new()
	twin.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	check(twin.parts.size() == s.parts.size() and twin.groups().size() == 1 and twin.linked(find(twin, "screen")), "also after saving and loading")
	twin.free()
	s.free()


func holding() -> void:
	print("On beams and plates")
	var s := Ship.new()
	s.wired = true
	s.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 2.0)))
	s.add_part(Part.create("beam", Transform3D(Basis(), Vector3(1.0, 0, 0)), Vector3(0.2, 0.2, 2.0)))
	var hit := {"part": s.parts[0], "point": Vector3(0, 0.1, 0.3), "normal": Vector3.UP}
	var at := Builder.place_on(hit, "panel", Parts.DEFS.panel.size, Basis())
	var p := Part.create("panel", at)
	check(s.would_hold(p), "a beam holds a panel")
	s.add_part(p)
	s.refresh()
	check(s.welds.is_empty() and s.groups().size() == 2, "without a weld")
	check((at.basis * Vector3.FORWARD).is_equal_approx(Vector3.UP), "it lies flat on it")
	# Another that reaches from one beam to the next.
	var bridge := Part.create("panel", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0.5, 0.115, -0.5)))
	s.add_part(bridge, false)
	s.refresh()
	check(Panels.hold(s.parts[0], bridge) and Panels.hold(s.parts[1], bridge) and s.groups().size() == 2, "it touches two beams, but does not hold them together")
	var plate := Part.create("plate", Transform3D(Basis(), Vector3(5, 0, 0)))
	s.add_part(plate, false)
	at = Builder.place_on({"part": plate, "point": Vector3(5.3, 0.05, 0.2), "normal": Vector3.UP}, "panel_bend", Parts.DEFS.panel_bend.size, Basis())
	var small := Part.create("panel_bend", at)
	s.add_part(small, false)
	s.refresh()
	check(Panels.hold(plate, small) and s.groups().size() == 3 and s.open_runs(small).is_empty() and s.open_seams().filter(func(o: Array) -> bool: return Panels.light(o[3].type)).is_empty(), "a plate holds one without a beam, and there is nothing to weld")
	check(s.free_part(small) and not s.parts.has(small), "it can be cut free")
	s.free()


func strength() -> void:
	print("Strength")
	var s := hull()
	var before := Structure.from_copies(s.parts, s._weld_list())
	before.forces[1] = Vector3(0, 3000, 0)
	before.solve()
	var seat := find(s, "seat")
	var p := put(s, "panel", seat, Vector3.ZERO)
	put(s, "screen", p, Vector3.ZERO)
	put(s, "button", p, Vector3(0.5, 0.1, 0))
	s.refresh()
	var after := Structure.from_copies(s.parts, s._weld_list())
	after.forces[1] = Vector3(0, 3000, 0)
	after.solve()
	check(before.worst().load > 0.01 and is_equal_approx(before.worst().load, after.worst().load) and before.joint_a.size() == after.joint_a.size(), "panels change nothing about the loads (%.3f, %.3f)" % [before.worst().load, after.worst().load])
	s.free()


func commands() -> void:
	print("Commands")
	var s := hull()
	var seat := find(s, "seat")
	s.dampers = false
	s.add_part(Part.create("gyro", Transform3D(Basis(), Vector3(0, -0.5, 0))))
	s.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(0, -0.6, -1.0))))
	var p := put(s, "panel", seat, Vector3.ZERO)
	var made := {}
	var n := 0
	for does: String in ["forward", "turn_left", "dampers", "faster", "cut", "dock", "fire"]:
		made[does] = put(s, "button", p, Vector3(-0.5 + (n % 6) * 0.2, 0.1 - (n / 6) * 0.2, 0))
		made[does].setup = PushButton.clean({"does": does, "mode": "hold", "text": Commands.ALL[does][0]})
		n += 1
	world.add_child(s)
	s.refresh()
	check(s.hinges.warnings().is_empty(), "nothing to complain about %s" % [s.hinges.warnings()])
	await steps(5)
	s.hinges.press(made.forward, true)
	s.hinges.press(made.turn_left, true)
	await steps(30)
	check(s.panel[0] == Vector3.FORWARD and s.panel[1].is_equal_approx(Vector3(0, Commands.TURN, 0)), "held buttons push and turn")
	check(s.angular_velocity.y > 0.1, "the ship turns (%.2f rad/s)" % s.angular_velocity.y)
	s.hinges.press(made.forward, false)
	s.hinges.press(made.turn_left, false)
	await steps(2)
	check(s.panel[0] == Vector3.ZERO and s.panel[1] == Vector3.ZERO, "and stop when let go")
	for i in 3:
		s.hinges.press(made.faster, true)
		s.hinges.press(made.faster, false)
	check(is_equal_approx(s.cruise, 0.3), "three presses make 30% throttle")
	s.hinges.press(made.cut, true)
	s.hinges.press(made.cut, false)
	check(s.cruise == 0.0, "one takes it away")
	check(not PushButton.is_on(made.dampers), "the lamp of the dampers is out")
	s.hinges.press(made.dampers, true)
	s.hinges.press(made.dampers, false)
	await steps(2)
	check(s.dampers and PushButton.is_on(made.dampers), "it is lit when they are on")
	s.hinges.press(made.fire, true)
	await steps(2)
	check(s.panel[2], "the trigger is one too")
	s.hinges.press(made.fire, false)
	var asked := []
	s.hinges.ordered.connect(func(b: Part) -> void: asked.append(b))
	s.hinges.press(made.dock, true)
	s.hinges.press(made.dock, false)
	check(asked == [made.dock], "others are passed on")
	# All lights, and one button on the panel that has a cable to a light.
	var lamps: Array[Part] = []
	for i in 2:
		var spot := Part.create("point", Transform3D(Basis(Vector3.UP, PI), Vector3(0.4 + 0.4 * i, 0, 2.015)))
		s.add_part(spot)
		lamps.append(Part.create("light_round", Parts.mounted("light_round", spot.xform)))
		s.add_part(lamps[i], false)
	s.refresh()
	made.cut.setup = PushButton.clean({"does": "lights", "mode": "hold", "text": "LIGHTS"})
	check(lamps.all(s.lights.wanted), "the lights are on")
	s.hinges.press(made.cut, true)
	s.hinges.press(made.cut, false)
	check(not lamps.any(s.lights.wanted), "a button turns all of them off")
	s.hinges.press(made.cut, true)
	s.hinges.press(made.cut, false)
	check(lamps.all(s.lights.wanted) and s.lights.worked_by(made.cut).is_empty(), "and on again")
	# Without a way to the core nothing happens.
	made.forward.setup.mode = "switch"
	s.hinges.press(made.forward, true)
	s.hinges.press(made.forward, false)
	await steps(2)
	check(s.panel[0] == Vector3.FORWARD, "a switch stays on")
	s.remove_line(s.lines[0])
	s.refresh()
	await steps(2)
	check(s.panel[0] == Vector3.ZERO and s.hinges.warnings().size() > 0, "without the cable of the seat it does nothing")
	# By name.
	var far := Part.create("point", Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 2.015)))
	s.add_part(far)
	var door := Part.create("button", Parts.mounted("button", far.xform))
	door.setup = PushButton.clean({"text": "HATCH"})
	s.add_part(door, false)
	made.cut.setup = PushButton.clean({"does": "button", "to": "HATCH", "text": "HATCH"})
	s.refresh()
	s.hinges.press(made.cut, true)
	s.hinges.press(made.cut, false)
	await steps(2)
	check(door.setup.on and PushButton.is_on(made.cut), "a button can press another one by its name, and shows its lamp")
	s.queue_free()
	await steps(2)


## In the shipyard: pointing at the seat and at panels, with the mirror on.
func yard() -> void:
	print("In the shipyard")
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	root.add_child(main)
	await steps(5)
	var b: Builder = main.builder
	var s := hull()
	b.replace_all(s.to_blueprint())
	s.free()
	b.set_process(false) # so that the camera stays where it is put
	var count := func(type: String) -> int: return b.ship.parts.filter(func(p: Part) -> bool: return p.type == type).size()
	var seat := find(b.ship, "seat")
	var rail: Transform3D = seat.xform * (Panels.edges("seat")[0][0] as Transform3D)
	var click := func(type: String, at: Vector3, out: Vector3) -> void:
		b._camera.look_at_from_position(at + out * 0.9, at, Vector3.FORWARD)
		b.select(type)
		b.aim(b._camera.unproject_position(at))
		b.place()
	b.mirror = true
	click.call("panel", rail.origin + rail.basis.y * -0.02, rail.basis.z)
	check(count.call("panel") == 1, "a click on the bracket puts a panel there")
	if count.call("panel") == 0:
		return
	var low := find(b.ship, "panel")
	check(absf(rad_to_deg((-low.xform.basis.z).angle_to(Vector3.UP)) - 45.0) < 0.1, "at 45 degrees")
	var face := -low.xform.basis.z
	click.call("button", low.xform * Vector3(0.1, 0.1, -0.015), face)
	click.call("panel_bend", low.xform * Vector3(0.58, 0, -0.015), face)
	check(count.call("button") == 2 and count.call("panel_bend") == 2, "the mirror makes two buttons and two angled panels (%d, %d)" % [count.call("button"), count.call("panel_bend")])
	check(b.ship.parts.all(func(p: Part) -> bool: return p.type != "button" or (p.xform.basis.y.dot(low.xform.basis.y) > 0.99)), "both stand upright")
	click.call("screen", low.xform * Vector3(0.4, 0, -0.015), face)
	check(count.call("screen") == 2, "screens fit beside them")
	click.call("panel", low.xform * Vector3(0, 0.19, -0.015), face)
	check(count.call("panel") == 2, "the upper edge takes another")
	b.ship.refresh()
	check(b.ship.reached(low, b.ship.links()).size() > 6, "it is all one piece with the seat (%d)" % b.ship.reached(low, b.ship.links()).size())
	# Copied with the select tool.
	b.set_selecting(true)
	b.selector.select_all()
	check(b.selector.copy(), "all of it can be copied")
	b.set_selecting(false)
	b.set_process(true)
	main.queue_free()
	await steps(2)


func key(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	await process_frame
	await physics_frame


## In the game: sitting down, looking at the panel with Alt, and pressing what is on it.
func flying() -> void:
	print("From the seat")
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	root.add_child(main)
	await steps(5)
	var s := hull()
	var seat := find(s, "seat")
	var p := put(s, "panel", seat, Vector3.ZERO)
	var damp := put(s, "button", p, Vector3(-0.1, 0.1, 0))
	damp.setup = PushButton.clean({"does": "dampers", "text": "DAMP"})
	put(s, "screen", p, Vector3(0.4, 0, 0)).setup = PanelScreen.clean({"show": "ship"})
	var design := s.to_blueprint()
	s.free()
	main.builder.replace_all(design)
	main.toggle_mode()
	await steps(5)
	var f: Flight = main.flight
	var ship: Ship = f.player
	seat = find(ship, "seat")
	damp = find(ship, "button")
	f.astronaut.sit(ship, seat)
	f.astronaut.third_person = false
	await steps(3)
	check(f.aimed_at_setup() == seat and f.at_hand == null, "looking ahead there is only the seat")
	f.astronaut.set_free(true)
	var eye := f.astronaut.camera_transform()
	var to := eye.basis.inverse() * (ship.to_global(damp.xform.origin) - eye.origin).normalized()
	# set_free() is called every step from the keyboard, so press Alt for real.
	await key(KEY_ALT)
	await steps(2)
	f.astronaut._free_turn = Vector2(atan2(-to.x, -to.z), asin(to.y))
	for i in 20:
		await process_frame
	await steps(3)
	check(f.at_hand == damp, "with Alt you look at a button (%s)" % [f.at_hand.type if f.at_hand else "nothing"])
	check(f.aimed_at_setup() == damp, "G would open its page")
	var before := ship.dampers
	await key(KEY_F)
	await key(KEY_F, false)
	check(ship.dampers != before and f.astronaut.seated(), "F presses it and you stay in the seat")
	main._open_arm(damp, ship)
	await steps(50)
	check(main.arm.page is ArmPages.ButtonPage, "its page opens")
	main.arm.page._choose()
	main.arm.page._set_does("forward", "")
	check(damp.setup.does == "forward" and damp.setup.text == "FWD" and damp.setup.mode == "hold", "and gives it another command, with its name")
	main.arm.page._choose()
	main.arm.page._set_does("", "")
	check(damp.setup.does == "" and damp.setup.text == "DOOR", "or none")
	main.arm.turn_to(find(ship, "screen"))
	await steps(3)
	check(main.arm.page is ArmPages.ScreenPage, "a screen has a page too")
	main.arm.put_away()
	await key(KEY_ALT, false)
	await steps(20)
	await key(KEY_F)
	check(not f.astronaut.seated(), "without Alt, F gets up")
	main.queue_free()
	await steps(2)
