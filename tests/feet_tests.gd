extends SceneTree
## Magnetic landing feet, on everything that they should hold on to.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/feet_tests.gd

const Clip := preload("res://tests/clip_tests.gd")
const SOLE := -2.0 # height of the soles of the Talon
var failures := 0
var errors := Clip.Errors.new()
var main: Node
var f: Flight
var ship: Ship
var notes: Array[String] = []


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func key(code: Key, shift := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.shift_pressed = shift
		e.pressed = down
		f._unhandled_input(e)
	await steps(1)


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	seed(5)
	var folder := OS.get_cache_dir().path_join("voidwright-feet-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	Options.file = folder.path_join("options.cfg")
	Sound.settings = folder.path_join("sound.cfg")
	root.add_child(main)
	f = main.flight
	f.encounters.on = false
	f.message.connect(func(t: String) -> void: notes.append(t))
	await steps(5)
	main.start_menu.buttons[true].pressed.emit()
	await steps(60)
	Options.mouse_aim = false
	ship = Ship.new()
	ship.load_blueprint(Starters.blueprint(1))
	check(Feet.of(ship).size() == 4, "the Talon has four magnetic feet")
	var home: Ship = main.survival.station
	f.take_in(ship, over(home.global_transform * Station.PAD, home.global_basis.y, 6.0))
	await steps(5)
	f.astronaut.sit(ship, ship.of_type("seat")[0])
	await steps(5)
	var stress := f.show_stress
	await key(KEY_L, true)
	check(f.show_stress != stress and not ship.feet_on, "Shift + L shows the stress colours")
	await key(KEY_L, true)

	await land("the landing pad", home, home.global_transform * Station.PAD, home.global_basis.y, 0.1)
	await saved()
	var rocks := f.ships().filter(func(s: Ship) -> bool: return s is BigRock)
	await rock("Ceres", rocks.filter(func(s: BigRock) -> bool: return s.deep != null)[0])
	await rock("a big asteroid that goes round", rocks.filter(func(s: BigRock) -> bool: return s.deep == null)[0])
	await moving()
	await too_fast()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## A place for the ship with its soles that far above a point, leaning a little.
func over(at: Vector3, up: Vector3, gap: float, lean := 0.0) -> Transform3D:
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.7 else Vector3.BACK).normalized()
	var b := Basis(side, up, side.cross(up)).orthonormalized()
	return Transform3D(b * Basis(Vector3.RIGHT, lean), at + up * (gap - SOLE))


func put(on: Ship, at: Transform3D) -> void:
	ship.freeze = true
	ship.global_transform = at
	ship.freeze = false
	ship.linear_velocity = Astronaut._velocity_at(on, at.origin)
	ship.angular_velocity = on.angular_velocity


## Comes close, switches the feet on, pushes, and lets go.
func land(what: String, on: Ship, at: Vector3, up: Vector3, lean := 0.0, gap := 1.0) -> void:
	print(what)
	var there := on.global_transform.affine_inverse()
	put(on, there.affine_inverse() * (there * over(at, up, gap, lean)))
	var had := ship.parts.size()
	await steps(2)
	await key(KEY_L)
	var took := 0
	while not ship.held and took < 600:
		took += 1
		await steps(1)
	check(ship.held, "they pull the ship in and hold (%.1f s)" % (took / 60.0))
	if not ship.held:
		print(notes.slice(-3))
		f.feet.forget(ship)
		return
	await steps(30)
	var place := on.global_transform.affine_inverse() * ship.global_transform
	Input.action_press("forward")
	Input.action_press("up")
	await steps(180)
	Input.action_release("forward")
	Input.action_release("up")
	var now := on.global_transform.affine_inverse() * ship.global_transform
	var off := now.origin.distance_to(place.origin)
	var turned := rad_to_deg(Quaternion(now.basis.orthonormalized()).angle_to(Quaternion(place.basis.orthonormalized())))
	check(ship.held and off < 0.03 and turned < 0.3, "and it stays there with the pilot pushing (%.3f m, %.2f°)" % [off, turned])
	check(ship.parts.size() == had, "nothing breaks (%d of %d parts)" % [ship.parts.size(), had])


func leave(on: Ship) -> void:
	var before := on.to_local(ship.world_center())
	await key(KEY_L)
	check(not ship.held and not ship.feet_on, "L lets go")
	Input.action_press("up")
	await steps(120)
	Input.action_release("up")
	check(on.to_local(ship.world_center()).distance_to(before) > 0.5, "and it flies again (%.1f m away)" % on.to_local(ship.world_center()).distance_to(before))


func saved() -> void:
	var some: Array[Ship] = [ship]
	var data: Array = JSON.parse_string(JSON.stringify(f.feet.to_data(some)))
	f.feet.forget(ship)
	check(not ship.held, "switched off")
	f.feet.from_data(data, some)
	await steps(120)
	check(ship.held, "a saved ship takes hold again")
	await leave(main.survival.station)


func rock(what: String, big: BigRock) -> void:
	var way := Vector3(0.35, 0.9, 0.2).normalized()
	var out := (big.global_basis * way).normalized()
	f.astronaut.stand()
	var high: Vector3 = big.to_global(way * (big.height(way) + 12.0))
	put(big, over(high, out, 0.0))
	f.astronaut.sit(ship, ship.of_type("seat")[0])
	await steps(20)
	var from: Vector3 = big.to_global(way * (big.height(way) + 5.0))
	var query := PhysicsRayQueryParameters3D.create(from, from - out * 20.0, 1, [ship.get_rid()])
	var hit := ship.get_world_3d().direct_space_state.intersect_ray(query)
	check(not hit.is_empty(), what + " has ground there")
	if hit.is_empty():
		return
	await land(what, big, hit.position, hit.normal, 0.1, 1.1)
	if ship.held:
		await leave(big)


## A large plate that drifts and turns.
func moving() -> void:
	var deck := Ship.new()
	for x in 5:
		deck.add_part(Part.create("beam", Transform3D(Basis(), Vector3(x * 4.0 - 8.0, 0, 0)), Vector3(0.2, 0.2, 8.0)), false)
	for x in 6:
		for z in 4:
			deck.add_part(Part.create("armor", Transform3D(Basis(), Vector3(x * 4.0 - 10.0, 0.2, z * 4.0 - 6.0)), Vector3(4, 0.2, 4)), false)
	deck.weld_all()
	deck.refresh()
	var at := ship.global_transform.translated(ship.global_basis.y * 60.0)
	f.take_in(deck, at)
	await steps(3)
	deck.linear_velocity = ship.linear_velocity + Vector3(4, 0, 2)
	deck.angular_velocity = deck.global_basis.y * 0.1
	ship.dampers = false # as when the pilot has matched its speed
	await land("a deck that drifts and turns", deck, deck.to_global(Vector3(0, 0.3, 0)), deck.global_basis.y)
	if ship.held:
		deck.linear_velocity += deck.global_basis.x * 2.0
		await steps(60)
		check(ship.held and (Astronaut._velocity_at(deck, ship.world_center()) - ship.linear_velocity).length() < 0.1, "a knock moves them both")
		f.take_out(deck)
		await steps(30)
		check(not ship.held and ship.feet_on, "without it the feet wait for something else")
		await key(KEY_L)


func too_fast() -> void:
	print("too fast")
	var home: Ship = main.survival.station
	var up := home.global_basis.y
	put(home, over(home.global_transform * Station.PAD, up, 1.2))
	ship.linear_velocity += home.global_basis.x * 5.0
	ship.dampers = false
	await key(KEY_L)
	await steps(20)
	check(not ship.held, "at 5 m/s they do not take hold")
