extends SceneTree
## The start screen, creative mode and its F10 menu, without a screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/creative_tests.gd

var failures := 0
var errors := Errors.new()
var main: Node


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


func press(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e)
	await process_frame


## Clicks a card and waits for its ship. Returns it.
func spawn(key: String) -> Ship:
	var s: Survival = main.survival
	main.flight.player = null
	await press(KEY_F10)
	s.spawn.cards[key].pressed.emit()
	for i in 900:
		await physics_frame
		if not s.spawner.busy():
			break
	return main.flight.player


## The wheel over the F10 menu, past both ends of the list.
func scrolling() -> void:
	var f: Flight = main.flight
	await steps(3)
	var list: ScrollContainer = main.survival.spawn._all.get_parent()
	var slot := f.slot
	var ends := []
	var slots := []
	for way: MouseButton in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		for i in 61:
			for down: bool in [true, false]:
				var e := InputEventMouseButton.new()
				e.button_index = way
				e.pressed = down
				e.factor = 1.0
				e.position = list.get_global_rect().get_center()
				e.global_position = e.position
				root.push_input(e, true)
		await process_frame
		ends.append(list.scroll_vertical)
		slots.append(f.slot)
	check(ends[0] > 0 and ends[1] == 0, "the wheel scrolls the list to both ends (%s)" % str(ends))
	check(slots == [slot, slot] and main.survival.spawn.visible, "and never reaches the bar of tools")


