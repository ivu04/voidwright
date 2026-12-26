extends SceneTree
## The select tool of the shipyard: boxes, moving, copying, mirroring and deleting several parts.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/select_tests.gd

var failures := 0
var errors := Errors.new()
var main: Node
var b: Builder
var s: Selector


class Errors extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	images()
	halves()
	pods()
	storage()
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = "user://test-suit.json"
	root.add_child(main)
	await process_frame
	b = main.builder
	s = b.selector
	await boxes()
	await dragging()
	await clipboard()
	await turning()
	await other_side()
	await around()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	quit(1 if failures else 0)


# --- The work on the ship ----------------------------------------------------------------------

static func corners(part: Part) -> PackedVector3Array:
	return Selector._corners_of(part, part.xform)


static func same_shape(a: PackedVector3Array, c: PackedVector3Array) -> bool:
	return a.size() == c.size() and Array(a).all(func(p: Vector3) -> bool: return Array(c).any(func(q: Vector3) -> bool: return p.distance_to(q) < 0.002))


func images() -> void:
	print("Mirror images")
	var turned := Transform3D(Basis(Vector3(1, 2, -0.5).normalized(), 0.8), Vector3(1.5, -0.7, 2.2))
	var plane := Plane(Vector3(0.3, -0.5, 0.8).normalized(), 0.4)
	var good := true
	var known := true
	var ports := true
	for type: String in Parts.PALETTE:
		var part := Part.create(type, turned)
		var image := Part.create(type, PartGroup.mirrored(type, turned, plane))
		var wanted := PackedVector3Array()
		for p in corners(part):
			wanted.append(PartGroup.over(plane, p))
		if not same_shape(wanted, corners(image)) or absf(image.xform.basis.determinant() - 1.0) > 0.001:
			good = false
			print("        not a mirror image: ", type)
		known = known and PartGroup.mirrored(type, turned, PartGroup.MIDDLE).is_equal_approx(Parts.mirrored(type, turned))
		for kind: String in Lines.RADIUS:
			for i in Parts.PORTS.get(type, []).size():
				if Parts.takes(type, i, kind):
					var k := PartGroup.mirrored_port(type, i, kind)
					var gap := PartGroup.over(plane, Lines.port(part, i)[0]).distance_to(Lines.port(image, k)[0])
					if gap > (0.001 if Parts.PORTS[type].size() > 2 else 0.25) or PartGroup.mirrored_port(type, k, kind) != i:
						ports = false
						print("        wrong port: ", type, " ", i, " ", k, " ", gap)
	check(good, "every part turns into its mirror image, for any plane")
	check(known, "over the centre line it is what the shipyard's mirror does")
	check(ports, "its cables and pipes go into the port across")
	var painted := [[Color.RED, 0], null]
	check(PartGroup.mirrored_coat("triangle", painted) == [null, [Color.RED, 0]] and PartGroup.mirrored_coat("plate", painted) == painted, "paint stays on its side")
	var data := Starters.blueprint(0)
	var there := PartGroup.reflected(PartGroup.reflected(data, plane), plane)
	var a := Ship.new()
	var c := Ship.new()
	a.load_blueprint(data)
	c.load_blueprint(there)
	var back := a.parts.size() == c.parts.size() and a.lines.size() == c.lines.size() and a.welds.size() == c.welds.size()
	for i in a.parts.size():
		back = back and a.parts[i].xform.is_equal_approx(c.parts[i].xform)
	check(back, "a ship mirrored twice is itself")
	a.free()
	c.free()


