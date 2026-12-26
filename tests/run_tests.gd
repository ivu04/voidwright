extends SceneTree
## Run with: godot --headless --path . -s tests/run_tests.gd

var failures := 0
var b_result := {}
var world: Node3D
var pieces: Array[Ship] = []
var errors := Errors.new()


## Counts script errors. They only stop one function here, but can crash the exported game.
class Errors extends Logger:
	var count := 0
	var _lock := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			_lock.lock()
			count += 1
			_lock.unlock()


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func spawn(ship: Ship, pos := Vector3.ZERO) -> Ship:
	ship.position = pos
	ship.split_off.connect(func(p: Ship) -> void:
		pieces.append(p)
		spawn(p, p.position))
	world.add_child(ship)
	return ship


func steps(n: int) -> void:
	for i in n:
		await physics_frame
		OS.delay_msec(4) # with --fixed-fps the structure checks still need time on their thread


func reset() -> void:
	for c in world.get_children():
		c.free()
	pieces.clear()


func beam_part(pos: Vector3, length: float, basis := Basis()) -> Part:
	return Part.create("beam", Transform3D(basis, pos), Vector3(0, 0, length))


func _initialize() -> void:
	OS.add_logger(errors)
	world = Node3D.new()
	root.add_child(world)
	await process_frame

	print("Building")
	var s := spawn(Shipyard.starter())
	check(s.groups().size() == 1, "starter ship is one connected piece (%d)" % s.groups().size())
	check(s.power_ratio == 1.0, "starter ship has enough power")
	check(absf(s.center_of_mass.x) < 0.2, "starter ship is roughly balanced")
	for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		check(s.thrust_along(Vector3(d)) > 100.0, "thrust along %s" % d)
	check(Shipyard.derelict().groups().size() == 1, "derelict is one piece")
	var copy := Ship.new()
	copy.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	check(copy.open_seams().is_empty(), "the starter ship comes fully welded")
	check(copy.parts.size() == s.parts.size() and copy.groups().size() == 1 and absf(copy.mass - s.mass) < 0.1, "blueprint survives save and load")
	copy.load_blueprint([{"t": "nope"}, 5, {"t": "beam", "p": [0, 0], "q": [], "s": 1}])
	check(copy.parts.is_empty(), "bad blueprint entries are skipped")
	copy.free()
	var a := beam_part(Vector3.ZERO, 4.0)
	check(Part.contact_points(a, beam_part(Vector3(0, 0.2, 0.7), 3.0, Basis(Vector3.UP, 0.6))).size() > 0, "beams join at an odd angle")
	check(Part.contact_points(a, beam_part(Vector3(0, 0.5, 0), 3.0)).is_empty(), "separate beams do not join")
	var ray := a.raycast(Vector3(0, 5, 1), Vector3.DOWN)
	check(ray.point.is_equal_approx(Vector3(0, 0.1, 1)) and ray.normal.is_equal_approx(Vector3.UP), "ray hits the beam's top")

	var b := Builder.new()
	world.add_child(b)
	b.open(s.to_blueprint())
	b.mirror = false
	for angle in [0.0, 15.0, 45.0, 75.0, 90.0]:
		for type in ["beam", "plate", "thruster"]:
			b.select(type)
			b.spin = Basis.from_euler(Vector3(deg_to_rad(angle), deg_to_rad(angle * 0.5), 0))
			b._target = b.ship.pick(Vector3(0, 9, 0.6), Vector3.DOWN)
			b._place = b.placement(b._target)
			var before := b.ship.parts.size()
			b.place()
			check(b.ship.parts.size() == before + 1, "there is room for a %s at %d degrees" % [type, int(angle)])
			check(b.ship.groups().size() >= 2, "%s only sits there until it is welded" % type) if angle == 0.0 else null
			b.ship.weld_all()
			check(b.ship.groups().size() == 1, "%s placed at %d degrees is welded on" % [type, int(angle)])
			b.undo()
	await holding(b)
	b.set_process(false)
	b._target = {}
	b.test_structure()
	while b.strength.is_empty():
		await process_frame
		b._finish_test()
	b_result = b.strength
	b.free()

	print("Flight")
	var built := s.parts.size()
	s.move_input = Vector3(0, 0, -1)
	await steps(60)
	check(s.linear_velocity.z < -5.0, "accelerates forward (%.1f m/s after 1 s)" % s.linear_velocity.z)
	check(s.angular_velocity.length() < 0.05, "flies straight")
	check(s.parts.size() == built and s.stress > 0.1 and s.stress < 1.0, "holds together at full thrust (load %d%%)" % int(s.stress * 100))
	s.move_input = Vector3.ZERO
	await steps(300)
	check(s.linear_velocity.length() < 0.5, "dampers stop it")
	s.turn_input = Vector3(0, 1, 0)
	await steps(60)
	check(s.parts.size() == built, "holds together in a turn")
	check(absf(s.angular_velocity.y - Ship.TURN_RATE) < 0.25, "turns at the commanded rate (%.2f)" % s.angular_velocity.y)

	s.turn_input = Vector3.ZERO
	await steps(120)
	check(s.angular_velocity.length() < 0.05, "stops turning (%.3f)" % s.angular_velocity.length())
	check(s.gyro_limit() / s.inertia.y < s.turn_along(Vector3.UP) * 0.3, "gyros are weak (%.2f) next to thrusters (%.2f rad/s²)" % [s.gyro_limit() / s.inertia.y, s.turn_along(Vector3.UP)])
	for part in s.parts.duplicate():
		if part.type == "thruster":
			s.remove_part(part)
	s.refresh()
	check(s.thrust_along(Vector3.FORWARD) == 0.0 and s.turn_along(Vector3.UP) == 0.0, "no thrusters means no hidden push")

	print("Shapes")
	var cube := Convex.from_box(AABB(-Vector3.ONE, Vector3.ONE * 2.0))
	var corner := cube.clip(Plane(Vector3.ONE.normalized(), 0.0))
	check(absf(corner.volume - 4.0) < 0.001, "a cube cut through the middle has half the volume (%.3f)" % corner.volume)
	var sum := 0.0
	for g in Convex.voronoi([cube], PackedVector3Array([Vector3(0.1, 0, 0), Vector3(-0.5, 0.3, 0.2), Vector3(0.4, -0.6, 0.1), Vector3(0, 0.2, -0.7)])):
		for c0: Convex in g:
			sum += c0.volume
	check(absf(sum - 8.0) < 0.01, "shards add up to the whole (%.3f of 8)" % sum)

	print("Beams")
	for look: Array in [["beam", Vector3(0, 0, 0.4)], ["beam", Vector3(0, 0, 12)], ["corner", Vector3(0, 0.8, 3)], ["corner", Vector3(0, 2, 0.5)], ["angled", Vector3.ZERO]]:
		var whole := Part.create(look[0], Transform3D(), look[1])
		check(whole.bounds.grow(0.006).encloses(whole.mesh().get_aabb()), "the bars of a %s stay inside it, %s" % [look[0], whole.size])
	var truss := beam_part(Vector3.ZERO, 4.0)
	check(truss.mesh() == beam_part(Vector3.UP, 4.0).mesh(), "beams of one size share a mesh")
	var metal := func(some: Array[Part]) -> float: # square metres of it to see
		var area := 0.0
		for p in some:
			var points: PackedVector3Array = p.surface()[Mesh.ARRAY_VERTEX]
			for i in range(0, points.size(), 3):
				area += (points[i + 1] - points[i]).cross(points[i + 2] - points[i]).length() / 2.0
		return area
	var all: float = metal.call([truss] as Array[Part])
	var remains: Array[Part] = truss.shatter(Vector3(0.1, 0, 0), 0.5, 5)
	remains.append_array(truss.fragments())
	var seen: float = metal.call(remains)
	check(remains.size() > 3 and seen > all * 0.85 and seen < all * 1.05, "a cracked one still shows its bars (%.2f of %.2f m²)" % [seen, all])
	truss = beam_part(Vector3.ZERO, 4.0)
	for i in 3:
		truss.burn(Vector3(0.08, 0.08, 0), 110.0, 0.15)
	truss.finish()
	var surface := truss.surface()
	var gap := INF
	var glow := 0.0
	for i in surface[Mesh.ARRAY_VERTEX].size():
		gap = minf(gap, surface[Mesh.ARRAY_VERTEX][i].distance_to(Vector3(0.08, 0.08, 0)))
		glow = maxf(glow, surface[Mesh.ARRAY_TEX_UV][i].x)
	check(truss.fragments().size() == 1 and gap > 0.04 and glow > 0.5, "shots take a bite out of a rod (%.2f m) and leave its ends hot (%.2f)" % [gap, glow])
	var lump: Array[Convex] = [Convex.from_box(AABB(Vector3.ONE * -0.02, Vector3.ONE * 0.04))]
	check(truss.visible() and not truss.piece(lump, {}).visible(), "between the bars there is nothing")

	print("Destruction")
	reset()
	var plate := Ship.new()
	plate.add_part(Part.create("plate", Transform3D(), Vector3(4, 0, 4)))
	plate.refresh()
	spawn(plate)
	var m := plate.mass
	plate.hit(Vector3.ZERO, 110.0, 0.4)
	check(plate.mass < m and plate.parts.size() == 1 and pieces.is_empty(), "a shot leaves a hole in a plate (%.2f to %.2f)" % [m, plate.mass])
	check(plate.parts[0].distance_to(Vector3.ZERO) > 0.05, "the hole is where it was hit")
	reset()
	var beam := Ship.new()
	beam.add_part(beam_part(Vector3.ZERO, 6.0))
	beam.refresh()
	spawn(beam)
	beam.angular_velocity = Vector3(0, 1, 0)
	await steps(1)
	for i in 4:
		beam.hit(beam.to_global(Vector3(0, 0, 0.5)), 110.0, 0.4)
	check(pieces.size() == 1, "a beam is cut in two")
	if pieces.size() == 1:
		var p := beam.mass * beam.linear_velocity + pieces[0].mass * pieces[0].linear_velocity
		check(p.length() < 1.0, "spinning halves fly apart in opposite directions")
	reset()
	var pane := Ship.new()
	pane.add_part(Part.create("plate", Transform3D(), Vector3(4, 0, 4)))
	pane.refresh()
	spawn(pane)
	m = pane.mass
	var loose := [0]
	pane.debris.connect(func(_m: Mesh, _t: Transform3D, _v: Vector3) -> void: loose[0] += 1)
	pane.shatter(Vector3.ZERO, 0.9, 4.0)
	var slanted := 0
	for piece in [pane] + pieces:
		for part in piece.parts:
			check(part.chunks.is_empty(), "crash damage makes no voxels")
			for solid in part.solids:
				slanted += 0 if solid.is_box else 1
	check(pieces.size() + loose[0] > 3 and slanted > 3, "a crash leaves jagged shards (%d bodies, %d bits)" % [pieces.size(), loose[0]])
	reset()
	var joined := Ship.new()
	joined.add_part(beam_part(Vector3.ZERO, 4.0))
	joined.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(0, 0.6, 1.2))))
	joined.refresh()
	spawn(joined)
	joined.welds.clear()
	joined._after_loss()
	check(pieces.size() == 1, "losing its welds sets a part adrift")
	reset()
	s = spawn(Shipyard.starter())
	await steps(2)
	var count := s.parts.size()
	m = s.mass
	var began := Time.get_ticks_usec()
	for i in 12:
		s.hit(s.to_global(Vector3(-0.95, 0.95, 1.2)), 110.0, 0.4)
	await steps(30)
	print("  time: explosion %.1f ms over 30 steps" % ((Time.get_ticks_usec() - began) / 1000.0))
	var blown := Time.get_ticks_msec()
	while Time.get_ticks_msec() - blown < 20000: # a busy computer needs longer, and steps are faster than real time here
		if s._blasts.is_empty() and not s._working() and pieces.size() > 3 and s.mass < m * 0.94: # the last pieces only come off once the strength check is done
			break
		await steps(1)
	check(s.mass < m * 0.94 and pieces.size() > 3 and pieces.size() < 60, "a reactor explosion tears the ship up (%d parts to %d, %d pieces)" % [count, s.parts.size(), pieces.size()])
	reset()
	s = spawn(Shipyard.starter(), Vector3(0, 0, 40))
	var rock := spawn(Shipyard.asteroid(6.0, 3))
	await steps(20)
	m = s.mass
	s.dampers = false
	s.linear_velocity = Vector3(0, 0, -40)
	await steps(120)
	check(not is_instance_valid(s) or s.mass < m, "a 40 m/s crash does damage")
	reset()
	rock_breaks()
	rock = spawn(Shipyard.asteroid(7.0, 5))
	var t := Time.get_ticks_usec()
	rock.hit(Vector3(0, 7, 0), 110.0, 0.4)
	print("  time: asteroid hit %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	var d := spawn(Shipyard.derelict(), Vector3(60, 0, 0))
	t = Time.get_ticks_usec()
	d.hit(d.to_global(Vector3(2.35, 0, -14.5)), 110.0, 0.4)
	d.hit(d.to_global(Vector3(2.35, 0.3, -14.5)), 110.0, 0.4)
	print("  time: derelict two hits %.1f ms, %d parts, %d welds" % [(Time.get_ticks_usec() - t) / 1000.0, d.parts.size(), d.welds.size()])

	t = Time.get_ticks_usec()
	d.shatter(d.to_global(Vector3(2.35, 0, -8.7)), 1.5, 5.0)
	print("  time: derelict crash %.1f ms, %d pieces" % [(Time.get_ticks_usec() - t) / 1000.0, pieces.size()])
	print("Welds")
	reset()
	var low := beam_part(Vector3.ZERO, 4.0)
	var high := beam_part(Vector3(0, 0.2, 0), 4.0)
	var seam := Weld.seams(low, high)
	check(seam.size() == 4 and absf(seam.reduce(func(sum: float, e: Array) -> float: return sum + e[0].distance_to(e[1]), 0.0) - 8.4) < 0.01, "a seam follows the outline of the contact")
	check(Weld.seams(low, beam_part(Vector3(0, 0.5, 0), 4.0)).is_empty(), "separate beams have no seam")
	var bench := Ship.new()
	bench.add_part(low)
	bench.add_part(high, false)
	bench.refresh()
	spawn(bench)
	check(bench.groups().size() == 2 and bench.open_seams().size() == 2, "parts are loose until they are welded")
	var gun := Welder.new()
	world.add_child(gun)
	var strong := []
	gun.step(bench, Vector3(0.1, 0.1, -0.6), false, 0.02)
	check(gun.ok, "the ball is green on a beam")
	for i in 121:
		gun.step(bench, Vector3(0.102, 0.1, -0.6 + 0.01 * i), true, 0.02)
		if i % 60 == 0 and i > 0:
			strong.append(Structure.from_parts(bench.parts, bench.welds).joint_count[0])
	gun.step(bench, Vector3(0.1, 0.1, 0.6), false, 0.02)
	check(gun.first == Welder.NOWHERE and absf(bench.weld_length() - 1.2) < 0.02 and bench.welds.size() < 8, "holding and moving draws a weld (%d pieces, %.2f m)" % [bench.welds.size(), bench.weld_length()])
	check(bench.groups().size() == 1 and strong[1] > strong[0] * 1.9 and strong[1] < strong[0] * 2.1, "twice the weld holds twice as much (%.1f, %.1f)" % strong)
	var laid := bench.weld_length()
	for held: bool in [true, false]:
		gun.step(bench, Vector3(-0.1, 0.1, -1), held, 0.02)
	check(gun.first.distance_to(Vector3(-0.1, 0.1, -1)) < 0.01 and bench.weld_length() == laid, "one click sets the first point")
	gun.step(bench, Vector3(-0.1, 0.1, 1.5), true, 0.02)
	gun.step(bench, Vector3(-0.1, 0.1, 1.5), false, 0.02)
	check(gun.first == Welder.NOWHERE and absf(bench.weld_length() - laid - 2.5) < 0.01, "the next click welds the whole line")
	laid = bench.weld_length()
	for held: bool in [true, false, true, false]:
		gun.step(bench, Vector3(-0.1, 0.1, -1), held, 0.02)
	for held: bool in [true, false]:
		gun.step(bench, Vector3(-0.1, 0.1, 1.5), held, 0.02)
	check(absf(bench.weld_length() - laid) < 0.03, "welding the same line again adds nothing")
	gun.step(bench, Welder.NOWHERE, false, 0.02)
	gun.cancel()
	gun.thicken(2)
	for z: float in [-0.5, 0.0]:
		for held: bool in [true, false]:
			gun.step(bench, Vector3(-0.1, 0.1, z), held, 0.02)
	check(absf(bench.weld_length() - laid) < 0.1 and bench.welds.any(func(w: Dictionary) -> bool: return w.r > 0.025), "a thicker one takes its place")
	check(Weld.plan(bench.parts, Vector3(3, 0, 0), Vector3(3, 0, 0), 0.02).is_empty(), "no weld in empty space")
	check(Weld.plan(bench.parts, Vector3(0.1, 0, 0), Vector3(-0.1, 0, 0), 0.02).is_empty(), "no weld through the inside of a beam")
	var rack := Ship.new()
	for part: Part in [beam_part(Vector3(0, 0, 0), 2.0), beam_part(Vector3(1.0, 0, 0), 2.0), Part.create("plate", Transform3D(Basis(), Vector3(0.5, 0.15, 0.5)), Vector3(3, 0, 1)), Part.create("plate", Transform3D(Basis(), Vector3(0.5, 0.15, -0.5)), Vector3(3, 0, 1))]:
		rack.add_part(part, false)
	check(Weld.plan(rack.parts, Vector3(0.5, 0.1, -0.4), Vector3(0.5, 0.1, 0.4), 0.02).is_empty(), "no weld between two plates")
	check(Weld.plan(rack.parts, Vector3(0.1, 0.1, 0.3), Vector3(0.9, 0.1, 0.3), 0.02).is_empty(), "no weld that leaves the beam halfway")
	check(Weld.main_seams(rack.parts[2], rack.parts[3]).size() > 0 and rack.open_seams().all(func(e: Array) -> bool: return Weld.is_beam(e[2])), "the yard only offers seams on beams")
	rack.put_welds(Weld.plan(rack.parts, Vector3(0.1, 0.1, -0.8), Vector3(0.1, 0.1, 0.8), 0.02), [], 0.0)
	check(rack.groups().size() == 2 and rack.groups()[0].size() == 3 and absf(rack.weld_length() - 1.6) < 0.15, "one weld on one beam holds two plates")
	rack.free()
	var again := Ship.new()
	again.load_blueprint(JSON.parse_string(JSON.stringify(bench.to_blueprint())))
	check(again.welds.size() == bench.welds.size() and absf(again.weld_length() - bench.weld_length()) < 0.001, "welds survive save and load")
	again.load_blueprint(bench.to_blueprint().filter(func(e: Dictionary) -> bool: return e.has("t")))
	check(again.groups().size() == 1 and again.open_seams().is_empty(), "ships saved before welds come welded")
	again.free()
	bench.welds = [Weld.make(low, high, Vector3(0.1, 0.1, -1), Vector3(0.1, 0.1, 1))]
	bench._cut_welds([[Vector3(0.1, 0.1, 0), 0.2, 0.2]])
	check(bench.welds.size() == 2 and bench.weld_length() < 1.8 and bench.weld_length() > 1.4, "damage cuts a weld in two (%.2f m left)" % bench.weld_length())
	bench.unweld(Vector3(0.1, 0.1, 0.5))
	bench.unweld(Vector3(0.1, 0.1, -0.5))
	bench._after_loss()
	check(pieces.size() == 1 and bench.parts.size() + pieces[0].parts.size() == 2, "without welds they come apart")
	pieces[0].linear_velocity = Vector3(0, 0.2, 0)
	bench.linear_velocity = Vector3.ZERO
	var momentum: Vector3 = pieces[0].linear_velocity * pieces[0].mass
	bench.absorb(pieces[0])
	check(bench.parts.size() == 2 and (bench.linear_velocity * bench.mass - momentum).length() < 0.01, "a loose piece can be taken back")
	bench.put_welds(Weld.plan(bench.parts, Vector3(0.1, 0.1, 0), Vector3(0.1, 0.1, 0.4), 0.02), [], 0.0)
	bench.refresh()
	check(bench.groups().size() == 1, "and welded on again")
	gun.free()
	await steps(5)
	for metres: float in [0.05, 1.6]:
		reset()
		s = Ship.new()
		s.add_part(beam_part(Vector3.ZERO, 6.0, Basis(Vector3.UP, PI / 2.0)))
		s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, 0.5, 0))))
		s.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(0, -0.6, 0))))
		var motor := Part.create("thruster", Transform3D(Basis(), Vector3(0, 0, 0.6)))
		s.add_part(motor, false)
		var left := metres
		for e: Array in Weld.seams(s.parts[0], motor):
			var part_of := minf(left / e[0].distance_to(e[1]), 1.0)
			if part_of > 0.0:
				s.welds.append(Weld.make(s.parts[0], motor, e[0], e[0].lerp(e[1], part_of)))
			left -= e[0].distance_to(e[1]) * part_of
		s.refresh()
		spawn(s)
		s.cruise = 1.0
		await steps(60)
		check((pieces.size() > 0) == (metres < 1.0), "an engine on %.2f m of weld %s" % [metres, "breaks off" if metres < 1.0 else "holds"])
	print("Structure")
	reset()
	# A cantilever: the textbook answer is stress = force * arm / (width^3 / 6).
	var arm := Ship.new()
	arm.add_part(Part.create("rock", Transform3D(Basis(), Vector3(0, 0, 0))))
	arm.add_part(beam_part(Vector3(0, 0, -2.5), 4.0))
	arm.refresh()
	var c := Structure.from_parts(arm.parts, arm.welds)
	c.masses[0] = 1e6
	c.spins[0] = Vector3.ONE * 1e7
	c.masses[1] = 0.001
	c.spins[1] = Vector3.ONE * 0.001
	c.forces[1] = Vector3(0, 100, 0)
	c.solve()
	var section: float = c.part_load[1] * c.strengths[1]
	# Load at the middle (2 m from the wall); the worst inner cut is at 0.3 m.
	var expected := 100.0 * 1.7 / (0.2 ** 3 / 6.0)
	print("  cantilever stress %.0f, by hand %.0f, cut at %s" % [section, expected, c.part_cut[1]])
	check(absf(section - expected) < expected * 0.05, "beam stress matches the hand calculation")
	check((c.joint_force[0].abs() - Vector3(0, 100, 0)).length() < 1.0, "the joint carries the whole load")
	arm.free()
	s = Ship.new()
	s.add_part(beam_part(Vector3.ZERO, 12.0, Basis(Vector3.UP, PI / 2.0)))
	s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, 0.5, 0))))
	s.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(0, -0.6, 0))))
	s.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(0, -0.6, 1.4))))
	for x in [-5.6, 5.6]:
		s.add_part(Part.create("thruster", Transform3D(Basis(), Vector3(x, 0, 0.6))))
	s.refresh()
	spawn(s)
	count = s.parts.size()
	s.move_input = Vector3(0, 0, -1)
	await steps(20)
	print("  engines on a long thin arm: load %d%%, power %.2f" % [int(s.stress * 100), s.power_ratio])
	await steps(100)
	check(pieces.size() > 0, "an overloaded arm snaps (%d pieces)" % pieces.size())

	print("  shipyard test of the starter ship: ", b_result)
	print("Astronaut")
	reset()
	s = spawn(Shipyard.starter())
	var a2 := Astronaut.new()
	world.add_child(a2)
	a2.enter_world(Vector3(-0.2, -7, -1.9), Vector3(-0.2, 0.1, -1.9))
	var live := func(n: int, move: Vector3) -> void:
		for i in n:
			await physics_frame
			a2.step(1.0 / 60.0, [s] + pieces.filter(func(p: Variant) -> bool: return is_instance_valid(p)), move, 0.0)
	await live.call(150, Vector3(0, 0, -0.35))
	check(a2._local.y > -1.7 and a2._local.y < 1.6, "flies in through the doorway (%s)" % a2._local)
	var settled := a2._local
	await live.call(60, Vector3.ZERO)
	s.cruise = 0.6
	await live.call(150, Vector3.ZERO)
	check(a2.grounded, "thrust puts the feet on the deck")
	check(absf(a2._local.z - (-0.9 - 0.83)) < 0.08, "stands on the upper deck (z %.2f)" % a2._local.z)
	check(a2.weight.length() > 5.0, "feels %.1f m/s² of weight" % a2.weight.length())
	settled = a2._local
	await live.call(120, Vector3.ZERO)
	check(a2._local.distance_to(settled) < 0.05, "stands still while the ship speeds up to %.0f m/s" % s.linear_velocity.length())
	s.turn_input = Vector3(0, 0, 0.3)
	settled = a2._local
	await live.call(120, Vector3.ZERO)
	check(a2._local.distance_to(settled) < 0.15, "stays put while the ship rolls")
	s.turn_input = Vector3.ZERO
	s.cruise = 0.0
	await live.call(200, Vector3.ZERO)
	check(a2._local.abs().x < 1.7 and a2._local.abs().y < 1.7 and a2._local.z > -3.5, "still aboard after braking (%s)" % a2._local)
	for p in s.parts:
		if p.type == "seat":
			a2.target = {"part": p}
	a2.ship = s
	a2.interact()
	check(a2.flying() == s, "sits down and has control")
	await live.call(5, Vector3.ZERO)
	a2.interact()
	check(not a2.seated() and a2.ship == s, "gets up again")

	print("Hand tools")
	for id: String in Items.TOOLS:
		if id == "paintgun": # plain metal, and the colour that is in it
			check(not Items.meshes(id).is_empty(), "the paintgun has its shape")
			continue
		var skins := Items.meshes(id).map(func(m: Mesh) -> Material: return m.surface_get_material(0))
		check(skins.all(func(m: Material) -> bool: return m is ORMMaterial3D and m.albedo_texture and m.orm_texture and m.normal_texture and m.emission_texture), "the %s has its pictures" % id)
	reset()
	var sheet := Ship.new()
	sheet.add_part(Part.create("plate", Transform3D(), Vector3(2, 0, 2)))
	sheet.add_part(Part.create("glass", Transform3D(Basis(), Vector3(4, 0, 0)), Vector3(1, 0, 1)))
	spawn(sheet)
	# Sweep the laser slowly across the plate, right through.
	var last := Vector3(-1.1, 0.04, 0)
	for i in 40:
		var next := Vector3(-1.1 + 2.2 * (i + 1) / 40.0, 0.04, 0)
		for depth in [0.04, -0.02]:
			sheet.cut([Vector3(last.x, depth, 0), Vector3(next.x, depth, 0)], Tools.LASER_DAMAGE, 1.0, Tools.LASER_WIDTH)
		last = next
	await steps(3)
	var halves := 0
	for b2: Ship in [sheet] + pieces:
		for p in b2.parts:
			if p.type == "plate" and p.mass() > 1.0:
				halves += 1
				check(not p.chunks.is_empty(), "the cut edge is made of voxels")
	var window: Part = sheet.parts.filter(func(p: Part) -> bool: return p.type == "glass")[0] if sheet.parts.any(func(p: Part) -> bool: return p.type == "glass") else null
	var glass_ship := sheet
	for other in pieces:
		for p in other.parts:
			if p.type == "glass":
				window = p
				glass_ship = other
	var pieces_before := pieces.size()
	glass_ship.cut([window.center()], Tools.LASER_DAMAGE, 1.0, Tools.LASER_WIDTH)
	check(not window.chunks.is_empty() and pieces.size() == pieces_before, "the laser melts a hole in glass without shattering it")
	check(halves == 2, "the laser cuts a plate in two (%d)" % halves)
	reset()
	s = spawn(Shipyard.derelict())
	var had := s.parts.size()
	var on := {"part": s.parts.filter(func(p: Part) -> bool: return p.type == "plate")[0]}
	var strike_time := Time.get_ticks_usec()
	s.shatter(s.global_transform * on.part.center(), Tools.HAMMER_RADIUS, Tools.HAMMER_FORCE, Tools.HAMMER_SHARDS)
	print("  time: hammer %.1f ms" % ((Time.get_ticks_usec() - strike_time) / 1000.0))
	var voxels := 0
	for p in s.parts:
		voxels += p.chunks.size()
	check(s.parts.size() != had or not pieces.is_empty() or s.parts.any(func(p: Part) -> bool: return not p.whole), "the hammer breaks a %s" % on.part.type)
	check(voxels == 0, "the hammer leaves shards and no voxels")

	print("Marks left by shots")
	reset()
	var wall := Ship.new()
	wall.add_part(Part.create("armor", Transform3D(), Vector3(3, 0, 3)))
	spawn(wall)
	for k in 3:
		wall.hit(Vector3(0, 0.08, 0), 110.0, 0.4)
	var first := {}
	for spot in wall.parts[0].chunks:
		var chunk: Chunk = wall.parts[0].chunks[spot]
		first[spot] = [chunk.hp.duplicate(), chunk.scorch.duplicate(), chunk.heat.duplicate()]
	await steps(10)
	wall.hit(Vector3(0.3, 0.08, 0.1), 110.0, 0.4)
	var kept := not first.is_empty()
	for spot in first:
		var chunk: Chunk = wall.parts[0].chunks.get(spot)
		for i in first[spot][0].size():
			kept = kept and (first[spot][0][i] > 0.0 or chunk == null or chunk.hp[i] <= 0.0)
		if chunk:
			for i in first[spot][1].size():
				kept = kept and chunk.scorch[i] >= first[spot][1][i] and chunk.heat[i] >= first[spot][2][i]
	check(kept, "a second shot beside a hole leaves the hole and its burn mark alone")

	print("Slanted parts")
	reset()
	var wedge := Part.create("triangle", Transform3D(), Vector3(2, 0.6, 3))
	check(absf(wedge.mass() - 2.0 * 0.6 * 3.0 / 2.0 * 8.0) < 0.01, "a thick triangle has half the material of a block (%.2f)" % wedge.mass())
	check(Parts.legal_size("plate", Vector3(1, 0.5, 1)).y > 0.45 and Parts.legal_size("armor", Vector3(1, 0.5, 1)).y < 0.25, "plates can be made thicker, armor can't")
	for run: float in [0.6, 1.4, 5.0]:
		var ramp := Part.create("angled", Transform3D(), Vector3(0, 0, run))
		check(absf(ramp.size.y - 0.2 - (run - 0.4)) < 0.001, "a %.1f m angled beam climbs at 45 degrees" % run)
		var length := 0.4 + (run - 0.4) * sqrt(2.0)
		check(absf(ramp.mass() - length * 0.04 * 12.0) < 0.02 * length, "  and keeps its thickness (%.2f)" % ramp.mass())
	for shape: Vector2 in [Vector2(0.5, 0.5), Vector2(1.2, 1.2), Vector2(0.8, 3.0), Vector2(5.0, 0.6)]:
		var bent := Part.create("corner", Transform3D(), Vector3(0, shape.x, shape.y))
		var whole_length := 0.4 + (shape - Vector2.ONE * 0.3).length()
		check(bent.solids.size() == 3 and absf(bent.mass() - whole_length * 0.04 * 12.0) < 0.05 * whole_length, "an angled beam of %.1f x %.1f m keeps its thickness (%.2f)" % [shape.x, shape.y, bent.mass()])
		check(bent.bounds.size.is_equal_approx(Vector3(0.2, shape.x, shape.y)), "  and fills its size")
		var around := Ship.new()
		around.add_part(bent)
		around.add_part(beam_part(Vector3(0, shape.x / 2.0 - 0.1, shape.y / 2.0 + 1.0), 2.0))
		around.add_part(beam_part(Vector3(0, -shape.x / 2.0 - 1.0, 0.1 - shape.y / 2.0), 2.0, Basis(Vector3.RIGHT, PI / 2.0)))
		var middle: Vector3 = (Vector3(0, shape.x / 2.0 - 0.1, shape.y / 2.0 - 0.2) + Vector3(0, 0.2 - shape.x / 2.0, 0.1 - shape.y / 2.0)) / 2.0
		check(around.groups().size() == 1 and not Weld.plan(around.parts, middle + Vector3(0.1, 0, 0), middle + Vector3(0.1, 0, 0), 0.02).is_empty(), "  joins beams at both ends, and takes welds on its slant")
		around.free()
	var ramp_ship := Ship.new()
	ramp_ship.add_part(Part.create("angled", Transform3D(), Vector3(0, 0, 1.4)))
	ramp_ship.add_part(beam_part(Vector3(0, 0.5, 2.7), 4.0))
	ramp_ship.add_part(beam_part(Vector3(0, -0.5, -2.7), 4.0))
	ramp_ship.add_part(Part.create("triangle", Transform3D(Basis(), Vector3(1.1, 0.5, 2.5)), Vector3(2, 0.1, 2)))
	ramp_ship.refresh()
	check(ramp_ship.groups().size() == 1, "angled beams and triangles join on")
	var hand := Transform3D(Basis.from_euler(Vector3(0.4, 0.3, 0.2)), Vector3(3, 1, 2))
	var left := Part.create("triangle", hand, Vector3(2, 0.4, 1))
	var right := Part.create("triangle", Parts.mirrored("triangle", hand), Vector3(2, 0.4, 1))
	var same := true
	for solid in left.solids:
		for p: Vector3 in solid.corners():
			same = same and right.distance_to(left.xform * p * Vector3(-1, 1, 1)) < 0.001
	check(same, "a mirrored triangle is a true mirror image")
	spawn(ramp_ship)
	ramp_ship.hit(Vector3(1.0, 0.5, 2.9), 200.0, 0.4)
	check(ramp_ship.parts.any(func(p: Part) -> bool: return p.type == "triangle" and not p.chunks.is_empty()), "a triangle burns like a plate")

	print("Engines on plates")
	for frame in [false, true]:
		reset()
		var tug := Ship.new()
		tug.add_part(Part.create("plate", Transform3D(Basis.from_euler(Vector3(PI / 2.0, 0, 0)), Vector3(0, 0, 0.05)), Vector3(3, 0, 3)))
		tug.add_part(Part.create("core", Transform3D(Basis(), Vector3(-0.9, 0, -0.4))))
		tug.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(0.9, 0, -0.7))))
		if frame:
			tug.add_part(beam_part(Vector3(0, 0, 0.2), 3.0, Basis(Vector3.UP, PI / 2.0)))
		tug.add_part(Part.create("thruster", Transform3D(Basis(), Vector3(0, 0, 0.8 if frame else 0.6))))
		tug.refresh()
		spawn(tug)
		var engine: Part = tug.parts[-1]
		check(tug.on_frame(engine) == frame, "the shipyard sees if an engine has a beam")
		tug.dampers = false
		tug.move_input = Vector3(0, 0, -1)
		await steps(60)
		if frame:
			check(tug.parts.has(engine), "an engine on a beam holds (load %d%%)" % int(tug.stress * 100))
		else:
			check(tug.groups().size() > 1 or not tug.parts.has(engine), "an engine on a bare plate is not held by anything")
	check(Shipyard.frigate().groups().size() == 1, "the frigate is one piece")

	print("Damage on a worker thread")
	reset()
	seed(3)
	var now_ship := spawn(Shipyard.frigate())
	var soon_ship := spawn(Shipyard.frigate(), Vector3(80, 0, 0))
	for each: Ship in [now_ship, soon_ship]:
		each.dampers = false
	var marks: Array[Vector3] = []
	for p in now_ship.parts:
		if p.type in ["beam", "plate"] and marks.size() < 12:
			marks.append(p.center())
	for at in marks:
		now_ship.hit(now_ship.to_global(at), 110.0, 0.4)
		soon_ship.hit_soon(at, 110.0, 0.4)
	for i in 600: # the worker needs real time, more of it on a busy computer
		await steps(1)
		if not soon_ship._working() and soon_ship._burns.is_empty() and soon_ship._stale.is_empty():
			break
	check(not soon_ship._working() and soon_ship._burns.is_empty() and soon_ship._stale.is_empty(), "queued hits are all worked out")
	var rest := [0.0, 0.0]
	for each: Ship in pieces + [now_ship, soon_ship]:
		rest[0 if each.global_position.x < 40.0 else 1] += each.mass
	check(absf(rest[0] - rest[1]) < rest[0] * 0.02, "and remove the same material as direct ones (%.0f, %.0f)" % rest)
	for p in soon_ship.parts:
		if p.type == "reactor":
			soon_ship.hit_soon(p.center(), 5000.0, 0.5)
			break
	for i in 60: # keep hitting it while it blows up
		if is_instance_valid(soon_ship) and not soon_ship.parts.is_empty():
			soon_ship.hit_soon(soon_ship.parts[i % soon_ship.parts.size()].center(), 110.0, 0.4)
			soon_ship.shatter(soon_ship.to_global(soon_ship.parts[0].center()), 0.5, 3.0) if i % 20 == 0 else null
		await steps(1)
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < 20000:
		await steps(1)
		if not is_instance_valid(soon_ship) or (soon_ship._blasts.is_empty() and not soon_ship._working()):
			break
	check(not is_instance_valid(soon_ship) or soon_ship._blasts.is_empty(), "a reactor blows up in the middle of a barrage")
	var orphans := 0
	for each: Ship in pieces + [soon_ship]:
		if is_instance_valid(each):
			for b2 in each.welds:
				orphans += 0 if each.parts.has(b2.a) and each.parts.has(b2.b) else 1
	check(orphans == 0, "no weld holds a part that is gone")

	print("Pistol")
	reset()
	var target_ship := Ship.new()
	target_ship.add_part(Part.create("plate", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), Vector3(3, 0, 3)))
	target_ship.refresh()
	var range_flight := Flight.new()
	world.add_child(range_flight)
	range_flight._space.add_child(target_ship)
	var full_mass := target_ship.mass
	var shooter := Transform3D(Basis(), Vector3(0, 0, 5))
	range_flight.fire_bullet(shooter.origin, Vector3.FORWARD, Vector3.ZERO, shooter.origin)
	check(range_flight._shots.size() == 1, "a bullet is on its way")
	for i in 20:
		range_flight._move_shots(1.0 / 60.0)
		await steps(1)
	var gone := full_mass - target_ship.mass
	check(range_flight._shots.is_empty() and gone > 0.0 and gone < full_mass * 0.01, "it leaves a small hole (%.3f of %.0f kg)" % [gone, full_mass])
	check(target_ship.linear_velocity.z < 0.0, "and pushes what it hits")
	range_flight.free()

	print("Drifting in the suit")
	reset()
	var drifter := Astronaut.new()
	world.add_child(drifter)
	for beside: Ship in [null, spawn(bench_ship())]:
		var near := [] if beside == null else [beside]
		var pace := Vector3.ZERO
		if beside:
			beside.dampers = false
			beside.linear_velocity = Vector3(0, 0, -5)
			await steps(2)
			drifter.enter_world(beside.world_center() + Vector3(0, beside.radius() + 3.0, 0), beside.world_center())
			pace = beside.linear_velocity
		var off := func() -> float: return (drifter.velocity - pace).length()
		drifter.velocity = pace
		for i in 30:
			drifter.step(1.0 / 60.0, near, Vector3(1, 0, 0), 0.0)
		var fast: float = off.call()
		for i in 60:
			drifter.step(1.0 / 60.0, near, Vector3.ZERO, 0.0)
		check(fast > 4.0 and absf(off.call() - fast) < 0.01, "you drift on after letting go of the keys (%.1f m/s)" % off.call())
		drifter.dampers = true
		drifter.step(1.0 / 60.0, near, Vector3.ZERO, 0.0)
		check(drifter.jetting == 1 and off.call() < fast, "the dampers fire the jets against it")
		for i in 60:
			drifter.step(1.0 / 60.0, near, Vector3.ZERO, 0.0)
		check(off.call() < 0.06 and drifter.jetting == 0, "until you hang still%s" % (" beside the ship" if beside else ""))
		drifter.dampers = false
	drifter.enter_world(Vector3(500, 0, 0), Vector3(500, 0, -10), Vector3.UP)
	drifter.dampers = true
	drifter.velocity = Vector3(0, 4, 0)
	for i in 60:
		drifter.step(1.0 / 60.0, [], Vector3(1, 0, 0), 0.0)
	check(drifter.velocity.x > 11.0 and absf(drifter.velocity.y) < 0.06, "you still speed up where you steer, and stop in the other directions (%s)" % drifter.velocity)
	drifter.dampers = false
	drifter.velocity = Vector3(0, 4, 0)
	drifter.step(1.0 / 60.0, [], Vector3.ZERO, 0.0)
	check(is_equal_approx(drifter.velocity.y, 4.0), "with the dampers off you drift again")
	drifter.jetpack = false
	drifter.dampers = true
	drifter.step(1.0 / 60.0, [], Vector3(1, 0, 0), 1.0)
	check(is_equal_approx(drifter.velocity.y, 4.0) and is_zero_approx(drifter.velocity.x) and drifter.jetting == 0, "with the jetpack off nothing fires, and you drift on")
	drifter.free()

	print("Sound")
	reset()
	var sound := Sound.new()
	world.add_child(sound)
	var names: Array = Sound.LOOPS.duplicate()
	for n: String in ["ignite", "railgun", "rock", "glass", "blast", "blast_big", "place", "remove", "tick"]:
		names.append(n)
	for n: String in Sound.VARIANTS:
		for i in Sound.VARIANTS[n]:
			names.append(n + str(i + 1))
	var man := Astronaut.new()
	world.add_child(man)
	man.step(0.01, [], Vector3(1, 0, -1), 1.0)
	check(man.jetting == 3, "every direction and rolling fire the suit jets")
	var rise := []
	for i in 40:
		sound._follow_suit(0.01, man)
		rise.append(sound._faded.jet)
	check(rise[0] < 0.002 and rise[14] < rise[29] * 0.6 and rise[14] > rise[29] * 0.3 and absf(rise[39] - db_to_linear(-13.1) * 1.4) < 0.01, "the jets' sound swells up over 0.3 s")
	man.step(0.01, [], Vector3.ZERO, 0.0)
	for i in 5:
		sound._follow_suit(0.01, man)
	check(sound._faded.jet == 0.0 and not sound._loops.jet.playing, "and stops with them")
	man.queue_free()
	check(names.all(func(n: String) -> bool: return Sound.stream(n) != null and Sound.stream(n).get_length() > 0.03), "all %d sounds load" % names.size())
	check(Sound.LOOPS.all(func(n: String) -> bool: return Sound.stream(n).loop_mode == AudioStreamWAV.LOOP_FORWARD and Sound.stream(n).loop_end > 40000), "steady sounds loop")
	var listed := []
	for group: Array in SoundMenu.ROWS:
		for row: Array in group[1]:
			listed.append(row[0])
	var every := Sound.LOOPS + Sound.VARIANTS.keys() + ["ignite", "railgun", "rock", "glass", "blast", "blast_big", "place", "remove", "tick", "charge", "release", "hose", "cash", "spray", "radio"]
	check(every.all(func(n: String) -> bool: return n in listed and Sound.USUAL.has(n)) and listed.size() == every.size(), "every sound has its own slider (%d)" % listed.size())
	check(sound.level("creak") == 0.0 and sound.level("hit") == 1.0, "metal groaning starts at 0")
	sound.set_level("gun", 0.5)
	sound.play("gun", Vector3.ZERO, null, -2.0)
	check(absf(sound.get_child(-1).volume_db - (-2.0 + linear_to_db(0.5))) < 0.01, "and the slider changes how loud it plays")
	var mine := spawn(Shipyard.starter())
	var other := spawn(Shipyard.starter(), Vector3(60, 0, 0))
	var pilot := Astronaut.new()
	world.add_child(pilot)
	for p in mine.parts:
		if p.type == "seat":
			pilot.seat = p
	pilot.seat_ship = mine
	pilot.ship = mine
	for flyer: Ship in [mine, other]:
		flyer.dampers = false
		flyer.move_input = Vector3(0, 0, -1)
	for i in 40:
		sound.follow(1.0 / 60.0, [mine, other], pilot)
		await steps(1)
	check(sound._engines.size() == 2 and sound._engines[mine].loops[2].playing, "engines are heard when they burn")
	check(sound._engines[mine].loops[0].bus == &"Hull" and sound._engines[other].loops[0].bus == &"Space", "your own ship is clear, others are dull")
	mine.move_input = Vector3.ZERO
	for i in 60:
		sound.follow(1.0 / 60.0, [mine, other], pilot)
		await steps(1)
	check(Sound.engine_mix(sound._engines[mine].burn, 6.0).max() < 0.05, "and fade when they stop (burn %.2f)" % sound._engines[mine].burn)
	var small: Array[float] = [0.05, 0.05, 0.04, 0.05, 0.05, 0.05, 0.05, 0.05]
	check(Sound.engine_mix(Sound.burn(small)[0], Sound.burn(small)[1]).max() < 0.001, "small corrections are silent")
	var hum := [0.5, 0.89, 0.91, 0.95, 0.99, 1.0].map(func(load: float) -> float: return Sound.strain_gain(load))
	check(hum[0] == 0.0 and hum[1] == 0.0 and hum[2] > 0.0 and hum[3] > hum[2] * 1.5 and hum[4] > hum[3] * 1.5 and hum[5] > hum[4], "beams hum from 90% load on, louder towards 100%")
	var heard := []
	for load: float in [0.85, 0.95, 0.99]:
		mine.stress = load
		for i in 120:
			sound._follow_strain(1.0 / 60.0)
		heard.append(sound._faded.strain if sound._loops.strain.playing else 0.0)
	check(heard[0] < 0.001 and heard[1] > 0.02 and heard[2] > heard[1] * 1.5, "in the ship too: %.3f at 85%%, %.3f at 95%%, %.3f at 99%%" % heard)
	mine.stress = 0.3
	for i in 120:
		sound._follow_strain(1.0 / 60.0)
	mine.stress = 1.4
	sound._follow_strain(1.0 / 60.0)
	mine.stress = 0.3
	for i in 30:
		sound._follow_strain(1.0 / 60.0)
	check(not sound._loops.strain.playing, "a single knock does not set it off")
	pilot.stand()
	sound.follow(1.0 / 60.0, [mine], pilot)
	check(sound._bus(mine) == &"Space", "letting go of the hull cuts you off from its sound")
	other.free()
	sound.follow(1.0 / 60.0, [mine], pilot)
	check(sound._engines.size() == 1, "a ship that is gone is forgotten")

	print("Starter ships")
	starters()
	print("Ship systems")
	await systems()
	print("Damaged ships")
	await damaged()
	print("Mining and items")
	await mining()
	print("Inventory bars")
	await part_bars()
	await drilling()
	print("Saved ships")
	await saved_ships()
	check(errors.count == 0, "no script errors along the way (%d)" % errors.count)
	print("%d failure(s)" % failures)
	quit(1 if failures else 0)


