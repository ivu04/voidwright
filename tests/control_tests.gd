extends SceneTree
## Flying by looking, matching speeds and the brakes of the suit.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/control_tests.gd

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
	await process_frame


func key(code: Key, ctrl := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		e.ctrl_pressed = ctrl
		f._unhandled_input(e)


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-control-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	Options.mouse_aim = true
	f = main.flight
	f.encounters.on = false
	await steps(5)
	main.start_survival(true)
	await steps(10)
	for i in Starters.NAMES.size():
		await aiming(i)
	await matching()
	await suit()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func board(i: int, at: Vector3) -> Ship:
	var ship := Starters.make(i)
	f.take_in(ship, Transform3D(Basis(), at))
	f.astronaut.sit(ship, ship.parts.filter(func(p: Part) -> bool: return p.type == "seat" and ship.answers(p))[0])
	await steps(5)
	return ship


func nose(ship: Ship) -> Basis:
	return (ship.global_basis * f.astronaut.seat.xform.basis).orthonormalized()


func aiming(i: int) -> void:
	var ship := await board(i, Vector3(0, 60000, 0))
	check(f.flown() == ship and f.aiming(), "%s follows the mouse" % Starters.NAMES[i])
	var goal := nose(ship) * Basis(Vector3.UP, 0.9) * Basis(Vector3.RIGHT, 0.5)
	f.look = goal
	var time := -1
	var past := 0.0
	var before := (goal.inverse() * nose(ship)).get_rotation_quaternion().get_axis()
	for n in 1500:
		await physics_frame
		var left := (goal.inverse() * nose(ship)).get_rotation_quaternion()
		if left.get_angle() < 0.02 and time < 0:
			time = n
		if time >= 0:
			past = maxf(past, left.get_angle())
		if time >= 0 and n > time + 240:
			break
	check(time > 0 and past < 0.04, "it turns there in %.1f s and stays (%.2f° off at most after that, spin %.3f)" % [time / 60.0, rad_to_deg(past), ship.angular_velocity.length()])
	# Looking around with Alt.
	f.astronaut.set_free(true)
	f.astronaut.turn_free(Vector2(300, 60))
	for n in 60:
		f._follow_look(ship, 0.0)
	check(nose(ship).z.angle_to(goal.z) < 0.02 and f.look.is_equal_approx(goal), "looking around with Alt does not turn it")
	f.astronaut.set_free(false)
	Input.action_press("roll_left")
	await steps(60)
	Input.action_release("roll_left")
	await steps(240)
	check(nose(ship).z.angle_to(goal.z) < 0.03 and nose(ship).y.angle_to(goal.y) > 0.15 and ship.angular_velocity.length() < 0.03, "Q rolls it by %.0f° and it stays so" % rad_to_deg(nose(ship).y.angle_to(goal.y)))
	f.astronaut.stand()
	ship.queue_free()
	await steps(2)


func matching() -> void:
	var ship := await board(0, Vector3(0, 60000, 0))
	var other := Starters.make(1)
	other.set_meta("name", "Quarry")
	f.take_in(other, Transform3D(Basis(), ship.global_position + nose(ship) * Vector3(0, 0, -300)))
	await steps(3)
	other.dampers = false
	other.linear_velocity = Vector3(12, 5, -9)
	await steps(1)
	key(KEY_Z, true)
	check(ship.reference != null and ship.reference.title == "Quarry", "Ctrl + Z picks the ship ahead")
	await steps(900)
	check(ship.linear_velocity.distance_to(other.linear_velocity) < 0.1, "your ship goes as fast as that one (%.2f m/s off)" % ship.linear_velocity.distance_to(other.linear_velocity))
	main.hud.update_fly(f)
	check(main.hud._against.text.contains("Quarry") and main.hud._speed.text == "0 m/s", "the screen says so: %s %s" % [main.hud._speed.text, main.hud._against.text])
	key(KEY_Z)
	check(ship.reference == null and not ship.dampers, "Z ends it")
	key(KEY_Z)
	await steps(900)
	check(ship.dampers and ship.linear_velocity.length() < 0.2, "and the dampers stop the ship again")
	key(KEY_Z, true)
	if ship.reference == null: # it is far off by now
		ship.reference = SpeedMatch.new()
		ship.reference.body = other
	other.queue_free()
	await steps(3)
	check(ship.reference == null, "a ship that is gone is let go")
	f.astronaut.stand()
	ship.queue_free()
	await steps(2)
	# A rock of the belt that is only a copy.
	var belt := f.belt
	var rock: Dictionary = {}
	for ring in belt._rings:
		for sector: Array in ring.sectors:
			for o: Dictionary in sector:
				if rock.is_empty() and ring.moon_of < 0 and o.ship == null and o.size > 3:
					rock = o
	var at := belt.home_of(rock).origin
	f.astronaut.global_position = at + Vector3(0, 700, 0)
	f.astronaut._local = f.astronaut.global_position
	f.astronaut.ship = null
	var found := SpeedMatch.aimed(f, at + Vector3(0, 700, 0), Vector3.DOWN)
	check(found != null and found.alive() and found.velocity().length() > 0.5, "an asteroid far off can be matched too: %s, %.1f m/s" % [found.title if found else "", found.velocity().length() if found else 0.0])


func suit() -> void:
	var a := f.astronaut
	a.global_position = Vector3(0, 60000, 0)
	a._local = a.global_position
	a.ship = null
	a.velocity = Vector3.ZERO
	a.dampers = true
	Input.action_press("forward")
	await steps(60)
	Input.action_release("forward")
	var fast := a.velocity.length()
	var n := 0
	while a.velocity.length() > 0.1 and n < 600:
		await physics_frame
		n += 1
	check(n < 35 and n > 5, "the suit takes 60 steps to reach %.1f m/s and %d to stop" % [fast, n])