## The left half of a ship is mirrored. Not all of what is on the right comes back that way,
## because the inside of the ships is not the same on both sides.
func halves() -> void:
	print("Half a ship")
	for n in Starters.SMALL:
		var whole := Ship.new()
		whole.load_blueprint(Starters.blueprint(n))
		var keep := {}
		for part in whole.parts:
			if part.xform.origin.x < 0.05:
				keep[part] = true
		# Half a door has nothing to hang on.
		for h in whole.hinges.all:
			for part in Ship.reached(h.b, whole.links(whole.hinges.all)):
				keep.erase(part)
		var half := Ship.new()
		half.load_blueprint(PartGroup.blueprint(whole, keep))
		var old_parts := half.parts.duplicate()
		var old_lines := half.lines.duplicate()
		var old_welds := half.welds.duplicate()
		var there: Array[Part] = []
		var made := PartGroup.images(half, half.parts, there)
		PartGroup.add_images(half, made)
		half.refresh()
		check(made.size() + there.size() == old_parts.size() and half.parts.all(func(p: Part) -> bool: return PartGroup.counterpart(half, p) != null), "%s: %d parts, %d of them in the middle, are the same on both sides now" % [Starters.NAMES[n], half.parts.size(), there.size()])
		check(PartGroup.images(half, half.parts).is_empty(), "and none is double")
		var unwelded := old_welds.filter(func(w: Dictionary) -> bool:
			return not half.welds.any(func(o: Dictionary) -> bool: return Weld.gap(o, PartGroup.over(PartGroup.MIDDLE, w.from)) < 0.05 and Weld.gap(o, PartGroup.over(PartGroup.MIDDLE, w.to)) < 0.05)).size()
		# A plate across the middle may hang on the side that was taken away.
		var off := half.groups().filter(func(g: Array) -> bool: return g.size() < half.parts.size() / 2)
		var skin := off.all(func(g: Array) -> bool: return g.size() == 1 and g[0].type in ["plate", "glass"] and absf(g[0].center().x) < 0.01)
		check(unwelded * 50 < old_welds.size() and skin, "the welds are there on both sides (%d of %d are not)" % [unwelded, old_welds.size()])
		var alone := old_lines.filter(func(l: Dictionary) -> bool:
			if not made.has(l.a) and not made.has(l.b):
				return false # between parts in the middle
			for end: Array in [[l.a, l.path[0]], [l.b, l.path[-1]]]:
				if not made.has(end[0]) and PartGroup._other_end(half, PartGroup.counterpart(half, end[0]), l.kind, end[1]).is_empty():
					return false # something else is in the port across, as in the only one of a seat
			return not half.lines.any(func(o: Dictionary) -> bool:
				return o.kind == l.kind and _across(o.path[0], l.path[0]) and _across(o.path[-1], l.path[-1]))).size()
		check(alone == 0, "every cable and pipe too, where the port across is free (%d of %d are not)" % [alone, old_lines.size()])
		whole.free()
		half.free()


static func _across(a: Vector3, c: Vector3) -> bool:
	return a.distance_to(PartGroup.over(PartGroup.MIDDLE, c)) < 0.26


## An engine on a hard point on the side of a beam, with a cable and a pipe to the ship.
static func bench() -> Ship:
	var ship := Ship.new()
	ship.wired = true
	ship.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 8.0)))
	ship.add_part(Part.create("tank", Transform3D(Basis(), Vector3(0, 0.52, -2.5))))
	ship.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, 0.5, 0))))
	ship.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-0.9, 0, 2)), Vector3(0.2, 0.2, 1.6)))
	ship.add_part(Part.create("hardpoint", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-1.88, 0, 2))))
	var point := ship.parts[-1]
	ship.add_part(Part.create("thruster", Parts.mounted("thruster", point.xform)))
	var tank := ship.parts[1]
	var core := ship.parts[2]
	ship.add_line(Lines.make("cable", core, 2, point, 0, [Vector3(-0.8, 0.2, 0.0), Vector3(-0.8, 0.2, 2.0)] as Array[Vector3]))
	ship.add_line(Lines.make("pipe", tank, 2, point, 1, [Vector3(-1.0, 0.3, -2.5), Vector3(-1.0, 0.3, 2.0)] as Array[Vector3]))
	ship.refresh()
	return ship


