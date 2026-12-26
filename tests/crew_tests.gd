extends SceneTree
## Ships whose pilot is killed: they stay whole, get no more orders, and can be taken.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/crew_tests.gd

const Clip := preload("res://tests/clip_tests.gd")
var failures := 0
var errors := Clip.Errors.new()
var main: Node
var f: Flight
var e: Encounters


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
	seed(7)
	var folder := OS.get_cache_dir().path_join("voidwright-crew-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	e = f.encounters
	await steps(5)
	main.toggle_mode()
	e.on = false
	await steps(5)
	await fighter()
	await frigate()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func bring(kind: String, numbers: Dictionary) -> Dictionary:
	f.astronaut.stand()
	f.astronaut.enter_world(Vector3(0, 900, 0), Vector3(1, 900, 0))
	var done := false
	for i in 20:
		done = done or e.spawn(kind, "red", numbers)
	check(done, "%s turns up" % kind)
	for i in 1800:
		if e.groups[-1].coming == 0:
			break
		await physics_frame
	return e.groups[-1]


func seats(s: Ship) -> Array:
	return s.of_type("seat").duplicate()


## Shoots at a seat with the cannon from close by, until whoever sits there is dead. Returns how many shots that took.
func shoot(s: Ship, seat: Part) -> int:
	for i in 12:
		if seat.slain or not s.parts.has(seat):
			return i
		var way := (s.global_basis * (seat.xform.basis * Vector3(0, 0.15, -1))).normalized()
		var goal := s.global_transform * seat.center()
		f._on_fired(goal + way * 12.0, -way, f.player)
		f._shots[-1].v += s.linear_velocity - f.player.linear_velocity
		await steps(25)
	return -1


func fighter() -> void:
	print("A fighter")
	var g := await bring("hunters", {"fighter": 1})
	var s: Ship = g.crew[0].ship
	await steps(120)
	check(s.move_input != Vector3.ZERO, "its pilot flies it")
	s.cruise = 0.5
	var seat: Part = seats(s)[0]
	var count := s.parts.size()
	var dampers := s.dampers
	var shots := await shoot(s, seat)
	check(seat.slain and s.parts.has(seat), "shots into the cockpit kill the pilot (%d)" % shots)
	check(s.has_type("core") and s.has_type("reactor") and not s._thrusters.is_empty(), "the ship still has its computer, reactor and engines (%d of %d parts)" % [s.parts.size(), count])
	await steps(5)
	var still := true
	for i in 120:
		await physics_frame
		still = still and s.move_input == Vector3.ZERO and s.turn_input == Vector3.ZERO and not s.trigger and s.cruise == 0.0
	check(still, "nobody gives it orders and the throttle is 0")
	check(s.dampers == dampers, "its dampers are as they were")
	check(s.power_ratio > 0.99, "it has power")
	check(e.groups.is_empty() and s.has_meta("npc") and e.is_adrift(s), "it counts as beaten")
	check(f.gunnery.foes_of(s).is_empty(), "and is after nobody")
	check(seat.node.get_node("pilot").mesh == Crew.mesh("red", false), "the pilot hangs in the straps")

	var again := Ship.new()
	again.load_blueprint(s.to_blueprint())
	check(seats(again)[0].slain and not again.has_crew(), "a saved ship keeps them dead")
	again.free()

	var a := f.astronaut
	a.ship = s
	a.target = {"part": seat}
	a.interact()
	check(seat.pilot == "" and not a.seated(), "you pull the pilot out")
	a.target = {"part": seat}
	a.interact()
	await steps(5)
	check(f.flown() == s and not s.has_meta("npc") and not e.is_adrift(s), "you sit down and the ship is yours")
	var v := s.linear_velocity
	var ahead := -(s.global_basis * seat.xform.basis.z).normalized()
	Input.action_press("forward")
	await steps(60)
	Input.action_release("forward")
	check((s.linear_velocity - v).dot(ahead) > 1.0, "and it flies (%.1f m/s faster)" % (s.linear_velocity - v).dot(ahead))


func frigate() -> void:
	print("A frigate")
	var g := await bring("escort", {"frigate": 1, "fighter": 0})
	var p: Pilot = g.crew[0]
	var s := p.ship
	var all := seats(s)
	await steps(30)
	for i in all.size():
		check(p.alive() and p in g.crew, "with %d of %d alive somebody flies it" % [all.size() - i, all.size()])
		s.hit_soon((all[i] as Part).center(), 60.0, 0.3)
		await steps(60)
		check(all[i].slain or not s.parts.has(all[i]), "one more is dead")
	check(not p.alive() and s.has_type("core") and not p in g.crew, "then nobody does, and it is whole")
	check(s.move_input == Vector3.ZERO and s.turn_input == Vector3.ZERO, "it gets no orders")
