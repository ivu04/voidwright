extends SceneTree
## The refinery, the crafting table and what things are made of.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/works_tests.gd

class Errors extends Logger:
	var count := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1

var errors := Errors.new()
var failures := 0
var main: Node
var s: Survival


func check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func wait(seconds: float) -> void:
	await steps(ceili(seconds * 60.0))


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-works-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false # nobody interferes
	s = main.survival
	await steps(5)
	recipes()
	paying()
	main.start_survival()
	await steps(60)
	await using()
	await refining()
	await crafting()
	await taking_back()
	await saving()
	more_modules()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## What the components of something sell for.
func worth(make: Dictionary) -> float:
	var sum := 0.0
	for name: String in make:
		sum += make[name] * Market.worth(Market.component(name))
	return sum


func recipes() -> void:
	print("Recipes")
	check(Market.COMPONENTS.size() == 20, "there are 20 components")
	for name: String in Market.COMPONENTS:
		var id := Market.component(name)
		var ore := Market.needs(id)
		check(Items.DEFS.has(id) and not ore.is_empty() and ore.keys().all(Items.is_ore) and Market.seconds(id) > 0.0 and Looks.has_mesh("components", id), "%s is made of ore and takes time" % name)
		check(Market.worth(id) >= ore.keys().reduce(func(sum: int, k: String) -> int: return sum + ore[k] * Market.ORE[k], 0), "%s is worth its ore" % name)
	var used := {}
	for type: String in Parts.PALETTE:
		var make := Market.recipe(type, 1.0)
		used.merge(make)
		check(not make.is_empty() and make.keys().all(func(n: String) -> bool: return Market.COMPONENTS.has(n)), "%s is made of components" % type)
		check(worth(make) < Market.cost(type, 1.0).cash, "taking a bought %s apart earns nothing ($%.0f)" % [type, worth(make)])
	for id: String in Market.TOOLS:
		check(Items.TOOLS.has(id) and Market.TOOLS[id].keys().all(func(n: String) -> bool: return Market.COMPONENTS.has(n)), "%s can be crafted" % id)
	check(used.size() == 20, "every component is good for something (%d)" % used.size())


func paying() -> void:
	print("Ways to pay")
	var rows: Array[Dictionary] = [Market.cost("reactor", 1.0)]
	var refined := 0
	var crafted := Works.needs({"part_reactor": 1})
	var fine := Works.needs(crafted)
	for id: String in fine:
		refined += fine[id]
	var raw := Market.build_from(rows, func(_id: String) -> int: return 0)
	var loose := Market.build_from(rows, func(id: String) -> int: return 999 if id.begins_with("comp_") else 0)
	var ready := Market.build_from(rows, func(_id: String) -> int: return 999)
	var kg: int = raw.ore.values().reduce(func(a: int, b: int) -> int: return a + b)
	check(ready.parts == {"part_reactor": 1} and ready.ore.is_empty(), "a ready piece is all it takes")
	check(loose.ore.is_empty() and loose.parts.keys().all(func(id: String) -> bool: return loose.parts[id] >= crafted[id]) and loose.parts != crafted, "loose components take more than the crafting table")
	check(raw.parts.is_empty() and kg > refined * 1.4, "and raw ore takes the most (%d kg, refined %d)" % [kg, refined])
	var half := Market.build_from(rows, func(id: String) -> int: return 5 if id == "comp_steel" else 0)
	check(half.parts == {"comp_steel": 5} and half.ore.ore_iron < raw.ore.ore_iron and half.ore.ore_iron > 0, "what is missing is made of ore")
	for i in 3:
		var ship := Ship.new()
		ship.load_blueprint(Starters.blueprint(i))
		var list := {}
		for row in Market.bill(ship):
			for name: String in row.make:
				list[Market.component(name)] = list.get(Market.component(name), 0) + ceili(row.make[name])
		var all := Works.needs(list)
		var time: float = list.keys().reduce(func(sum: float, id: String) -> float: return sum + Market.seconds(id) * list[id], 0.0)
		print("  %s: %d components, %.0f s to refine, %s" % [Starters.NAMES[i], list.values().reduce(func(a: int, b: int) -> int: return a + b), time, all])
		print("     from raw ore: ", Market.build_from(Market.bill(ship), func(_id: String) -> int: return 0).ore)
		ship.free()


func stand(at: Vector3, look: Vector3) -> void:
	var st := s.station
	main.flight.astronaut.enter_world(st.to_global(at), st.to_global(look), st.global_basis.y)


func using() -> void:
	print("Using them")
	var a: Astronaut = main.flight.astronaut
	for i in 2:
		var spot: Array = s.station.spots[Station.SPOTS.size() + i]
		stand(Vector3(spot[0].x, 0.95, spot[0].z + 1.6), spot[0])
		await steps(30)
		check(a.grounded and s.prompt() == ["F  refine ore", "F  craft"][i], "you can stand at it and use it (%s)" % s.prompt())
		check(s.use() and s.works_screen.visible and s.works_screen.kind == ["refinery", "crafter"][i], "F opens its screen")
		s.close_screens()
		check(not s.screen_open(), "and it closes")
	check(s.outposts.all(func(o: Station) -> bool: return o.works.modules.size() == 2), "every station has both")


