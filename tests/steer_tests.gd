extends SceneTree
## Turning in place, also for ships with more engines on one side than on the other.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/steer_tests.gd

const AXES := {"pitch": Vector3.RIGHT, "yaw": Vector3.UP, "roll": Vector3.BACK}
var failures := 0
var errors := preload("res://tests/survival_tests.gd").Errors.new()
var main: Node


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
	var folder := OS.get_cache_dir().path_join("voidwright-steer-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false
	await steps(5)
	main.start_survival(true)
	await steps(10)
	for ship: Ship in main.survival.my_ships():
		ship.queue_free()
	await steps(3)
	for kind: String in ["even", "one side", "one corner"]:
		for i in Starters.NAMES.size():
			await turning(i, kind)
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## A starter ship, whole or without the small engines on its right side, or but for one of them in each direction.
func made(i: int, kind: String) -> Ship:
	var ship := Starters.make(i)
	var kept := {}
	for p: Part in ship.parts.filter(func(q: Part) -> bool: return q.type in Parts.ENGINES):
		var way := Vector3i((-p.xform.basis.z).round())
		var gone := kind == "one side" and p.center().x > ship.center_of_mass.x + 0.2 and p.type != "huge"
		if kind == "one corner":
			gone = kept.has(way)
			kept[way] = true
		if gone:
			ship.remove_part(p)
	ship.refresh()
	return ship


## Puts it far from everything.
func put(ship: Ship) -> void:
	var rock: BigRock = main.survival.rock
	main.flight.take_in(ship, Transform3D(Basis(), rock.to_global(Vector3(0, 60000, 0)) - ship.center_of_mass))
	await steps(3)


func turning(i: int, kind: String) -> void:
	for axis: String in AXES:
		for damped: bool in [false, true]:
			var ship := made(i, kind)
			await put(ship)
			ship.dampers = damped
			var from := ship.world_center()
			ship.turn_input = AXES[axis]
			ship.manned = true
			await steps(120)
			var pace := ship.angular_velocity.length() / ship.turn_rate()
			var speed := ship.linear_velocity.length()
			ship.turn_input = Vector3.ZERO
			await steps(120)
			var off := ship.world_center().distance_to(from)
			check(off < 0.1 and speed < 0.05 and ship.linear_velocity.length() < 0.05,
				"%s, %s, %s, dampers %s: turns at %d%%, moves %.2f m, %.2f m/s in the turn and %.2f m/s after it" % [Starters.NAMES[i], kind, axis, "on" if damped else "off", roundi(pace * 100.0), off, speed, ship.linear_velocity.length()])
			ship.queue_free()
			await steps(1)