## Pointing the welder at shot parts, and losing every engine.
## Holding a part by one of its points, and snapping to the points of another.
func holding(b: Builder) -> void:
	for type: String in Parts.PALETTE:
		var size: Vector3 = Parts.DEFS[type].size
		var points := Parts.snap_points(type, size)
		var most := 0
		for p: Dictionary in points:
			most = maxi(most, p.kind)
			check(Parts.solids(type, size).any(func(c: Convex) -> bool: return c.distance_to(p.at) < 0.003), "%s: a snap point lies on the part" % type) if points.find(p) == 0 else null
		var bigger := Parts.legal_size(type, size + Vector3.ONE * 0.4)
		check(most == Parts.FACE and Parts.snap_points(type, bigger).size() == points.size(), "%s keeps its %d snap points when resized" % [type, points.size()])
	b.replace_all([])
	b.select("plate")
	b.mirror = false
	b.spin = Basis()
	b.place()
	b.select("beam")
	var plate: Part = b.ship.parts[0]
	var middle := {"part": plate, "point": Vector3(0.93, 0.05, 0.96), "normal": Vector3.UP}
	var beam := Parts.snap_points("beam", b.size)
	for i in beam.size():
		if beam[i].kind == Parts.CORNER and beam[i].at.is_equal_approx(Vector3(0.1, -0.1, 2.0)):
			b.grip = i
	var held: Vector3 = beam[b.grip].at
	check((b.placement(middle) * held).distance_to(Vector3(0.9, 0.04, 1.0)) < 0.001, "the held corner goes where you point")
	middle["mark"] = Vector3(1.0, 0.05, 1.0)
	for angle: float in [0.0, 0.4, 1.3]:
		b.spin = Basis(Vector3.UP, angle)
		check((b.placement(middle) * held).distance_to(Vector3(1.0, 0.05, 1.0)) < 0.011, "the held corner sits on the plate's corner, turned %.1f" % angle)
	b.spin = Basis()
	# With the camera: aim close to a corner of the plate, on it and just past it.
	b._camera.look_at_from_position(Vector3(4, 5, 6), Vector3.ZERO)
	var corner := b._camera.unproject_position(Vector3(1.0, 0.05, 1.0))
	for off: Vector2 in [Vector2(0, -8), Vector2(0, 6)]:
		b.aim(corner + off)
		var above := 0.05 if off.y < 0.0 else -0.05 # lower down the cursor is on the plate's side
		check(b._target.has("mark") and (b._place * held).distance_to(Vector3(1.0, above, 1.0)) < 0.011, "aiming near a corner snaps to it (%s)" % off)
	b.aim(corner + Vector2(0, 200))
	check(b._target.is_empty(), "far from the part there is nothing to snap to")
	b.snap = false
	b.aim(corner + Vector2(0, -8))
	check(not b._target.has("mark"), "no markers with snap off")
	b.snap = true
	# Choose a point: hold, point, let go. A tap goes back to the middle.
	b.aim(corner + Vector2(0, -60))
	b.start_grip(corner)
	var on_ghost := b._points_on_screen(b.type, b.size, b._place)
	b.aim(on_ghost[2][0])
	b._grip_time = 1.0
	b.end_grip(on_ghost[2][0])
	check(b.grip == on_ghost[2][2] and not b.gripping, "the point under the cursor is the one it is held by")
	b.start_grip(corner)
	b.aim(corner)
	b.end_grip(corner)
	check(b.grip == -1, "a tap holds it by the middle again")
	b.mirror = true
	b.undo()
	b.undo()


