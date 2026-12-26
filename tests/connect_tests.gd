extends SceneTree
## Branches on cables and pipes, the pipe port of the seat, and the tabs of the arm screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/connect_tests.gd

var failures := 0
var errors := Errors.new()
var main: Node
var none: Array[Vector3] = []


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
	_run.call_deferred()


func _run() -> void:
	branches()
	await by_hand()
	await in_the_yard()
	await tabs()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	quit(1 if failures else 0)


static func one(s: Ship, type: String, n := 0) -> Part:
	return s.parts.filter(func(p: Part) -> bool: return p.type == type)[n]


## A beam with a crate, a tank and a seat on it, and a pipe from the crate to the tank.
func bench() -> Ship:
	var s := Ship.new()
	s.wired = true
	s.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 8.0)))
	s.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0, 0.6, 3.0))))
	s.add_part(Part.create("tank", Transform3D(Basis(), Vector3(0, 0.52, -2.5))))
	s.add_part(Part.create("seat", Transform3D(Basis(), Vector3(0, 0.8, 0.5))))
	s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, -0.5, 0))))
	s.add_line(Lines.make("pipe", one(s, "crate"), 0, one(s, "tank"), 1, [Vector3(0.5, 0.5, 2.0), Vector3(0.5, 0.5, -1.0)] as Array[Vector3]))
	s.refresh()
	return s


func branches() -> void:
	print("Branches")
	var s := bench()
	var seat := one(s, "seat")
	check(s.crates_for(seat).is_empty(), "a seat without a pipe reaches no storage")
	check(Parts.takes("seat", 0, "cable") and Parts.takes("seat", 1, "pipe") and not Parts.takes("seat", 0, "pipe") and not Parts.takes("seat", 1, "cable"), "one port of the seat is for cables, the other for pipes")
	var host := s.lines[0]
	var end := Lines.branch(host, Vector3(3, 0.5, 0.5), Vector3(-3, 0.5, 0.5))
	check(end[3].distance_to(Vector3(0.5, 0.5, 0.5)) < 0.03, "a branch starts where the pipe is aimed at")
	s.add_line(Lines.between("pipe", end, [seat, 1], [Vector3(0.5, 0.2, 0.9)] as Array[Vector3]))
	s.refresh()
	check(s.lines[1].a == seat and s.lines[1].path[-1].is_equal_approx(end[3]), "it runs from the port to the pipe, whichever was first")
	check(s.crates_for(seat).size() == 1 and s.tanks_for(seat).size() == 1, "and connects the seat to all that is on it")
	check(Lines.between("pipe", end, end, none).is_empty(), "a line has to go somewhere")
	check(Lines.mesh(s.lines).get_surface_count() == 2, "it can be drawn")
	var data: Array = JSON.parse_string(JSON.stringify(s.to_blueprint()))
	var copy := Ship.new()
	copy.load_blueprint(data)
	check(copy.lines.size() == 2 and is_same(copy.lines[1].get("on"), copy.lines[0]) and copy.lines[1].path == s.lines[1].path and copy.crates_for(one(copy, "seat")).size() == 1, "a branch is saved with the ship")
	copy.free()
	var packed: Dictionary = JSON.parse_string(JSON.stringify(Survival.pack(s)))
	copy = Survival.unpack(packed)
	check(copy.lines.size() == 2 and copy.crates_for(one(copy, "seat")).size() == 1, "and in survival mode")
	copy.free()
	for bad: Variant in [7, -1, "x", null, 1]: # broken files do no harm
		var broken := data.duplicate(true)
		broken[-1]["on"] = bad
		copy = Ship.new()
		copy.load_blueprint(broken)
		check(copy.lines.size() == 1, "a branch on nothing is left out (%s)" % str(bad))
		copy.free()
	# A branch on the branch, and then the first pipe goes.
	s.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0, -0.6, 2.5))))
	s.add_line(Lines.between("pipe", [one(s, "crate", 1), 0], Lines.branch(s.lines[1], s.lines[1].path[1], s.lines[1].path[1] + Vector3.UP), none))
	s.refresh()
	check(s.crates_for(seat).size() == 2, "a branch can have a branch")
	# The seat holds on to the first pipe, the second crate to the seat's.
	var first := s.lines[0]
	s.cut_section(first, first.path[0])
	s.refresh()
	check(s.lines.size() == 3 and s.crates_for(seat) == [one(s, "crate", 1)] and s.tanks_for(seat).size() == 1, "only the section up to the branch is taken away")
	copy = Ship.new()
	copy.load_blueprint(s.to_blueprint())
	check(copy.lines.size() == 3 and copy.crates_for(one(copy, "seat")).size() == 1 and copy.tanks_for(one(copy, "seat")).size() == 1, "and that is saved")
	s.remove_line(s.lines[0])
	s.refresh()
	check(s.lines.size() == 2 and s.lines[0].k == Lines.LOOSE and s.crates_for(seat).size() == 1 and s.tanks_for(seat).is_empty(), "without the pipe its branch has a loose end")
	s.add_line(Lines.between("pipe", [one(s, "tank"), 0], Lines.loose_ends(s.lines[0])[0], none))
	s.refresh()
	check(s.tanks_for(seat).size() == 1 and Lines.mesh(s.lines).get_surface_count() == 2, "which something else can be connected to")
	s.free()
	copy.free()
	s = bench()
	s.add_line(Lines.between("pipe", [one(s, "seat"), 1], Lines.branch(s.lines[0], Vector3(3, 0.5, 0.5), Vector3(-3, 0.5, 0.5)), none))
	s.remove_part(one(s, "tank"))
	s.refresh()
	check(s.lines.size() == 2 and s.crates_for(one(s, "seat")).size() == 1, "a lost tank takes only its own section")
	s.remove_part(one(s, "crate"))
	s.refresh()
	check(s.lines.is_empty(), "what led only there goes as well (%d)" % s.lines.size())
	s.free()
	sections()
	for name: String in Starters.NAMES:
		var ship := Starters.make(Starters.NAMES.find(name))
		check(ship.crates_for(one(ship, "seat")).size() > 0 and ship.crates_for(one(ship, "access")) == ship.crates_for(one(ship, "seat")), "the seat of %s reaches its storage" % name)
		check(ship.tanks_for(one(ship, "access")).size() > 0, "and its access port the tanks")
		ship.free()


