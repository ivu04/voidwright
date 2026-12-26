extends SceneTree
## Hinges, buttons and the arm screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/hinge_tests.gd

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
	geometry()
	await swinging()
	await strength()
	await in_the_way()
	await door()
	await modes()
	await breaking()
	await playing()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	quit(1 if failures else 0)


## A core on a beam, a hinge at its front end, and an arm of so many metres on that.
func rig(type := "barrel", arm := 3.0, wire := true) -> Ship:
	var s := Ship.new()
	s.wired = true
	s.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 4.0)))
	s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, -0.5, 1.0))))
	var half := Parts.stat(type, "most") # keeps the warning about unused things away
	half = Parts.DEFS[type].size.z / 2.0
	var a := Part.create(type, Transform3D(Basis(), Vector3(0, 0, -2.0 - half)))
	s.add_part(a)
	var b := Part.create(Hinge.HALVES[type], Hinge.other_side(type, a.xform))
	s.add_part(b)
	s.add_part(Part.create("beam", Transform3D(Basis(), b.xform.origin + Vector3(0, 0, -half - arm / 2.0)), Vector3(0.2, 0.2, arm)))
	var point := Part.create("point", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(0.115, 0, 0)))
	s.add_part(point)
	s.add_part(Part.create("button", Parts.mounted("button", point.xform)))
	if wire:
		s.add_line(Lines.make("cable", point, 0, a, 0, [Vector3(0.2, -0.3, -1.0)] as Array[Vector3]))
	s.refresh()
	world.add_child(s)
	return s


func find(s: Ship, type: String) -> Part:
	for p in s.parts:
		if p.type == type:
			return p
	return null


func clear() -> void:
	for c in world.get_children():
		c.free()


func geometry() -> void:
	print("Halves")
	for type: String in Hinge.HALVES:
		var at := Transform3D(Basis.from_euler(Vector3(0.4, 1.0, 2.0)), Vector3(3, -2, 5))
		var a := Part.create(type, at)
		for angle: float in [0.0, 37.0, 90.0, 180.0]:
			var b := Part.create(Hinge.HALVES[type], Hinge.other_side(type, at, angle))
			check(Hinge.fits(a, b) and absf(Hinge.angle_of(a, b) - angle) < 0.05, "%s at %d degrees is recognised" % [type, angle])
	check(Hinge.clean("ram", {"open": 500, "closed": "x", "torque": NAN, "speed": 0, "hold": 3}) == {"closed": 0.0, "open": 90.0, "torque": 0.6, "speed": 0.05, "hold": true}, "bad settings are put right")
	check(PushButton.clean({"mode": "x", "text": "ABCDEFGHIJK", "color": 99, "on": 1}) == {"mode": "switch", "text": "ABCDEFGH", "color": 6, "on": false, "does": "", "to": ""}, "for buttons too")
	for type: String in ["barrel", "ram", "point", "button"]:
		check(Parts.model(type).get_surface_count() > 3, "%s has a model" % type)


