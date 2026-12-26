extends SceneTree
## The motor of the arm screen, dragging parts into the bar, the pick-up line, and the bars for
## propellant and cargo. Run with: godot --headless --fixed-fps 60 --path . -s tests/screen_tests.gd

const Hinges := preload("res://tests/play_hinges.gd")

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await process_frame


func mouse(at: Vector2, button := 0, down := false) -> void:
	var e: InputEventMouse = InputEventMouseButton.new() if button else InputEventMouseMotion.new()
	if button:
		e.button_index = button
		e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if (down or not button) else 0
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	if e is InputEventMouseMotion:
		e.relative = Vector2(20, 20)
	Input.parse_input_event(e)
	await frames(2)


## How many players of a sound are running, however they were started.
func playing(under: Node, sound: String) -> int:
	return under.find_children("*", "AudioStreamPlayer", true, false).filter(func(p: AudioStreamPlayer) -> bool:
		return p.playing and p.stream.resource_path.contains(sound)).size()


func _initialize() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = "user://test_suit.json"
	root.add_child(main)
	await frames(3)
	var b: Builder = main.builder
	var f: Flight = main.flight
	# The motor.
	b.replace_all(Hinges.design())
	await frames(2)
	var most := 0
	for i in 6:
		main._open_arm(b.ship.hinges.all[0].a, b.ship)
		await frames(20)
		most = maxi(most, playing(f.sound, "servo"))
		main.arm.close()
		await frames(10)
		most = maxi(most, playing(f.sound, "servo"))
	check(most == 1, "the arm has one motor, however often it opens (%d)" % most)
	main._open_arm(b.ship.hinges.all[0].a, b.ship)
	await frames(80)
	check(main.arm.ready_to_use() and playing(f.sound, "servo") == 0, "it is quiet while the screen is up")
	main.arm.close()
	await frames(60)
	check(playing(f.sound, "servo") == 0, "and after it went away")
	check(Sound._once("servo").loop_mode == AudioStreamWAV.LOOP_DISABLED and Sound.stream("servo").loop_mode == AudioStreamWAV.LOOP_FORWARD, "a loop played once does end")
	# Dragging a part across the numbers of the bars.
	var bar: PartBar = main.hud._part_bar
	bar.file = "user://test_bars.json"
	bar.show_bar(0)
	bar.asked_menu.emit()
	await frames(3)
	var tile: Control = main.hud._parts_menu._pictures.core.get_parent()
	var tab := bar._tabs[2].get_global_rect().get_center()
	var slot := bar._bar.slot(8).get_global_rect().get_center()
	await mouse(tile.get_global_rect().get_center())
	await mouse(tile.get_global_rect().get_center(), MOUSE_BUTTON_LEFT, true)
	await mouse(tile.get_global_rect().get_center() + Vector2(20, 20))
	await mouse(tab)
	await mouse(tab + Vector2(3, 0))
	check(root.gui_is_dragging() and bar.current == 0, "a drag across a number does not change the bar")
	await mouse(slot)
	await mouse(slot, MOUSE_BUTTON_LEFT, false)
	check(bar.current == 0 and bar.bars[0][8] == "core", "and the part lands where it is let go")
	await mouse(tab)
	await mouse(tab, MOUSE_BUTTON_LEFT, true)
	await mouse(tab, MOUSE_BUTTON_LEFT, false)
	check(bar.current == 2, "a click on a number does")
	main.hud._parts_menu.close()
	DirAccess.remove_absolute(bar.file)
	# What is on board.
	b.replace_all(Starters.blueprint(2))
	await frames(2)
	main.toggle_mode()
	await frames(5)
	var s := f.player
	var a := f.astronaut
	a.sit(s, s.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	await frames(5)
	var full := s.propellant()
	check(full[0] == full[1] and full[1] > 0.0 and main.hud._propellant._amount.text.ends_with("L"), "propellant: %s" % main.hud._propellant._amount.text)
	for p in s.parts:
		p.fuel *= 0.04
	var crate: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "crate")[0]
	crate.store.add("ore_iron", 340)
	await frames(3)
	check(main.hud._propellant._warn and absf(main.hud._propellant._full - 0.04) < 0.01, "the bar goes down and warns: %s" % main.hud._propellant._amount.text)
	check(s.cargo()[2] == 340 and main.hud._cargo._amount.text.begins_with("340 / "), "cargo: %s" % main.hud._cargo._amount.text)
	crate.store.add("part_core", 5)
	await frames(3)
	check(main.hud._cargo._amount.text.ends_with("% full"), "with other things in it: %s" % main.hud._cargo._amount.text)
	# Ore comes by itself, so nothing asks for a key.
	a.stand()
	a.enter_world(Vector3(0, 400, 0), Vector3(0, 400, -10), Vector3.UP)
	await frames(3)
	check(not main.hud._cargo.visible, "away from the ship its bars are gone")
	var ahead := a.eye() - a.head_basis().z * 1.8
	f.loot.drop("ore_iron", 5, ahead, a.velocity)
	check(f.loot.aimed(a.eye(), -a.head_basis().z).is_empty() and main.hud._under_crosshair(f) == "", "no line about ore that comes by itself")
	f.loot.clear()
	f.loot.drop("ore_iron", 5, ahead, a.velocity, true)
	check(main.hud._under_crosshair(f).begins_with("F  pick up"), "but there is one for ore that was dropped")
	f.loot.clear()
	while f.bag.add("ore_ice", 50) == 0:
		pass
	f.loot.drop("ore_iron", 5, ahead, a.velocity)
	await frames(5)
	check(main.hud._under_crosshair(f) == "The suit is full", "a full suit says so")
	DirAccess.remove_absolute(main.suit_file)
	print("%d failures" % failures)
	quit(1 if failures else 0)