func pods() -> void:
	print("Moving")
	var ship := bench()
	var engine := ship.parts[5]
	check(ship.linked(engine) and ship.tanks_for(engine).size() == 1 and ship.groups().size() == 1, "an engine works on its hard point")
	var pod := ship.parts.slice(3)
	var typed: Array[Part] = []
	typed.assign(pod)
	var now := Ship.new()
	root.add_child(ship)
	now.load_blueprint(PartGroup.blueprint(ship, Selector._set_of(pod)))
	root.add_child(now)
	now.transform = Transform3D(Basis(), Vector3(0, 0, -1.5))
	var made := now.parts.duplicate()
	PartGroup.move(ship, typed, now)
	ship.refresh()
	engine = made[2]
	check(ship.parts.size() == 6 and is_equal_approx(engine.xform.origin.z, 0.5), "it moves with the beam it hangs on")
	check(ship.groups().size() == 1, "the beam is welded to the ship at its new place")
	check(ship.lines.size() == 2 and ship.linked(engine) and ship.tanks_for(engine).size() == 1, "the cable and the pipe follow it")
	check(ship.lines.all(func(l: Dictionary) -> bool: return l.path[-1].is_equal_approx(Lines.port(l.b, l.k)[0])), "and end where the ports are now")
	# Branches: one on the pipe that follows.
	var tank := Part.create("tank", Transform3D(Basis(), Vector3(0, -0.52, -2.5)))
	ship.add_part(tank)
	var host: Dictionary = ship.lines.filter(func(l: Dictionary) -> bool: return l.kind == "pipe")[0]
	var at: Vector3 = host.path[1].lerp(host.path[2], 0.5)
	ship.add_line(Lines.between("pipe", [tank, 2], Lines.branch(host, at, at + Vector3.UP * 0.001), [] as Array[Vector3]))
	ship.refresh()
	check(ship.tanks_for(engine).size() == 2, "a second tank feeds the same pipe through a branch")
	typed.assign(made)
	var again := Ship.new()
	again.load_blueprint(PartGroup.blueprint(ship, Selector._set_of(made)))
	root.add_child(again)
	again.transform = Transform3D(Basis(), Vector3(0, 0, 1.0))
	made = again.parts.duplicate()
	PartGroup.move(ship, typed, again)
	ship.refresh()
	check(ship.lines.size() == 3 and ship.tanks_for(made[2]).size() == 2, "the branch stays on the pipe when that is laid anew")
	# The other side.
	var there: Array[Part] = []
	typed.assign(made)
	var over := PartGroup.images(ship, typed, there)
	PartGroup.add_images(ship, over)
	ship.refresh()
	var twin: Part = over[made[2]]
	check(over.size() == 3 and there.is_empty() and ship.groups().size() == 1, "its mirror image is welded to the same ship")
	check(ship.linked(twin) and ship.tanks_for(twin).size() == 2, "and has a cable and a pipe of its own")
	check(twin.xform.basis.z.is_equal_approx(made[2].xform.basis.z * Vector3(-1, 1, 1)), "it pushes the other way")
	ship.free()


func storage() -> void:
	print("Copies")
	var ship := Ship.new()
	ship.add_part(Part.create("crate", Transform3D()))
	ship.add_part(Part.create("seat", Transform3D(Basis(), Vector3(0, 2, 0))))
	ship.parts[0].store.add("ore_iron", 60)
	ship.parts[1].pilot = "red"
	var data := PartGroup.blueprint(ship, Selector._set_of(ship.parts))
	var copy := Ship.new()
	copy.load_blueprint(PartGroup.emptied(data))
	check(copy.parts[0].store.empty() and copy.parts[1].pilot == "", "a copy of a crate is empty and a copy of a seat too")
	copy.load_blueprint(data)
	check(copy.parts[0].store.count("ore_iron") == 60, "what is moved keeps what is in it")
	copy.free()
	ship.free()


# --- The mouse and the keys -----------------------------------------------------------------------