func swinging() -> void:
	print("Swinging")
	var s := rig()
	var h: Hinge = s.hinges.all[0]
	var button := find(s, "button")
	check(s.groups().size() == 1 and s.hinges.all.size() == 1, "the pin holds the two halves together")
	check(h.buttons == [button] and s.hinges.source, "the cable makes the button work the hinge")
	check(s.hinges.warnings().is_empty(), "nothing to complain about %s" % [s.hinges.warnings()])
	await steps(30)
	check(h.angle == 0.0 and h.speed == 0.0, "it stays closed by itself")
	var arm: Part = s.parts[4]
	var core := find(s, "core")
	var middle := s.world_center()
	var held := s.welds.filter(func(w: Dictionary) -> bool: return w.b == h.b or w.a == arm).size()
	s.hinges.press(button, true)
	s.hinges.press(button, false)
	await steps(10)
	check(h.angle > 1.0 and h.angle < 20.0, "it takes its time (%.1f degrees)" % h.angle)
	check(core.xform.origin.is_equal_approx(Vector3(0, -0.5, 1.0)), "the side with the core stays")
	await steps(140)
	check(h.angle == 90.0 and absf(Hinge.angle_of(h.a, h.b) - 90.0) < 0.05, "it opens to 90 degrees (%.2f)" % h.angle)
	var pin := h.pin()
	check(arm.xform.origin.distance_to(pin + Vector3(0, 0.295 + 1.5, -0.1)) < 0.01, "and the beam on it stands up")
	check(s.shape_owner_get_transform(arm.shape_owner).is_equal_approx(arm.xform), "so does its collision shape")
	check(s.welds.filter(func(w: Dictionary) -> bool: return (w.b == h.b or w.a == arm) and arm.within(w.from, 0.1)).size() == held and held > 0, "its welds went along")
	check(s.lines[0].path[-1].is_equal_approx(Lines.port(h.a, 0)[0]), "the cable is still in its port")
	check(s.world_center().distance_to(middle) < 0.02, "the middle of the ship did not move (%.3f m)" % s.world_center().distance_to(middle))
	check(s.groups().size() == 1 and s.hinges.moving.is_empty(), "it is one piece and at rest")
	# Saved half open, loaded half open.
	h.a.setup.open = 45.0
	h.a.setup.speed = 1.0
	await steps(90)
	check(h.angle == 45.0, "a new angle counts at once")
	var again := Ship.new()
	again.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	check(again.hinges.all.size() == 1 and absf(again.hinges.all[0].angle - 45.0) < 0.05 and again.hinges.all[0].a.setup == h.a.setup, "it is saved with its angle and settings")
	check(find(again, "button").setup.on and again.hinges.all[0].buttons.size() == 1, "and the button with what it was")
	again.free()
	for i in 6:
		s.hinges.press(button, true)
		s.hinges.press(button, false)
		await steps(90)
	check(h.angle == 45.0 and Hinge.fits(h.a, h.b), "going to and fro does not wear it out")
	clear()


func strength() -> void:
	print("Torque")
	var s := rig("barrel", 4.0)
	var h: Hinge = s.hinges.all[0]
	h.a.setup.torque = 0.05
	h.a.setup.speed = 1.0
	s.hinges.press(find(s, "button"), true)
	await steps(20)
	var weak := h.angle
	clear()
	s = rig("barrel", 4.0)
	h = s.hinges.all[0]
	h.a.setup.torque = 1.0
	h.a.setup.speed = 1.0
	s.hinges.press(find(s, "button"), true)
	await steps(20)
	check(h.angle > weak * 1.5, "more torque gets it going sooner (%.1f and %.1f degrees)" % [h.angle, weak])
	clear()
	# Pushed the wrong way by the ship's own acceleration.
	s = rig("barrel", 12.0)
	h = s.hinges.all[0]
	h.a.setup.torque = 0.05
	s.hinges.press(find(s, "button"), true)
	for i in 90:
		s.apply_central_force(s.global_basis.y * s.mass * 8.0)
		await physics_frame
	check(h.angle < 5.0 and s.hinges.trouble(h) != "", "a weak hinge stalls under load (%.1f degrees, %s)" % [h.angle, s.hinges.trouble(h)])
	h.a.setup.torque = 1.0
	for i in 200:
		s.apply_central_force(s.global_basis.y * s.mass * 8.0)
		await physics_frame
	check(h.angle > 60.0, "a strong one does not (%.1f degrees)" % h.angle)
	clear()


