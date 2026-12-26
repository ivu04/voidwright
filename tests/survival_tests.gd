extends SceneTree
## Survival mode, played through without a screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/survival_tests.gd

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


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-survival-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false # nobody interferes
	await steps(5)
	prices()
	await arrival()
	await walking()
	await trading()
	await printing()
	await flying()
	await mining()
	await designing()
	await coming_back()
	await around_ceres()
	await in_a_cave()
	await at_an_outpost()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func prices() -> void:
	print("Prices")
	for type: String in Parts.PALETTE:
		check(Market.DEVICES.has(type) or Market.STRUCTURE.has(type), "%s has a price" % type)
	for type: String in Market.DEVICES:
		check(Items.DEFS.has(Market.item(type)), "%s can be stored" % type)
	for id: String in Ore.KINDS:
		check(Items.DEFS.has(id) and Items.is_ore(id) and Market.worth(id) > 0, "%s can be carried and sold" % id)
	check(Ore.KINDS.size() == 10 and Ore.SHARE.size() == 10 and BigRock.CERES_SHARE.size() == 10 and Belt.ZONES.all(func(z: Array) -> bool: return z[1].size() == 10), "there are ten kinds of ore")
	var near := range(10).filter(func(k: int) -> bool: return BigRock.CERES_SHARE[k] > 0.0).map(func(k: int) -> String: return Ore.KINDS[k])
	for type: String in Market.DEVICES:
		if type not in ["cannon", "railgun", "laser", "pdc", "pdc_rail"] + Swivel.TYPES:
			check(Market.recipe(type, 1.0).keys().all(func(name: String) -> bool: return Market.needs("comp_" + name).keys().all(func(id: String) -> bool: return id in near)), "%s can be made of what is on Ceres" % type)
	check(Market.cash(1234567) == "$1,234,567" and Market.cash(999) == "$999", "money is written with commas")
	var mole := Starters.make(2)
	var sum := Market.total(Market.bill(mole))
	check(sum < Market.START_MONEY, "the first money buys a Mole (%s)" % Market.cash(sum))
	mole.free()


func arrival() -> void:
	print("Arrival")
	main.start_survival()
	main.survival.visitors.on = false # or one of them lands where these hold a ship
	var s: Survival = main.survival
	var a: Astronaut = main.flight.astronaut
	await steps(120)
	check(s.running and s.money == Market.START_MONEY, "a new game begins with money")
	check(a.ship == s.station and a.grounded, "you stand on the landing pad")
	check(s.has_game() == false or s.money > 0, "nothing is lost")
	# Walk to the desk in the hangar: put there, not walked.
	var desk: Vector3 = Station.SPOTS[2][0]
	stand(Vector3(61.9, 0.9, -11.6), desk)
	await steps(30)
	check(s.prompt() == "F  build a ship", "the desk offers to build (%s)" % s.prompt())
	check(a.grounded, "and there is a floor to stand on")
	stand(Vector3(43, 0.95, -20.3), Station.SPOTS[0][0])
	await steps(30)
	check(s.prompt() == "F  trade", "the terminal offers to trade (%s)" % s.prompt())
	stand(Vector3(28.4, 0.9, -19.6), Station.SPOTS[3][0])
	await steps(30)
	check(s.prompt() == "F  take the tether", "the tether hangs in its post (%s)" % s.prompt())
	# Down on the ground of the asteroid.
	var high := s.station.to_global(Vector3(16, -2, 14))
	var under := s.station.to_local(s.rock.to_global(s.rock.pick(high, -s.station.global_basis.y).point)) + Vector3(0, 0.88, 0)
	stand(under, under + Vector3(0, 0, -5))
	await steps(60)
	check(a.ship == s.rock and a.grounded, "you can walk on the asteroid")


func stand(at: Vector3, look: Vector3) -> void:
	var st: Station = main.survival.station
	main.flight.astronaut.enter_world(st.to_global(at), st.to_global(look), st.global_basis.y)


