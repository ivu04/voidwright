extends SceneTree
## Tests for the tabs of the arm screen and for the markers, run with:
##   godot --headless --fixed-fps 60 --path . -s tests/marker_tests.gd

class Errors extends Logger:
	var count := 0
	func _log_error(_f: String, _file: String, _line: int, _code: String, _why: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1

var failures := 0
var errors := Errors.new()
var main: Node


func check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func key(code: Key, letter := 0) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.keycode = code
		e.unicode = letter if down else 0
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func unfolded(open := true) -> void:
	for i in 80:
		await process_frame
	check(main.arm.ready_to_use() == open, "the screen is %s" % ("up" if open else "away"))


func click(control: Control) -> void:
	var arm: ArmScreen = main.arm
	var at := control.get_global_rect().get_center()
	var place := root.get_final_transform() * arm.in_window(at - ArmScreen.PAGE_AT)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = place
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-markers-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false # nobody interferes
	await steps(5)
	await in_the_range()
	await at_the_station()
	await keys_and_tabs()
	saved_nonsense()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func in_the_range() -> void:
	print("Test range")
	var arm: ArmScreen = main.arm
	var f: Flight = main.flight
	main.builder.replace_all(Starters.blueprint(0))
	await steps(2)
	var seat_there: Part = main.builder.ship.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0]
	main._open_arm(seat_there, main.builder.ship)
	check(arm._bar.tabs.player.disabled and arm._bar.tabs.gps.disabled and not arm._bar.tabs.ship.disabled, "in the shipyard there is only the ship")
	arm.put_away()
	main.toggle_mode()
	await steps(3)
	f.astronaut.enter_world(Vector3(0, 60, 0), Vector3(0, 100, 0))
	await steps(3)
	await key(KEY_G)
	check(arm.opened and arm.tab == "player" and arm.page is SuitPages.PlayerPage and arm._frame == null, "G opens the screen about you, without a ship")
	check(arm._bar.tabs.components.disabled and arm._bar.tabs.ship.disabled, "and nothing about ships")
	await unfolded()
	var seen := root.get_visible_rect().size
	var top := arm.in_window(-ArmScreen.PAGE_AT) / seen
	var end := arm.in_window(ArmScreen.PAGE) / seen
	check(end.x - top.x > 0.75 and top.x > 0.0 and end.x < 1.0 and top.y > 0.1 and end.y > 0.93 and end.y <= 1.0, "the glass fills the lower part of the window: %s to %s" % [top, end])
	check(arm.page.where() == "Floating", "you float")
	check(arm.page._slots[0][0].texture == Items.pictures.get("laser") and arm.page._full.text.begins_with("%d of 26" % Items.TOOLS.size()), "what you carry: %s" % arm.page._full.text)
	var boots := f.astronaut.boots
	await click(arm.page._boots)
	check(f.astronaut.boots != boots, "the boots are switched there")
	f.astronaut.boots = boots
	await click(arm._bar.tabs.gps)
	check(arm.tab == "gps" and arm.page is SuitPages.GpsPage and arm.page._rows.size() == 1 and arm.page.chosen == "Your ship", "the GPS page knows your ship")
	check(not arm.page._delete.visible and not arm.page._name.editable, "which can't be renamed or deleted")
	var page: SuitPages.GpsPage = arm.page
	page._new(false)
	await steps(2)
	var m: Dictionary = f.markers.own[0]
	check(page._rows.size() == 2 and is_same(page.chosen, m) and (f.markers.home() * m.at).distance_to(f.astronaut.global_position) < 0.5, "a new marker is where you are")
	check(page._name.has_focus(), "and waits for a name")
	await key(KEY_G, "G".unicode_at(0))
	await key(KEY_I, "k".unicode_at(0))
	check(arm.opened and m.name == "Gk", "typing G does not close it: %s" % m.name)
	await click(page._rows[1][1])
	check(not page._name.has_focus(), "a click elsewhere ends typing")
	page._at[0].text = "1200"
	page._at[0].text_changed.emit("1200")
	page._at[1].text_changed.emit("abc")
	check(is_equal_approx(m.at.x, 1200.0) and is_finite(m.at.y), "coordinates can be typed in")
	await click(page._colors[3])
	check(m.color == Markers.COLORS[3], "it gets a colour")
	page._search.text = "gk"
	page.show_values()
	check(page._rows.size() == 1, "the search finds it")
	page._search.text = ""
	page.show_values()
	await steps(2) # the list is laid out again
	await click(page._rows[0][3])
	check(f.markers.switched.get("Your ship") == false and not f.markers.all()[0].shown, "your ship can be hidden")
	await click(page._rows[0][3])
	await key(KEY_G)
	await unfolded(false)
	check(f.markers.visible, "the markers are drawn again")
	# They stay where they are when the world is moved back.
	var ship_far := f.markers.all()[0].at.distance_to(f.markers.all()[1].at) as float
	f.astronaut.enter_world(Vector3(0, 1700, 0), Vector3(0, 1800, 0))
	var before := f.astronaut.global_position.distance_to(f.markers.all()[1].at) as float
	await steps(3)
	check(f.astronaut.global_position.length() < 100.0 and absf(f.astronaut.global_position.distance_to(f.markers.all()[1].at) - before) < 2.0, "moving the world back moves the markers")
	check(absf(f.markers.all()[0].at.distance_to(f.markers.all()[1].at) - ship_far) < 2.0, "along with the ship")
	# On screen.
	var a := f.astronaut
	m.at = f.markers.home().affine_inverse() * (a.eye() - a.head_basis().z * 500.0)
	await process_frame
	var middle := f.markers._sheet.size / 2.0
	check(f.markers.spot(f.markers.all()[1]).distance_to(middle) < 20.0, "a marker straight ahead is in the middle")
	m.at = f.markers.home().affine_inverse() * (a.eye() + a.head_basis().z * 500.0 + a.head_basis().x * 100.0)
	var spot := f.markers.spot(f.markers.all()[1])
	var free := Rect2(Markers.MARGIN, f.markers._sheet.size - Markers.MARGIN * 2.0).grow(1.0)
	check(spot.is_finite() and (free.has_point(spot) or free.size.x < 0.0), "one behind you is at the edge")
	m.shown = false
	check(not f.markers.spot(f.markers.all()[1]).is_finite(), "a hidden one is not drawn")
	var names := f.markers.all().map(func(p: Dictionary) -> String: return p.name)
	check(names == ["Your ship", "Gk"], "other people's ships are not in the list")
	# From the seat all four tabs work.
	var seat: Part = f.player.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0]
	a.sit(f.player, seat)
	await steps(3)
	check(not f.markers.spot(f.markers.all()[0]).is_finite(), "the ship you sit in has no marker on screen")
	await key(KEY_G)
	arm.show_tab("player")
	check(arm.page.where().begins_with("In the seat of"), "from the seat too")
	await unfolded()
	await click(arm._bar.tabs.components)
	check(arm.part == seat and arm._frame.visible, "the components start with the seat")
	arm._frame._search.text = "reac"
	arm._frame._search.text_changed.emit("reac")
	check(arm._frame._tabs.size() > 0 and arm._frame._tabs.keys().all(func(p: Part) -> bool: return p.type == "reactor"), "the search finds the reactors")
	arm._frame._tabs.values()[0].pressed.emit()
	await process_frame
	check(arm.part.type == "reactor", "and one opens")
	var reactor := arm.part
	await click(arm._bar.tabs.ship)
	check(arm.page is ShipPages.GeneralPage and arm._frame._list.get_child_count() > 3 and not arm._frame._search.visible, "ship info counts the components")
	await click(arm._bar.tabs.components)
	check(arm.part == reactor, "going back opens the last component")
	await click(arm._bar.tabs.gps)
	arm.page.chosen = m
	arm.page.show_values()
	await click(arm.page._delete)
	check(f.markers.own.is_empty() and arm.page._rows.size() == 1, "a marker can be deleted")
	arm.put_away()
	f.markers.add(Vector3.ZERO)
	main.toggle_mode()
	await steps(3)
	check(f.markers.own.is_empty(), "they are gone in the shipyard")


