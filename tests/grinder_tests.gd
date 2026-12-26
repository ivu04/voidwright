extends SceneTree
## The grinder in the hand, the one on a ship, and storage that opens: on ships and at the stations.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/grinder_tests.gd

const Survive := preload("res://tests/survival_tests.gd")

var failures := 0
var errors := Survive.Errors.new()
var main: Node
var f: Flight
var a: Astronaut
var notes: Array[String] = []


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
	var folder := OS.get_cache_dir().path_join("voidwright-grinder-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	a = f.astronaut
	f.message.connect(func(text: String) -> void: notes.append(text))
	await steps(5)
	tables()
	main.builder.replace_all(_plan())
	main.toggle_mode()
	await steps(5)
	a.boots = false
	a._airtime = 1e9
	await by_hand()
	await storage()
	await by_ship()
	main.toggle_mode()
	await steps(3)
	await stations()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## A long beam with a beam across its end, a core, a crate and a reactor on it.
func _plan() -> Array:
	var plan := Ship.new()
	plan.add_part(Part.create("beam", Transform3D()))
	plan.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1.1, 0, -1.5)), Vector3(0.2, 0.2, 2.0)))
	plan.add_part(Part.create("beam", Transform3D(Basis(), Vector3(2.0, 0, -0.6)), Vector3(0.2, 0.2, 1.6)))
	plan.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, -0.5, 1.5))))
	plan.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0, 0.6, 1.4))))
	plan.add_part(Part.create("reactor", Transform3D(Basis(), Vector3(-0.6, 0, -0.9))))
	plan.refresh()
	var data := plan.to_blueprint()
	plan.free()
	return data


func tables() -> void:
	print("What pieces give")
	for type: String in Parts.PALETTE:
		var mass := Part.create(type, Transform3D()).mass()
		var from := Market.salvage(type, mass)
		check(not from.is_empty() and from.keys().all(func(id: String) -> bool: return Items.DEFS.has(id)), "%s gives something" % type)
		var worth := 0.0
		for id: String in from:
			worth += from[id] * Market.worth(id)
		check(worth <= Market.cost(type, mass).cash, "%s costs %d and its pieces sell for %d" % [type, Market.cost(type, mass).cash, worth])
	check(Market.salvage("ram_b", 7.0) == Market.salvage("ram", 8.0), "half a hinge counts as a hinge, for they go together")
	check(Items.TOOLS.size() <= Inventory.QUICK, "every tool has its number key")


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


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func hold(seconds: float) -> void:
	press()
	await steps(int(seconds * 60.0))
	press(false)
	await steps(2)


func one(s: Ship, type: String) -> Part:
	return s.parts.filter(func(p: Part) -> bool: return p.type == type)[0]


func others() -> Array:
	return f.ships().filter(func(s: Ship) -> bool: return s != f.player and s.has_meta("built"))