## Through every door on foot, and over steps.
func walking() -> void:
	print("Walking")
	var a: Astronaut = main.flight.astronaut
	var there: Station = main.survival.station
	for way: Array in [["the front door of the shop", Vector3(43.2, 1.0, -7), Vector3(43.2, 1.0, -21)], ["the shop's side door", Vector3(31, 1.0, -15.3), Vector3(39, 1.0, -15.3)], ["the doors between shop and hangar", Vector3(46, 1.0, -15.3), Vector3(57, 1.0, -15.3)]]:
		stand(way[1], way[2])
		await steps(30)
		var highest := 0.0
		Input.action_press("forward")
		for i in int(way[1].distance_to(way[2]) / Astronaut.WALK_SPEED * 60.0) + 40:
			await physics_frame
			highest = maxf(highest, a._hop.length())
		Input.action_release("forward")
		var past: float = (there.to_local(a.global_position) - way[1]).dot((way[2] - way[1]).normalized())
		check(past > way[1].distance_to(way[2]) - 0.5 and highest < 0.1, "%s has no step in it (%.1f m, %.2f m up)" % [way[0], past, highest])
	for high: float in [0.1, 0.3, 0.5, 1.2]:
		var s := Ship.new()
		root.add_child(s)
		s.freeze = true
		s.position = Vector3(0, 3000, 0)
		s.add_part(Part.create("plate", Transform3D(), Vector3(4, 0.1, 12)))
		s.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.05 + high / 2.0, -2)), Vector3(high, high, 4)))
		var walker := Astronaut.new()
		root.add_child(walker)
		walker.enter_world(s.to_global(Vector3(0, 0.95, 2)), s.to_global(Vector3(0, 0.95, -9)), Vector3.UP)
		var held := true
		for i in 160:
			walker.step(1.0 / 60.0, [s], Vector3(0, 0, -1) if i > 20 and s.to_local(walker.global_position).z > -4.5 else Vector3.ZERO, 0.0)
			held = held and (walker.grounded or i < 20)
		var at := s.to_local(walker.global_position)
		if high > 0.6:
			check(at.z > -2.0, "a wall of %.1f m stops you" % high)
		else:
			check(at.z < -4.4 and at.y < 1.0 and held, "the boots go over a step of %.1f m and down again" % high)
		walker.free()
		s.free()
	_rough_walks()
	var velocity: Vector3 = a.velocity
	var me: Vector3 = a.global_position
	for i in 5:
		main.flight._hits_person({"bullet": false}, me + Vector3(0, 0, 5), Vector3.FORWARD, 10.0)
	var kick := (a.velocity - velocity).length()
	check(kick > 0.1 and kick < 0.6, "being shot only nudges you (%.2f m/s)" % kick)
	a.velocity = velocity


## Boots over holes, small bumps and dug-up rock: upright, and never off the ground.
func _rough_walks() -> void:
	seed(1)
	var s := Ship.new()
	root.add_child(s)
	s.freeze = true
	s.position = Vector3(0, 3000, 0)
	s.add_part(Part.create("plate", Transform3D(), Vector3(4, 0.1, 16)))
	for z: float in [-6.0, -2.0, 2.0, 6.0]:
		s.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, -0.15, z)), Vector3(0.2, 0.2, 4)))
	for z: float in [1.0, 0.5, -1.0]:
		s.add_part(Part.create("beam", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 0.1, z)), Vector3(0.1, 0.1, 2)))
	for hole: Vector3 in [Vector3(0, 0.05, 4), Vector3(0.4, 0.05, 2.6), Vector3(0, 0.05, -3.0)]:
		s.shatter(s.to_global(hole), 0.65, 3.0, 12)
	var on_ship := _rough_walk(s, s.to_global(Vector3(0, 0.95, 6)), Vector3.UP, Vector3.FORWARD, 200)
	check(on_ship[0] > 9.0 and on_ship[1] < 10.0 and on_ship[2] == 0, "the boots hold over holes and bumps in a hull (%.1f m, %.0f° at most, %d steps off)" % on_ship)
	s.free()
	var rock := BigRock.new("ceres")
	root.add_child(rock)
	var walks := []
	for from: Vector3 in [Vector3(1.3, 1.0, -0.5), Vector3(-1.0, 0.4, 0.8), Vector3(0.2, -1.0, 0.6)]:
		var out := from.normalized()
		while true: # even ground, whatever the shape of Ceres is
			var heights := range(9).map(func(i: int) -> float: return rock.height((out + out.cross(Vector3.RIGHT).normalized() * i * 0.0032).normalized()))
			if heights.max() - heights.min() < 2.0:
				break
			out = out.rotated(Vector3.UP, 0.03)
		var ground: Dictionary = rock.pick(rock.to_global(out * 1500.0), rock.global_basis * -out)
		var up: Vector3 = (ground.point - rock.global_position).normalized()
		var way := up.cross(Vector3.RIGHT).normalized()
		for i in 6:
			var spot: Dictionary = rock.pick(ground.point + up * 5.0 + way * (2.0 + i * 1.6), -up)
			for deep in 2:
				rock.shatter(spot.point - up * 0.25 * deep, 0.65, 3.0, 12)
		walks.append(_rough_walk(rock, ground.point + up * 0.92, up, way, 270))
		print("  %.1f m, %.0f° at most, %d steps off" % walks[-1])
	var good := walks.filter(func(w: Array) -> bool: return w[0] > 8.0 and w[1] < 50.0 and w[2] < 40)
	check(good.size() >= 2, "and over ground you have dug up, in %d of 3 places" % good.size())
	rock.free()