func to(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	Input.warp_mouse(at)
	await process_frame
	b.aim(at) # without a window the mouse stays where it is
	s.aim(at)


func button(at: Vector2, down: bool, which := MOUSE_BUTTON_LEFT, ctrl := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = which
	e.position = at
	e.global_position = at
	e.pressed = down
	e.ctrl_pressed = ctrl
	b._unhandled_input(e)
	await process_frame


func click(at: Vector2, ctrl := false) -> void:
	await to(at)
	b._on_button(_press(at, true, ctrl))
	b._on_button(_press(at, false, ctrl))


static func _press(_at: Vector2, down: bool, ctrl := false) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.ctrl_pressed = ctrl
	return e


## Holds the left button from one place to another, all in one frame so that the real mouse stays out of it.
func drag(from: Vector2, over: Vector2, ctrl := false) -> void:
	await process_frame
	b.aim(from)
	b._on_button(_press(from, true, ctrl))
	b.aim(from.lerp(over, 0.5))
	b.aim(over)
	b._on_button(_press(over, false, ctrl))


func key(code: Key, ctrl := false, shift := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	b._on_key(e)


func on_screen(p: Vector3) -> Vector2:
	return b._camera.unproject_position(p)


## A deck in the middle of the view with four crates on it, looked at from above.
func deck() -> void:
	var ship := Ship.new()
	ship.wired = true
	ship.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 10.0)))
	ship.add_part(Part.create("plate", Transform3D(Basis(), Vector3(0, 0.15, 0)), Vector3(8, 0.1, 10)))
	for at: Vector3 in [Vector3(-3, 0.69, -3), Vector3(-1.5, 0.69, -3), Vector3(-3, 0.69, 0), Vector3(-1.5, 0.69, 2)]:
		ship.add_part(Part.create("crate", Transform3D(Basis(), at)))
	ship.refresh()
	b.replace_all(ship.to_blueprint())
	ship.free()
	b.set_selecting(true)
	b._yaw = 0.0
	b._pitch = -1.5
	b._distance = 20.0
	b._focus = Vector3.ZERO
	b._process(0.0)


func types() -> Array:
	return s.picked.map(func(p: Part) -> String: return p.type)


func boxes() -> void:
	print("Boxes")
	deck()
	check(b.in_hand() == "select" and not b._ghost.visible, "the select tool is in hand and no new part is on the mouse")
	await drag(on_screen(Vector3(-4.0, 1.2, -3.8)), on_screen(Vector3(-0.7, 1.2, -2.2)))
	check(types() == ["crate", "crate"], "a box selects what is inside, and not the deck it only touches %s" % [types()])
	await drag(on_screen(Vector3(-3.8, 1.2, 0.8)), on_screen(Vector3(-2.3, 1.2, -0.8)), true)
	check(s.picked.size() == 3, "with Ctrl another box adds to it, from any corner")
	b.aim(on_screen(Vector3(-1.5, 1.2, 2)))
	b._on_button(_press(Vector2.ZERO, true, true))
	b._on_button(_press(Vector2.ZERO, false, true))
	check(s.picked.size() == 4, "a click with Ctrl adds one")
	b._on_button(_press(Vector2.ZERO, true, true))
	b._on_button(_press(Vector2.ZERO, false, true))
	check(s.picked.size() == 3, "and takes it out again")
	b._on_button(_press(Vector2.ZERO, true))
	b._on_button(_press(Vector2.ZERO, false))
	check(s.picked.size() == 1, "a plain click selects only that one")
	var parts := b.ship.parts.size()
	key(KEY_A, true)
	check(s.picked.size() == parts, "Ctrl + A selects all")
	check(b.ship.parts.all(func(p: Part) -> bool: return p.node.material_overlay != null), "what is selected is lit")
	key(KEY_ESCAPE)
	check(s.picked.is_empty() and b.ship.parts.all(func(p: Part) -> bool: return p.node.material_overlay == null), "Escape lets go of it")
	key(KEY_A, true)
	key(KEY_Q)
	check(not b.selecting and b.in_hand() == "beam" and b.ship.parts.all(func(p: Part) -> bool: return p.node.material_overlay == null), "Q goes back to parts")