func by_hand() -> void:
	print("By hand")
	var s := f.player
	f.choose(Items.TOOLS.find("grinder"))
	check(a.tools.current == Tools.GRINDER, "the grinder is on %d" % (f.slot + 1))
	var had := f.bag.count("comp_girder")
	# The beam across joins the last one to the ship: with it gone, that one floats.
	var cross := s.parts[1]
	var gives := Grinder.gives(cross)
	look(s.to_global(Vector3(1.1, 1.4, -1.5)), s.to_global(cross.center()), Vector3.FORWARD)
	await steps(3)
	check(a.tools.tip == "Hold  grind it down for " + gives and "girder" in gives, a.tools.tip)
	var time := Grinder.time(cross)
	await hold(time * 0.5)
	check(s.parts.has(cross) and cross.ground > 0.3 and cross.ground < 0.7, "half the time is half of it (%.2f of %.1f s)" % [cross.ground, time])
	await steps(30)
	check(a.tools.clock == cross.ground, "it stays as it is")
	await hold(time * 0.5 + 0.1)
	check(not s.parts.has(cross), "and the rest goes")
	var got := f.bag.count("comp_girder") - had
	check(absf(got - Market.salvage("beam", cross.mass()).comp_girder) <= 1.0, "the suit has the girders (%d)" % got)
	check(others().size() == 1 and others()[0].parts.size() == 1 and others()[0].linear_velocity.length() < 0.3, "what hung on it floats free, gently")
	check(s.has_type("core") and s.groups().size() == 1, "the ship is whole otherwise")
	# A reactor doesn't blow up, and a crate gives up what is in it.
	var parts := s.parts.size()
	var reactor := one(s, "reactor")
	look(s.to_global(reactor.center() + Vector3(-1.6, 0.3, 0)), s.to_global(reactor.center()))
	await steps(3)
	await hold(Grinder.time(reactor) + Tools.GRIND_PAUSE)
	check(s.parts.size() == parts - 1 and s.parts.all(func(p: Part) -> bool: return p.whole), "a reactor comes apart without a blast")
	check(f.bag.count("comp_heat") == 4, "and its cells are in the suit (%d)" % f.bag.count("comp_heat"))
	# Nothing happens to rock.
	var rock: Ship = f.ships().filter(func(o: Ship) -> bool: return o.has_type("rock"))[0]
	var out := (rock.world_center() - s.world_center()).normalized().cross(Vector3.UP).normalized()
	var hit := f.first_hit(rock.world_center() + out * 20.0, -out, 40.0)
	var at: Vector3 = rock.world_center() + out * (20.0 - hit.t)
	a.ship = null
	look(at + out * 1.5, at)
	await steps(1)
	look(at + out * 1.5, at)
	await hold(0.1)
	check("pickaxe" in notes[-1], "rock is for the pickaxe (%s)" % notes[-1])
	# A full suit leaves it floating, and picks it up once there is room.
	for i in range(Inventory.QUICK, Inventory.SUIT):
		f.bag.slots[i] = {"id": "ore_ice", "count": 50}
	var piece: Ship = others()[0]
	look(piece.world_center() + Vector3(0, 1.5, 0.2), piece.world_center(), Vector3.FORWARD)
	await steps(2)
	look(piece.world_center() + Vector3(0, 1.5, 0.2), piece.world_center(), Vector3.FORWARD)
	await hold(Grinder.time(piece.parts[0]) + 0.1)
	check(not is_instance_valid(piece) or piece.is_queued_for_deletion(), "the last piece of a wreck takes the wreck with it")
	var waste := f.loot.pieces.filter(func(p: Dictionary) -> bool: return p.id == "comp_girder")
	check(not waste.is_empty(), "with a full suit it floats")
	for i in range(Inventory.QUICK, Inventory.SUIT):
		f.bag.slots[i] = {}
	await steps(150)
	check(f.bag.count("comp_girder") > 0 and f.loot.pieces.filter(func(p: Dictionary) -> bool: return p.id == "comp_girder").is_empty(), "with room again it comes in")


func storage() -> void:
	print("Storage opens by itself")
	var s := f.player
	var crate := one(s, "crate")
	f.bag.add("ore_copper", 30)
	look(s.to_global(crate.center() + Vector3(1.8, 0.2, 0)), s.to_global(crate.center()))
	await steps(3)
	check(a.target.get("part") == crate and main.hud._under_crosshair(f).begins_with("F  open      Hold  grind it down for"), main.hud._under_crosshair(f))
	await key(KEY_F)
	check(main.inventory.visible and main.inventory.stores.size() == 1 and main.inventory.stores[0] == crate.store, "F opens it")
	await steps(10)
	check(main.inventory.visible, "and it stays open")
	main.inventory._press(f.bag, f.bag.slots.find_custom(func(x: Dictionary) -> bool: return x.get("id", "") == "ore_copper"), true, false)
	check(crate.store.count("ore_copper") == 30 and f.bag.count("ore_copper") == 0, "shift and click puts copper in it")
	crate.store.add("part_gyro", 2)
	await key(KEY_F)
	check(not main.inventory.visible, "F closes it")
	main.toggle_mode()
	await steps(3)
	main.toggle_mode()
	await steps(5)
	s = f.player
	crate = one(s, "crate")
	check(crate.store.count("ore_copper") == 30 and crate.store.count("part_gyro") == 2, "it is still there after the shipyard")
	f.choose(Items.TOOLS.find("grinder"))
	a.boots = false
	a._airtime = 1e9
	for i in 2:
		look(s.to_global(crate.center() + Vector3(1.8, 0.2, 0)), s.to_global(crate.center()))
		await steps(2)
	var copper := f.bag.count("ore_copper")
	await hold(Grinder.time(crate) + 0.1)
	check(not s.has_type("crate") and f.bag.count("ore_copper") == copper + 30 and f.bag.count("part_gyro") == 2, "ground down, it hands over what was in it")


func _miner() -> Ship:
	var s := Ship.new()
	s.add_part(Part.create("beam", Transform3D()))
	s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, -0.5, 1.5))))
	s.add_part(Part.create("hardpoint", Transform3D(Basis(), Vector3(0, 0, -2.0 - Parts.RIM))))
	s.refresh()
	s.add_part(Part.create("grinder", Parts.mounted("grinder", s.parts[2].xform)), false)
	s.add_part(Part.create("crate", Transform3D(Basis(), Vector3(0, 0.6, 1.4))))
	s.add_part(Part.create("tank", Transform3D(Basis(), Vector3(0, -0.52, -0.6))))
	s.refresh()
	return s