## How far you get, how far you lean at most, and for how many steps the boots hold nothing.
func _rough_walk(s: Ship, from: Vector3, up: Vector3, way: Vector3, time: int) -> Array:
	var walker := Astronaut.new()
	root.add_child(walker)
	walker.enter_world(from, from + way, up)
	walker.velocity = up * -0.6 # nothing pulls it down here
	var lean := 0.0
	var off := 0
	for i in time:
		walker.step(1.0 / 60.0, [s], Vector3(0, 0, -1) if i > 25 else Vector3.ZERO, 0.0)
		lean = maxf(lean, up.angle_to(walker._view.y))
		off += 0 if walker.grounded or i < 26 else 1
	var gone := (walker.global_position - from).dot(way)
	walker.free()
	return [gone, rad_to_deg(lean), off]


func trading() -> void:
	print("Trading")
	var s: Survival = main.survival
	main.flight.bag.add("ore_iron", 120)
	main.flight.bag.add("ore_uranium", 7)
	var before := s.money
	s.trade.open()
	s.trade._choose_all()
	check(s.trade._total() == 240 + 210, "sell everything adds up")
	s.trade._deal()
	check(s.money == before + 450 and s.have("ore_iron") == 0, "ore turns into money")
	s.trade._switch(true)
	s.trade.amounts = {"part_thruster": 2}
	s.trade._count()
	s.trade._deal()
	check(s.have("part_thruster") == 2 and s.money == before + 450 - 600, "components can be bought")
	check(not s.buy({"part_reactor": 5000}), "but not more than you can pay for")
	s.sell({"part_thruster": 1})
	check(s.money == before + 450 - 450, "a used one sells for half")
	s.trade.close()


func printing() -> void:
	print("Printing")
	var s: Survival = main.survival
	s.hangar.open()
	check(s.hangar.designs[s.hangar.at].name == "Mole", "the desk shows the small miner first")
	var mine: Dictionary = s.hangar._offers.mine
	check(mine.parts.get("part_thruster", 0) == 1 and mine.cash == s.hangar._offers.buy.cash - 300, "an engine of your own saves its price")
	check(not s.hangar._offers.craft.can, "crafting needs ore")
	s.hangar.way = "mine"
	var before := s.money
	s.hangar._order()
	check(s.station.printer.busy() and not s.hangar.visible, "the robots begin")
	check(s.money == before - mine.cash and s.have("part_thruster") == 0, "and it is paid for")
	var printer := s.station.printer
	var worst := 0.0
	var on := 0
	var count := 0
	while printer.busy() and count < 60 * 120:
		await physics_frame
		await process_frame
		count += 1
		if printer.stage == "print":
			for r in printer._robots:
				if r.on:
					on += 1
					worst = maxf(worst, absf(r.tip.y - printer.level))
		if count == 60 * 12:
			check(s.my_ships().is_empty(), "it is not a ship before it is done")
	print("  took %d steps, torches on %.0f%%, off the layer by up to %.2f m" % [count, 25.0 * on / count, worst])
	check(count < 60 * 60, "it takes less than a minute")
	check(on > count, "the torches are at work")
	await steps(30)
	var ships := s.my_ships()
	check(ships.size() == 1 and ships[0].get_meta("name") == "Mole", "a Mole stands in the hangar")
	if ships.is_empty():
		return
	var ship: Ship = ships[0]
	check(ship.linear_velocity.length() < 0.05 and ship.groups().size() == 1 and ship.stress < 1.0, "in one piece, and still")
	check(ship.parts.all(func(p: Part) -> bool: return p.node.get_surface_override_material(0) == null), "with its real materials")
	check(s.hangar_busy() != "", "and the next one waits until it is out")


