extends SceneTree
## The shipyard's structure test. Run with: godot --headless --fixed-fps 60 --path . -s tests/load_tests.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func near(a: float, b: float, part := 0.05) -> bool:
	return absf(a - b) <= absf(b) * part


## A 4 m beam welded to something that does not move, with a force and a torque on its free half.
func pulled(force: Vector3, torque: Vector3) -> Structure:
	var arm := Ship.new()
	arm.add_part(Part.create("rock", Transform3D()))
	arm.add_part(Part.create("beam", Transform3D(Basis(), Vector3(0, 0, -2.5)), Vector3(0, 0, 4.0)))
	arm.refresh()
	var s := Structure.from_parts(arm.parts, arm.welds)
	s.masses[0] = 1e6
	s.spins[0] = Vector3.ONE * 1e7
	s.masses[1] = 0.001
	s.spins[1] = Vector3.ONE * 0.001
	s.forces[1] = force
	s.torques[1] = torque
	s.solve()
	arm.free()
	return s


func settle(b: Builder) -> void:
	while b.result == null:
		await process_frame
		b._finish_test()


func _initialize() -> void:
	print("Forces in a beam")
	var strong := Parts.stat("beam", "strength")
	var s := pulled(Vector3(0, 0, 1000), Vector3.ZERO) # towards the rock
	# The force is spread along the beam: 0.3 m from the end, 3.7 of 4 m of it push.
	check(near(s.part_most[1][0] * strong, 1000.0 * 3.7 / 4.0 / 0.04) and s.part_most[1][1] < 1e-6, "pushed against the wall it is compressed")
	s = pulled(Vector3(0, 0, -1000), Vector3.ZERO)
	check(near(s.part_most[1][1] * strong, 1000.0 * 3.7 / 4.0 / 0.04) and s.part_most[1][0] < 1e-6, "pulled away it is under tension")
	s = pulled(Vector3.ZERO, Vector3(0, 0, 500))
	# Textbook for a square bar: stress = moment / (0.208 * width^3).
	var twist := 1.7 * 500.0 * 3.7 / 4.0 / (0.208 * 0.2 ** 3)
	check(near(s.part_most[1][4] * strong, twist) and near(s.part_load[1] * strong, twist), "twisted, it matches the hand calculation (%.0f, %.0f)" % [s.part_most[1][4] * strong, twist])
	check(s.part_most[1][2] < s.part_most[1][4] * 0.01, "and nothing bends")

	print("Grades")
	check(is_equal_approx(LoadTest.margin(1.0 / 1.5), 0.0), "two thirds of the breaking load is a margin of 0")
	check(LoadTest.grade(0.53) == LoadTest.GOOD and LoadTest.grade(0.54) == LoadTest.THIN, "green ends at 53%")
	check(LoadTest.grade(0.66) == LoadTest.THIN and LoadTest.grade(0.67) == LoadTest.BAD, "yellow ends at 67%")

	print("Cases")
	var ship := Starters.make(2)
	var empty := ship.mass
	var center := ship.center_of_mass
	var test := LoadTest.new(ship)
	test.wait()
	var full := empty
	for p in ship.parts:
		full += Parts.payload(p.type)
	check(near(test.mass, full, 0.001) and test.mass > empty * 1.5, "it is weighed full (%.0f, empty %.0f)" % [test.mass, empty])
	check(near(ship.mass, empty, 0.001) and ship.center_of_mass.is_equal_approx(center), "and the ship itself is left as it was")
	check(test.cases.size() == 19 and test.names.size() == 19, "six ways, six turns, both together, and all at once")
	check(test.burning[-1].size() == ship._thrusters.size(), "every engine burns in the last")
	var over := true
	for c in test.cases:
		for i in test.parts.size():
			over = over and c.part_load[i] <= test.part_load[i]
	check(over, "the worst of all is no lower than any case")
	ship.free()

	print("In the shipyard")
	var b := Builder.new()
	root.add_child(b)
	await process_frame
	b.set_process(false)
	b.open(Starters.blueprint(2))
	await settle(b)
	b.set_testing(true)
	var solid := 0
	var faint := 0
	for p in b.ship.parts:
		if p.type in LoadView.SOLID:
			solid += int(p.node.material_override == null)
		elif not LoadTest.is_beam(p):
			faint += int(p.node.material_override == LoadView.faint())
	var points := b.ship.parts.filter(func(p: Part) -> bool: return p.type in LoadView.SOLID).size()
	var beams := b.ship.parts.filter(LoadTest.is_beam)
	check(solid == points and points > 0 and faint == b.ship.parts.size() - points - beams.size(), "all but beams and hard points turns faint")
	var right := true
	for p: Part in beams:
		right = right and p.node.material_override.albedo_color == LoadView.COLORS[LoadTest.grade(b.result.part_load[b.result.parts.find(p)])]
	check(right, "beams have the colour of their worst case")
	check(LoadTest.is_beam(b.inspected()), "the hardest working beam is picked")
	b.view.kind = 0
	b.view.case = 18
	b.repaint()
	check(b.view._arrows.visible and b.view._arrows.multimesh.instance_count == b.ship._thrusters.size(), "arrows show the engines")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var had := b.ship.parts.size()
	b._target = {"part": b.ship.parts[0], "point": Vector3.ZERO, "normal": Vector3.UP}
	b._unhandled_input(click)
	check(b.ship.parts.size() == had, "nothing can be placed meanwhile")
	b._target = {}
	b.set_testing(false)
	check(b.ship.parts.all(func(p: Part) -> bool: return p.node.material_override == null and (p.node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON) != Parts.MOUNT_FACE.has(p.type)) and not b.view.visible, "leaving gives the ship its looks back")
	b.set_testing(true)
	b.select("plate")
	check(not b.testing, "taking a part ends the test")
	b.set_testing(true)
	b.replace_all(Starters.blueprint(0))
	await settle(b)
	check(b.testing and b.result.parts.size() == b.ship.parts.size(), "another ship is tested right away")
	b.close()
	b.free()
	print("%d failures" % failures)
	quit(1 if failures else 0)
