extends SceneTree
## The hand, the welder's work on whole pieces, and building with holograms, played without a screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/build_tests.gd

const Survive := preload("res://tests/survival_tests.gd")

var failures := 0
var errors := Survive.Errors.new()
var main: Node
var f: Flight
var a: Astronaut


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
	var folder := OS.get_cache_dir().path_join("voidwright-build-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	a = f.astronaut
	await steps(5)
	print("Cutting free, carrying and welding")
	main.builder.replace_all([])
	var plan := Ship.new()
	plan.add_part(Part.create("beam", Transform3D()))
	plan.add_part(Part.create("beam", Transform3D(Basis(), Vector3(0, 0.2, 0)), Vector3(0.2, 0.2, 2.0)))
	plan.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, -0.5, 1.5))))
	plan.add_part(Part.create("hardpoint", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-0.28, 0, -1.0))))
	plan.refresh()
	plan.add_part(Part.create("access", Parts.mounted("access", plan.parts[3].xform)), false)
	var data := plan.to_blueprint()
	plan.free()
	main.builder.replace_all(data)
	main.toggle_mode()
	await steps(5)
	a.boots = false
	a._airtime = 1e9
	await cutting()
	await clock()
	await docking()
	await rooms()
	main.toggle_mode()
	await yard()
	await steps(3)
	await wild(folder)
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## Floats at a place, looking at another, and stays there.
func look(from: Vector3, at: Vector3, up := Vector3.UP) -> void:
	a.velocity = Vector3.ZERO
	var near := a.ship
	a.global_position = from - (Basis.looking_at(at - from, up).y * Astronaut.EYE)
	a._view = Basis.looking_at(at - from, up)
	a._pitch = 0.0
	a._local = near.to_local(a.global_position) if is_instance_valid(near) else a.global_position
	a._previous = a._local


func press(on := true) -> void:
	f._tool_held = on
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	f._tool_held = on # the test has no mouse to capture


func hold(seconds: float) -> void:
	press()
	await steps(int(seconds * 60.0))
	press(false)
	await steps(2)


func click() -> void:
	await hold(0.05)


func loose() -> Array:
	return f.ships().filter(func(s: Ship) -> bool: return s != f.player and s.has_meta("built"))


func cutting() -> void:
	var s := f.player
	f.choose(3)
	check(a.tools.current == Tools.WELDER, "the welder is on 4")
	look(s.to_global(Vector3(2.0, 0.6, 0.3)), s.to_global(Vector3(0, 0.22, 0.3)))
	await steps(3)
	a.tools.right_click(f)
	await steps(3)
	check(s.parts.size() == 4 and loose().size() == 1, "right click cuts a beam free (%d parts, %d loose)" % [s.parts.size(), loose().size()])
	var beam: Ship = loose()[0]
	check(beam.linear_velocity.length() < 0.2, "and it hardly moves (%.2f m/s)" % beam.linear_velocity.length())
	f.choose(Inventory.QUICK)
	check(a.tools.current == Tools.HAND, "0 is the hand")
	await steps(2)
	await click()
	var hand := a.tools.hand
	check(hand.held == beam, "a click takes hold of it")
	look(s.to_global(Vector3(2.0, 3.0, 0.3)), s.to_global(Vector3(-2.0, 3.0, 0.3)))
	await steps(90)
	var goal := a.eye() - a.head_basis().z * hand._far
	check(beam.to_global(hand._grip).distance_to(goal) < 0.1, "it follows the crosshair (%.2f m off)" % beam.to_global(hand._grip).distance_to(goal))
	hand.pull(-4.0)
	await steps(60)
	check(beam.world_center().distance_to(a.eye()) > 2.6, "the wheel moves it away (%.1f m)" % beam.world_center().distance_to(a.eye()))
	hand.turn(a.head_basis().y, PI / 2.0)
	await steps(90)
	check(absf((s.global_basis.inverse() * beam.global_basis).z.x) > 0.98, "it turns")
	hand.turn(a.head_basis().y, PI / 2.0)
	# Back onto the ship, by the point it was taken by.
	look(s.to_global(Vector3(2.0, 1.2, 0.1)), s.to_global(Vector3(0, 0.1, 0.1)))
	await steps(120)
	check(not hand._dock.is_empty() and not hand._dock.locks, "aimed at the ship it snaps on")
	await click()
	await steps(20)
	check(not hand.holding(), "another click lets go")
	var rel := s.global_transform.affine_inverse() * beam.global_transform * beam.parts[0].xform
	print("  lies at ", rel.origin, " moving ", (beam.linear_velocity - s.linear_velocity).length())
	check(f.touching(beam, beam.parts[0]).size() == 1, "it touches the other beam")