func damaged() -> void:
	reset()
	seed(5)
	var s := spawn(Starters.make(0))
	s.freeze = true
	await steps(2)
	for i in 8:
		s.hit_soon(s.parts[randi() % s.parts.size()].center(), Flight.SHOT_DAMAGE, Flight.SHOT_SPREAD)
	while s._working() or not s._burns.is_empty():
		await steps(1)
	var broken := s.parts.filter(func(p: Part) -> bool: return not p.whole)
	var welder := Welder.new()
	world.add_child(welder)
	var fine := 0
	for p: Part in broken:
		for i in 40:
			var at := p.xform * (p.bounds.position + p.bounds.size * Vector3(randf(), randf(), randf()))
			welder.step(s, at, false, 0.016)
			fine += int(welder.ok)
	check(broken.size() > 10 and fine > 50, "the welder works on damaged parts (%d parts, %d spots)" % [broken.size(), fine])
	var hull := beam_part(Vector3.ZERO, 4.0)
	var hurt := beam_part(Vector3(0.14, 0.14, 0.7), 3.0, Basis(Vector3.UP, 0.6))
	hurt.whole = false
	check(Part.contact_points(hull, hurt).size() > 0 and Part.contact_points(hurt, hull).size() > 0, "a damaged beam still meets another")
	s.freeze = false
	await steps(3)
	for p: Part in s.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES):
		s._hurt_device(p, p.center(), 1e6, 0.5)
	s._after_loss()
	await steps(2)
	check(s._thrusters.is_empty() and not s._flames.visible and s._flames.multimesh.instance_count > 0, "flames go out with the last engine")