func sections() -> void:
	print("Sections")
	var s := bench()
	var seat := one(s, "seat")
	s.add_line(Lines.between("pipe", [seat, 1], Lines.branch(s.lines[0], Vector3(3, 0.5, 0.5), Vector3(-3, 0.5, 0.5)), none))
	s.refresh()
	# A shot between the branch and the tank.
	root.add_child(s)
	s.snip(Vector3(2, 0.5, -0.5), Vector3.LEFT, 3.0, 0.01)
	root.remove_child(s)
	check(s.lines.size() == 3 and s.crates_for(seat).size() == 1 and s.tanks_for(seat).is_empty(), "a shot cuts off only what is behind it")
	var loose := []
	for l in s.lines:
		loose.append_array(Lines.loose_ends(l))
	check(loose.size() == 2 and loose[0][3].distance_to(loose[1][3]) < 0.15, "and leaves two loose ends")
	var copy := Ship.new()
	copy.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	check(copy.lines.size() == 3 and copy.crates_for(one(copy, "seat")).size() == 1 and copy.tanks_for(one(copy, "seat")).is_empty(), "loose ends are saved")
	copy.free()
	s.add_line(Lines.between("pipe", loose[0], loose[1], none))
	s.refresh()
	check(s.lines.size() == 4 and s.tanks_for(seat).size() == 1, "one short piece mends it")
	# Two lines of their own, and one without a port between them.
	s.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0, -2, 3.0))))
	s.add_line(Lines.between("pipe", [one(s, "crate", 1), 0], Lines.loose_at(Vector3(0, -2, 0)), none))
	s.refresh()
	check(s.crates_for(seat).size() == 1, "a pipe to nowhere connects nothing")
	s.add_line(Lines.between("pipe", Lines.branch(s.lines[-1], Vector3(0, -2, 1), Vector3(0, -2, 1.01)), Lines.branch(s.lines[0], Vector3(0.5, 0.5, 1.5), Vector3(0.5, 0.51, 1.5)), none))
	s.refresh()
	check(s.crates_for(seat).size() == 2 and s.lines[-1].i == Lines.JOINED and s.lines[-1].k == Lines.JOINED, "a pipe can join two others")
	copy = Ship.new()
	copy.load_blueprint(s.to_blueprint())
	check(copy.lines.size() == s.lines.size() and copy.crates_for(one(copy, "seat")).size() == 2, "that is saved too")
	copy.free()
	# What a gun with its hard point leaves behind when it comes off.
	var nets := s.lines.size()
	s.remove_part(one(s, "crate", 1))
	s.refresh()
	check(s.crates_for(seat).size() == 1 and s.lines.size() <= nets, "a part that comes off leaves the rest connected")
	# At random: whatever goes, the lines stay in order and nothing holds on to what is gone.
	var ok := true
	for turn in 9:
		seed(turn)
		var r := Starters.make(turn % Starters.NAMES.size())
		for n in 25:
			if r.lines.is_empty():
				break
			var l: Dictionary = r.lines.pick_random()
			var at: Vector3 = Lines.stretch(l, 0.0, randf() * Lines.length(l) + 0.01)[-1]
			match randi() % 4:
				0: r.cut_section(l, at)
				1: r._cut_around(l, at, randf() * 0.5)
				2: r.add_line(Lines.between(l.kind, Lines.branch(l, at, at + Vector3.UP * 0.01), Lines.loose_at(at + Vector3(randf(), 1, randf())), none))
				3:
					var o: Dictionary = r.lines.pick_random()
					if o.kind == l.kind and not is_same(o, l):
						r.add_line(Lines.between(l.kind, Lines.branch(l, at, at + Vector3.UP * 0.01), Lines.branch(o, at, at + Vector3.UP * 0.01), none))
			if randi() % 12 == 0:
				r.remove_part(r.parts.pick_random())
			r.refresh()
			for i in r.lines.size():
				var x := r.lines[i]
				for key: String in ["from", "on"]:
					if x.has(key):
						var host := r._line_index(x[key])
						ok = ok and host >= 0 and host < i and Lines.gap(x[key], x.path[0 if key == "from" else -1]) < Lines.SAME
				ok = ok and x.path.size() > 1 and (x.i < 0 or r.parts.has(x.a)) and (x.k < 0 or r.parts.has(x.b))
				ok = ok and x.has("from") == (x.i == Lines.JOINED) and x.has("on") == (x.k == Lines.JOINED)
		copy = Ship.new()
		copy.load_blueprint(r.to_blueprint())
		ok = ok and copy.lines.size() == r.lines.size()
		copy.free()
		r.free()
	check(ok, "whatever is cut, every end is on something that is there")
	s.free()