func by_ship() -> void:
	print("On a ship")
	var s := _miner()
	f._enter(s, Vector3(0, 300, 0))
	await steps(3)
	var gun := one(s, "grinder")
	check(s._guns.has(gun) and s.groups().size() == 1, "it is locked onto its hard point")
	check(gun.node.has_node("wheels") and gun.node.get_node("wheels").mesh.get_surface_count() > 0, "with its wheels in it")
	check(Parts.model("grinder").get_surface_count() > Looks.mesh("devices", "grinder").get_surface_count(), "which are in its picture too")
	check(Pilot.new(s, f).guns().is_empty(), "nobody takes it for a gun")
	# A wreck right in front of it.
	var wreck := Ship.new()
	wreck.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)))
	wreck.add_part(Part.create("plate", Transform3D(Basis(), Vector3(0, 0.15, -0.9))))
	wreck.add_part(Part.create("cannon", Transform3D(Basis(), Vector3(0.5, 0.42, -1.0))))
	wreck.refresh()
	var mouth := s.to_global(gun.xform * Vector3(0, 0, -0.95))
	f._enter(wreck, mouth + Vector3(0, 0, -0.35))
	await steps(3)
	var mine := s.parts.size()
	var store: Inventory = one(s, "crate").store
	s.trigger = true
	await steps(30)
	check(is_instance_valid(wreck) and wreck.parts.size() == 3 and wreck.parts.all(func(p: Part) -> bool: return p.ground == 0.0), "without choosing it the trigger leaves it off")
	s.weapon = "grinder"
	var n := 0
	while n < 900 and is_instance_valid(wreck) and not wreck.is_queued_for_deletion():
		n += 1
		await physics_frame
	check(n < 900, "it eats a wreck whole (%.1f s)" % (n / 60.0))
	await steps(60)
	s.trigger = false
	check(s.parts.size() == mine and s.groups().size() == 1, "and nothing of its own ship")
	check(store.count("comp_girder") >= 1 and store.count("comp_tube") == 6 and store.count("comp_armor") == 3, "all of it is in the crate (%d girders, %d tubes, %d armor)" % [store.count("comp_girder"), store.count("comp_tube"), store.count("comp_armor")])
	check(s.linear_velocity.length() < 1.0 and s.angular_velocity.length() < 0.5, "the ship hardly moved (%.2f m/s)" % s.linear_velocity.length())
	# Somebody else's ship notices.
	var npc := Ship.new()
	npc.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)))
	npc.add_part(Part.create("beam", Transform3D(Basis(), Vector3(0, 0, -2.1))))
	npc.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, 0.5, -3.0))))
	npc.refresh()
	npc.set_meta("npc", true)
	var gone := npc.parts[0]
	f._enter(npc, Vector3(0, 340, 0))
	await steps(2)
	f.grind_down(npc, gone, [store] as Array[Inventory])
	await steps(2)
	check(npc.parts.size() == 2 and others().all(func(o: Ship) -> bool: return not o.has_meta("npc")), "a piece of someone else's ship")
	# Loose pieces a little way off come to it.
	var bit := Ship.new()
	bit.add_part(Part.create("beam", Transform3D(), Vector3(0.2, 0.2, 0.8)))
	bit.refresh()
	f._enter(bit, s.to_global(gun.xform * Vector3(0.5, 0.2, -4.35)))
	s.trigger = true
	n = 0
	while n < 600 and is_instance_valid(bit) and not bit.is_queued_for_deletion():
		n += 1
		await physics_frame
	s.trigger = false
	check(n < 600, "a small piece is drawn in (%.1f s)" % (n / 60.0))
	await steps(5)
	check(not f.grinder.biting, "and then it is still")