func saved_ships() -> void:
	reset()
	var home := OS.get_cache_dir().path_join("voidwright-test-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(home)
	var old := home.path_join("ship.json")
	var starter := Shipyard.starter()
	var plan := starter.to_blueprint()
	var count := starter.parts.size()
	starter.free()
	var file := FileAccess.open(old, FileAccess.WRITE)
	file.store_string(JSON.stringify(plan))
	file.close()
	var folder := home.path_join("ships")
	var library := ShipLibrary.new(folder, old)
	check(library.ships.size() == 1 and library.ships[0].parts == count, "the ship saved by an older version is in the library")
	check(FileAccess.file_exists(old), "and its own file is left alone")
	var beam := [{"t": "beam", "p": [0, 0, 0], "q": [0, 0, 0, 1], "s": [0.2, 0.2, 4]}, {"welded": true}]
	var id := library.save(beam)
	check(library.find(id).name == "Ship 1" and library.find(id).parts == 1, "a new ship gets a free name")
	check(library.rename(id, "  Mule / 2: \"best\"  ") and not library.rename(id, "   "), "ships can have any name but an empty one")
	library.save(plan, id)
	check(library.ships.size() == 2 and library.find(id).parts == count, "saving over a ship replaces it")
	for i in 3:
		library.save(beam)
	file = FileAccess.open(folder.path_join("broken.json"), FileAccess.WRITE)
	file.store_string("{\"ship\": 3")
	file.close()
	var again := ShipLibrary.new(folder, old)
	check(again.ships.size() == 5, "all are there after a restart, and a broken file is skipped (%d)" % again.ships.size())
	check(again.find(id).name == "Mule / 2: \"best\"", "names are kept")

	var b := Builder.new()
	world.add_child(b)
	b.open(beam)
	var menu := ShipMenu.new(b, again)
	world.add_child(menu)
	menu.open()
	check(not b.is_processing() and not b.is_processing_unhandled_input(), "the shipyard waits while the menu is open")
	menu.choose(id)
	menu.load_chosen()
	check(not menu.visible and b.is_processing() and b.ship.parts.size() == count and b.saved_as == id, "a ship loads from the menu")
	menu.quick_save()
	check(again.ships.size() == 5, "saving a loaded ship saves over it")
	b.undo()
	check(b.ship.parts.size() == 1 and b.saved_as == "", "undo brings back the ship from before, as a new one")
	menu.quick_save()
	check(again.ships.size() == 6 and menu.visible, "saving a new ship adds it and asks for its name")
	menu._name.text = "Dart"
	menu.close()
	check(again.find(b.saved_as).name == "Dart", "closing the menu keeps the name")
	menu.open()
	var gone := menu._chosen
	menu._delete_chosen()
	check(again.find(gone).is_empty() and not FileAccess.file_exists(folder.path_join(gone + ".json")) and menu._chosen != gone, "a deleted ship is gone")
	menu.quick_save()
	check(again.find(b.saved_as).parts == 1 and again.ships.size() == 6, "saving after deleting makes a new one")
	menu.close()
	reset()
	for path: String in [folder, home]:
		for name in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(name))
		DirAccess.remove_absolute(path)