func dragging() -> void:
	print("Dragging")
	deck()
	await drag(on_screen(Vector3(-4.0, 1.2, -3.8)), on_screen(Vector3(-0.7, 1.2, -2.2)))
	var undo := b._undo.size()
	var from := on_screen(Vector3(-3, 1.19, -3))
	var step := on_screen(Vector3(-3, 1.19, 0.0)) - from
	b.aim(from)
	b._on_button(_press(from, true))
	b.aim(from + Vector2(step.x + 30, 20))
	b.aim(from + Vector2(on_screen(Vector3(2, 0.2, 0)).x - on_screen(Vector3(0, 0.2, 0)).x, 0))
	check(s.carried != null and s.moving and s.carried.parts.size() == 2, "what is selected can be dragged")
	check(b.ship.parts.size() == 6 and b.ship.to_blueprint().filter(func(d: Dictionary) -> bool: return d.has("t")).size() == 6, "the ship still has it all meanwhile")
	check(not b.ship.parts[2].node.visible, "but shows it only once")
	b._on_button(_press(from, false))
	var x: Array = s.picked.map(func(p: Part) -> float: return snappedf(p.xform.origin.x, 0.01))
	check(s.carried == null and b.ship.parts.size() == 6 and x[0] > -1.5 and is_equal_approx(x[1] - x[0], 1.5), "letting go puts it down there %s" % [x])
	check(s.picked.all(func(p: Part) -> bool: return absf(p.xform.origin.y - 0.69) < 0.011 and absf(p.xform.origin.z + 3.0) < 0.11), "on the deck, not in or above it")
	check(b._undo.size() == undo + 1, "that is one step to undo")
	key(KEY_Z, true)
	check(is_equal_approx(b.ship.parts[2].xform.origin.x, -3.0), "Ctrl + Z puts it back")
	# The arrows.
	await drag(on_screen(Vector3(-4.0, 1.2, -3.8)), on_screen(Vector3(-0.7, 1.2, -2.2)))
	b.aim(Vector2(10, 10))
	var tip := on_screen(s._middle + Vector3.RIGHT * s._arrow_size() * 0.7)
	b.aim(tip)
	check(s._axis == 0, "an arrow lights up under the mouse")
	b._on_button(_press(tip, true))
	var there := on_screen(s._middle + Vector3.RIGHT * (s._arrow_size() * 0.7 + 2.0))
	b.aim(there)
	b.aim(there + Vector2(0, 40))
	check(absf(s._pose.origin.x - 2.0) < 0.11 and is_zero_approx(s._pose.origin.y) and is_zero_approx(s._pose.origin.z), "an arrow only moves it along itself %s" % s._pose.origin)
	b._on_button(_press(there, false))
	check(s.carried == null and absf(s.picked[0].xform.origin.x + 1.0) < 0.11, "and lets go of it there")
	# No room.
	b.aim(Vector2(10, 10))
	tip = on_screen(s._middle + Vector3.BACK * s._arrow_size() * 0.7)
	b.aim(tip)
	b._on_button(_press(tip, true))
	b.aim(tip + on_screen(Vector3(0, 0.69, 5)) - on_screen(Vector3(0, 0.69, 0)))
	var red := not s.blocked.is_empty()
	var was := s.picked[0].xform.origin
	b._on_button(_press(tip, false))
	check(red and s.carried == null and s.picked[0].xform.origin.is_equal_approx(was) and b.ship.parts.all(func(p: Part) -> bool: return p.node.visible), "where there is no room it goes back to where it was")
	key(KEY_F)
	check(s.moving and s.carried != null, "F hangs it on the mouse")
	key(KEY_ESCAPE)
	check(s.carried == null and s.picked.size() == 2 and b.ship.parts.size() == 6, "Escape puts it back, still selected")


