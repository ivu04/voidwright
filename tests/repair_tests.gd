extends SceneTree
## Hangars where nothing breaks, and ships that carry their blueprint to be repaired by.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/repair_tests.gd

var failures := 0
var errors := Errors.new()
var main: Node


class Errors extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1


func check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func settle(ship: Ship) -> void:
	for i in 600:
		await physics_frame
		if not is_instance_valid(ship) or (not ship._working() and ship._burns.is_empty() and ship._stale.is_empty() and ship._blasts.is_empty()):
			return


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-repair-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false
	await steps(5)
	seed(7)
	every_ship()
	hinged()
	await bitten()
	console()
	main.start_survival()
	await steps(30)
	await in_the_hangar()
	await by_hand()
	await by_the_robots()
	await saved()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## Type, place, and size of all parts, and how much weld and line there is.
func sum_of(ship: Ship) -> Array:
	return [ship.parts.size(), snappedf(ship.mass, 0.01), snappedf(ship.welds.reduce(func(s: float, w: Dictionary) -> float: return s + Weld.length(w), 0.0), 0.1), ship.lines.size(), ship.groups().size(), snappedf(ship.lines.reduce(func(s: float, l: Dictionary) -> float: return s + Lines.length(l), 0.0), 0.1)]


## Breaks a ship in several ways and puts it back together at once.
func every_ship() -> void:
	print("Blueprints")
	for name: String in Starters.NAMES:
		var ship := Starters.make(Starters.NAMES.find(name))
		root.add_child(ship)
		ship.plan = RepairPlan.of(ship)
		var before := sum_of(ship)
		check(ship.plan.needs(ship).is_empty(), "%s: nothing is wrong with it at first" % name)
		var lost := []
		ship.split_off.connect(func(piece: Ship) -> void: lost.append(piece))
		for i in 4:
			if ship.parts.is_empty():
				break
			var part: Part = ship.parts[randi() % ship.parts.size()]
			ship.shatter(ship.to_global(part.center()), 1.6, 6.0)
			if not ship.parts.is_empty():
				ship.hit(ship.to_global(ship.parts[randi() % ship.parts.size()].center()), 200.0, 0.5)
		var broken := sum_of(ship)
		var needs := ship.plan.needs(ship).size()
		check(needs > 0 and broken != before, "a crash leaves %d things to repair" % needs)
		var start := Time.get_ticks_msec()
		var fresh := ship.plan.restore_all(ship)
		check(sum_of(ship) == before, "and all is as it was, %s %s, %d new parts, %d ms" % [before, sum_of(ship), fresh.size(), Time.get_ticks_msec() - start])
		check(ship.plan.needs(ship).is_empty(), "with nothing left to repair (%s)" % [ship.plan.needs(ship).slice(0, 5)])
		for piece: Ship in lost:
			piece.free()
		ship.free()


## A door that stands open gets its lost parts back where it is now.
func hinged() -> void:
	print("Hinges")
	var ship := Starters.make(Starters.NAMES.size() - 1)
	root.add_child(ship)
	ship.plan = RepairPlan.of(ship)
	var h: Hinge = ship.hinges.all.filter(func(x: Hinge) -> bool: return x.leader == x and x.a.type == "barrel")[0]
	h._look_around()
	var side := h.side.duplicate()
	var t := h.turn(40.0)
	for part: Part in side:
		part.xform = t * part.xform
	for w in ship.welds:
		if w.a in side:
			w.from = t * w.from
			w.to = t * w.to
	ship.refresh()
	check(ship.plan.needs(ship).filter(func(n: Dictionary) -> bool: return n.has("slot")).is_empty(), "an open door is not damage")
	var sheet: Part = side.filter(func(p: Part) -> bool: return Parts.is_structure(p.type) and p != h.b)[0]
	var at := sheet.xform
	var slot := sheet.slot
	ship.remove_part(sheet)
	ship.refresh()
	var back := ship.plan.restore(ship, slot)
	check(back != null and back.xform.is_equal_approx(at), "a piece of an open door comes back where the door is")
	ship.free()