func in_the_way() -> void:
	print("Things in the way")
	var s := rig("ram", 2.0)
	var h: Hinge = s.hinges.all[0]
	# A post on the fixed side with a bar that reaches out over the arm.
	s.add_part(Part.create("beam", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 1.1, -1.0)), Vector3(0.2, 0.2, 2.0)))
	s.add_part(Part.create("beam", Transform3D(Basis(), Vector3(0, 2.0, -3.1)), Vector3(0.2, 0.2, 4.0)))
	s.refresh()
	h = s.hinges.all[0]
	h.a.setup.speed = 1.0
	check(s.groups().size() == 1 and s.hinges.warnings().is_empty(), "a bar above the arm")
	s.hinges.press(find(s, "button"), true)
	await steps(240)
	check(h.angle > 15.0 and h.angle < 85.0 and h.blocked != null, "it stops at the bar (%.1f degrees)" % h.angle)
	check(s.hinges.trouble(h).contains("in the way"), "and says so: %s" % s.hinges.trouble(h))
	var at := h.angle
	await steps(60)
	check(absf(h.angle - at) < 0.1, "it does not creep on")
	s.hinges.press(find(s, "button"), false)
	s.hinges.press(find(s, "button"), true)
	await steps(240)
	check(h.angle == 0.0, "it can go back")
	clear()
	s = rig("barrel", 2.0)
	s.add_part(Part.create("beam", Transform3D(Basis(), Vector3(0.2, 0, -2.3)), Vector3(0.2, 0.2, 3.0))) # welded to both sides
	s.refresh()
	check(s.hinges.warnings().size() == 1, "a beam along both halves is noticed")
	s.hinges.press(find(s, "button"), true)
	await steps(30)
	check(s.hinges.all[0].angle == 0.0 and s.hinges.trouble(s.hinges.all[0]) != "", "and locks it")
	clear()


## A door on two hinges.
func door() -> void:
	print("Two hinges in line")
	var s := Ship.new()
	s.load_blueprint(load("res://tests/play_hinges.gd").design())
	world.add_child(s)
	var two := s.hinges.all.filter(func(h: Hinge) -> bool: return h.a.type == "barrel")
	check(two.size() == 2 and two[0].leader == two[1].leader and s.hinges.warnings().is_empty(), "they work together %s" % [s.hinges.warnings()])
	check(two[0].buttons.size() == 1 and two[1].a.setup == two[0].a.setup, "and share what they are set to")
	s.hinges.press(s.parts.filter(func(p: Part) -> bool: return p.setup.get("text") == "RAMP")[0], true)
	await steps(200)
	check(two[0].angle == 90.0 and absf(two[1].angle - 90.0) < 0.05, "the ramp turns on both (%.1f, %.1f, %s)" % [two[0].angle, two[1].angle, s.hinges.trouble(two[0])])
	s.hinges.press(s.parts.filter(func(p: Part) -> bool: return p.setup.get("text") == "ARM")[0], true)
	await steps(400)
	check(s.hinges.all.all(func(h: Hinge) -> bool: return absf(h.angle - 90.0) < 0.05), "the ram lifts its arm %s" % [s.hinges.all.map(func(h: Hinge) -> Array: return [h.title(), h.angle, s.hinges.trouble(h)])])
	clear()


func modes() -> void:
	print("Buttons")
	var s := rig("barrel", 1.0)
	var h: Hinge = s.hinges.all[0]
	var button := find(s, "button")
	h.a.setup.speed = 1.0
	button.setup.mode = "hold"
	s.hinges.press(button, true)
	await steps(90)
	var open := h.angle
	s.hinges.press(button, false)
	await steps(90)
	check(open == 90.0 and h.angle == 0.0, "hold: open while pressed")
	button.setup.mode = "hold_off"
	await steps(90)
	open = h.angle
	s.hinges.press(button, true)
	await steps(90)
	check(open == 90.0 and h.angle == 0.0, "hold for off: closed while pressed")
	s.hinges.press(button, false)
	button.setup.mode = "timer"
	await steps(90)
	s.hinges.press(button, true)
	s.hinges.press(button, false)
	await steps(120)
	open = h.angle
	await steps(300)
	check(open == 90.0 and h.angle == 0.0, "timer: open for a while")
	h.test = 30.0
	await steps(60)
	check(h.angle == 30.0, "the arm screen can try an angle")
	# No cable: it holds, or swings.
	h.test = -1.0
	s.remove_line(s.lines[0])
	s.refresh()
	h = s.hinges.all[0]
	await steps(30)
	check(h.angle == 30.0 and not h.powered(), "without its cable it holds its position")
	h.a.setup.hold = false
	for i in 60:
		s.apply_central_force(s.global_basis.y * s.mass * -5.0)
		await physics_frame
	check(h.angle > 40.0, "or swings freely when the ship moves (%.1f degrees)" % h.angle)
	clear()