func clipboard() -> void:
	print("Copy and paste")
	deck()
	Selector.clip = []
	key(KEY_C, true)
	check(Selector.clip.is_empty(), "nothing is copied while nothing is selected")
	await drag(on_screen(Vector3(-4.0, 1.2, -3.8)), on_screen(Vector3(-0.7, 1.2, -2.2)))
	key(KEY_C, true)
	key(KEY_V, true)
	check(s.carried != null and not s.moving and b.ship.parts.size() == 6, "a copy hangs on the mouse")
	b.aim(on_screen(Vector3(2.4, 0.2, 2)))
	check(s.blocked.is_empty(), "there is room for it")
	b._on_button(_press(Vector2.ZERO, true))
	b._on_button(_press(Vector2.ZERO, false))
	check(s.carried == null and b.ship.parts.size() == 8 and s.picked.size() == 2 and s.picked[0] == b.ship.parts[6], "a click places it, and then it is selected")
	check(s.picked.all(func(p: Part) -> bool: return absf(p.xform.origin.y - 0.69) < 0.011), "on the surface under the mouse")
	key(KEY_X, true)
	check(b.ship.parts.size() == 6 and s.picked.is_empty(), "Ctrl + X takes it away")
	key(KEY_V, true)
	b.aim(on_screen(Vector3(-3, 0.69, -3)))
	b._on_button(_press(Vector2.ZERO, true))
	var stacked := b.ship.parts.size()
	check(stacked == 8 and s.picked[0].xform.origin.y > 1.6, "on top of a crate it stands on the crate")
	key(KEY_DELETE)
	check(b.ship.parts.size() == 6, "Delete takes it away")
	key(KEY_Z, true)
	check(b.ship.parts.size() == 8, "and undo brings it back")
	b.replace_all([])
	key(KEY_V, true)
	b.aim(Vector2(800, 450))
	b._on_button(_press(Vector2.ZERO, true))
	check(b.ship.parts.size() == 2, "it can be pasted into another ship, even an empty one")
	b.set_selecting(false)
	key(KEY_V, true)
	check(b.selecting and s.carried != null, "Ctrl + V also works with a part in hand")
	b.select("beam")
	check(not b.selecting and s.carried == null and b.ship.parts.size() == 2, "taking a part in hand leaves the tool")


func turning() -> void:
	print("Turning and flipping")
	deck()
	s.select([b.ship.parts[2], b.ship.parts[3]])
	key(KEY_R)
	var at: Array = s.picked.map(func(p: Part) -> Vector3: return p.xform.origin)
	check(s.carried == null and is_equal_approx(absf(at[0].z - at[1].z), 1.5) and is_equal_approx(at[0].x, at[1].x), "R turns the selection around its middle %s" % [at])
	deck()
	var ship := b.ship
	ship.add_part(Part.create("triangle", Transform3D(Basis(), Vector3(3, 0.24, 3)), Vector3(1.0, 0.1, 1.6)))
	ship.refresh()
	var tri := ship.parts[-1]
	var before := corners(tri)
	s.select([tri])
	s.flip(Vector3.RIGHT)
	var wanted := PackedVector3Array()
	for p in before:
		wanted.append(PartGroup.over(Plane(Vector3.RIGHT, 3.0), p))
	check(s.picked.size() == 1 and same_shape(wanted, corners(s.picked[0])), "flipping makes a true mirror image in the same place")
	s.flip(Vector3.RIGHT)
	check(same_shape(before, corners(s.picked[0])), "and twice is as it was")
	key(KEY_C, true)
	key(KEY_V, true)
	key(KEY_X)
	b.aim(on_screen(Vector3(2, 0.2, 0)))
	check(s.carried != null and s.blocked.is_empty(), "X flips a copy that hangs on the mouse")
	key(KEY_T, false, true)
	b.aim(on_screen(Vector3(2, 0.2, 0)))
	b._on_button(_press(Vector2.ZERO, true))
	check(s.picked.size() == 1 and absf(s.picked[0].xform.basis.y.y) < 0.98, "Shift + T tilts it by 15 degrees")


