extends SceneTree
## Copying, cutting and pasting whole ships in creative mode, without a screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/clip_tests.gd
## With a screen, `-- <folder>` also takes a picture of the hologram.

var failures := 0
var errors := Errors.new()
var main: Node
var notes: Array[String] = []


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


func key(code: Key, ctrl := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.ctrl_pressed = ctrl
		e.pressed = down
		root.push_input(e)
	await process_frame


func click(button: MouseButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.factor = 1.0
		main.flight._unhandled_input(e)
	await process_frame


func ready_clip() -> void:
	for i in 900:
		await steps(1)
		if main.survival.clip._drawn:
			break
	await steps(60)


func look_at(ship: Ship) -> void:
	var a: Astronaut = main.flight.astronaut
	a.enter_world(a.global_position, ship.to_global(ship.of_type("core")[0].center()))
	a.velocity = ship.linear_velocity


## In open space, that far above the station.
func high(up: float) -> void:
	var yard: Transform3D = main.survival.station.global_transform
	var at := yard.origin + yard.basis.y * up
	main.flight.astronaut.enter_world(at, at + yard.basis.z * 100.0, yard.basis.y)


func shot(name: String) -> void:
	if OS.get_cmdline_user_args().is_empty():
		return
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_jpg(OS.get_cmdline_user_args()[0].path_join(name + ".jpg"), 0.9)


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-clip-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	Options.file = folder.path_join("options.cfg")
	Sound.settings = folder.path_join("sound.cfg")
	root.add_child(main)
	main.flight.encounters.on = false
	main.flight.message.connect(func(t: String) -> void: notes.append(t))
	main.survival.message.connect(func(t: String) -> void: notes.append(t))
	await steps(5)
	main.start_menu.buttons[true].pressed.emit()
	await steps(60)
	var s: Survival = main.survival
	var f: Flight = main.flight
	var clip := s.clip
	var a := f.astronaut
	check(s.running and s.creative and f.active, "creative begins")
	high(1500.0)
	await steps(5)
	await key(KEY_V, true)
	check(clip.ship == null and "Nothing to paste" in notes[-1], "nothing to paste yet")
	s.spawner.add("Mole", Starters.blueprint(2))
	for i in 900:
		await steps(1)
		if not s.spawner.busy():
			break
	var mole: Ship = f.player
	var crate: Part = mole.parts.filter(func(p: Part) -> bool: return p.store != null)[0]
	crate.store.add("ore_iron", 70)
	mole.of_type("tank")[0].fuel = 11.0
	mole.refresh()
	var count := mole.parts.size()
	look_at(mole)
	await steps(3)

	print("Copy and paste")
	var jet := a.jetpack
	var third := a.third_person
	await key(KEY_C, true)
	check(clip.saved.get("name") == "Mole", "Ctrl + C copies the ship you look at (%s)" % notes[-1])
	await key(KEY_V, true)
	await ready_clip()
	check(clip._drawn and clip.blocked and is_equal_approx(clip._far, clip.ship.radius() + ShipClip.SPARE), "Ctrl + V shows it, red where the first one is")
	await shot("paste-blocked")
	var before := f.ships().size()
	await click(MOUSE_BUTTON_LEFT)
	check(clip.ship != null and f.ships().size() == before, "a click does not put it there")
	a.enter_world(a.global_position, a.global_position - (mole.world_center() - a.global_position))
	await steps(60)
	check(not clip.blocked, "blue on the other side")
	var far := clip._far
	await click(MOUSE_BUTTON_WHEEL_UP)
	check(clip._far > far, "the wheel moves it away")
	var turned := clip.spot().basis
	await key(KEY_R)
	check(absf(clip.spot().basis.x.dot(turned.x)) < 0.01, "R turns it")
	await steps(30)
	await shot("paste-fits")
	var there := clip.spot()
	await click(MOUSE_BUTTON_LEFT)
	var copied: Ship = f.player
	check(clip.ship == null and copied != mole and f.ships().size() == before + 1 and copied.global_position.distance_to(there.origin) < 0.5, "a click puts it down there")
	await steps(90)
	check(copied.parts.size() == count and copied in s.my_ships(), "whole (%d of %d parts) and yours" % [copied.parts.size(), count])
	check(copied.cargo()[0] == mole.cargo()[0] and copied.cargo()[0] > 0.0 and absf(copied.of_type("tank")[0].fuel - 11.0) < 0.2, "with its cargo and its fuel")
	check(copied.welds.size() == mole.welds.size() and copied.lines.size() == mole.lines.size() and copied.plan != null, "its welds, cables and blueprint")
	await shot("pasted")

	print("Cancel")
	await key(KEY_V, true)
	await click(MOUSE_BUTTON_RIGHT)
	check(clip.ship == null, "right click cancels")
	await key(KEY_V, true)
	await key(KEY_ESCAPE)
	check(clip.ship == null and not main.pause_menu.visible, "so does Esc, without the menu")
	check(a.jetpack == jet and a.third_person == third, "the jetpack and the camera are left alone")

	print("From the seat")
	var seat: Part = copied.of_type("seat")[0]
	a.sit(copied, seat)
	await steps(5)
	check(clip.aimed() == copied, "from the seat it copies the ship you fly")
	await key(KEY_X, true)
	check(is_instance_valid(copied) and not copied.is_queued_for_deletion() and "Get up" in notes[-1], "which can't be cut")
	await key(KEY_V, true)
	await ready_clip()
	check(clip.has_mouse() and not copied.trigger, "the guns wait while something is being pasted")
	check(clip._far > copied.radius() + clip.ship.radius(), "it keeps clear of your ship")
	await click(MOUSE_BUTTON_RIGHT)
	a.interact()
	await steps(5)

	print("Cut")
	a.enter_world(mole.world_center() + (mole.world_center() - copied.world_center()).normalized() * 20.0, mole.world_center())
	look_at(mole)
	await steps(3)
	a.ship = mole # as if standing on it
	await key(KEY_X, true)
	await steps(5)
	check(not is_instance_valid(mole) and clip.saved.name == "Mole", "Ctrl + X takes the ship away (%s)" % notes[-1])
	check(a.global_position.is_finite() and (a.ship == null or is_instance_valid(a.ship)), "and you stay where you are")
	f.call_drone()
	await steps(5)
	var drone: Ship = f.enemies[0]
	a.enter_world(drone.world_center() + drone.global_basis.y * 25.0, drone.to_global(drone.of_type("core")[0].center()))
	check(clip.aimed() == drone, "an enemy ship can be cut too")
	clip.cut()
	await steps(30)
	check(f.enemies.is_empty() and not is_instance_valid(drone), "and is gone")
	a.enter_world(s.station.to_global(Vector3(0, 60, 0)), s.station.world_center())
	await steps(3)
	check(clip.aimed() == null, "the station can't be taken")

	print("The largest ship")
	high(3000.0)
	s.spawner.add("Meridian", Starters.blueprint(3))
	for i in 3000:
		await steps(1)
		if not s.spawner.busy():
			break
	var big: Ship = f.player
	await steps(400)
	print("    %d parts, %d drones on board" % [big.parts.size(), f.carriers.riders(big).size()])
	look_at(big)
	await steps(3)
	before = f.ships().size()
	var riders: int = f.carriers.riders(big).size()
	await key(KEY_X, true)
	await steps(10)
	check(not is_instance_valid(big) and f.ships().size() == before - 1 - riders, "it is cut along with its drones")
	var clock := Time.get_ticks_msec()
	await key(KEY_V, true)
	await ready_clip()
	print("    ready after %d ms" % (Time.get_ticks_msec() - clock))
	clock = Time.get_ticks_msec()
	await click(MOUSE_BUTTON_LEFT)
	print("    put down in %d ms" % (Time.get_ticks_msec() - clock))
	check(clip.ship == null and f.player != null and f.player.get_meta("name") == "Meridian", "and comes back")
	var size: int = f.player.parts.size() if f.player else 0
	await steps(300)
	check(f.player != null and f.player.parts.size() == size, "whole")

	print("Survival")
	main._to_start()
	await steps(5)
	main.start_menu.buttons[false].pressed.emit()
	await steps(60)
	await key(KEY_V, true)
	check(s.running and not s.creative and clip.ship == null, "the keys do nothing in survival")
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)