func starters() -> void:
	reset()
	for i in Starters.SMALL: # the big one has tests of its own, see capital_tests.gd
		var name: String = Starters.NAMES[i]
		var s := spawn(Starters.make(i))
		check(share_in_beams(s) > 0.65, "%s: cables and pipes run through the beams (%d%%)" % [name, roundi(share_in_beams(s) * 100.0)])
		check(s.groups().size() == 1 and s.power_ratio == 1.0, "%s is one piece, with power for everything" % name)
		check((s.has_type("drill") or s.parts.filter(func(p: Part) -> bool: return p.type == "cannon").size() == 4) and s.has_type("crate") and s.has_type("access") and s.has_type("seat"), "%s has its guns or a drill, a seat and storage" % name)
		check(absf(s.center_of_mass.x) < 0.1, "%s is balanced" % name)
		for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
			check(s.thrust_along(d) > 600.0 and s.turn_along(d) > 0.85, "%s pushes and turns along %s" % [name, d])
		var worst := 0.0
		for turn: Vector3 in [Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
			var st := Structure.from_copies(s.parts, s._weld_list())
			s.apply_command(Vector3.FORWARD, turn * 1e5, st.forces, st.torques, 40)
			st.solve()
			worst = maxf(worst, st.worst().load)
		check(worst < 0.85, "%s holds at full thrust while turning (%d%%)" % [name, worst * 100.0])
		var copy := Ship.new()
		copy.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
		var skin := ["plate", "triangle", "glass"] # it hangs on short welds, see WhiteShips._hang()
		check(copy.open_seams().all(func(run: Array) -> bool: return run[2].type in skin or run[3].type in skin), "%s comes fully welded, but for its skin" % name)
		copy.free()
		var seat: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0]
		var view := pilot_view(s, seat)
		check(view[0] > 0.15 and view[1] > 0.4, "the pilot of %s sees out of the windows (%d%% of the picture, %d%% of its middle)" % [name, view[0] * 100.0, view[1] * 100.0])
		var a := Astronaut.new()
		world.add_child(a)
		a.ship = s
		a.seat = seat
		a.seat_ship = s
		a.stand()
		var up := seat.xform.basis.y
		check([Astronaut.FOOT, 0.0, Astronaut.HEAD].all(func(h: float) -> bool:
			return not s.parts.any(func(p: Part) -> bool: return p.within(a._local + up * h, Astronaut.RADIUS))), "there is room to stand up in %s (%s)" % [name, a._local])
		a.free()