func by_hand() -> void:
	print("By hand")
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = OS.get_cache_dir().path_join("voidwright-connect-%d.json" % OS.get_process_id())
	root.add_child(main)
	Options.mouse_aim = false # these move the stick
	await steps(3)
	var plan := bench()
	main.builder.replace_all(plan.to_blueprint())
	plan.free()
	main.toggle_mode()
	await steps(3)
	var f: Flight = main.flight
	var s := f.player
	f.choose(5)
	await steps(1)
	var tool := f.astronaut.tools.lines
	check(f.astronaut.tools.current == Tools.PIPE, "the pipe tool is in hand")
	var seat := one(s, "seat")
	var port: Vector3 = s.to_global(Lines.port(seat, 1)[0])
	var look := s.global_basis * Vector3.FORWARD
	for held: bool in [false, true]:
		tool.step(f, port - look * 0.5, look, held)
	check(not tool.start.is_empty() and tool.start[0] == seat and tool.start[1] == 1, "a click starts at the seat's pipe port")
	var from := s.to_global(Vector3(2.0, 0.5, 1.5))
	look = s.global_basis * Vector3.LEFT
	tool.step(f, from, look, false)
	check(tool.hint() == "Click   Connect to this pipe", "aimed at a pipe, it offers to connect (%s)" % tool.hint())
	tool.step(f, from, look, true)
	check(s.lines.size() == 2 and s.crates_for(seat).size() == 1, "a click on the pipe connects")
	tool.step(f, from, look, false)
	check(tool.start.is_empty() and tool.hint().begins_with("Click   Branch off here"), "a pipe can also be the start")
	# The other way round, from the pipe to the port.
	s.remove_line(s.lines[1])
	s.refresh()
	for held: bool in [false, true]:
		tool.step(f, from, look, held)
	check(not tool.start.is_empty() and tool.start[1] == -1, "a click on a pipe starts there")
	look = s.global_basis * Vector3.FORWARD
	for held: bool in [false, true]:
		tool.step(f, port - look * 0.5, look, held)
	check(s.lines.size() == 2 and s.crates_for(seat).size() == 1, "and ends at the port")
	f.choose(4)
	await steps(1)
	look = s.global_basis * Vector3.LEFT
	for held: bool in [false, true]:
		tool.step(f, from, look, held)
	check(tool.start.is_empty(), "a cable does not start on a pipe")
	print("What there is to connect to")
	var free := Connections.free_places(s, "cable")
	check(free.filter(func(p: Array) -> bool: return p[1] == Connections.ORANGE).map(func(p: Array) -> Part: return p[2]) == [seat], "the seat without a cable stands out")
	check(free.size() == 5 and Connections.free_places(s, "pipe").size() == 8, "and the free ports show (%d, %d)" % [free.size(), Connections.free_places(s, "pipe").size()])
	check("Seat" in tool.marks.legend(), "in words too (%s)" % tool.marks.legend())
	# From the seat to somewhere in the open, with two clicks at the same place.
	port = s.to_global(Lines.port(seat, 0)[0])
	look = s.global_basis * Vector3.FORWARD
	for held: bool in [false, true]:
		tool.step(f, port - look * 0.5, look, held)
	look = s.global_basis * Vector3.DOWN
	for n in 2:
		for held: bool in [false, true]:
			tool.step(f, s.to_global(Vector3(0, 1.0, -1.0)), look, held)
	check(s.lines[-1].kind == "cable" and s.lines[-1].k == Lines.LOOSE and tool.start.is_empty(), "two clicks at one place leave a loose end")
	var end: Vector3 = s.to_global(s.lines[-1].path[-1])
	for held: bool in [false, true]:
		tool.step(f, end - look * 0.4, look, held)
	check(not tool.start.is_empty() and tool.start[1] == Lines.JOINED, "where the next cable can start")
	var core := one(s, "core")
	look = s.global_basis * -Lines.port(core, 0)[1]
	for held: bool in [false, true]:
		tool.step(f, s.to_global(Lines.port(core, 0)[0]) - look * 0.3, look, held)
	check(s.linked(seat), "and connect the seat")
	# A right click takes one section of the pipe.
	f.choose(5)
	await steps(1)
	from = s.to_global(Vector3(2.0, 0.5, -0.5))
	look = s.global_basis * Vector3.LEFT
	tool.step(f, from, look, false)
	tool.back()
	check(s.crates_for(seat).size() == 1 and s.tanks_for(seat).is_empty(), "a right click takes one section away")
	f.choose(0)