## Devices lose pieces as they are damaged. A repair brings those back.
func bitten() -> void:
	print("Pieces of devices")
	var ship := Starters.make(0)
	root.add_child(ship)
	ship.gravity_scale = 0.0
	ship.plan = RepairPlan.of(ship)
	var engine: Part = ship.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES)[0]
	await steps(2)
	var mesh := engine.node.mesh
	var full := engine.hp
	ship._hurt_device(engine, engine.center(), full * 0.7, 1.0)
	for i in 600:
		await physics_frame
		if not engine.worn.is_empty():
			break
	check(not engine.worn.is_empty() and engine.node.mesh != mesh, "a damaged %s loses pieces" % engine.type)
	ship._hurt_device(engine, engine.center(), full * 0.1, 1.0)
	await steps(1) # more are being cut off right now
	ship.plan.restore(ship, engine.slot)
	await steps(60)
	check(engine.worn.is_empty() and engine.bitten == 0 and engine.hp == full and engine.node.mesh == engine.mesh(), "and has them back after the repair")
	check(ship.plan.needs(ship).is_empty(), "with nothing left to do")
	ship.free()


## Control panels hang on each other and on the seat, and nothing of it is welded.
func console() -> void:
	print("Control panels")
	var bench := preload("res://tests/panel_tests.gd")
	var ship: Ship = bench.hull()
	var seat: Part = bench.find(ship, "seat")
	var panel: Part = bench.put(ship, "panel", seat, seat.xform * Panels.RAIL[0])
	var button: Part = bench.put(ship, "button", panel, panel.xform * Vector3(-0.5, 0.1, 0))
	button.setup.does = "dock"
	var screen: Part = bench.put(ship, "screen", panel, panel.xform * Vector3(0.2, 0, 0))
	ship.refresh()
	root.add_child(ship)
	ship.plan = RepairPlan.of(ship)
	var before := sum_of(ship)
	check(ship.latches.size() >= 3 and ship.plan.needs(ship).is_empty(), "a console on a seat is whole (%s)" % [ship.plan.needs(ship)])
	var slot := button.slot
	for part: Part in [button, screen, panel, seat]:
		ship.remove_part(part)
	ship.refresh()
	check(ship.plan.needs(ship).size() >= 4, "without it there are %d things to repair" % ship.plan.needs(ship).size())
	check(ship.plan.restore(ship, slot) == null, "a button can't come before its panel")
	ship.plan.restore_all(ship)
	check(sum_of(ship) == before and ship.plan.needs(ship).is_empty(), "it all comes back (%s %s)" % [before, sum_of(ship)])
	check(ship.plan.on(ship)[slot][0].setup.does == "dock", "and the button does what it did")
	ship.free()


func yard(at: Vector3) -> Vector3:
	return main.survival.station.to_global(at)


func put(ship: Ship, name: String, at: Vector3) -> void:
	ship.set_meta("name", name)
	ship.plan = RepairPlan.of(ship)
	main.flight.take_in(ship, main.survival.station.global_transform * Transform3D(Basis(), at))


func in_the_hangar() -> void:
	print("In the hangar")
	var f: Flight = main.flight
	var ship := Starters.make(0)
	put(ship, "Kestrel", Vector3(76, 8, -20))
	await steps(30)
	var before := sum_of(ship)
	for gun: String in ["cannon", "railgun", "pdc"]:
		for i in 4:
			f._on_fired(ship.world_center() + ship.global_basis * Vector3(9, 0.3 * i, 0.5 * i), -ship.global_basis.x, main.survival.station, gun)
	f.fire_bullet(ship.world_center() + ship.global_basis * Vector3(9, 0, 0), -ship.global_basis.x, Vector3.ZERO, Vector3.ZERO)
	await steps(60)
	await settle(ship)
	check(f._shots.is_empty() and sum_of(ship) == before and ship.plan.needs(ship).is_empty(), "shots do nothing to a ship")
	ship.cut_soon([Vector3.ZERO, Vector3(0, 0, 1)], 500.0, 500.0, 0.6)
	ship.shatter(ship.world_center(), 3.0, 9.0)
	ship.hit(ship.world_center(), 900.0, 1.0)
	await settle(ship)
	check(sum_of(ship) == before and ship.plan.needs(ship).is_empty(), "nor do a laser, a blow or an explosion")
	for way: Vector3 in [Vector3(-40, 0, 0), Vector3(0, -40, 0), Vector3(10, 0, -45)]: # the open side is the other way
		ship.global_transform = main.survival.station.global_transform * Transform3D(Basis(), Vector3(76, 8, -20))
		ship.linear_velocity = main.survival.station.global_basis * way
		ship.angular_velocity = Vector3.ZERO
		await steps(45)
	await settle(ship)
	check(sum_of(ship) == before and ship.plan.needs(ship).is_empty(), "and it can hit the walls at 45 m/s")
	# The same outside.
	ship.global_transform = main.survival.station.global_transform * Transform3D(Basis(), Vector3(76, 90, -20))
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	await steps(5)
	check(not ship.safe_at(ship.world_center()), "above the station it is not safe")
	f._on_fired(ship.world_center() + ship.global_basis * Vector3(12, 0, 0), -ship.global_basis.x, main.survival.station, "railgun")
	await steps(60)
	await settle(ship)
	check(not ship.plan.needs(ship).is_empty(), "there a slug leaves %d things to repair" % ship.plan.needs(ship).size())
	ship.free()