func clock() -> void:
	var s := f.player
	var beam: Ship = loose()[0]
	var part := beam.parts[0]
	f.choose(3)
	var at := beam.to_global(part.xform.origin)
	look(at + s.global_basis * Vector3(1.6, 0.9, 0), at)
	await steps(20)
	check(a.tools.tip == "Hold  weld it on", "the welder offers to weld it on (%s)" % a.tools.tip)
	press()
	await steps(60)
	var share := a.tools.clock
	press(false)
	await steps(3)
	check(share > 0.4 and share < 0.6, "after a second the clock is halfway (%.2f)" % share)
	check(s.parts.has(part) and s.groups().size() == 1, "and it holds with half a weld")
	var half := s.welds.filter(func(w: Dictionary) -> bool: return w.b == part or w.a == part).reduce(func(sum: float, w: Dictionary) -> float: return sum + Weld.length(w), 0.0) as float
	press()
	var n := 0
	while n < 300 and (n < 5 or a.tools.auto.running):
		n += 1
		await physics_frame
	press(false)
	await steps(3)
	var full := s.welds.filter(func(w: Dictionary) -> bool: return w.b == part or w.a == part).reduce(func(sum: float, w: Dictionary) -> float: return sum + Weld.length(w), 0.0) as float
	print("  half %.2f m, full %.2f m, the rest took %.2f s" % [half, full, n / 60.0])
	check(half > full * 0.35 and half < full * 0.65, "half the time is half the weld")
	check(n > 45 and n < 80 and s.open_runs(part).is_empty(), "holding again does the rest")
	# A tap leaves nothing behind.
	a.tools.right_click(f)
	await steps(20)
	check(not s.parts.has(part), "cut free again")
	await click()
	await steps(5)
	check(not s.parts.has(part) and loose().size() == 1, "a tap is not a weld")
	# A hologram in the same place can't be built, and doesn't keep the beam from being welded.
	var site := f.field.site_for(s)
	var piece: Ship = loose()[0]
	var plan := f.field.add_plan(site, "beam", part.size, s.global_transform.affine_inverse() * piece.global_transform * part.xform)
	await steps(15)
	check(not f.field.trouble(site, plan).is_empty() and a.tools.tip == "Hold  weld it on", "a blocked hologram leaves the beam behind it be (%s)" % a.tools.tip)
	await hold(2.4)
	check(s.parts.has(part) and s.open_runs(part).is_empty(), "so it can be welded")
	f.field.remove_plan(site, plan)
	a.tools.right_click(f)
	await steps(5)


func docking() -> void:
	var s := f.player
	var port: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "access")[0]
	var point: Part = s.parts.filter(func(p: Part) -> bool: return p.type == "hardpoint")[0]
	check(s.latches.any(func(l: Dictionary) -> bool: return l.b == port), "the port is locked on")
	look(s.to_global(Vector3(-2.5, 0.2, -1.0)), s.to_global(port.xform.origin))
	await steps(3)
	a.tools.right_click(f)
	await steps(3)
	check(not s.parts.has(port), "the welder takes a device off its hard point")
	f.choose(Inventory.QUICK)
	await steps(2)
	await click()
	var hand := a.tools.hand
	check(hand.holding() and hand.held.parts[0] == port, "the hand takes it")
	look(s.to_global(Vector3(-3.0, 3.0, -1.0)), s.to_global(Vector3(3, 3.0, -1.0)))
	await steps(60)
	check(hand._dock.is_empty(), "away from the hard point it is free")
	look(s.to_global(Vector3(-2.5, 0.2, -1.0)), s.to_global(point.xform.origin))
	await steps(90)
	check(hand._dock.get("locks", false), "near it, it is drawn on")
	await click()
	await steps(3)
	check(s.parts.has(port) and s.groups().size() == 1 and s.latches.any(func(l: Dictionary) -> bool: return l.b == port), "and locks on")


