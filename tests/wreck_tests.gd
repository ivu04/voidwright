extends SceneTree
## Tests how devices lose pieces and shatter, see scripts/wreck.gd.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/wreck_tests.gd

const Errors := preload("res://tests/run_tests.gd").Errors

var failures := 0
var errors := Errors.new()
var world: Node3D
var effects: Effects
var loose := [0] # shards that flew off


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame
		OS.delay_msec(4)


## A device on a hard point on a plate.
func rig(type: String) -> Array:
	var ship := Ship.new()
	var beam := Part.create("beam", Transform3D(), Vector3(0, 0, 3))
	ship.add_part(beam)
	var part := Part.create(type, Transform3D(Basis(), Vector3(0, 0.1 + Parts.DEFS[type].size.y / 2.0, 0)))
	ship.add_part(part)
	ship.refresh()
	ship.debris.connect(func(m: Mesh, at: Transform3D, v: Vector3) -> void:
		loose[0] += 1
		effects.debris(m, at, v))
	ship.wrecked.connect(effects.wreck)
	world.add_child(ship)
	return [ship, part]


static func area(part: Part) -> float:
	var sum := 0.0
	var skins := Wreck.skins_of(part)
	for path: String in skins:
		for f: Dictionary in skins[path][0].faces:
			if f.paint == Wreck.torn():
				continue
			for i in range(0, f.points.size(), 3):
				sum += (f.points[i + 1] - f.points[i]).cross(f.points[i + 2] - f.points[i]).length() / 2.0
	return sum


func _initialize() -> void:
	OS.add_logger(errors)
	world = Node3D.new()
	root.add_child(world)
	effects = Effects.new()
	world.add_child(effects)
	await process_frame
	var t := Time.get_ticks_msec()
	Wreck.warm()
	print("  time: reading the models %d ms" % (Time.get_ticks_msec() - t))
	print("Losing pieces")
	for type: String in Parts.PALETTE:
		if not Parts.is_structure(type):
			await one(type)
	print("Together")
	await engine()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	quit(1 if failures else 0)


func one(type: String) -> void:
	var made := rig(type)
	var ship: Ship = made[0]
	var part: Part = made[1]
	await steps(2)
	var before := area(part)
	var full := Parts.stat(type, "hp")
	var side := part.xform * Vector3(0, part.size.y / 2.0, 0)
	loose[0] = 0
	var left := [1.0]
	var slowest := 0 # on the worker
	var held := 0 # and on the main thread
	for i in 6: # to a tenth of its hit points
		ship._hurt_device(part, side, full * 0.15, 1000.0)
		var began := Time.get_ticks_usec()
		while ship._bite_task >= 0 or not ship._hurt.is_empty():
			if ship._bite_task >= 0:
				WorkerThreadPool.wait_for_task_completion(ship._bite_task)
				slowest = maxi(slowest, Time.get_ticks_usec() - began)
				ship._bite_task = -1
				began = Time.get_ticks_usec()
				ship._end_bites()
				held = maxi(held, Time.get_ticks_usec() - began)
			began = Time.get_ticks_usec()
			ship._step_bites()
			held = maxi(held, Time.get_ticks_usec() - began)
		left.append(area(part) / before)
	await steps(4)
	var falls := true
	for i in 6:
		falls = falls and left[i + 1] <= left[i]
	var solid := 0.0
	for s in part.solids:
		solid += s.volume
	check(falls and left[-1] < 0.96 and left[-1] > 0.15 and loose[0] >= 3 and ship.parts.has(part) and (Panels.light(type) or ship.groups().size() == 1), # what sits on a control panel is not welded to the beam
		"%s: %d pieces come off, %d%% of it is left (%d ms a hit, %.1f ms of them for the game itself, %d shapes)" % [type, loose[0], left[-1] * 100.0, slowest / 1000.0, held / 1000.0, part.solids.size()])
	ship._hurt_device(part, side, full, 1000.0)
	t0 = Time.get_ticks_usec()
	var job: Dictionary = effects._breaking[0].job
	while not effects._breaking.is_empty():
		await physics_frame
	check(not ship.parts.has(part) and job.shards.size() >= 5, "then all of it shatters (%d shards, %d ms)" % [job.shards.size(), (Time.get_ticks_usec() - t0) / 1000.0])
	effects.clear()
	ship.queue_free()
	await steps(2)


var t0 := 0


## What a player does: shots at an engine, until it is gone.
func engine() -> void:
	var made := rig("thruster")
	var ship: Ship = made[0]
	var part: Part = made[1]
	await steps(3)
	var mass := ship.mass
	loose[0] = 0
	var shots := 0
	while ship.parts.has(part) and shots < 30:
		var hit := part.raycast(Vector3(0.05, 3, 0.1), Vector3.DOWN)
		if hit.is_empty():
			hit = part.raycast(Vector3(randf_range(-0.3, 0.3), 3, randf_range(-0.4, 0.4)), Vector3.DOWN)
		if not hit.is_empty():
			ship.hit_soon(hit.point, 22.0, 0.3)
		shots += 1
		await steps(12)
		if shots == 4:
			while ship._bite_task >= 0 or not ship._hurt.is_empty():
				await steps(1)
			check(part.bitten > 0 and loose[0] > 0 and not part.worn.is_empty() and ship.mass == mass, "four bullets take pieces off an engine (%d), and it still counts as whole" % loose[0])
			var copy := Ship.new()
			copy.load_blueprint(ship.to_blueprint())
			check(copy.parts.size() == 2 and copy.parts[1].worn.is_empty(), "a saved ship comes back whole")
			copy.free()
			var deep := Part.create("thruster", part.xform)
			check(part.pieces().size() > 1 and deep.pieces().size() == 1, "shots go into the holes")
	check(shots < 30, "it is gone after %d of them" % shots)
	await steps(20)
	ship.queue_free()
	# The end of a barrel does not stay in the air when its middle is gone.
	made = rig("cannon")
	part = made[1]
	await steps(2)
	var job := {"part": part, "skins": Wreck.skins_of(part), "at": Vector3(0, 0, -0.35), "count": 1, "size": 0.45, "solids": part.solids, "box": part.bounds, "now": 0.0, "mount": Plane(Vector3.BACK, 0.9)}
	Wreck.bite(job)
	var front := 0.0
	for f: Dictionary in job.worn[""].skin.faces:
		front = minf(front, f.area.position.z)
	check(front > -0.6, "the front of a gun falls off when its barrel is cut (%.2f m left)" % -front)
	made[0].queue_free()
	# A ship that disappears while a piece is being cut.
	made = rig("huge")
	await steps(2)
	made[0]._hurt_device(made[1], Vector3(0, 4, 0), 900.0, 1000.0)
	made[0]._step_bites()
	made[0].free()
	made = rig("huge")
	await steps(2)
	made[0]._hurt_device(made[1], Vector3(0, 4, 0), 1e6, 1000.0)
	await steps(1)
	effects.clear()
	await steps(3)