func at_the_station() -> void:
	print("Survival")
	var s: Survival = main.survival
	var f: Flight = main.flight
	main.start_survival()
	await steps(5)
	var names := f.markers.all().map(func(p: Dictionary) -> String: return p.name)
	check(names.slice(0, 4) == ["Station", "Halden Post", "Meridian Yard", "Farrow Station"], "the stations are known: %s" % ", ".join(names))
	await key(KEY_G)
	await unfolded()
	check(main.arm.page._money.get_child_count() == 6 and main.arm.page.where() == "Standing on the home station", "you, in survival: %s" % main.arm.page.where())
	main.arm.show_tab("gps")
	await steps(2)
	check(main.arm.page._rows.size() == names.size(), "all of them are listed")
	main.arm.put_away()
	var m: Dictionary = f.markers.add(f.astronaut.global_position)
	m.name = "Here"
	f.markers.switched["Halden Post"] = false
	var at: Vector3 = m.at
	main._leave_survival()
	await steps(3)
	check(f.markers.own.is_empty(), "leaving takes them away")
	main.start_survival()
	await steps(5)
	check(f.markers.own.size() == 1 and f.markers.own[0].name == "Here" and f.markers.own[0].at.distance_to(at) < 0.01 and f.markers.own[0].color == m.color, "and coming back brings yours back")
	check(not f.markers.all()[1].shown and f.markers.all()[0].shown, "with what was hidden")
	check(s.running, "still there")
	main._leave_survival()
	await steps(3)


