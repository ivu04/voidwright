extends SceneTree
## The white ships a player begins with: their rooms, doors and how hard they can be flown.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/ship_tests.gd

var failures := 0
var world := Node3D.new()


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	InputMap.add_action("run")
	root.add_child(world)
	_run.call_deferred()


func _run() -> void:
	for i in Starters.SMALL:
		print(Starters.NAMES[i])
		var s := Starters.make(i)
		world.add_child(s)
		s.refresh()
		strength(s)
		welding(s)
		await doors(s)
		await walk(s, i)
		await hard_flying(s)
		s.free()
	print("%d failures" % failures)
	quit(1 if failures else 0)


## In the shipyard's own test, with full tanks and storage.
func strength(s: Ship) -> void:
	var test := LoadTest.new(s)
	test.wait()
	var worst: float = test.part_load.max()
	check(LoadTest.grade(worst) != LoadTest.BAD, "the shipyard's test finds it strong enough (%d%% of what breaks a part)" % roundi(worst * 100.0))
	check(LoadTest.grade(test.joint_load.max()) != LoadTest.BAD, "and its joints (%d%%)" % roundi(test.joint_load.max() * 100.0))


func welding(s: Ship) -> void:
	s.weld_all()
	check(s.hinges.all.all(func(h: Hinge) -> bool: return not Ship.reached(h.a, s.links(s.hinges.all)).has(h.b)), "welding all of it leaves the doors free")


## Every door has a button on both sides, and either opens it. It closes by itself.
func doors(s: Ship) -> void:
	var leaders := s.hinges.all.filter(func(h: Hinge) -> bool: return h.leader == h)
	check(leaders.size() >= 1 and s.hinges.source, "%d doors with power" % leaders.size())
	for h: Hinge in leaders:
		var name: String = "%s at %s" % [h.buttons[0].setup.text if h.buttons else "?", h.a.xform.origin.snapped(Vector3.ONE * 0.1)]
		var way: Vector3 = h.a.xform.basis.y # it opens that way
		var sides := h.buttons.map(func(b: Part) -> float: return signf((b.xform.origin - h.a.xform.origin).dot(way)))
		check(sides.size() == 2 and sides[0] != sides[1], "%s has a button on both sides" % name)
		check(not s.lines.any(func(l: Dictionary) -> bool: return hangs_in(l.path, h.a.xform)), "and no cable or pipe across it")
		for button in h.buttons:
			s.hinges.press(button, true)
			await steps(6)
			s.hinges.press(button, false)
			await steps(180)
			var opened := h.angle
			await steps(420)
			check(opened > 89.0 and h.angle < 0.5, "either opens it, and it closes by itself (%d, %d degrees)" % [opened, h.angle])


## Whether a line runs through the opening of the door on this hinge.
func hangs_in(path: Array, hinge: Transform3D) -> bool:
	for k in path.size() - 1:
		for n in 41:
			var at: Vector3 = hinge.affine_inverse() * path[k].lerp(path[k + 1], n / 40.0)
			if at.z < -0.2 and at.z > -1.1 and absf(at.y) < 0.35 and at.x * signf(hinge.basis.x.y) > 0.1 and at.x * signf(hinge.basis.x.y) < 1.7:
				return true
	return false


## From space through a hatch into the seat, and to the machines at the stern.
func walk(s: Ship, index: int) -> void:
	if index == 0:
		await climb_in(s, Vector3(0, 0.4, 7.8), Vector3(-0.35, 0, 4.2), Vector3(-0.35, 0, 1.0))
	elif index == 1:
		await climb_in(s, Vector3(0, 0.8, 7.2), Vector3(0, 0, 2.4), Vector3(0, 0, 3.8))
	else:
		await climb_in(s, Vector3(0, 0.4, 6.0), Vector3(-0.45, 0, 2.5), Vector3(-0.45, 0, 1.2))