func other_side() -> void:
	print("To the other side")
	b.mirror = false
	b.replace_all(bench().to_blueprint())
	b.set_selecting(true)
	check(b.ship.parts.size() == 6 and b.ship.lines.size() == 2, "an engine pod on one side only")
	s.select(b.ship.parts.slice(3))
	key(KEY_X)
	check(b.ship.parts.size() == 9 and s.picked.size() == 3 and s.picked[0].xform.origin.x > 0.5, "X puts its mirror image on the other side and selects that")
	check(b.ship.groups().size() == 1 and b.ship.linked(s.picked[2]) and b.ship.tanks_for(s.picked[2]).size() == 1, "welded, wired and fed like the first")
	key(KEY_X)
	check(b.ship.parts.size() == 9, "doing it again adds nothing")
	key(KEY_A, true)
	key(KEY_X)
	check(b.ship.parts.size() == 9, "nor with the whole ship selected")
	key(KEY_Z, true)
	check(b.ship.parts.size() == 6, "one undo takes it away again")
	# An engine that is copied by itself locks onto another hard point.
	var ship := b.ship
	ship.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0.9, 0, 2)), Vector3(0.2, 0.2, 1.6)))
	ship.add_part(Part.create("hardpoint", Transform3D(Basis(Vector3.UP, -PI / 2.0), Vector3(1.88, 0, 2))))
	ship.refresh()
	var point := ship.parts[-1]
	b._yaw = PI / 2.0
	b._pitch = 0.0
	b._process(0.0)
	s.select([ship.parts[5]])
	key(KEY_C, true)
	key(KEY_V, true)
	b.aim(on_screen(point.xform.origin))
	check(s._lock.get("part") == point, "a copied engine locks onto a hard point")
	b._on_button(_press(Vector2.ZERO, true))
	check(ship.parts.size() == 9 and Parts.is_mounted(ship.parts[-1], point), "and stays on it")
	# A hinge is never torn in two.
	ship.add_part(Part.create("barrel", Transform3D(Basis(), Vector3(0, 3, 0))))
	ship.add_part(Part.create("barrel_b", Hinge.other_side("barrel", Transform3D(Basis(), Vector3(0, 3, 0)))))
	ship.refresh()
	s.select([ship.parts[-1]])
	check(s.picked.size() == 2, "half a hinge brings the other half along")


## What else can happen while something is in hand.
func around() -> void:
	print("In between")
	b.mirror = true
	b.replace_all(Starters.blueprint(0))
	b.set_selecting(true)
	var parts := b.ship.parts.size()
	key(KEY_A, true)
	key(KEY_F)
	b.pause(true)
	check(s.carried == null and b.ship.parts.size() == parts and b.ship.parts.all(func(p: Part) -> bool: return p.node.visible), "a menu that opens puts back what was carried")
	b.pause(false)
	key(KEY_F)
	key(KEY_B)
	check(b.testing and not b.selecting and s.picked.is_empty(), "the structure test can be opened from here")
	b.set_testing(false)
	b.set_selecting(true)
	key(KEY_A, true)
	key(KEY_F)
	main.toggle_mode()
	await process_frame
	check(main.flight.active and main.flight.player.parts.size() == parts, "launching while carrying takes the whole ship")
	main.toggle_mode()
	await process_frame
	check(b.active and b.ship.parts.size() == parts and not b.selecting, "and back in the yard nothing is in hand")
	b.set_selecting(true)
	main.hud.update_build(b, "")
	check(main.hud._actions.visible and main.hud._actions._all.visible and not main.hud._actions._picked[0].visible, "the buttons offer to select everything")
	main.hud._actions._all.pressed.emit()
	main.hud.update_build(b, "")
	check(s.picked.size() == parts and main.hud._actions._picked[0].visible and not main.hud._actions._all.visible, "and then what to do with it")
	b.take("beam")
	main.hud.update_build(b, "")
	check(not main.hud._actions.visible, "with a part in hand they are gone")