func in_the_yard() -> void:
	print("In the yard")
	main.toggle_mode()
	await steps(3)
	var b: Builder = main.builder
	var plan := bench()
	b.replace_all(plan.to_blueprint())
	plan.free()
	await steps(2)
	var seat := one(b.ship, "seat")
	b.set_laying("pipe")
	b.plumber.start = [seat, 1]
	b.plumber._end = Lines.branch(b.ship.lines[0], Vector3(3, 0.5, 1.5), Vector3(-3, 0.5, 1.5))
	b.plumber.press(b.ship, false)
	check(b.ship.lines.size() == 2 and b.ship.crates_for(seat).size() == 1, "a branch is laid in the shipyard")
	b.undo()
	check(b.ship.lines.size() == 1, "and undone")
	# With the mouse: over the pipe, and away from every port.
	var at: Vector2 = b._camera.unproject_position(Vector3(0.5, 0.5, 0.6))
	b.plumber.aim(b.ship, at, true)
	check(b.plumber._end.size() == 4 or not b.plumber._end.is_empty(), "the cursor finds the pipe")
	b.plumber.cancel()
	b.plumber.start = [one(b.ship, "seat"), 1]
	b.plumber.legs = [[Vector3(0, 1.5, 0)]]
	b.plumber._end = []
	b.plumber._clicked = Vector2(50, 50)
	b.plumber._cursor = Vector2(51, 50)
	b.plumber.press(b.ship, false)
	check(b.ship.lines.size() == 2 and b.ship.lines[1].k == Lines.LOOSE, "two clicks at one place leave a loose end")
	b.set_laying("")