## How deep the parts of a piece are in those of every other ship, at most.
func deepest(piece: Ship) -> float:
	var out := 0.0
	for s: Ship in f.ships():
		if s == piece or s is Fixed:
			continue
		var there := s.global_transform.affine_inverse() * piece.global_transform
		for p in piece.parts:
			for other in s.parts:
				out = maxf(out, Overlap.between_parts(p, there * p.xform, other, other.xform)[0])
	return out


## Nothing is carried or placed into something else.
func rooms() -> void:
	print("No room")
	var s := f.player
	var away := s.global_transform * Transform3D(Basis(), Vector3(0, 6, 0))
	var frame := Ship.new() # a floor with two walls
	frame.set_meta("built", true)
	frame.add_part(Part.create("plate", Transform3D(), Vector3(4, 0.1, 4)))
	frame.add_part(Part.create("plate", Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(-0.6, 0.65, 0)), Vector3(1.2, 0.1, 4)))
	frame.add_part(Part.create("plate", Transform3D(Basis(Vector3.BACK, PI / 2.0), Vector3(0.6, 0.65, 0)), Vector3(1.2, 0.1, 4)))
	frame.refresh()
	f.take_in(frame, away)
	var bar := Ship.new()
	bar.set_meta("built", true)
	bar.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 2.0)))
	bar.refresh()
	f.take_in(bar, away * Transform3D(Basis(), Vector3(0, 3.0, 0)))
	f.choose(Inventory.QUICK)
	var hand := a.tools.hand
	look(away * Vector3(0, 5.0, 0.01), away * Vector3(0, 3.0, 0), away.basis.z)
	await steps(5)
	await click()
	check(hand.held == bar, "a loose beam is in hand")
	# Straight down through the floor, with the beam pushed away as far as it goes.
	var rest := frame.global_position
	look(away * Vector3(1.4, 2.6, 0), away * Vector3(1.4, -3.0, 0.01), away.basis.z)
	hand.pull(-20.0)
	hand._turn = hand._frame_basis().inverse() * away.basis.orthonormalized() * Basis(Vector3.RIGHT, 0.3)
	var worst := 0.0
	for i in 150:
		await physics_frame
		worst = maxf(worst, deepest(bar))
	var low: float = (away.affine_inverse() * bar.world_center()).y
	check(worst < 0.012 and low > 0.1 and low < 0.6, "a beam doesn't go through a floor (%.0f mm deep, %.2f m above it)" % [worst * 1000.0, low])
	# Swung sideways against the wall, and turned there.
	look(away * Vector3(2.4, 0.5, 1.2), away * Vector3(-3.0, 0.5, 1.2))
	worst = 0.0
	for i in 200:
		if i == 60:
			hand.turn(a.head_basis().y, PI / 2.0)
		if i == 130:
			hand.turn(a.head_basis().z, PI / 2.0)
		await physics_frame
		worst = maxf(worst, deepest(bar))
	check(worst < 0.012 and (away.affine_inverse() * bar.world_center()).x > 0.7, "nor through a wall, nor when it is turned (%.0f mm deep)" % (worst * 1000.0))
	check(frame.linear_velocity.length() < 0.01 and frame.global_position.distance_to(rest) < 0.01, "and it doesn't push what it leans on (%.3f m/s)" % frame.linear_velocity.length())
	check(hand.holding(), "the hand still has it")
	# 2 m long, it can't lie across the gap of 1.1 m between the walls, but along it it can.
	look(away * Vector3(0, 3.4, 0.4), away * Vector3(0, 0, 0))
	hand._turn = hand._frame_basis().inverse() * away.basis.orthonormalized() * Basis(Vector3.UP, PI / 2.0)
	await steps(150)
	check(absf((away.affine_inverse() * bar.world_center()).x) < 0.4, "it finds its way over the wall")
	check(hand._dock.is_empty() and hand._tight, "it doesn't snap to where it has no room")
	check(deepest(bar) < 0.012, "and stays out of the walls (%.0f mm)" % (deepest(bar) * 1000.0))
	hand.turn(away.basis.y, PI / 2.0)
	await steps(200)
	check(not hand._dock.is_empty(), "the other way round it fits")
	await click()
	await steps(3)
	var lies := away.affine_inverse() * bar.world_center()
	check(not hand.holding() and absf(lies.y - 0.154) < 0.02 and deepest(bar) < 0.012, "and lies on the floor between them (%.2f m, %.0f mm deep)" % [lies.y, deepest(bar) * 1000.0])
	# Holograms.
	var site := f.field.site_for(frame)
	var made := FieldBuilder.make("beam", Vector3(0.2, 0.2, 2.0), Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.3, 1.4)))
	check(f.field._in_the_way(FieldBuilder._placed(made, frame.global_transform)).contains("plate"), "a hologram can't go through the walls of the ship it is on")
	made = FieldBuilder.make("beam", Vector3(0.2, 0.2, 1.0), Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.14, 1.4)))
	check(f.field._in_the_way(FieldBuilder._placed(made, frame.global_transform), true).is_empty(), "a shorter one fits between them")
	f.field.add_plan(site, "beam", made[0].size, made[0].xform)
	check(f.field._in_the_way(FieldBuilder._placed(made, frame.global_transform), true).contains("hologram"), "but not twice in the same place")
	f.field.remove_plan(f.field.sites[0], f.field.sites[0].plans[0])
	for gone: Ship in [bar, frame]:
		gone.queue_free()
	await steps(2)