func pausing() -> void:
	print("Esc menu")
	var f: Flight = main.flight
	var menu: PauseMenu = main.pause_menu
	var ship: Ship = f.player
	ship.linear_velocity = Vector3(0, 6, 0)
	await steps(5)
	await press(KEY_ESCAPE)
	check(menu.visible and paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc opens it")
	var at := ship.global_position
	var speed := ship.linear_velocity
	await steps(60)
	check(ship.global_position == at and speed.length() > 1.0, "the world stands still")
	await press(KEY_F10)
	check(not main.survival.spawn.visible, "other keys do nothing")
	menu.buttons.options.pressed.emit()
	menu.mouse.value = 2.0
	menu.volume.value = 0.4
	menu.full_screen.button_pressed = true
	check(Options.mouse == 2.0 and main.flight.sound.volume == 0.4 and Options.full_screen, "the options work")
	menu.buttons.sounds.pressed.emit()
	await press(KEY_ESCAPE)
	check(not main.sound_menu.visible and menu.visible and paused, "Esc closes the sound volumes first")
	await press(KEY_ESCAPE)
	check(menu.visible and menu.buttons.resume.is_visible_in_tree(), "then the options")
	Options.mouse = 1.0
	Options.full_screen = false
	Options.load_all()
	check(Options.mouse == 2.0 and Options.full_screen, "which are kept for the next time")
	await press(KEY_ESCAPE)
	await steps(30)
	check(not menu.visible and not paused and ship.global_position.distance_to(at) > 1.0 and f.active, "then the menu, and the world goes on (%.1f m)" % ship.global_position.distance_to(at))


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-creative-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	Options.file = folder.path_join("options.cfg")
	Sound.settings = folder.path_join("sound.cfg")
	var library := ShipLibrary.new(folder.path_join("ships"), "")
	var mine := library.save(Starters.blueprint(1))
	library.rename(mine, "My Talon")
	main.ship_menu.library = library
	main.survival.hangar.library = library
	main.survival.spawn.library = library
	root.add_child(main)
	main.flight.encounters.on = false
	await steps(5)
	var s: Survival = main.survival
	var f: Flight = main.flight
	print("Start screen")
	check(main.start_menu.visible and not main.hud.visible, "the game begins at the start screen")
	await press(KEY_TAB)
	check(main.builder.active and not f.active, "keys do nothing behind it")
	main.start_menu.buttons[true].pressed.emit()
	for i in 10:
		await process_frame
	check(s.running and s.creative and f.active and not main.start_menu.visible and main.hud.visible, "Creative begins")
	print("Creative")
	await steps(120)
	check(s.station != null and s.nearest(f.astronaut.global_position) == s.station, "you begin at your own station")
	check(f.ships().has(s.rock) and s.outposts.size() == 3, "Ceres and the stations of the belt are there")
	check(f.astronaut.ship == s.station and f.astronaut.grounded, "you stand on its landing pad")
	check(f.markers.all().any(func(m: Dictionary) -> bool: return m.name == "Station"), "and it is marked")
	check(s.short_of("reactor", 500.0, f.astronaut.global_position) == "", "building is free")
	print("F10")
	await press(KEY_F10)
	check(s.spawn.visible and s.spawn.cards.size() == 1 + 4 + 6, "F10 lists your ship, the four to start with and six enemy ships (%d)" % s.spawn.cards.size())
	await scrolling()
	await press(KEY_F10)
	check(not s.spawn.visible, "F10 closes it")
	var names := {mine: "My Talon", "Kestrel": "Kestrel", "Talon": "Talon", "Mole": "Mole"}
	for side: String in Factions.SIDES:
		for kind: String in Factions.KINDS:
			names["%s-%s" % [side, kind]] = Factions.NAMES[side + " " + kind]
	for key: String in names:
		var ship: Ship = await spawn(key)
		if not is_instance_valid(ship):
			check(false, "%s appears" % names[key])
			continue
		var parts := ship.parts.size()
		var gap := ship.world_center().distance_to(f.astronaut.global_position) - ship.radius()
		check(ship.get_meta("name") == names[key] and gap > 0.0 and gap < 160.0, "%s appears, %.0f m away" % [names[key], gap])
		await steps(90)
		check(is_instance_valid(ship) and ship.parts.size() == parts, "and stays whole (%d of %d parts)" % [ship.parts.size(), parts])
		check(ship in s.my_ships() and ship.parts.all(func(p: Part) -> bool: return p.pilot.is_empty()), "it is yours, and nobody sits in it")
		if key in ["blue-frigate", "red-fighter"]:
			var seat: Part = ship.parts.filter(func(p: Part) -> bool: return p.type == "seat" and ship.answers(p))[0]
			f.astronaut.sit(ship, seat)
			await steps(5)
			check(f.flown() == ship, "you can fly it")
			var next: Ship = await spawn("Mole")
			check(is_instance_valid(next) and next.world_center().distance_to(ship.world_center()) > ship.radius() + next.radius(), "a ship that is spawned from the seat keeps clear of it")
			next.queue_free()
			f.astronaut.interact()
			await steps(5)
		ship.queue_free()
		f.astronaut.enter_world(f.astronaut.global_position, f.astronaut.global_position - f.astronaut.head_basis().z, f.astronaut.head_basis().y)
		await steps(3)
	print("From the shipyard")
	await press(KEY_F10)
	s.spawn.cards[mine].get_node("edit").pressed.emit()
	await steps(3)
	check(main.builder.active and main.builder.saved_as == mine and not f.active and not s.spawn.visible, "Edit opens your ship in the shipyard, and only that")
	check(not s.spawner.busy(), "without spawning it")
	check(not s.spawn.cards["red-fighter"].has_node("edit"), "enemy ships can't be opened there")
	f.player = null
	main.toggle_mode()
	for i in 600:
		await physics_frame
		if not s.spawner.busy():
			break
	check(f.active and is_instance_valid(f.player) and f.player.get_meta("name") == "My Talon", "Tab spawns it")
	f.call_drone()
	await steps(2)
	check(not f.enemies[0] in s.my_ships(), "a hostile drone is not yours")
	await pausing()
	print("The station's hangar")
	var purse := s.money
	s.hangar.open()
	await steps(3)
	check(s.hangar.designs.size() >= 4, "the desk has your designs")
	s.close_screens()
	check(s.short_of("reactor", 500.0, s.station.world_center()) == "" and s.money == purse, "and nothing costs anything")
	print("Leaving")
	await press(KEY_TAB)
	check(main.pause_menu.visible and s.running, "Tab opens the menu too")
	main.pause_menu.buttons.leave.pressed.emit()
	check(s.running, "leaving creative asks first")
	main.pause_menu.buttons.leave.pressed.emit()
	await steps(3)
	check(not paused, "the game is not left standing still")
	check(not s.running and main.start_menu.visible and not s.has_game(), "it goes back to the start screen, and creative is not saved")
	main.start_menu.buttons[false].pressed.emit()
	for i in 10:
		await process_frame
	await steps(60)
	print("Survival")
	check(s.running and not s.creative and s.station != null and s.money == Market.START_MONEY, "Survival begins at the station with its own money")
	await press(KEY_F10)
	check(not s.spawn.visible, "F10 does nothing there")
	s.hangar.open()
	var enemy := Factions.NAMES.values()
	check(s.hangar.designs.size() == 4 and s.hangar.designs.all(func(d: Dictionary) -> bool: return not d.name in enemy), "the hangar has no enemy ships")
	await press(KEY_ESCAPE)
	check(not s.hangar.visible and not main.pause_menu.visible, "Esc closes the screen that is open, without the menu")
	main._edit(Starters.blueprint(1))
	await steps(3)
	main.builder.set_testing(true)
	await press(KEY_ESCAPE)
	check(not main.builder.testing and not main.pause_menu.visible, "in the shipyard it ends the structure test first")
	main.builder.set_selecting(true)
	main.builder.selector.select_all()
	await press(KEY_ESCAPE)
	check(main.builder.selector.picked.is_empty() and not main.pause_menu.visible, "and selects nothing")
	main.builder.set_selecting(false)
	await press(KEY_ESCAPE)
	check(main.pause_menu.visible, "then it opens the menu")
	main.pause_menu.buttons.leave.pressed.emit()
	await steps(3)
	check(s.design.get("ship", []).size() == Starters.blueprint(1).size(), "the design in the shipyard is kept")
	check(s.has_game() and main.start_menu.visible, "survival is saved, and you are back at the start screen")
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for sub: String in ["ships", ""]:
		for file in DirAccess.get_files_at(folder.path_join(sub)):
			DirAccess.remove_absolute(folder.path_join(sub).path_join(file))
	DirAccess.remove_absolute(folder.path_join("ships"))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)