## A small ship with everything on hard points and nothing connected yet.
func bench_ship() -> Ship:
	var s := Ship.new()
	s.wired = true
	s.add_part(beam_part(Vector3.ZERO, 6.0))
	s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0.5, 0, 0))))
	s.add_part(Part.create("seat", Transform3D(Basis(), Vector3(0, 0.8, -1.5))))
	s.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(-0.6, 0, 0.5))))
	s.add_part(Part.create("tank", Transform3D(Basis(), Vector3(0.6, 0, 1.6))))
	s.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0, 0.6, 0.6))))
	s.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0, 0.6, 1.6))))
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 3.18))
	var front := Transform3D(Basis(), Vector3(0, 0, -3.18))
	s.add_part(Part.create("hardpoint", back))
	s.add_part(Part.create("thruster", Parts.mounted("thruster", back)), false)
	s.add_part(Part.create("hardpoint", front))
	s.add_part(Part.create("drill", Parts.mounted("drill", front, 1)), false)
	s.refresh()
	return s


func one(s: Ship, type: String, index := 0) -> Part:
	return s.parts.filter(func(p: Part) -> bool: return p.type == type)[index]


func systems() -> void:
	reset()
	var s := spawn(bench_ship())
	check(s.groups().size() == 1 and s.latches.size() == 6, "hard points hold their devices and crates hold each other (%d)" % s.latches.size())
	check(s.thrust_along(Vector3.FORWARD) == 0.0 and not s.answers(one(s, "seat")) and Plumber.warnings(s).size() == 6, "nothing works before it is connected (%s)" % [Plumber.warnings(s)])
	var none: Array[Vector3] = []
	s.add_line(Lines.make("cable", one(s, "seat"), 0, one(s, "core"), 0, none))
	s.add_line(Lines.make("cable", one(s, "core"), 1, one(s, "reactor"), 0, none))
	s.add_line(Lines.make("cable", one(s, "core"), 2, one(s, "hardpoint", 0), 0, none))
	s.refresh()
	check(s.answers(one(s, "seat")) and s.linked(one(s, "thruster")) and not s.linked(one(s, "drill")) and s.thrust_along(Vector3.FORWARD) == 0.0, "an engine with a cable still wants fuel")
	s.add_line(Lines.make("pipe", one(s, "tank"), 0, one(s, "hardpoint", 0), 1, none))
	s.refresh()
	check(s.thrust_along(Vector3.FORWARD) > 600.0, "with fuel it pushes")
	s.add_line(Lines.make("cable", one(s, "hardpoint", 0), 2, one(s, "hardpoint", 1), 0, none))
	s.add_line(Lines.make("pipe", one(s, "crate", 1), 1, one(s, "hardpoint", 1), 1, [Vector3(0, 1.5, 0)] as Array[Vector3]))
	s.refresh()
	check(s.linked(one(s, "drill")) and s.crates_for(one(s, "drill")).size() == 2 and Plumber.warnings(s).is_empty(), "lines go on through hard points, and crates that touch share")
	var copy := Ship.new()
	copy.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	check(copy.wired and copy.lines.size() == 6 and copy.lines[5].path.size() == 3 and copy.thrust_along(Vector3.FORWARD) > 600.0, "cables and pipes are saved with the ship")
	copy.free()
	one(s, "tank").fuel = 1.0
	s.move_input = Vector3(0, 0, -1)
	await steps(200)
	check(s.thrust_along(Vector3.FORWARD) == 0.0 and s.fuel_left() == 0.0 and s.linear_velocity.length() > 0.3, "the engine stops when the tank is empty")
	s.move_input = Vector3.ZERO
	one(s, "tank").fuel = 100.0
	s.refresh()
	var chain: Dictionary = s.lines.filter(func(l: Dictionary) -> bool: return l.kind == "cable" and l.b == one(s, "hardpoint", 0))[0]
	var spot: Vector3 = chain.path[0].lerp(chain.path[-1], 0.6)
	s._cut_welds([[spot, 0.1, 0.1]])
	s.refresh()
	check(not s.linked(one(s, "thruster")) and not s.linked(one(s, "drill")), "a cut cable stops everything after it")
	var engine := one(s, "thruster")
	s._hurt_device(one(s, "hardpoint", 0), one(s, "hardpoint", 0).center(), 1e6, 0.5)
	s._after_loss()
	check(not s.parts.has(engine), "an engine comes off with its hard point")
	# An old ship keeps flying without any of this.
	var old := Ship.new()
	old.load_blueprint(Shipyard.starter().to_blueprint())
	check(not old.wired and old.thrust_along(Vector3.FORWARD) > 600.0, "ships from before cables still fly")
	old.free()

	# Everything in the yard: hard points, devices on them, crates and lines.
	reset()
	var b := Builder.new()
	root.add_child(b)
	b.open([])
	b.mirror = false
	b.select("plate")
	b.place()
	var plate := b.ship.parts[0]
	b.select("hardpoint")
	b._target = {"part": plate, "point": plate.xform * Vector3(0.3, 0.05, 0), "normal": Vector3.UP}
	b._place = b.placement(b._target)
	b.place()
	var point := b.ship.parts[1]
	check(point.xform.basis.z.y < -0.99 and Lines.port(point, 0)[0].y < plate.center().y - 0.05, "a hard point goes through the hull with its ports inside")
	for type: String in Parts.MOUNTS:
		if Parts.MOUNT_ON.has(type):
			continue # not for this kind of hard point
		b.select(type)
		b._target = {"part": point, "point": point.center(), "normal": Vector3.UP}
		b._place = b.placement(b._target)
		b.place()
		check(b.ship.latches.size() == 2 and b.ship.latches[0].b.type == type, "%s locks onto it" % type)
		b.undo()
		point = b.ship.parts[1]
	b.select("crate")
	for n in 2:
		var under: Part = b.ship.parts[0] if n == 0 else b.ship.parts[-1]
		b._target = {"part": under, "point": under.center() + Vector3(-0.6, 0, 0) - Vector3.UP * (0.05 if n == 0 else 0.5), "normal": Vector3.DOWN}
		b._place = b.placement(b._target)
		b.place()
	check(b.ship.latches.size() == 2 and b.ship.latches[0].a.type == "crate", "a crate snaps to another")
	b.set_laying("pipe")
	var crate := b.ship.parts[2]
	b.plumber._end = [b.ship.parts[1], 0]
	b.plumber.press(b.ship, false)
	b.plumber._next = [Vector3(0.5, -1, 0.5)] as Array[Vector3]
	b.plumber._end = []
	b.plumber.press(b.ship, false)
	b.plumber._end = [crate, 3]
	b.plumber.press(b.ship, false)
	check(b.ship.lines.size() == 1 and b.ship.lines[0].path.size() == 3 and b.ship.crates_for(b.ship.parts[1]).size() == 2, "a pipe is laid from port to port")
	b.undo()
	check(b.ship.lines.is_empty() and b.ship.parts.size() == 4, "and undone")
	for screen: Vector2 in [Vector2(300, 300), Vector2(640, 360), Vector2(800, 450)]:
		b.aim(screen)
	b.close()
	b.free()