## A small ship out in space, repaired with the welder, by looking at the holograms.
func by_hand() -> void:
	print("By hand")
	var f: Flight = main.flight
	var s: Survival = main.survival
	var a := f.astronaut
	var ship := Starters.make(0)
	var up := Vector3(76, 90, -20)
	put(ship, "Kestrel", up)
	await steps(10)
	var before := sum_of(ship)
	var engine: Part = ship.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES)[0]
	var type := engine.type
	var slot := engine.slot
	ship._hurt_device(engine, engine.center(), 1e6, 0.3)
	ship._after_loss()
	await settle(ship)
	check(not ship.parts.has(engine), "the %s is shot off" % type)
	f.bag.load_data([])
	f.bag.add("welder", 1)
	f.choose(0)
	a.enter_world(ship.to_global(engine.xform.origin + Vector3(0, 0, 3.0)), ship.to_global(engine.xform.origin), ship.global_basis.y)
	await steps(5)
	a.velocity = ship.linear_velocity
	var sites := f.field.sites.filter(func(x: Variant) -> bool: return is_instance_valid(x) and x.repairs)
	check(sites.size() == 1 and sites[0].host == ship, "with the welder in hand the holograms are there")
	var plan: Dictionary = {}
	for p: Dictionary in sites[0].plans:
		if p.get("slot", -1) == slot:
			plan = p
	check(not plan.is_empty() and plan.gone, "one of them is the engine")
	var why: String = f.field.trouble(sites[0], plan)
	check(why.begins_with("Your suit is short of"), "it takes material (%s)" % why)
	f.bag.add(Market.item(type), 1)
	check(f.field.trouble(sites[0], plan) == "", "an engine from the shop will do (%s)" % f.field.trouble(sites[0], plan))
	var seen: Dictionary = f.field.aimed_plan(a.eye(), a.eye().direction_to(sites[0].to_global(engine.center())), 5.0)
	check(not seen.is_empty(), "it is under the crosshair")
	f.field.work(sites[0], plan, 5.0)
	check(ship.plan.on(ship).has(slot) and f.bag.count(Market.item(type)) == 0, "the welder makes it real, and the engine is used up")
	s.creative = true # for the rest, nothing costs anything
	for round in 40:
		await steps(26)
		sites = f.field.sites.filter(func(x: Variant) -> bool: return is_instance_valid(x) and x.repairs and not x.is_queued_for_deletion())
		if sites.is_empty():
			break
		for p: Dictionary in sites[0].plans.duplicate():
			if is_instance_valid(sites[0]) and f.field.trouble(sites[0], p) == "":
				f.field.work(sites[0], p, 5.0)
	s.creative = false
	check(sum_of(ship) == before and sites.is_empty(), "then everything is as it was (%s %s)" % [before, sum_of(ship)])
	f.choose(Inventory.QUICK)
	await steps(3)
	# A cut cable shows as well.
	var cable: Dictionary = ship.lines[0]
	ship.cut_section(cable, cable.path[0])
	ship.refresh()
	check(ship.plan.needs(ship).any(func(n: Dictionary) -> bool: return n.has("line")), "a cut cable is to be repaired")
	f.choose(0)
	await steps(30)
	sites = f.field.sites.filter(func(x: Variant) -> bool: return is_instance_valid(x) and x.repairs)
	check(sites.size() == 1 and sites[0].plans[0].has("line"), "and has a hologram")
	f.field.work(sites[0], sites[0].plans[0], 5.0)
	check(sum_of(ship) == before, "that lays it again")
	# What is built on becomes part of the blueprint.
	var beam: Part = ship.parts.filter(func(p: Part) -> bool: return p.type == "beam")[0]
	var site := f.field.site_for(ship)
	var more := f.field.add_plan(site, "beam", Vector3(0.2, 0.2, 1.0), beam.xform * Transform3D(Basis(), Vector3(0, 0.2, 0)))
	f.field._finish(site, more)
	var added: Part = ship.parts[-1]
	check(added.slot == ship.plan._entries.size() - 1, "a beam that is built on goes into the blueprint")
	ship.remove_part(added)
	ship.refresh()
	check(ship.plan.needs(ship).size() == 1 and ship.plan.restore(ship, ship.plan.needs(ship)[0].slot) != null, "and can be repaired too")
	ship.free()
	f.field.clear()
	await steps(3)