## Every kind of thing goes into an open container and out again, by the button and by hand.
func all_kinds(box: Inventory) -> void:
	var screen: InventoryScreen = main.inventory
	var mine := f.bag.to_data()
	var its := box.to_data()
	f.bag.load_data([])
	box.load_data([])
	check(screen._store_all.disabled and screen._take_all.disabled, "with nothing to move the buttons are off")
	f.bag.load_data([[0, "welder", 1], [1, "comp_steel", 40], [2, "part_seat", 2], [9, "grinder", 1], [10, "whisky", 3], [11, "card_supply", 1], [12, "mod_jets", 1], [13, "ore_iron", 20]])
	screen._store_all.pressed.emit()
	check(box.count("comp_steel") == 40 and box.count("part_seat") == 2 and box.count("grinder") == 1 and box.count("whisky") == 3 and box.count("ore_iron") == 20, "one button stores components, parts, spare tools, finds and ore")
	check(f.bag.count("welder") == 1 and f.bag.count("card_supply") == 1 and f.bag.count("mod_jets") == 1 and screen._store_all.disabled, "the tools on the number keys, cards and upgrades stay with you")
	screen._take_all.pressed.emit()
	check(box.empty() and f.bag.count("comp_steel") == 40, "one button takes it all back")
	f.bag.load_data([[10, "comp_steel", 5], [11, "ore_iron", 5]])
	screen._store_ore.pressed.emit()
	check(box.count("ore_iron") == 5 and box.count("comp_steel") == 0, "ore can still go alone")
	var refused := []
	for id: String in Items.DEFS:
		for way in 2:
			f.bag.load_data([[8, id, 1]])
			box.load_data([])
			if way == 0:
				screen._press(f.bag, 8, true, false)
			else: # pressed on one slot, let go over the other
				await drag(screen, f.bag, 8, box, 0)
			if box.count(id) != 1 or f.bag.count(id) != 0:
				refused.append(id)
	check(refused.is_empty(), "all %d things can be sent or dragged in %s" % [Items.DEFS.size(), refused])
	f.bag.load_data(mine)
	box.load_data(its)


func drag(screen: InventoryScreen, from: Inventory, i: int, to: Inventory, k: int) -> void:
	for step: Array in [[from, i, true], [to, k, false]]:
		var b: Button = screen._grids[step[0]][step[1]][0]
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = step[2]
		e.position = root.get_final_transform() * b.get_global_rect().get_center()
		e.global_position = e.position
		var m := InputEventMouseMotion.new()
		m.position = e.position
		m.global_position = e.position
		Input.parse_input_event(m)
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await process_frame


func stations() -> void:
	print("At the stations")
	main.start_survival()
	var s: Survival = main.survival
	await steps(20)
	check(s.station.containers.size() == 7 and s.outposts.all(func(o: Station) -> bool: return o.containers.size() == 7), "every station has its cargo containers")
	check(s.rooms.all(func(r: StorageRoom) -> bool: return r.containers.size() == 3), "and so have the storage rooms")
	# The red one at the back of the landing pad.
	var place := Station.spot(Station.PLACES.crate_red[2]).origin
	var here := s.station.global_transform
	var middle := here * (place + Vector3(0, 0.6, 0))
	a.enter_world(here * (place + Vector3(0, 0.9, 1.9)), middle, here.basis.y)
	await steps(30)
	a._pitch = asin((here.basis.inverse() * (middle - a.eye()).normalized()).y)
	await steps(3)
	var note: String = main.hud._under_crosshair(f)
	check(note.begins_with("F  open      Cargo container, empty"), note)
	await key(KEY_F)
	var red: Inventory = s.station.containers["crate_red 2"]
	check(main.inventory.visible and main.inventory.stores == ([red] as Array[Inventory]), "F opens it")
	f.bag.add("ore_iron", 70)
	main.inventory._store_all.pressed.emit()
	check(red.count("ore_iron") == 70, "ore goes in")
	await all_kinds(red)
	await steps(5)
	check(main.inventory.visible, "it stays open while you stand there")
	main.inventory.close()
	check(s.have("ore_iron") == 70, "the station reaches it")
	s.rooms[0].containers["crate_red 1"].add("whisky", 3)
	s.outposts[1].containers["crate_teal 0"].add("part_core", 1)
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	await steps(20)
	check(s.station.containers["crate_red 2"].count("ore_iron") == 70 and s.rooms[0].containers["crate_red 1"].count("whisky") == 3 and s.outposts[1].containers["crate_teal 0"].count("part_core") == 1, "all of it is there the next time")
	var money := s.money
	check(s.sell({"ore_iron": 70}) == 140 and s.money == money + 140 and s.station.containers["crate_red 2"].empty(), "and can be sold from there")
	s.trade.open()
	await steps(3)
	check("cargo containers" in s.trade._where.text, s.trade._where.text)
	s.close_screens()
	a.enter_world(s.outposts[0].world_center() + Vector3(0, 400, 0), Vector3.ZERO)
	check(s.stores().size() == 1, "far from any station there is only the suit")
	main.toggle_mode()
	await steps(3)