## Lays a cable again with the wire tool, and shoots it off.
func hand_lines(f: Flight) -> void:
	var a := f.astronaut
	var s := f.player
	f.choose(4)
	var tool := a.tools.lines
	check(a.tools.current == Tools.WIRE, "the wire tool is in hand")
	var line: Dictionary = s.lines.filter(func(l: Dictionary) -> bool: return l.a.type == "seat")[0]
	check(s.linked(line.a), "the seat is connected")
	s.remove_line(line)
	s.refresh()
	check(not s.linked(line.a), "and not without its cable")
	for end: Array in [[line.a, line.i], [line.b, line.k]]:
		var port := Lines.port(end[0], end[1])
		var at: Vector3 = s.to_global(port[0])
		var way: Vector3 = s.global_basis * -(port[1] as Vector3)
		for held: bool in [false, true]:
			tool.step(f, at - way * 0.17, way, held)
	check(s.lines.size() > 0 and s.lines[-1].a == line.a and s.linked(line.a), "laid by hand, it is connected again")
	# A bullet right across the middle of it.
	var path: Array = s.lines[-1].path
	var k := 1
	for n in range(1, path.size() - 1):
		if path[n].distance_to(path[n + 1]) > path[k].distance_to(path[k + 1]):
			k = n
	var middle: Vector3 = (path[k] + path[k + 1]) / 2.0
	var side: Vector3 = (path[k + 1] - path[k]).cross(Vector3(0.3, 1, 0.2)).normalized()
	# From the side where no other cable or pipe runs beside it.
	var sides := [side, -side, side.cross(path[k + 1] - path[k]).normalized(), -side.cross(path[k + 1] - path[k]).normalized()]
	var room := sides.map(func(way: Vector3) -> float:
		var least := INF
		for other: Dictionary in s.lines.slice(0, -1):
			for n in other.path.size() - 1:
				var near := Geometry3D.get_closest_points_between_segments(middle - way * 0.3, middle + way * 0.3, other.path[n], other.path[n + 1])
				least = minf(least, near[0].distance_to(near[1]))
		return least)
	side = sides[room.find(room.max())]
	var many := s.lines.size()
	f.snip(s.to_global(middle + side * 0.3), s.global_basis * -side, 0.2, 0.01)
	check(s.lines.size() == many, "a bullet that falls short cuts nothing")
	f.snip(s.to_global(middle + side * 0.3), s.global_basis * -side, 0.6, 0.01)
	check(s.lines.size() == many + 1 and not s.linked(line.a), "one that goes through a cable cuts it")
	f.choose(0)


func share_in_beams(s: Ship) -> float:
	var rails := Router.new(s).rails
	var all := 0.0
	var inside := 0.0
	for l in s.lines:
		for n in l.path.size() - 1:
			var far: float = l.path[n].distance_to(l.path[n + 1])
			var count := int(far / 0.05) + 1
			for k in count:
				var p: Vector3 = l.path[n].lerp(l.path[n + 1], (k + 0.5) / count)
				all += far / count
				if rails.any(func(r: Router.Rail) -> bool: return r.nearest(p).distance_to(p) < 0.2):
					inside += far / count
	return inside / all


## Rock breaks along facets, and chunks of it fit together.
func rock_breaks() -> void:
	var rock := Shipyard.asteroid(4.2, 4)
	var part: Part = rock.parts[0]
	var hit := part.raycast(Vector3(0.3, 0.4, 20), Vector3.FORWARD)
	var before := part.mass()
	for i in 6:
		part.burn(hit.point + Vector3(i * 0.3 - 0.7, 0, -i * 0.1), 60.0, 0.9)
	part.finish()
	check(part.mass() < before and part.chunks.size() > 1, "a hit takes rock away")
	var slanted := 0
	var points := 0
	var apart := 0
	for key: Vector3i in part.chunks:
		var c: Chunk = part.chunks[key]
		points += c.normals.size()
		for n in c.normals:
			if maxf(absf(n.x), maxf(absf(n.y), absf(n.z))) < 0.99:
				slanted += 1
		var next: Chunk = part.chunks.get(key + Vector3i.RIGHT)
		if next:
			for i in c.depths.size():
				if i % (c.nx + 1) == c.nx and absf(c.depths[i] - next.depths[i - c.nx]) > 0.0001:
					apart += 1
	check(points > 0 and slanted > points * 0.8, "it breaks along facets, not in cubes")
	check(apart == 0, "chunks of rock fit together without a seam")
	rock.free()


## Presses a key in the running game.
func press(key: Key, ctrl := false) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.ctrl_pressed = ctrl
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
	await process_frame


func part_bars() -> void:
	var path := OS.get_cache_dir().path_join("voidwright-bars-%d.json" % OS.get_process_id())
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = path + ".suit"
	main.hud._part_bar.file = path
	root.add_child(main)
	Options.mouse_aim = false # these move the stick
	await process_frame
	var b: Builder = main.builder
	var bar: PartBar = main.hud._part_bar
	var menu: PartsMenu = main.hud._parts_menu
	for id: String in Parts.PALETTE + PartBar.TOOLS.keys():
		check(menu._pictures.has(id) and bar.bars.any(func(row: Array) -> bool: return id in row), "%s is in the parts menu and in a bar" % id)
	await press(KEY_3)
	check(b.type == "plate" and bar.current == 0, "a number takes a part from the bar")
	await press(KEY_2, true)
	await press(KEY_3)
	check(bar.current == 1 and b.type == "reactor", "Ctrl and a number goes to another bar")
	await press(KEY_9)
	check(b.laying and b.in_hand() == "cable", "tools are in the bars too")
	await press(KEY_5, true)
	await press(KEY_0)
	check(bar.current == 4 and b.in_hand() == "cable", "an empty slot changes nothing")
	await press(KEY_I)
	check(menu.visible and not b.is_processing() and b.snap, "I opens the list of parts")
	bar._drop_on(Vector2.ZERO, {"part": "drill"}, 4)
	bar.pointed = "seat"
	await press(KEY_1)
	check(bar.bars[4][4] == "drill" and bar.bars[4][0] == "seat", "parts go from the list into the bar")
	bar._drop_on(Vector2.ZERO, {"part": "drill", "from": [4, 4]}, 0)
	check(bar.bars[4][0] == "drill" and bar.bars[4][4] == "seat", "two slots swap")
	await press(KEY_I)
	check(not menu.visible and b.is_processing(), "and I closes it")
	await press(KEY_1)
	check(b.type == "drill" and not b.laying, "what was dropped there can be used")
	await press(KEY_N)
	check(not b.snap, "N is snap now")
	await press(KEY_I)
	main.toggle_mode()
	await process_frame
	check(not menu.visible and main.flight.active, "taking off closes the list")
	await press(KEY_2, true)
	check(bar.current == 4, "the bars rest while you fly")
	main.toggle_mode()
	await process_frame
	check(b.is_processing(), "and the yard works afterwards")
	var again := PartBar.new()
	again.file = path
	root.add_child(again)
	check(again.current == 4 and again.bars == bar.bars, "the bars are remembered")
	again.free()
	main.queue_free()
	await steps(2)
	for f: String in [path, main.suit_file if is_instance_valid(main) else path + ".suit"]:
		DirAccess.remove_absolute(f)