func by_the_robots() -> void:
	print("By the robots")
	var s: Survival = main.survival
	var ship := Starters.make(0)
	put(ship, "Kestrel", Vector3(74, 9, -20))
	ship.rotate_object_local(Vector3.UP, 1.2)
	await steps(5)
	var before := sum_of(ship)
	Shelter.stations = []
	ship.shatter(ship.to_global(Vector3(0, 0, -2)), 1.8, 6.0)
	ship.hit(ship.world_center(), 900.0, 0.6)
	await settle(ship)
	Shelter.stations = s.stations()
	main.flight.astronaut.enter_world(yard(Vector3(61.9, 0.9, -11.6)), yard(Vector3(60, 1.5, -11.6)), s.station.global_basis.y)
	await steps(20)
	check(s.to_mend() == ship, "the desk knows the broken ship")
	s.hangar.open()
	check(s.hangar.designs[s.hangar.at].name == "Repair Kestrel" and s.hangar._go.text == "Repair it", "and offers to repair it first")
	var price: int = s.hangar._offers.buy.cash
	var whole := Market.total(Market.bill(s.hangar._model))
	check(price > 0 and price < whole, "for less than a new one (%s of %s)" % [Market.cash(price), Market.cash(whole)])
	s.money = whole
	s.hangar.refresh()
	s.hangar.way = "buy"
	s.hangar._show_ways()
	check(not s.hangar._go.disabled, "it can begin (%s)" % s.hangar._why.text)
	s.hangar._order()
	check(s.money == whole - price and s.station.printer.busy(), "that is paid, and the robots begin")
	var n := 0
	while s.station.printer.busy() and n < 60 * 90:
		await physics_frame
		n += 1
	await steps(5)
	check(sum_of(ship) == before and ship.plan.needs(ship).is_empty(), "after %d s it is whole (%s %s)" % [n / 60, before, sum_of(ship)])
	check(not ship.freeze and ship.is_inside_tree() and ship in s.my_ships() and s.station.to_local(ship.world_center()).distance_to(Printer.BED) < 9.0, "and stands on the platform, ready to fly")
	check(s.to_mend() == null, "with nothing left to do")


## The blueprint is saved with the ship, and a lost part is still known after that.
func saved() -> void:
	print("Saved")
	var ship: Ship = main.survival.my_ships()[0]
	var before := sum_of(ship)
	var engine: Part = ship.parts.filter(func(p: Part) -> bool: return p.type in Parts.ENGINES)[0]
	ship.remove_part(engine)
	ship.refresh()
	var data: Dictionary = JSON.parse_string(JSON.stringify(Survival.pack(ship)))
	var again := Survival.unpack(data)
	root.add_child(again)
	var needs := again.plan.needs(again)
	check(needs.filter(func(x: Dictionary) -> bool: return x.has("slot")).size() == 1 and needs[0].slot == engine.slot, "the missing engine is still missing (%s)" % [needs])
	again.plan.restore_all(again)
	check(sum_of(again) == before, "and can be put back (%s %s)" % [before, sum_of(again)])
	data.erase("plan")
	for d: Dictionary in data.ship:
		d.erase("n")
	var old := Survival.unpack(data)
	check(old.plan.needs(old).is_empty(), "a ship from an older game goes by how it was saved")
	old.free()
	again.free()
	# Without its core it is still yours.
	ship.remove_part(ship.parts.filter(func(p: Part) -> bool: return p.type == "core")[0])
	ship.refresh()
	check(ship in main.survival.builds(), "a ship without its core is kept as well")