func breaking() -> void:
	print("Damage")
	var s := rig("barrel", 3.0)
	var bits: Array[Ship] = []
	s.split_off.connect(func(p: Ship) -> void:
		bits.append(p)
		world.add_child.call_deferred(p))
	s.hinges.press(find(s, "button"), true)
	await steps(30)
	var arm: Part = s.parts[4]
	s.hit_soon(arm.xform * Vector3(0, 0, -1.2), 110.0, 0.4) # while it turns
	await steps(30)
	check(s.hinges.all.size() == 1 and s.hinges.all[0].angle > 5.0, "it goes on turning when it is shot at")
	var far := 0.0
	for p in s.parts:
		if p.type == "beam" and p != s.parts[0]:
			far = maxf(far, p.xform.origin.distance_to(s.hinges.all[0].b.xform * Vector3(0, 0, -0.1475 - 1.5)))
	check(far < 0.02, "and the shot beam stays where it belongs (%.3f m)" % far)
	await steps(90)
	s._hurt_device(s.hinges.all[0].b, s.hinges.all[0].b.center(), 1e4, 1.0)
	s._after_loss()
	await steps(5)
	check(bits.size() >= 1 and s.hinges.all.is_empty(), "a broken hinge lets the arm go")
	clear()


## The shipyard, the flight and the arm screen, in the game itself.
func playing() -> void:
	print("In the game")
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = OS.get_cache_dir().path_join("voidwright-hinge-%d.json" % OS.get_process_id())
	root.add_child(main)
	await steps(3)
	var b: Builder = main.builder
	b.replace_all([])
	b.mirror = false
	b.select("beam")
	b.place()
	var beam := b.ship.parts[0]
	var put := func(type: String, on: Part, at: Vector3, normal: Vector3) -> Part:
		b.select(type)
		b._target = {"part": on, "point": at, "normal": normal}
		b._place = b.placement(b._target)
		b.place()
		return b.ship.parts[-1]
	var turning: Part = put.call("barrel", beam, Vector3(0.06, 0.03, -2.0), Vector3.FORWARD)
	check(turning.type == "barrel_b" and b.ship.hinges.all.size() == 1, "placing a hinge puts down both halves")
	var hinge: Hinge = b.ship.hinges.all[0]
	check(hinge.a.xform.origin.is_equal_approx(Vector3(0, 0, -2.1475)), "in line with the beam it stands on")
	var arm: Part = put.call("beam", turning, turning.xform * Vector3(0, 0, -0.1475), Vector3.FORWARD)
	check(absf(arm.xform.origin.x) + absf(arm.xform.origin.y) < 0.01, "a beam goes on its other end")
	var point: Part = put.call("point", beam, Vector3(0.1, 0.02, 1.0), Vector3.RIGHT)
	var button: Part = put.call("button", point, point.xform.origin, Vector3.RIGHT)
	check(absf(point.xform.origin.x - 0.115) < 0.001 and Parts.is_mounted(button, point), "a button locks onto a small hard point")
	b.weld_all()
	check(b.ship.groups().size() == 1 and not b.ship.welds.any(func(w: Dictionary) -> bool: return w.b == button), "all of it can be welded, the button holds by itself")
	check(b.warnings().any(func(w: String) -> bool: return w.contains("without a cable to a button")), "a hinge without a cable is noticed")
	b.set_laying("cable")
	check(b.plumber._ports(b.ship).size() >= 0 and "cable" in Parts.TAKES.barrel, "cables go into hinges")
	b.ship.add_line(Lines.make("cable", point, 0, hinge.a, 2, [] as Array[Vector3]))
	b.set_laying("")
	b.ship.refresh()
	put.call("core", beam, Vector3(0, -0.1, 0.0), Vector3.DOWN)
	b.weld_all()
	check(not b.warnings().any(func(w: String) -> bool: return w.contains("hinge") or w.contains("button")), "nothing left to complain about")
	# Twins and taking away.
	b.mirror = true
	var side_on := put.call("ram", beam, Vector3(0.1, 0, 0.7), Vector3.RIGHT) as Part
	check(b.ship.hinges.all.size() == 3, "a mirrored hinge works too")
	b._target = {"part": side_on, "point": side_on.xform.origin, "normal": Vector3.RIGHT}
	b.remove()
	check(b.ship.hinges.all.size() == 1 and not b.ship.has_type("ram") and not b.ship.has_type("ram_b"), "taking away one half takes the rest")
	b.mirror = false
	# The arm screen in the shipyard.
	main._open_arm(hinge.a, b.ship)
	await steps(90)
	check(main.arm.ready_to_use() and main.arm.page is ArmPages.HingePage, "the arm screen shows a hinge in the shipyard")
	main.arm.page._try("open")
	await steps(200)
	check(b.ship.hinges.all[0].angle == 90.0, "and can try it there")
	main.arm.page._try("closed")
	await steps(200)
	main.arm.close()
	await steps(60)
	check(not main.arm.visible and main.arm.page == null and b.is_processing(), "it folds away again")
	# In flight.
	main.toggle_mode()
	await steps(3)
	var f: Flight = main.flight
	var s := f.player
	var live := find(s, "button")
	var up := s.global_basis * Vector3.UP
	var eye := s.to_global(live.xform.origin + Vector3(1.4, 0, 0))
	f.astronaut.enter_world(eye - up * Astronaut.EYE, s.to_global(live.xform.origin) - up * Astronaut.EYE, up)
	f.astronaut.boots = false
	await steps(3)
	check(f.aimed_at_setup() == live, "you look at the button")
	await key(KEY_F, true)
	await key(KEY_F, false)
	await steps(30)
	check(s.hinges.all[0].angle > 1.0, "F presses it")
	await key(KEY_G, true)
	check(main.arm.opened and main.arm.part == live and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "G brings up the arm screen")
	await steps(90)
	main.arm.page._text.text = ""
	for letter in "RAMP":
		var e := InputEventKey.new()
		e.keycode = OS.find_keycode_from_string(letter)
		e.physical_keycode = e.keycode
		e.unicode = letter.unicode_at(0)
		e.pressed = true
		Input.parse_input_event(e)
		await process_frame
	check(live.setup.text == "RAMP", "typing changes the text (%s)" % live.setup.text)
	await click(main.arm, Vector2(304 + 297 + 100, 150))
	check(live.setup.mode == "hold", "the mouse works on the glass (%s)" % live.setup.mode)
	await click(main.arm, Vector2(601 + 42 * 4 + 18, 320))
	check(live.setup.color == 4, "a colour can be picked")
	await key(KEY_ESCAPE, true)
	check(not main.arm.opened and main.arm.visible, "Esc sends it away")
	await steps(60)
	check(not main.arm.visible, "and it is gone")
	main.toggle_mode()
	check(find(b.ship, "button").setup.text == "RAMP" and find(b.ship, "button").setup.color == 4, "the shipyard remembers what was set in flight")
	var suit: String = main.suit_file
	main.queue_free()
	await steps(2)
	DirAccess.remove_absolute(suit)


func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	await process_frame
	await process_frame


func click(arm: ArmScreen, at: Vector2) -> void:
	var place := root.get_final_transform() * arm.in_window(at)
	var move := InputEventMouseMotion.new()
	move.position = place
	Input.parse_input_event(move)
	await process_frame
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = place
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