func flying() -> void:
	print("Flying")
	var s: Survival = main.survival
	var ship: Ship = s.my_ships()[0]
	var a: Astronaut = main.flight.astronaut
	a.sit(ship, ship.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	await steps(3)
	check(main.flight.flown() == ship, "you can sit in it and fly")
	var parts := ship.parts.size()
	Input.action_press("forward")
	await steps(170)
	Input.action_release("forward")
	var at := s.station.to_local(ship.world_center())
	check(at.x > 95.0 and ship.parts.size() == parts, "out through the launch gate without a scratch (x %.0f m)" % at.x)
	ship.freeze = true # a landing by hand of fate
	ship.global_transform = s.station.global_transform * Transform3D(Basis(), Station.PAD + Vector3(0, 3.0, 0))
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	ship.freeze = false
	await steps(5)
	for p in ship.parts:
		if p.type == "tank":
			p.fuel = 500.0
	var money := s.money
	check(s.tethered() == null and s.stores().size() == 1 + s.containers_here().size() and s.fuel_wanted()[1] == 0, "a ship over the pad is not connected by itself")
	await tethering(ship)
	var price: int = s.fuel_wanted()[1] # hovering took a little
	s.refuel()
	check(price in [75, 76] and s.money == money - price and is_equal_approx(ship.fuel_left(), 1.0), "the tether fills the tanks for money")
	# Set down on the deck: it holds.
	ship.linear_velocity = s.station.global_basis.y * -1.5
	ship.dampers = false
	await steps(180)
	at = s.station.to_local(ship.world_center())
	check(at.y > 0.8 and at.y < 6.0 and ship.parts.size() == parts, "the landing pad holds a ship (%.1f m)" % at.y)
	ship.dampers = true


## Takes the tether from its post to the ship, by hand.
func tethering(ship: Ship) -> void:
	var s: Survival = main.survival
	var a: Astronaut = main.flight.astronaut
	a.stand()
	stand(Vector3(28.4, 0.9, -19.6), Station.SPOTS[3][0])
	await steps(5)
	await key(KEY_F)
	check(s.tether.carried and a.tools.carrying, "F takes the tether from the post")
	var f: Flight = main.flight
	f.take_part("beam")
	check(f.field.placing() and not s.tether.carried and not a.tools.carrying, "a part in hand lets go of it")
	await key(KEY_R)
	check(f.field.placing(), "R only turns the part then")
	await key(KEY_F)
	check(s.tether.carried and not f.field.placing(), "and taking it again puts the part away")
	var port: Part = ship.parts.filter(func(p: Part) -> bool: return p.type == "access")[0]
	var out := -port.xform.basis.z
	var eye := port.xform * Vector3(0, 0, -1.2)
	var look := Basis.looking_at(ship.global_basis * -out, ship.global_basis.y)
	a.enter_world(ship.to_global(eye) - look.y * Astronaut.EYE, ship.to_global(eye - out) - look.y * Astronaut.EYE, ship.global_basis.y)
	a.boots = false
	await steps(5)
	check(s.prompt().begins_with("F  plug in"), "it can go into the access port (%s)" % s.prompt())
	await key(KEY_F)
	check(s.tethered() == ship and not s.tether.carried and not a.tools.carrying, "F plugs it in")
	check(s.stores().size() == 2 + s.containers_here().size() and s.fuel_wanted()[1] in [75, 76], "and the station reaches storage and tanks")
	check(s.prompt().contains("R  unplug"), "R would unplug it (%s)" % s.prompt())
	await key(KEY_G)
	check(main.arm.opened and main.arm.part == port and main.arm.page._fill.visible, "the arm screen offers fuel at the port")
	main.arm.put_away()
	await steps(3)
	a.boots = true


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await steps(2)


func mining() -> void:
	print("Mining")
	var s: Survival = main.survival
	var ship: Ship = s.my_ships()[0]
	var rock := s.rock
	var iron: Array = rock.deep.ore[-8] # on the ground, not far from the station
	var way := Vector3(iron[0], iron[1], iron[2]).normalized()
	var top := way * (rock.height(way) + 1.0)
	var from := rock.to_global(top + way * 9.0) # nose down
	ship.freeze = true
	ship.global_transform = Transform3D(Basis.looking_at(rock.to_global(top) - from, rock.global_basis.x), from)
	var drill: Vector3 = ship.parts.filter(func(p: Part) -> bool: return p.type == "drill")[0].center()
	ship.global_position -= ship.global_basis * Vector3(drill.x, drill.y, 0) # it points at the top
	ship.linear_velocity = Vector3.ZERO
	ship.angular_velocity = Vector3.ZERO
	await steps(15)
	check(s.tethered() == ship, "the tether reaches a little way out")
	var there := ship.global_transform
	ship.global_position += rock.global_basis * way * 60.0
	await steps(3)
	ship.global_transform = there
	check(s.tethered() == null and s.tether.at_home(), "far away the tether comes loose")
	ship.freeze = false
	ship.trigger = true
	ship.weapon = "drill"
	var slow := 0
	for i in 420:
		ship.trigger = true
		ship.aim_point = ship.world_center() - ship.global_basis.z * 200.0
		var t := Time.get_ticks_usec()
		# The flight takes the trigger from the mouse, so the drill is fired here.
		ship._shoot(1.0 / 60.0)
		await physics_frame
		slow = maxi(slow, Time.get_ticks_usec() - t)
	ship.trigger = false
	for i in 1000: # the digging is done beside the game, and on a busy computer it comes later
		await steps(3)
		if not rock._working() and rock._burns.is_empty() and rock._stale.is_empty():
			break
	await steps(10)
	check(rock.radius() == BigRock.top_of("ceres") and not main.flight.first_hit(rock.to_global(-way * 1000.0), rock.global_basis * way, 400.0).is_empty(), "the rest of Ceres is still solid")
	var ore: int = ship.parts.filter(func(p: Part) -> bool: return p.store != null)[0].store.count("ore_iron")
	check(s.stores().size() == 1 + s.containers_here().size(), "out there the station can't sell it")
	check(ore > 100, "the drill fills the crate (%d kg of iron)" % ore)
	check(rock._cut.size() > 0 and rock._cut.size() < 8, "in a hole in the asteroid (%d cells)" % rock._cut.size())
	print("  slowest step %.1f ms, %d pieces float" % [slow / 1000.0, main.flight.loot.pieces.size()])
	check(slow < 60000, "and the game keeps up")
	var deepest := 0.0
	for i in 9: # it sank a little while it drilled, so the hole is not quite in the middle
		var aim := rock.to_global(top) + rock.global_basis.x * (i % 3 - 1) * 0.4 + rock.global_basis.z * (i / 3 - 1) * 0.4
		var hole := rock.pick(from, (aim - from).normalized())
		deepest = maxf(deepest, hole.get("t", 99.0))
	check(deepest > 9.6, "the ground is deeper there (%.1f m)" % (deepest - 9.0))
	# Fly into it, slowly: the ground stops a ship.
	var above := rock.to_global(ground(Vector3(-110, rock.plateau, 20), 8.0))
	ship.freeze = true
	ship.global_transform = Transform3D(ship.global_basis, above)
	ship.linear_velocity = Vector3.ZERO
	await steps(2)
	ship.freeze = false
	ship.dampers = false
	ship.linear_velocity = -(rock.to_local(above).normalized() * 3.0) * rock.global_basis.inverse()
	await steps(300)
	var p := rock.to_local(ship.world_center())
	check(p.length() > rock.height(p.normalized()), "a ship does not sink into the asteroid")
	ship.dampers = true
	print("  damaged: ", ship.parts.filter(func(q: Part) -> bool: return not q.whole).map(func(q: Part) -> String: return "%s %s" % [q.type, q.xform.origin]))


func ground(way: Vector3, over: float) -> Vector3:
	way = way.normalized()
	return way * (main.survival.rock.height(way) + over)


func designing() -> void:
	print("Designing")
	var s: Survival = main.survival
	main.flight.astronaut.stand()
	var where: Transform3D = s.my_ships()[0].global_transform
	s.hangar.open()
	s.hangar.show_design("Kestrel")
	check(s.hangar.designs[s.hangar.at].name == "Kestrel" and not s.hangar._offers.buy.can, "a Kestrel is still too dear")
	main._edit(s.hangar._data)
	await steps(20)
	check(main.builder.active and not main.flight.active, "the design opens in the shipyard")
	main.builder.ship.remove_part(main.builder.ship.parts[-1])
	main.toggle_mode()
	await steps(5)
	check(main.flight.active and s.hangar.visible and s.hangar.designs[s.hangar.at].name == "Your design", "Tab brings it back to the desk")
	check(s.my_ships()[0].global_transform.origin.distance_to(where.origin) < 1.0, "and the world waited")
	s.close_screens()


func coming_back() -> void:
	print("Coming back")
	var s: Survival = main.survival
	# Near the post again, on the tether.
	var home: Ship = s.my_ships()[0]
	home.global_transform = s.station.global_transform * Transform3D(Basis(), Station.PAD + Vector3(0, 5.0, 0))
	home.linear_velocity = Vector3.ZERO
	home.angular_velocity = Vector3.ZERO
	await steps(3)
	s.tether.plug(home, home.parts.filter(func(p: Part) -> bool: return p.type == "access")[0])
	await steps(3)
	check(s.have("ore_iron") > 100, "back on the tether, the ore can be sold")
	var money := s.money
	var kg := s.my_ships()[0].parts.filter(func(p: Part) -> bool: return p.store != null)[0].store.count("ore_iron") as int
	var parts: int = s.my_ships()[0].parts.size()
	var at: Vector3 = s.station.to_local(s.my_ships()[0].global_position)
	main.toggle_mode()
	await steps(5)
	check(main.builder.active and not s.running and main.flight.survival == null, "Tab leaves for the shipyard")
	main.toggle_mode()
	await steps(20)
	check(main.flight.active and main.flight.frigate != null, "the test range still works")
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	main.survival.visitors.on = false # or one of them lands where these hold a ship
	await steps(10)
	check(s.money == money, "the money is still there")
	var ships := s.my_ships()
	check(ships.size() == 1 and ships[0].parts.size() == parts and ships[0].groups().size() == 1, "and the ship, whole (%d parts of %d)" % [ships[0].parts.size() if ships else 0, parts])
	check(ships[0].parts.filter(func(p: Part) -> bool: return p.store != null)[0].store.count("ore_iron") == kg, "with its cargo")
	check(s.station.to_local(ships[0].global_position).distance_to(at) < 1.5, "where it was left")
	check(s.tethered() == ships[0] and s.stores().size() == 2 + s.containers_here().size(), "still on the tether")
	# Left while the robots are at work.
	s.money = 50000
	s.hangar.open()
	s.hangar.show_design("Talon")
	s.hangar.way = "buy"
	s.hangar._show_ways()
	s.hangar._order()
	await steps(120)
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	main.survival.visitors.on = false # or one of them lands where these hold a ship
	await steps(10)
	check(s.my_ships().any(func(x: Ship) -> bool: return x.get_meta("name") == "Talon"), "a ship that was being printed is ready when you return")
	main.toggle_mode()
	await steps(5)


func around_ceres() -> void:
	print("Around Ceres")
	main.start_survival()
	main.survival.visitors.on = false # or one of them lands where these hold a ship
	await steps(10)
	var s: Survival = main.survival
	var rock := s.rock
	var way := Vector3(0.4, 0.5, 0.7)
	var pull := Gravity.at(rock.to_global(ground(way, 5.0)))
	check(is_equal_approx(pull.length(), Gravity.PULL) and pull.dot(rock.global_basis * way) < 0.0, "a weak pull close to the ground (%.2f m/s²)" % pull.length())
	check(Gravity.at(rock.to_global(ground(way, 20.5))) == Vector3.ZERO, "and none from 20 m up")
	check(Gravity.at(s.station.to_global(Vector3(76, 5, -20))) == Vector3.ZERO, "nor in the hangar")
	var hung := Starters.make(0)
	main.flight.take_in(hung, Transform3D(rock.global_basis * Basis(Quaternion(Vector3.UP, way.normalized())), rock.to_global(ground(way, 12.0))))
	await steps(60)
	var high := rock.to_local(hung.world_center()).length()
	await steps(900)
	check(hung.gravity.length() > 0.2 and absf(rock.to_local(hung.world_center()).length() - high) < 0.3, "a ship with its dampers on holds itself up in it (%.2f m in 15 s)" % (rock.to_local(hung.world_center()).length() - high))
	hung.dampers = false
	await steps(120)
	check(rock.to_local(hung.world_center()).length() < high - 0.3, "and comes down when they are off")
	hung.dampers = true
	hung.queue_free()
	check(absf(rock.radius() - 725.0) < 45.0, "Ceres is 1.4 km across (%.0f m)" % (rock.radius() * 2.0))
	var kinds := {}
	for d: Array in rock.deep.ore:
		kinds[int(d[6])] = true
	check(kinds.size() == 5, "it holds the five common ores")
	check(s.outposts.size() == 3 and s.outposts.map(func(o: Station) -> String: return o.get_meta("id")) == ["npc_1", "npc_2", "npc_3"], "three more stations stand in the belt")
	var middle := rock.global_position
	var last := 0.0
	for post in s.outposts:
		var far := post.global_position.distance_to(middle)
		check(far > last + 200.0, "%s is %.0f m out" % [post.get_meta("name"), far])
		last = far
	for place in s.stations():
		_on_the_ground(place)


## A station stands on the ground as it is: nothing sticks through the floor, legs and ramps reach down, and
## you can walk around it.
func _on_the_ground(place: Station) -> void:
	var name: String = place.get_meta("name", "the home station")
	var zero := SurvivalWorld.stands(place.ground)
	var steepest := 0.0
	var highest := -INF
	var lowest := INF
	for x in range(-10, 131, 3):
		for z in range(-40, 31, 3):
			var y := place.ground.ground_below(zero.x + x, zero.z + z) - zero.y
			var slope := Vector2(place.ground.ground_below(zero.x + x + 3, zero.z + z) - zero.y - y, place.ground.ground_below(zero.x + x, zero.z + z + 3) - zero.y - y).length() / 3.0
			steepest = maxf(steepest, rad_to_deg(atan(slope)))
			if x >= 0 and x <= 120 and z >= -34 and z <= 0:
				highest = maxf(highest, y)
				lowest = minf(lowest, y)
	print("  %s: ground from %.1f to %.1f m, slopes up to %.0f degrees" % [name, lowest, highest, steepest])
	check(steepest <= 45.0, "you can walk all around %s" % name)
	check(highest < -1.4, "no rock sticks through the floor of %s" % name)
	var boxes := place.parts.map(func(p: Part) -> AABB: return p.xform * p.bounds)
	var floating := 0
	for at: Array in Station.PLACES.leg:
		var foot := Vector3(at[0], 0, -at[1])
		var y := place.ground.ground_below(zero.x + foot.x, zero.z + foot.z) - zero.y
		if not boxes.any(func(b: AABB) -> bool: return b.grow(0.05).has_point(Vector3(foot.x, y, foot.z))):
			floating += 1
	check(floating == 0, "every leg of %s stands on the rock (%d do not)" % [name, floating])
	for at: Array in Station.PLACES.ramp:
		var end := Vector3(at[0] + 2.0, 0, 0)
		var met := false
		for i in 4:
			end += Station.RAMP
			met = met or place.ground.ground_below(zero.x + end.x, zero.z + end.z) - zero.y > end.y - 0.5 and boxes.any(func(b: AABB) -> bool: return b.grow(0.3).has_point(end))
		check(met, "its ramp at %d m reaches the ground" % at[0])


func in_a_cave() -> void:
	print("In the caves")
	var s: Survival = main.survival
	var a: Astronaut = main.flight.astronaut
	var rock := s.rock
	var deep := rock.deep
	check(deep.shafts.size() == 3 and rock.caves.is_empty(), "three ways lead down")
	for shaft in deep.shafts:
		var down := rock.pick(rock.to_global(shaft * 1.02), rock.global_basis * -shaft.normalized())
		check(not down.is_empty() and shaft.length() - (down.point as Vector3).length() > 34.0, "one is open for %.0f m" % (shaft.length() - (down.point as Vector3).length()))
	var least := INF
	for p in deep.ways:
		for way: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			var wall := rock.pick(rock.to_global(p), rock.global_basis * way)
			least = minf(least, wall.t if not wall.is_empty() else INF)
	check(least > 5.0, "a small ship fits all the way, there are %.1f m to every side" % least)
	var middle: Vector3 = deep.halls[1][0]
	var up := middle.normalized()
	var fall := rock.pick(rock.to_global(middle), rock.global_basis * -up)
	check(not fall.is_empty() and fall.part != null, "a hall has a floor")
	a.enter_world(rock.to_global(fall.point + up * 1.0), rock.to_global(fall.point + up * 1.0 + Vector3(0, 0, 9)), rock.global_basis * up)
	await steps(30)
	var slow := 0
	Input.action_press("forward")
	for i in 90:
		var t := Time.get_ticks_usec()
		await physics_frame
		slow = maxi(slow, Time.get_ticks_usec() - t)
	Input.action_release("forward")
	print("  slowest step %.1f ms" % (slow / 1000.0))
	await steps(30)
	var here := rock.to_local(a.global_position)
	check(a.ship == rock and a.grounded and here.distance_to(fall.point) > 2.0 and rock.height(here.normalized()) - here.length() > 50.0, "you can walk there, %.0f m down" % (rock.height(here.normalized()) - here.length()))
	var real: Array = main.flight.deposits._all.filter(func(d: Dictionary) -> bool: return d.ship != null)
	check(real.size() > 2, "%d clusters of ore are around you" % real.size())
	var ship: Ship = real[0].ship
	var kind: int = real[0].part.ore.kinds[0]
	var got := {}
	ship.mined.connect(func(_at: Vector3, id: String, _kg: float, _by: Ship) -> void: got[id] = true)
	var at: Vector3 = ship.parts[0].solids[0].bounds.get_center()
	ship.cut_soon(PackedVector3Array([at, at + Vector3(0.1, 0.1, 0)]), Tools.LASER_DAMAGE, 1.0, Tools.LASER_WIDTH)
	for i in 200:
		await steps(1)
		if not ship._working() and ship._burns.is_empty() and ship._stale.is_empty():
			break
	check(not got.is_empty(), "drilling one frees %s (%s)" % [Ore.KINDS[kind], got.keys()])
	check(is_instance_valid(ship) and ship.freeze, "and the rest of it stays on the wall")
	var saved := rock.to_local(a.global_position)
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	main.survival.visitors.on = false # or one of them lands where these hold a ship
	await steps(20)
	check(main.survival.rock.to_local(a.global_position).distance_to(saved) < 2.0, "when you return you are where you were")


func at_an_outpost() -> void:
	print("At a station in the belt")
	var s: Survival = main.survival
	var a: Astronaut = main.flight.astronaut
	var post := s.outposts[1]
	a.enter_world(post.to_global(Vector3(43, 0.95, -20.3)), post.to_global(Station.SPOTS[0][0]), post.global_basis.y)
	await steps(60)
	check(s.prompt() == "F  trade", "its terminal offers to trade (%s)" % s.prompt())
	check(s.tether.get_parent() == post, "it has a tether")
	a.enter_world(post.to_global(Vector3(61.9, 0.9, -11.6)), post.to_global(Station.SPOTS[2][0]), post.global_basis.y)
	await steps(30)
	check(s.prompt() == "F  build a ship" and s.hangar_busy() == "", "its desk offers to build (%s)" % s.prompt())
	check(s.in_hangar(post.to_global(Vector3(76, 5, -20))), "its hangar takes money")
	s.money = 50000
	var before := s.my_ships().size()
	s.hangar.open()
	s.hangar.show_design("Mole")
	s.hangar.way = "buy"
	s.hangar._show_ways()
	s.hangar._order()
	await steps(60)
	check(post.printer.busy() and s.worksite() == post and not s.station.printer.busy(), "its robots begin")
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	main.survival.visitors.on = false # or one of them lands where these hold a ship
	await steps(10)
	post = s.outposts[1]
	check(s.my_ships().size() == before + 1 and s.my_ships().any(func(x: Ship) -> bool: return post.to_local(x.world_center()).distance_to(Printer.BED) < 12.0), "and the ship waits there when you return")
	check(post.to_local(a.global_position).distance_to(Vector3(61.9, 0.9, -11.6)) < 1.5, "as you do")
	main.toggle_mode()
	await steps(5)