## A drill eats a rock and the ore goes into the crates.
func drilling() -> void:
	reset()
	var f := Flight.new()
	root.add_child(f)
	var s := bench_ship()
	var none: Array[Vector3] = []
	for l: Array in [["cable", one(s, "seat"), 0, one(s, "core"), 0], ["cable", one(s, "core"), 1, one(s, "hardpoint", 1), 0], ["pipe", one(s, "crate"), 0, one(s, "hardpoint", 1), 1], ["cable", one(s, "core"), 2, one(s, "reactor"), 0]]:
		s.add_line(Lines.make(l[0], l[1], l[2], l[3], l[4], none))
	f.launch(s.to_blueprint())
	s.free()
	s = f.player
	var rock := Shipyard.asteroid(4.0, 4)
	rock.freeze = true
	f._enter(rock, Vector3(0, 0, -11.5))
	f.astronaut.seat = one(s, "seat")
	f.astronaut.seat_ship = s
	f._control(s, Vector3.ZERO, 0.0)
	check(f.flown() == s and s.weapon == "drill", "the drill is in hand in the seat")
	f.astronaut.seat = null # or the mouse has the trigger
	for i in 600:
		var angle := i * 0.05
		s.trigger = true
		s.weapon = "drill"
		s.linear_velocity = Vector3(cos(angle), sin(angle), 0) * 1.2
		s.angular_velocity = Vector3.ZERO
		await physics_frame
		OS.delay_msec(3)
		s.trigger = true
	var ore := 0
	for c in s.crates_for(one(s, "drill")):
		for slot in c.store.slots:
			ore += slot.get("count", 0)
	check(ore > 5, "ore from the drill lands in storage (%d kg)" % ore)
	for type: String in ["cannon", "railgun", "laser"]:
		var gun := Part.create(type, Parts.mounted(type, one(s, "hardpoint", 1).xform))
		f._on_fired(Vector3(0, 0, -5), Vector3.FORWARD, s, type) if type != "laser" else f.beams.fire(f, Vector3(0, 0, -5), Vector3.FORWARD, s, gun)
		var before := rock.parts.size()
		await steps(30)
		check(is_instance_valid(rock), "%s hits a rock (%d, %d parts)" % [type, before, rock.parts.size()])
	f.astronaut.seat = one(s, "seat")
	s.position = Vector3(0, 300, 0)
	f._enter(Shipyard.asteroid(4.0, 4), Vector3(0, 300, -30))
	s.rotation = Vector3.ZERO
	await steps(2)
	var vector := FlightVector.new()
	root.add_child(vector)
	s.linear_velocity = Vector3(0, 0, -4)
	vector.update(f)
	check(not vector.visible, "no flight vector below 5 m/s")
	s.linear_velocity = Vector3(0, 0, -6)
	vector.update(f)
	check(vector.time_left() < 10.0, "the flight vector sees the rock coming (%.1f s)" % vector.time_left())
	vector.free()
	# The free camera, in the seat and out of it, in first and third person.
	var a := f.astronaut
	var stick := f.stick
	for seated: bool in [true, false]:
		a.seat = one(s, "seat") if seated else null
		for third: bool in [false, true]:
			a.third_person = third
			a.far = 1.0
			a._process(1.0)
			var before := a._camera.global_transform
			var facing := a.head_basis()
			var middle := s.world_center() if seated and third else before.origin if not third else a.eye_transform().origin
			a.set_free(true)
			a.turn_free(Vector2(300, 100))
			a._process(1.0)
			var gap := a._camera.global_position.distance_to(middle)
			for i in 6:
				a.zoom(-1.0)
			a._process(1.0)
			var wide := a._camera.global_position.distance_to(middle)
			var sees := (-a._camera.global_basis.z).dot((middle - a._camera.global_position).normalized())
			check((gap < 0.05 or third) and wide > gap + 1.0 and sees > 0.99 and a.outside(), "free camera %s, %s (%.1f to %.1f m)" % ["in the seat" if seated else "on foot", "third person" if third else "first person", gap, wide])
			a.set_free(false)
			a._process(1.0)
			check(a.head_basis().is_equal_approx(facing) and f.stick == stick and (third or a._camera.global_transform.is_equal_approx(before)), "and nothing has turned after it")
	f.finish()
	f.free()


func mining() -> void:
	reset()
	var bag := Inventory.new(4)
	check(bag.add("ore_iron", 70) == 0 and bag.slots[0].count == 50 and bag.slots[1].count == 20, "ore stacks up to 50 kg")
	check(bag.add("laser", 1) == 0 and bag.add("ore_ice", 60) == 10 and bag.room("ore_iron") == 30, "what does not fit is left over")
	check(bag.put(1, {"id": "ore_iron", "count": 40}) == {"id": "ore_iron", "count": 10}, "a stack fills up and the rest stays in hand")
	check(bag.put(2, {"id": "hammer", "count": 1}).id == "laser", "different things swap places")
	var chest := Inventory.new(1)
	bag.send(0, chest)
	bag.send(1, chest)
	check(chest.count("ore_iron") == 50 and bag.count("ore_iron") == 50 and bag.slots[0].is_empty(), "sending stops when the other side is full")
	var hold := Inventory.new(1, Inventory.DEEP)
	check(hold.add("ore_iron", 230) == 30 and hold.count("ore_iron") == 200, "a slot of a cargo container takes four times as much")
	var pocket := Inventory.new(2)
	pocket.add("laser", 1)
	check(pocket.put(0, hold.take(0)).count == 200 and pocket.count("laser") == 1, "too big a stack does not swap places")
	check(pocket.put(1, {"id": "ore_iron", "count": 200}) == {"id": "ore_iron", "count": 150}, "and in the suit a slot still takes 50 kg")
	hold.load_data([[0, "ore_iron", 200]])
	check(hold.count("ore_iron") == 200, "a full container is saved and loaded whole")
	var twin := Inventory.new(4)
	twin.load_data(JSON.parse_string(JSON.stringify(bag.to_data() + [[9, "laser", 1], [0, "gold", 1], 3, [0, "laser", -1]])))
	check(twin.slots == bag.slots, "items survive save and load, and bad entries are skipped")

	# Cut into a vein that shows at the surface.
	var rock := spawn(Shipyard.asteroid(4.2, 4))
	var found := {}
	rock.mined.connect(func(_at: Vector3, id: String, kg: float, _ship: Ship) -> void: found[id] = found.get(id, 0.0) + kg)
	var part := rock.parts[0]
	var spot := Vector3.INF
	for v in part.ore.veins:
		var way := Vector3(v.x, v.y, v.z).normalized()
		var hit := part.raycast(way * 20.0, -way)
		if not hit.is_empty() and part.ore.at(hit.point) >= 0:
			spot = hit.point
			break
	check(spot != Vector3.INF, "ore shows on the outside of an asteroid")
	var id: String = Ore.KINDS[part.ore.at(spot)]
	rock.cut([spot], Tools.LASER_DAMAGE, 1.0, Tools.LASER_WIDTH)
	rock.cut([spot * 0.95], Tools.LASER_DAMAGE, 1.0, Tools.LASER_WIDTH)
	check(found.get(id, 0.0) > 2.0, "the laser frees ore (%s)" % found)
	found.clear()
	rock.free()
	rock = spawn(Shipyard.asteroid(4.2, 4))
	rock.mined.connect(func(_at: Vector3, ore: String, kg: float, _ship: Ship) -> void: found[ore] = found.get(ore, 0.0) + kg)
	rock.shatter(rock.to_global(spot), Tools.HAMMER_RADIUS, Tools.HAMMER_FORCE, Tools.HAMMER_SHARDS)
	check(found.get(id, 0.0) > 1.0, "the hammer frees ore (%s)" % found)
	found.clear()
	reset()

	# Storage: kept in the ship's plan, spilled when it breaks.
	var ship := Ship.new()
	ship.load_blueprint(Starters.blueprint(0))
	var store: Part = ship.parts.filter(func(p: Part) -> bool: return p.store != null)[0]
	store.store.add("ore_copper", 33)
	var again := Ship.new()
	again.load_blueprint(JSON.parse_string(JSON.stringify(ship.to_blueprint())))
	check(again.parts.filter(func(p: Part) -> bool: return p.store != null)[0].store.count("ore_copper") == 33, "storage keeps its contents when the ship is saved")
	again.free()
	spawn(ship)
	var out := []
	ship.spilled.connect(func(_at: Vector3, stacks: Array, _ship: Ship) -> void: out.append_array(stacks))
	ship._hurt_device(store, store.center(), 1000.0, 1.0)
	check(out == [{"id": "ore_copper", "count": 33}] and store.store.empty(), "broken storage spills what was in it")
	reset()

	# The whole way, in the game itself.
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = OS.get_cache_dir().path_join("voidwright-suit-%d.json" % OS.get_process_id())
	root.add_child(main)
	Options.mouse_aim = false # these move the stick
	var f: Flight = main.flight
	f.bag.load_data([])
	main.toggle_mode()
	await steps(3)
	check(Items.TOOLS.all(func(t: String) -> bool: return f.bag.count(t) == 1), "you start with every tool")
	f.choose(1)
	check(f.astronaut.tools.current == Tools.HAMMER, "a number key takes a tool in hand")
	f.bag.take(7)
	f.choose(7)
	check(f.astronaut.tools.current == Tools.NONE, "an empty slot is empty hands")
	f.loot.drop("ore_iron", 12, f.astronaut.global_position + Vector3(1.5, 0, 0), f.astronaut.velocity)
	await steps(60)
	check(f.bag.count("ore_iron") == 12 and f.loot.pieces.is_empty(), "ore that floats close by is collected")
	await hand_lines(f)
	f.throw_out(f.bag.take(0))
	await steps(5)
	check(f.bag.count("laser") == 0 and f.loot.pieces.size() == 1, "a dropped tool stays where it is")
	check(f.loot.pick_up(f.loot.pieces[0], f.bag) and f.bag.count("laser") == 1, "and can be picked up")
	var box: Part = f.player.parts.filter(func(p: Part) -> bool: return p.store != null)[0]
	main.inventory.open(box, [box.store] as Array[Inventory])
	InventoryScreen.send_ore(f.bag, box.store)
	check(box.store.count("ore_iron") == 12 and f.bag.count("ore_iron") == 0, "ore goes into storage")
	main.inventory._press(box.store, 0, false, true)
	check(main.inventory._hand.count == 6, "a right click takes half")
	main.inventory.close()
	check(box.store.count("ore_iron") == 12, "closing puts back what was in hand")
	main.toggle_mode()
	var kept: Array = main.builder.ship.parts.filter(func(p: Part) -> bool: return p.store != null)
	check(kept[0].store.count("ore_iron") == 12, "the ship still holds it back in the shipyard")
	var suit: String = main.suit_file
	main.queue_free()
	await steps(2)
	DirAccess.remove_absolute(suit)


## How much of the pilot's picture is not blocked, as a whole and around its middle.
func pilot_view(s: Ship, seat: Part) -> Array[float]:
	const ROWS := 18
	var walls := s.parts.filter(func(p: Part) -> bool: return not p.type in ["glass", "beam"] and p != seat) # one sees through the lattice of a beam
	var eye := seat.xform * Vector3(0, Astronaut.EYE, 0)
	var high := tan(deg_to_rad(39.0))
	var open := [0, 0]
	var all := [0, 0]
	for row in ROWS:
		for column in ROWS * 16 / 9:
			var x := ((column + 0.5) / (ROWS * 16 / 9) * 2.0 - 1.0) * high * 16.0 / 9.0
			var y := ((row + 0.5) / ROWS * 2.0 - 1.0) * high
			var way := seat.xform.basis * Vector3(x, y, -1).normalized()
			var free := not walls.any(func(p: Part) -> bool: return not p.raycast(eye, way).is_empty())
			for k in 2 if absf(x) < 0.45 and absf(y) < 0.35 else 1:
				all[k] += 1
				open[k] += int(free)
	return [float(open[0]) / all[0], float(open[1]) / all[1]]