## The same in the shipyard.
func yard() -> void:
	await steps(3)
	var b: Builder = main.builder
	var before := b.ship.to_blueprint()
	b.replace_all([])
	b.set_process(false)
	b.mirror = false
	b.select("beam")
	b.size = Vector3(0.2, 0.2, 2.0)
	b.place()
	var beam := b.ship.parts[0]
	var put := func(type: String, at: Vector3, normal: Vector3, spin := Basis()) -> int:
		b.select(type)
		b.spin = spin
		b._target = {"part": beam, "point": at, "normal": normal}
		b._place = b.placement(b._target)
		var n := b.ship.parts.size()
		b.place()
		return b.ship.parts.size() - n
	check(put.call("beam", Vector3(0, 0.1, 0), Vector3.UP) == 1, "a beam goes on a beam")
	check(put.call("beam", Vector3(0, 0.1, 0.3), Vector3.UP, Basis(Vector3.UP, PI / 2.0)) == 0, "but not into the one that is there")
	b._place = beam.xform
	b.place()
	check(b.ship.parts.size() == 2, "nor right on top of the same one")
	check(put.call("hardpoint", Vector3(0.1, 0, 0), Vector3.RIGHT) == 1, "a hard point has room beside them")
	var steps_back := b._undo.size()
	put.call("plate", Vector3(0, 0.1, 0.5), Vector3.UP)
	check(b._undo.size() == steps_back, "what was refused is nothing to undo")
	b.mirror = true
	check(put.call("crate", Vector3(0.1, 0, -0.9), Vector3.RIGHT) == 2, "two crates with the mirror")
	b.replace_all([])
	b.mirror = false
	b.select("plate")
	b.place()
	beam = b.ship.parts[0]
	check(put.call("hardpoint", Vector3(0, 0.05, 0), Vector3.UP) == 1, "a hard point is sunk into the hull")
	b.mirror = true
	check(put.call("crate", Vector3(0.7, 0.05, 0), Vector3.UP) == 0 and put.call("hardpoint", Vector3(0.2, 0.05, 0.6), Vector3.UP) == 0, "a part and its mirror image can't be in each other")
	b.replace_all(before)
	b.set_process(true)


