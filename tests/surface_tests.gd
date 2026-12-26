extends SceneTree
## Surfaces at the same height, which flicker, and the way through the hangar.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/surface_tests.gd

class Errors extends Logger:
	var count := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1

var errors := Errors.new()
var failures := 0
var main: Node


func check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	layers()
	var folder := OS.get_cache_dir().path_join("voidwright-surfaces-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false # nobody interferes
	await steps(5)
	main.start_survival()
	await steps(30)
	await through()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## How many pairs of parts share a plane, and how many of those are in the same layer.
func shared(ship: Ship) -> Array[int]:
	var planes := {}
	var pairs := {}
	for part in ship.parts:
		if part.layer == 0:
			continue
		for face in PartLayers._faces(part):
			for key: Vector4i in face[0]:
				for other: Array in planes.get_or_add(key, []):
					if other[0] != part and face[1].intersects(other[1]):
						pairs[[other[0], part]] = other[0].layer == part.layer
				planes[key].append([part, face[1]])
	return [pairs.size(), pairs.values().count(true)]


func layers() -> void:
	print("Parts in one plane")
	var ship := Ship.new()
	ship.add_part(Part.create("plate", Transform3D(Basis(), Vector3.ZERO), Vector3(2, 0.1, 2)), false)
	ship.add_part(Part.create("plate", Transform3D(Basis(), Vector3(1, 0, 1)), Vector3(2, 0.1, 2)), false)
	ship.add_part(Part.create("plate", Transform3D(Basis(), Vector3(9, 0, 0)), Vector3(2, 0.1, 2)), false)
	ship.refresh()
	var p := ship.parts
	check(p[0].layer == 1 and p[1].layer == 2 and p[2].layer == 1, "only plates that overlap get other layers")
	check(p[1].node.get_instance_shader_parameter("part_layer") == 2.0, "and are drawn that way")
	check(p[0].xform.origin == Vector3.ZERO and p[1].xform.origin == Vector3(1, 0, 1), "nothing moves")
	p[1].xform.origin = Vector3(5, 0, 5)
	ship.refresh()
	check(p[1].layer == 1, "a part that is moved is sorted again")
	ship.free()
	for name: String in ["fighter", "miner", "frigate"]:
		for faction: String in ["red", "blue"]:
			var one := Factions.make(faction, name)
			var found := shared(one)
			check(found[0] > 0 and found[1] == 0, "%s %s: %d pairs share a plane, %d of them would flicker" % [faction, name, found[0], found[1]])
			one.free()


## A ship flies in at the front of the hangar and out at the back.
func through() -> void:
	print("Through the hangar")
	var st: Station = main.survival.station
	var space := st.get_world_3d().direct_space_state
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = BoxShape3D.new()
	ask.shape.size = Vector3(Printer.LIMIT.x, Printer.LIMIT.y, 2.0)
	ask.transform = st.global_transform * Transform3D(Basis(), Vector3(76.5, 8.0, 15))
	ask.motion = st.global_basis * Vector3(0, 0, -75)
	var free := space.cast_motion(ask)
	check(free[0] == 1.0, "the largest ship that can be built here fits all the way (free for %.0f of 75 m)" % (free[0] * 75.0))
	var ship := Starters.make(0)
	main.flight.take_in(ship, st.global_transform * Transform3D(Basis(), Vector3(76.5, 8.0, 15)))
	var hits := []
	ship.body_entered.connect(func(what: Node) -> void: hits.append(what.name))
	var count := ship.parts.size()
	ship.linear_velocity = st.linear_velocity + st.global_basis * Vector3(0, 0, -20)
	var at := Vector3.ZERO
	for i in 400:
		await physics_frame
		at = st.to_local(ship.world_center())
		if at.z < -50:
			break
	check(at.z < -50, "%s is out at the back, at %s" % [ship.get_meta("name", "the ship"), at])
	check(hits.is_empty() and ship.parts.size() == count, "and touched nothing (%s)" % [hits])