func refining() -> void:
	print("Refining")
	var bag: Inventory = main.flight.bag
	bag.add("ore_iron", 100)
	bag.add("ore_copper", 20)
	var works := s.station.works
	s.works_screen.show_kind("refinery")
	check(s.works_screen._lines.size() == 20, "the refinery lists 20 components")
	s.works_screen.amounts = {"comp_steel": 5, "comp_coil": 2}
	s.works_screen._count()
	s.works_screen._make()
	check(bag.count("ore_iron") == 100 - 12 and bag.count("ore_copper") == 12, "the ore is taken")
	var time := Market.seconds("comp_steel") * 5 + Market.seconds("comp_coil") * 2
	check(is_equal_approx(works.waiting("refinery"), time), "it will take %.0f seconds" % time)
	await wait(Market.seconds("comp_steel") * 1.5)
	check(works.tray.count("comp_steel") == 1 and works.tray.count("comp_coil") == 0, "one comes after another")
	await wait(time)
	check(works.tray.count("comp_steel") == 5 and works.tray.count("comp_coil") == 2 and not works.busy(), "and lies in the tray")
	check(not s.make({"comp_lens": 1}), "without gold there is no lens")
	check(s.have("comp_steel") == 5, "the station can use what is in the tray")


func crafting() -> void:
	print("Crafting")
	var works := s.station.works
	var bag: Inventory = main.flight.bag
	var iron := bag.count("ore_iron")
	s.works_screen.show_kind("crafter")
	check(s.works_screen._lines.has("part_thruster") and s.works_screen._lines.has("welder") and not s.works_screen._lines.has("part_beam"), "it lists devices and tools")
	s.works_screen.amounts = {"part_crate": 2}
	s.works_screen._count()
	check(s.works_screen._go.disabled and s.works_screen._refine.visible and not s.works_screen._refine.disabled, "what is missing can be refined")
	s.works_screen._refine_missing()
	check(bag.count("ore_iron") == iron - 7 * 2 - 8 and works.orders.refinery.size() == 2, "just what is missing")
	check(s.works_screen.amounts.get("part_crate") == 2, "and the choice stays")
	await wait(works.waiting("refinery") + 0.2)
	s.works_screen.refresh()
	check(not s.works_screen._go.disabled, "then it can be crafted")
	s.works_screen._make()
	check(s.have("comp_steel") == 0 and s.have("comp_bolts") == 0 and works.busy("crafter"), "the components are used up")
	await wait(works.waiting("crafter") + 0.2)
	check(works.tray.count("part_crate") == 2 and not works.busy(), "two crates are ready")
	s.works_screen._collect("part_crate")
	check(bag.count("part_crate") == 2 and works.tray.count("comp_coil") == 2, "they go to the suit, the rest stays")
	bag.add("ore_iron", 10)
	check(s.make({"comp_tube": 1, "comp_steel": 2}), "for a pickaxe")
	await wait(works.waiting("refinery") + 0.2)
	check(s.make({"hammer": 1}), "tools are made the same way")
	await wait(works.waiting("crafter") + 0.2)
	check(works.tray.count("hammer") == 1, "and a pickaxe is ready")
	s.close_screens()


func taking_back() -> void:
	print("Taking back")
	var works := s.station.works
	main.flight.bag.add("ore_iron", 60)
	var iron := s.have("ore_iron")
	s.make({"comp_bearing": 10})
	await steps(30)
	s.unmake("refinery", 0)
	check(s.have("ore_iron") == iron - 3 and works.orders.refinery.is_empty(), "an order gives its ore back, but for the one at work")
	await wait(Market.seconds("comp_bearing"))
	check(s.have("comp_bearing") == 1, "which is finished")
	s.unmake("refinery", 0)
	for i in works.tray.slots.size():
		works.tray.slots[i] = {"id": "hammer", "count": 1}
	s.make({"comp_bolts": 1})
	await steps(120)
	check(works.full("refinery"), "a full tray stops it")
	works.tray.take(3)
	await steps(5)
	check(works.tray.count("comp_bolts") == 1 and not works.busy(), "and it goes on when there is room")
	works.tray.load_data([])


func saving() -> void:
	print("Saving")
	main.flight.bag.add("ore_iron", 60)
	var works := s.station.works
	works.tray.add("comp_motor", 3)
	s.make({"comp_steel": 9, "comp_tube": 4})
	await wait(Market.seconds("comp_steel") * 1.5)
	var left := works.waiting("refinery")
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	await steps(2)
	works = s.station.works
	check(works.tray.count("comp_motor") == 3 and works.tray.count("comp_steel") == 1, "the tray is saved")
	check(absf(works.waiting("refinery") - left) < 0.3 and works.modules.size() == 2, "and what is at work (%.1f s of %.1f)" % [works.waiting("refinery"), left])
	var junk := Station.new()
	junk.works.from_data({"modules": [{"kind": "oven"}, 3], "orders": {"refinery": [{"id": "hammer", "count": 2}, {"id": "comp_nothing"}], "crafter": 7}, "tray": "x"})
	check(junk.works.modules.size() == 2 and not junk.works.busy(), "a broken file does no harm")
	junk.free()


func more_modules() -> void:
	print("More modules")
	var post := s.outposts[0]
	check(post.works.add("refinery"), "a third module fits beside the others")
	post.works.modules[2].level = 2
	check(post.works.speed("refinery") == 3, "and together they are three times as fast")
	post.works.order("comp_steel", 30)
	for i in roundi(Market.seconds("comp_steel") * 100) + 5:
		post.works.step_kind("refinery", 0.1)
	check(post.works.tray.count("comp_steel") == 30, "30 plates in a third of the time (%d)" % post.works.tray.count("comp_steel"))
	while post.works.modules.size() < Works.SLOTS.size():
		post.works.add("crafter")
	check(not post.works.add("crafter"), "until every place is taken")