func wild(folder: String) -> void:
	print("Building in survival")
	main.start_survival()
	var g: Survival = main.survival
	await steps(10)
	var st := g.station
	var here := st.to_global(Vector3(15, 25, 60))
	a.ship = null
	a._airtime = 1e9
	look(here, here + st.global_basis.x * 5.0, st.global_basis.y)
	await steps(5)
	main.field.toggle()
	await process_frame
	check(main.field.menu.visible, "the list of parts opens")
	main.field.menu.chosen.emit("beam")
	main.field.menu.close()
	await steps(3)
	check(f.field.placing() and a.tools.current == Tools.HAND, "a beam is in hand")
	f.field.place()
	check(f.field.sites.size() == 1 and f.field.sites[0].plans.size() == 1, "a click places a hologram")
	var first := f.field.sites[0].to_global(f.field.sites[0].plans[0].at.origin)
	f.take_part("plate")
	look(first + st.global_basis * Vector3(0, 2.0, 0.6), first, st.global_basis.x)
	await steps(12)
	f.field.place()
	check(f.field.sites.size() == 1 and f.field.sites[0].plans.size() == 2, "and one on that")
	f.take_part("welder")
	check(a.tools.current == Tools.WELDER, "the parts menu also has the welder")
	var money := g.money
	look(first + st.global_basis * Vector3(0, -2.0, 0.6), first, st.global_basis.x)
	await steps(5)
	check(a.tools.tip.begins_with("Your suit is short of"), "no ore, no beam (%s)" % a.tools.tip)
	await hold(2.5)
	check(g.builds().is_empty(), "so nothing is built")
	f.bag.add("ore_iron", 100)
	var need: int = g.bill_for("beam", f.field.sites[0].plans[0].parts[0].mass(), first).ore.ore_iron
	await hold(1.0)
	check(g.builds().is_empty() and absf(f.field.sites[0].plans[0].done - 0.5) < 0.05, "half the time is half a beam")
	await hold(1.2)
	check(g.builds().size() == 1 and g.money == money and f.bag.count("ore_iron") == 100 - need, "ore becomes a beam (%d kg)" % need)
	var ship: Ship = g.builds()[0]
	look(first + st.global_basis * Vector3(0, 2.0, 0.6), first, st.global_basis.x)
	await steps(5)
	await hold(2.2)
	check(ship.parts.size() == 2 and ship.groups().size() == 1 and ship.open_seams().is_empty(), "and the plate is welded to it (%d parts)" % ship.parts.size())
	check(f.field.sites.is_empty(), "no holograms are left")
	# One that touches no beam.
	f.take_part("core")
	look(first + st.global_basis * Vector3(0.7, 2.0, 0.8), first + st.global_basis * Vector3(0.7, 0, 0.8), st.global_basis.x)
	await steps(12)
	f.field.place()
	f.take_part("welder")
	f.bag.add("part_core", 1)
	await steps(15)
	print("  on the plate: ", a.tools.tip)
	check(a.tools.tip.begins_with("No beam"), "a core on a bare plate can't be welded")
	a.tools.right_click(f)
	check(f.field.sites.is_empty(), "right click takes a hologram away")
	f.take_part("core")
	look(first + st.global_basis * Vector3(0, -2.0, 0.6), first, st.global_basis.x)
	await steps(12)
	f.field.place()
	f.take_part("welder")
	await steps(3)
	await hold(2.2)
	check(ship.has_type("core") and f.bag.count("part_core") == 0 and g.my_ships().has(ship), "a component from the suit makes it a ship")
	f.take_part("beam")
	look(first + st.global_basis * Vector3(3, 6.0, 3), first + st.global_basis * Vector3(10, 6, 3), st.global_basis.y)
	await steps(12)
	f.field.place()
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	await steps(10)
	check(g.my_ships().size() == 1 and g.my_ships()[0].parts.size() == 3, "the build is saved")
	check(f.field.sites.size() == 1, "and so is a hologram")
	# In the hangar money will do.
	var desk := g.station.to_global(Vector3(76, 4, -20))
	f.bag.load_data([])
	f.bag.add("welder", 1)
	money = g.money
	check(g.bill_for("beam", 2.0, desk).cash > 0 and g.bill_for("beam", 2.0, first).cash == 0, "money counts in the hangar only")
	main.toggle_mode()
	await steps(5)