## What G, I and the button with the keys do.
func keys_and_tabs() -> void:
	print("G, I and the keys")
	var arm: ArmScreen = main.arm
	var f: Flight = main.flight
	var hud: Hud = main.hud
	var list: PartsMenu = hud._parts_menu
	await steps(2)
	var shown := func() -> Array: return hud._helps().filter(func(h: Control) -> bool: return h.is_visible_in_tree())
	check(main.builder.active and hud._guide.visible and hud._keys.visible and shown.call().is_empty(), "the keys are folded away")
	hud._keys.pressed.emit()
	await steps(2)
	check(shown.call() == [hud._build_help], "a click shows them")
	await key(KEY_I)
	check(list.visible and not hud._guide.visible, "I opens the parts in the shipyard, over the keys")
	await key(KEY_G)
	check(not list.visible and arm.opened and arm.tab == "ship", "G goes from there to the arm screen")
	await unfolded()
	await key(KEY_G)
	await unfolded(false)
	check(main.builder.is_processing(), "and back to building")
	main.toggle_mode()
	await steps(3)
	f.astronaut.enter_world(Vector3(0, 60, 0), Vector3(0, 100, 0))
	await steps(3)
	check(shown.call() == [hud._walk_help], "the keys for walking")
	hud._keys.pressed.emit()
	await steps(2)
	check(shown.call().is_empty(), "and away again")
	await key(KEY_I)
	check(main.inventory.visible and not f.listing and hud._guide.visible, "I opens the inventory")
	main.inventory._tabs.get_child(1).pressed.emit()
	await steps(3)
	check(not main.inventory.visible and main.field.menu.visible, "its second tab has the parts")
	var tabs: Control = main.field.menu.find_children("*", "HBoxContainer", true, false)[0]
	tabs.get_child(0).pressed.emit()
	await steps(3)
	check(main.inventory.visible and not main.field.menu.visible, "and the first one goes back")
	main.inventory._tabs.get_child(1).pressed.emit()
	await steps(3)
	main.field.menu.chosen.emit("beam")
	main.field.menu.close()
	await steps(3)
	check(f.field.placing(), "a part from there can be placed")
	await key(KEY_G)
	check(arm.opened and arm.tab == "player", "G opens the arm screen even then")
	arm.put_away()
	await steps(3)
	await key(KEY_I)
	await key(KEY_G)
	check(arm.opened and not main.inventory.visible, "and from the inventory")
	arm.put_away()
	var seat: Part = f.player.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0]
	f.astronaut.sit(f.player, seat)
	await steps(3)
	await key(KEY_I)
	check(main.inventory.visible and main.inventory._tabs.get_child(1).disabled, "nobody builds from the seat")
	main.inventory.close()
	main.toggle_mode()
	await steps(3)


func saved_nonsense() -> void:
	var marks: Markers = main.flight.markers
	for bad: Variant in [null, 3, [], {"own": 5}, {"own": [4, {"name": "x"}, {"name": 1, "at": [0, 0, 0]}, {"name": "x", "at": [0, "1", 0]}], "switched": [1]}]:
		marks.from_data(bad)
		check(marks.own.is_empty(), "nonsense in the file is left out")
	marks.from_data({"own": [{"name": "ok", "at": [1, 2, 3], "color": "zzz"}]})
	check(marks.own.size() == 1 and marks.own[0].shown, "and what is fine is kept")
	marks.clear()