func tabs() -> void:
	print("Tabs")
	main.builder.replace_all(Starters.blueprint(2))
	main.toggle_mode()
	await steps(3)
	var f: Flight = main.flight
	var s := f.player
	var a := f.astronaut
	var seat := one(s, "seat")
	a.sit(s, seat)
	await steps(3)
	f.stick = Vector2(0.5, 0)
	await key(KEY_G)
	var arm: ArmScreen = main.arm
	check(arm.opened and arm.part == seat and arm.page is ShipPages.InfoPage, "G in the seat opens the screen")
	check(f.stick == Vector2.ZERO, "and centres the stick")
	var all := ShipPages.components(s)
	var wanted := s.parts.filter(func(p: Part) -> bool: return Parts.is_component(p.type)).size()
	check(all.size() == wanted and arm._frame._tabs.size() == wanted and ShipPages.connected(s, seat).size() > wanted, "with a tab for each of the %d components" % wanted)
	check(arm._frame._tabs.keys().all(func(p: Part) -> bool: return arm._frame._tabs[p].disabled == (p.type in ["barrel", "button"])), "all of them connected, but for the doors with their own cables")
	for i in 90:
		await process_frame
	for c: Array in all:
		arm._frame._tabs[c[0]].pressed.emit()
		await process_frame
		if arm.part != c[0] or arm.page.part != c[0]:
			check(false, "the tab of %s opens its page" % c[1])
	check(arm.part == all[-1][0], "every tab opens its page")
	await general(arm, s)
	arm.turn_to(one(s, "crate"))
	one(s, "crate").store.add("ore_iron", 30)
	await steps(20)
	check(arm.page._goods.get_child_count() == 1 and arm.page._open.visible, "the page of the crate shows what is in it")
	arm.page._open.pressed.emit()
	await steps(3)
	check(main.inventory.visible and main.inventory.stores.size() == 1 and not arm.opened, "and opens the storage from the seat")
	await steps(10)
	check(main.inventory.visible, "where it stays open")
	main.inventory.close()
	await key(KEY_I)
	check(main.inventory.visible and main.inventory.chest == seat, "I in the seat does the same")
	main.inventory.close()
	# Without its cable and pipe the seat is on its own.
	for l: Dictionary in s.lines.duplicate():
		if l.a == seat or l.b == seat:
			s.remove_line(l)
	s.refresh()
	await key(KEY_G)
	var tabs: Dictionary = arm._frame._tabs
	check(tabs.values().filter(func(t: Button) -> bool: return not t.disabled).size() == 1 and not tabs[seat].disabled, "what is not connected can't be opened")
	check(arm.page._open.visible, "but the seat still opens the storage")
	arm.close()
	for i in 60:
		await process_frame
	check(arm.page == null and arm._frame == null and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless", "it folds away")
	await key(KEY_I)
	check(main.inventory.visible and main.inventory.chest == seat and main.inventory._chest_side.visible and main.inventory.stores.size() == 1, "I in the seat shows the suit and the ship's storage without any pipe")
	await steps(5)
	check(main.inventory.visible, "and stays open")
	main.inventory.close()


## The page of the whole ship, with its power.
func general(arm: ArmScreen, s: Ship) -> void:
	arm._bar.tabs.ship.pressed.emit()
	await steps(3)
	check(arm.part == null and arm.page is ShipPages.GeneralPage and arm._bar.tabs.ship.button_pressed, "one tab is for the whole ship")
	var p := s.power()
	var sum := 0.0
	for user: Array in p.users.values():
		sum += user[1]
	check(p.most > 0.0 and is_equal_approx(p.most, sum) and is_equal_approx(minf(p.made / p.most, 1.0), s.power_ratio), "power: %d made, %d at most, %d now" % [p.made, p.most, p.now])
	var turning := s.throttles().duplicate()
	s.turn_along(Vector3.UP)
	check(s.throttles() == turning, "asking how fast it turns leaves the engines alone")
	s.cruise = 1.0
	await steps(20)
	var busy := s.power()
	check(busy.now > p.now and busy.now <= busy.most, "engines that burn use more: %d" % busy.now)
	check(arm.page._numbers.get_child(0).text == "Consumption now" and arm.page._numbers.get_child(1).text != "0", "and the page says so")
	s.cruise = 0.0
	var reactor := one(s, "reactor")
	var had := s.lines.duplicate()
	for l: Dictionary in had:
		if l.a == reactor or l.b == reactor:
			s.remove_line(l)
	s.refresh()
	await steps(20)
	check(arm.page._note.text.contains("without a cable"), "a reactor without a cable is noticed: %s" % arm.page._note.text)
	s.lines.assign(had)
	s.refresh()
	await steps(3)


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await steps(2)
