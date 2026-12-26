extends SceneTree
## The guns that swivel: how far and how fast they turn, that they follow the mouse and hit
## what is there, and that no ready-made ship has one.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/swivel_tests.gd

const Yard := preload("res://tests/swivel_yard.gd")

var failures := 0
var errors := preload("res://tests/survival_tests.gd").Errors.new()
var main: Node
var f: Flight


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
	seed(5)
	var folder := OS.get_cache_dir().path_join("voidwright-swivels-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	Options.mouse_aim = false # these move the stick
	f = main.flight
	await steps(5)
	lists()
	joint()
	main.toggle_mode()
	f.encounters.on = false
	await steps(5)
	await piloting()
	await others()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func lists() -> void:
	print("Lists")
	for type: String in Swivel.TYPES:
		var fixed := Swivel.kind(type)
		check(type in Parts.PALETTE and type in Parts.GUNS and Items.DEFS.has(Market.item(type)) and Parts.locks_on(type, "hardpoint"), "%s can be built" % type)
		check(Market.DEVICES[type].cash > Market.DEVICES[fixed].cash * 1.5, "and costs more: %d instead of %d" % [Market.DEVICES[type].cash, Market.DEVICES[fixed].cash])
	var with := []
	for file in DirAccess.get_files_at("res://ships"):
		if "_swivel" in FileAccess.get_file_as_string("res://ships/" + file):
			with.append(file)
	check(with.is_empty() and not DirAccess.get_files_at("res://ships").is_empty(), "no ready-made ship has one %s" % [with])


func joint() -> void:
	print("The joint")
	var ship: Ship = Yard.make(["cannon_swivel"])
	root.add_child(ship)
	ship.freeze = true
	var gun: Part = ship.swivels("cannon_swivel")[0]
	check(Swivel.aim(gun).angle_to(Vector3.FORWARD) < 0.001, "it rests straight ahead")
	var from := ship.global_transform * gun.xform * Swivel.ball(gun.type).origin
	var way := Vector3(0.4, 0.2, -1).normalized()
	Swivel.step(ship, gun, from + way * 100.0, 0.05)
	check(absf(Swivel.aim(gun).angle_to(Vector3.FORWARD) - 0.05 * Swivel.TURN.cannon_swivel) < 0.001, "it takes time to turn")
	for i in 60:
		Swivel.step(ship, gun, from + way * 100.0, 1.0 / 60.0)
	check(Swivel.aim(gun).angle_to(way) < 0.001, "it gets there")
	var barrel: Node3D = gun.node.get_node("gun")
	check((-barrel.global_basis.z).angle_to(way) < 0.001, "and looks like it")
	for i in 90:
		Swivel.step(ship, gun, from + Vector3(0, 3, -1) * 100.0, 1.0 / 60.0)
	check(absf(Swivel.aim(gun).angle_to(Vector3.FORWARD) - Swivel.MOST) < 0.001 and Swivel.aim(gun).y > 0.5, "it stops at %d degrees" % roundi(rad_to_deg(Swivel.MOST)))
	for i in 90:
		Swivel.step(ship, gun, from + Vector3(0.1, 0, 1) * 100.0, 1.0 / 60.0)
	check(Swivel.aim(gun).angle_to(Vector3.FORWARD) < 0.001, "it does not try to look behind itself")
	var again := Ship.new()
	again.load_blueprint(JSON.parse_string(JSON.stringify(ship.to_blueprint())))
	check(again.has_type("cannon_swivel") and again.swivels("cannon_swivel").size() == 1, "it is saved with the ship")
	again.free()
	ship.queue_free()


## In the seat, with the mouse as stick. Each kind has to hit a plate far to the side of where
## the ship looks, and the fixed gun has to miss it.
func piloting() -> void:
	print("Piloting")
	var at := Vector3(0, 300, 0)
	for type: String in Swivel.TYPES + ["cannon"]:
		var ship: Ship = Yard.make([type])
		f.take_in(ship, Transform3D(Basis(), at))
		await steps(3)
		f.astronaut.sit(ship, ship.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
		await steps(2)
		check(f.flown() == ship and ship.weapon == type, "%s is in hand" % type)
		f.stick = Vector2(0.55, -0.3)
		var way := Swivel.mouse_way(f, ship)
		check(way.x > 0.2 and way.y > 0.1, "the mouse points right and up")
		var target := Ship.new()
		target.add_part(Part.create("plate", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO), Vector3(6, 0.1, 6)))
		target.refresh()
		f.take_in(target, Transform3D(Basis(), f.astronaut.eye() + way * 60.0))
		target.look_at(ship.global_position)
		var shots := []
		ship.fired.connect(func(_a: Vector3, _b: Vector3, _c: Ship, gun: String) -> void: shots.append(gun))
		ship.beamed.connect(func(_a: Vector3, _b: Vector3, _c: Ship, _g: Part) -> void: shots.append("laser"))
		var before := target.mass
		for i in 150:
			ship.freeze = false
			ship.linear_velocity = Vector3.ZERO
			ship.angular_velocity = Vector3.ZERO
			ship.global_transform = Transform3D(Basis(), at) # the stick would turn it
			f.stick = Vector2(0.55, -0.3)
			await physics_frame
			if i == 40 and type in Swivel.TYPES:
				var gun: Part = ship.swivels(type)[0]
				var from := ship.global_transform * Swivel.muzzle(gun)
				var on := f.first_hit(from, ship.global_basis * Swivel.aim(gun), 200.0, ship.get_rid())
				check(on.get("ship") == target and from.direction_to(Swivel.pointed(f, ship)).angle_to(ship.global_basis * Swivel.aim(gun)) < 0.01, "the gun followed the mouse")
			if i > 40: # the mouse button does not work in a test
				ship.trigger = true
				ship.mouse_point = Swivel.pointed(f, ship) if type in Swivel.TYPES else Vector3.INF
				ship._shoot(1.0 / 60.0)
		await steps(30)
		var hurt := not is_instance_valid(target) or target.mass < before - 0.001 or target.linear_velocity.length() > 0.01 # holed, or pushed
		check(hurt == (type in Swivel.TYPES), "%s %s a plate off to the side (%d shots, all %s)" % [type, "hits" if hurt else "misses", shots.size(), shots[0] if shots else "-"])
		if type in Swivel.TYPES:
			check(not shots.is_empty() and shots.all(func(s: String) -> bool: return s == Swivel.kind(type)), "it shoots like the fixed one")
		f.stick = Vector2.ZERO
		f.astronaut.stand()
		for s: Variant in [ship, target]:
			if is_instance_valid(s):
				s.queue_free()
		await steps(3)


## Whoever else flies a ship aims with aim_point, and an empty ship lets its guns rest.
func others() -> void:
	print("Without the player")
	var ship: Ship = Yard.make(["cannon_swivel"])
	f.take_in(ship, Transform3D(Basis(), Vector3(300, 300, 0)))
	var gun: Part = ship.swivels("cannon_swivel")[0]
	for i in 60:
		ship.trigger = true
		ship.aim_point = ship.global_position + Vector3(-40, 0, -100)
		await physics_frame
	check((ship.global_basis * Swivel.aim(gun)).angle_to(Vector3(-40, 0, -100)) < 0.1, "a pilot who is not the player aims it too")
	ship.trigger = false
	await steps(60)
	check(Swivel.aim(gun).angle_to(Vector3.FORWARD) < 0.01, "it goes back to rest")
	ship.queue_free()
	await steps(2)