## These ships have one cabin, and their door is the stairs at the stern. `inside` is where
## one gets in to, and `machines` another place to walk to.
func climb_in(s: Ship, start: Vector3, inside: Vector3, machines: Vector3) -> void:
	var a := Astronaut.new()
	world.add_child(a)
	a.enter_world(s.to_global(start), s.to_global(Vector3(0, start.y, 0)), Vector3.UP)
	var door: Hinge = s.hinges.all.filter(func(h: Hinge) -> bool: return h.leader == h)[0]
	var knock := func() -> void: # from beyond the reach of the stairs
		var near: Part = door.buttons.filter(func(b: Part) -> bool: return b.xform.origin.distance_to(a._local) < Astronaut.REACH)[0]
		s.hinges.press(near, true)
		s.hinges.press(near, false)
		await steps(100)
	await knock.call()
	check(await go_to(a, s, inside), "someone gets in over the stairs %s" % a._local.snapped(Vector3.ONE * 0.1))
	check(a.grounded, "and stands on the floor")
	await steps(480)
	var seat: Part = s.of_type("seat")[0]
	check(await go_to(a, s, seat.xform.origin + Vector3(0, 0, 0.9)), "walks to the seat %s" % a._local.snapped(Vector3.ONE * 0.1))
	var way := s.to_global(seat.xform.origin) - a.eye()
	a._view = (s.global_basis * Basis.looking_at(Vector3.FORWARD)).orthonormalized()
	a._pitch = asin(way.normalized().dot(a._view.y))
	a.step(1.0 / 60.0, [s], Vector3.ZERO, 0.0)
	a.interact()
	check(a.flying() == s, "sits down and can fly")
	a.stand()
	check(await go_to(a, s, machines), "walks to the machines %s" % a._local.snapped(Vector3.ONE * 0.1))
	await go_to(a, s, inside)
	await knock.call()
	check(await go_to(a, s, start), "and out into space again %s" % a._local.snapped(Vector3.ONE * 0.1))
	a.free()


## Walks or floats there with the eyes on it. Opens the doors on the way as one would, from
## where the door does not swing.
func go_to(a: Astronaut, s: Ship, to: Vector3) -> bool:
	for n in 900:
		var left := to - a._local
		left.y = 0.0
		if left.length() < 0.25:
			for i in 20:
				a.step(1.0 / 60.0, [s], Vector3.ZERO, 0.0)
				await physics_frame
			return true
		a._view = (s.global_basis * Basis.looking_at(left.normalized(), Vector3.UP)).orthonormalized()
		var waits := false
		for h: Hinge in s.hinges.all:
			var middle := h.a.xform * Vector3(0, 0, -0.65)
			middle.y = 0.0
			if h.leader != h or Geometry3D.get_closest_point_to_segment(middle, a._local * Vector3(1, 0, 1), to * Vector3(1, 0, 1)).distance_to(middle) > 0.5 or a._local.distance_to(middle) > 2.4:
				continue
			if h.angle < 80.0:
				waits = true
				for button in h.buttons:
					var reached := button.xform.origin.distance_to(a._local) < Astronaut.REACH
					if reached and not PushButton.is_on(button):
						s.hinges.press(button, true)
						s.hinges.press(button, false)
						break
		a.step(1.0 / 60.0, [s], Vector3.ZERO if waits else Vector3.FORWARD * (1.0 if a.grounded else 0.35), 0.0)
		await physics_frame
	return false


## Full thrust while turning as hard as it can, every way, and then hard braking.
func hard_flying(s: Ship) -> void:
	var many := s.parts.size()
	var torn := [0]
	s.snapped.connect(func(_at: Vector3, _ship: Ship) -> void: torn[0] += 1)
	s.manned = true
	for push: Vector3 in [Vector3.FORWARD, Vector3.ZERO, Vector3.BACK]:
		for turn: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD, Vector3(1, 1, 1), Vector3(-1, 1, -1)]:
			s.move_input = push
			s.turn_input = turn
			await steps(75)
	s.move_input = Vector3.ZERO
	s.turn_input = Vector3.ZERO
	await steps(60)
	check(s.parts.size() == many and s.groups().size() == 1 and torn[0] == 0, "half a minute of the hardest flying breaks nothing (%d of %d parts, %d breaks)" % [s.parts.size(), many, torn[0]])
