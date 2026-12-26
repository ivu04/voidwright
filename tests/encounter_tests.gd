extends SceneTree
## Who other ships aim at, and what they do when they see the player.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/encounter_tests.gd

var failures := 0
var errors := preload("res://tests/survival_tests.gd").Errors.new()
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
	var folder := OS.get_cache_dir().path_join("voidwright-encounters-%d" % OS.get_process_id())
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
	who()
	where()
	await drone()
	await escort()
	await convoy()
	await by_chance()
	await at_station()
	await safe_zone()
	await in_the_hive()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func alone(at: Vector3) -> void:
	if f.astronaut.seated():
		f.astronaut.stand()
	f.astronaut.enter_world(at, at + Vector3.RIGHT)


func who() -> void:
	print("Who they aim at")
	alone(Vector3(0, 400, 0))
	check(f.quarry().ship == null and f.quarry().at.distance_to(Vector3(0, 400, 0)) < 1.0, "someone floating alone, not the ship they left behind")
	var other := Starters.make(1)
	f.take_in(other, Transform3D(Basis(), Vector3(0, 300, 0)))
	f.astronaut.sit(other, other.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	check(f.quarry().ship == other, "another ship, once you sit in it")
	f.astronaut.sit(f.player, f.player.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	check(f.quarry().ship == f.player, "and your own again")
	other.queue_free()


func where() -> void:
	print("Where they aim")
	var ship := f.player
	var core := ship.parts.filter(func(p: Part) -> bool: return p.type == "core")[0] as Part
	var eye := ship.world_center() + Vector3(30, 20, -120)
	var parts := {}
	var middle := Vector3.ZERO
	var near := 0
	var spread := 0.0
	for i in 200:
		var at := Pilot.spot_on(ship, eye)
		middle += at / 200.0
		spread += at.distance_to(ship.center_of_mass) / 200.0
		near += int(at.distance_to(core.center()) < 0.8)
		for p in ship.parts:
			if p.within(at, 0.02):
				parts[p] = true
	check(parts.size() > 20, "at many parts of the hull (%d)" % parts.size())
	check(near < 40, "seldom right at the core (%d of 200)" % near)
	check(spread > 1.2, "away from the middle, %.1f m on average" % spread)


func drone() -> void:
	print("The drone")
	alone(Vector3(0, 400, 0))
	f.call_drone()
	await steps(10)
	var d := f.enemies[0]
	check(d.aim_point.distance_to(f.quarry().at) < 25.0, "aims at the person outside")
	f.astronaut.sit(f.player, f.player.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	d.position = f.player.world_center() + Vector3(0, 90, 90)
	d.look_at(f.player.world_center())
	d.linear_velocity = Vector3.ZERO
	var had := f.player.mass
	var fired := [0]
	d.fired.connect(func(_a: Vector3, _b: Vector3, _c: Ship, _d: String) -> void: fired[0] += 1)
	var far := 0.0
	for i in 900:
		await physics_frame
		if not is_instance_valid(f.player): # now and then nothing is left of it. Godot crashes when a freed ship is asked something
			break
		if is_instance_valid(d):
			far = maxf(far, d.world_center().distance_to(f.player.world_center()))
	check(fired[0] > 10, "fires (%d shots)" % fired[0])
	var left := f.player.mass if is_instance_valid(f.player) else 0.0
	check(left < had, "and hits (%.1f to %.1f)" % [had, left])
	check(far < 250.0, "stays around (%.0f m at most)" % far)
	if is_instance_valid(d):
		d.queue_free()
	f.enemies.clear()


## Starts afresh, far from everything else.
func afresh(kind: String, numbers := {}) -> Dictionary:
	main.toggle_mode()
	main.toggle_mode()
	e.on = false
	await steps(3)
	alone(Vector3(0, 900, 0))
	var worst := 0
	var done := false
	for i in 20:
		done = done or e.spawn(kind, "red", numbers)
	check(done, "%s turns up" % kind)
	for i in 1800:
		if e.groups.all(func(g: Dictionary) -> bool: return g.coming == 0):
			break
		var t := Time.get_ticks_msec()
		await physics_frame
		worst = maxi(worst, Time.get_ticks_msec() - t)
	print("        slowest step while they are made: %d ms" % worst)
	return e.groups[0]


func escort() -> void:
	print("An escort")
	var g: Dictionary = await afresh("escort", {"fighter": 2})
	check(g.crew.size() == 3, "a frigate and two fighters")
	check(f.quarry().at.distance_to(g.crew[0].at()) > 700.0, "far off (%.0f m)" % f.quarry().at.distance_to(g.crew[0].at()))
	var from: Vector3 = g.crew[0].at()
	await steps(1500)
	check(not g.alert, "nobody notices you")
	var lead: Pilot = g.crew[0]
	check(lead.at().distance_to(from) > 250.0, "they travel (%.0f m)" % lead.at().distance_to(from))
	for p: Pilot in g.crew.slice(1):
		check(lead.ship in f.docks.cluster(p.ship), "a fighter rides on the frigate (%.0f m)" % p.at().distance_to(lead.at()))
	# Close by, but behind a rock.
	var rock := Shipyard.asteroid(14.0, 3)
	var at := lead.at() + lead.ship.global_basis * Vector3(0, 70, -70) # however they are tilted
	alone(at)
	f.astronaut.velocity = lead.ship.linear_velocity
	f.take_in(rock, Transform3D(Basis(), at.lerp(lead.at(), 0.4)))
	check(not lead._in_sight(f.quarry(), (at - lead.at()).normalized(), at.distance_to(lead.at())), "a rock hides you")
	rock.queue_free()
	await steps(240)
	check(g.warned and not g.alert, "in the open they see you, and tell you to go")
	for i in 60 * 30:
		if g.alert:
			break
		alone(lead.at() + lead.ship.global_basis * Vector3(0, 70, -70))
		f.astronaut.velocity = lead.ship.linear_velocity
		await physics_frame
	check(g.alert, "if you stay they attack")
	# Now in a ship.
	var mine := Starters.make(0)
	f.take_in(mine, Transform3D(Basis(), lead.at() + Vector3(0, 220, 0)))
	f.astronaut.sit(mine, mine.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	var had := mine.mass
	var gone := false
	for i in 1500:
		await physics_frame
		gone = gone or not is_instance_valid(mine) or mine.mass < had
	check(gone, "and shoot at your ship")
	check(g.crew.size() == 3, "not at each other (%d left)" % g.crew.size())
	# Far away they forget.
	alone(lead.at() + Vector3(0, 1500, 0))
	await steps(60 * 27)
	check(not g.alert, "out of sight they give up")
	check(g.seen_at.distance_to(f.quarry().at) > 900.0, "without knowing where you went")
	alone(lead.at() + Vector3(0, 4000, 0)) # the fighters came some of the way
	await steps(130)
	for p: Pilot in g.crew:
		print("        %s at %.0f m" % [p.kind, p.at().distance_to(f.quarry().at)])
	check(e.groups.is_empty(), "and far away they are taken out of the game")


func convoy() -> void:
	print("Miners")
	var g: Dictionary = await afresh("convoy", {"miner": 2, "fighter": 0})
	check(g.crew.size() == 3 and g.rock != null, "a frigate, two miners and a rock")
	var seen := {}
	var ore := 0
	var gains := [0]
	f.gained.connect(func(_id: String, _n: int) -> void: gains[0] += 1)
	var had := g.rock.mass as float
	for i in 60 * 100:
		await physics_frame
		for p: Pilot in g.crew:
			seen[p.get_meta("job")] = true
		ore = maxi(ore, f.loot.pieces.size())
	check(seen.has("haul") and seen.has("pour"), "miners bring ore (%s)" % ", ".join(seen.keys()))
	check(ore > 1, "it floats over to the frigate (%d pieces at once)" % ore)
	check(f.loot.pieces.size() < 40, "and does not pile up (%d)" % f.loot.pieces.size())
	check(gains[0] == 0, "it is not reported as yours")
	check(not is_instance_valid(g.rock) or g.rock.mass < had, "the rock is dug into")
	check(g.crew.size() == 3, "nobody crashed (%d left)" % g.crew.size())
	check(not g.alert, "nobody saw you")
	var miner: Pilot = g.crew[1]
	alone(miner.at() + Vector3(0, 60, 0))
	await steps(60 * 5)
	check(g.warned and not g.alert, "until you come close")
	for i in 60 * 40:
		if g.alert:
			break
		await physics_frame
	check(g.alert, "and stay")
	await steps(60 * 6)
	check(miner.at().distance_to(f.quarry().at) > 80.0, "then the miners run (%.0f m)" % miner.at().distance_to(f.quarry().at))
	# Taking one of their ships.
	var ship := miner.ship
	f.astronaut.sit(ship, ship.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	await steps(3)
	check(not ship.has_meta("npc") and f.quarry().ship == ship and g.crew.size() == 2, "a ship you take is yours, and they shoot at it")


func by_chance() -> void:
	print("By chance")
	main.toggle_mode()
	main.toggle_mode()
	e.on = true
	check(e._wait >= Encounters.FIRST.x, "nobody is there at first")
	e._wait = 0.1
	await steps(20)
	check(e.groups.size() >= 1, "then somebody comes")
	numbers()
	await others()
	await battle()
	await wreck()


## The size of a group is left to chance.
func numbers() -> void:
	print("How many")
	e.on = false
	for kind: String in Encounters.KINDS:
		var sizes := {}
		for i in 60:
			main.flight.encounters.clear()
			e._bring(kind, "red", Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, {})
			sizes[e.groups[0].coming] = true
		var list := sizes.keys()
		list.sort()
		check(list.size() > 1 and list[0] > 0, "%s: %s" % [kind, ", ".join(list.map(func(n: int) -> String: return str(n)))])
	e.clear()
	var kinds := {}
	for i in 300:
		kinds[e.some_kind()] = true
	check(kinds.size() == Encounters.KINDS.size(), "all kinds turn up")


func others() -> void:
	print("Other groups")
	var g: Dictionary = await afresh("patrol", {"fighter": 3})
	var from: Vector3 = g.crew[0].at()
	await steps(900)
	check(g.crew.size() == 3 and g.crew[0].at().distance_to(from) > 120.0, "a patrol flies by (%.0f m)" % g.crew[0].at().distance_to(from))
	check(g.crew[1].at().distance_to(g.crew[0].at()) < 90.0, "together")
	g = await afresh("diggers", {"miner": 2, "fighter": 1})
	var had: float = g.rock.mass
	await steps(60 * 45)
	check(g.crew.size() == 3 and (not is_instance_valid(g.rock) or g.rock.mass < had), "miners dig by themselves")
	check(not g.crew.any(func(p: Pilot) -> bool: return p.get_meta("job") != "dig"), "and keep what they find")
	g = await afresh("hunters", {"fighter": 2})
	var gap: float = g.crew[0].at().distance_to(f.quarry().at)
	await steps(60 * 40)
	check(g.crew.size() == 2 and g.crew[0].at().distance_to(f.quarry().at) < gap * 0.6, "hunters come for you (from %.0f m to %.0f m)" % [gap, g.crew[0].at().distance_to(f.quarry().at)])


func battle() -> void:
	print("A battle")
	var g: Dictionary = await afresh("battle", {"frigate": 0, "fighter": 2})
	check(e.groups.size() == 2 and e.groups[0].side != e.groups[1].side, "red against blue")
	var fired := [0]
	var masses := 0.0
	for one in e.groups:
		for p: Pilot in one.crew:
			masses += p.ship.mass
			p.ship.fired.connect(func(_a: Vector3, _b: Vector3, _c: Ship, _d: String) -> void: fired[0] += 1)
	var both := e.groups.duplicate()
	var fought := 0
	for i in 60 * 120:
		await physics_frame
		fought += 1
		if both.any(func(one: Dictionary) -> bool: return one.crew.is_empty()):
			break
	var now := 0.0
	for one: Dictionary in both:
		for p: Pilot in one.crew:
			now += p.ship.mass
	check(fired[0] > 20 and now < masses, "they shoot at each other (%d shots, %.0f of %.0f kg left)" % [fired[0], now, masses])
	check(not both.any(func(one: Dictionary) -> bool: return one.alert), "not at you")
	print("        after %d s: %s ships left" % [fought / 60, str(both.map(func(one: Dictionary) -> int: return one.crew.size()))])
	for one: Dictionary in both:
		if not one.crew.is_empty():
			e.struck(one.crew[0].ship)
			check(one.alert, "until you shoot at them")
			break


func wreck() -> void:
	print("A wreck")
	f.loot.clear()
	var g: Dictionary = await afresh("wreck", {"fighter": 1})
	check(e._left.size() == 1 and g.crew.size() == 1, "a dead ship with a guard")
	var ship: Ship = e._left[0]
	for i in 1200: # the holes in it are made beside the game
		await physics_frame
		if i > 60 and ship._burns.is_empty() and not ship._working() and ship._stale.is_empty():
			break
	check(not ship.has_type("core") and ship.parts.size() > 60 and ship.groups().size() == 1, "in one piece (%d parts)" % ship.parts.size())
	check(ship.parts.any(func(p: Part) -> bool: return p.store != null and not p.store.to_data().is_empty()), "with things in its hold")
	check(f.loot.pieces.size() > 3, "and others beside it (%d)" % f.loot.pieces.size())
	check(g.crew[0].at().distance_to(ship.world_center()) < 90.0, "the guard stays there")


func at_station() -> void:
	print("In survival mode")
	main.toggle_mode()
	main.start_survival()
	await steps(20)
	e.on = false
	var mine: int = main.survival.my_ships().size()
	var ok := false
	for i in 10:
		ok = ok or e.spawn("escort")
	check(ok, "somebody passes by the station")
	await steps(400)
	check(not e.groups[0].alert, "and leaves you alone there")
	check(main.survival.my_ships().size() == mine, "their ships are not saved as yours")
	f._recentre()
	main.toggle_mode()
	check(e.groups.is_empty(), "leaving clears them away")


func safe_zone() -> void:
	print("The safe zone")
	main.start_survival()
	await steps(5)
	var belt := f.belt
	check(belt.safe(f.quarry().at), "you begin in the safe zone")
	for l: Array in Belt.LARGE + [Belt.HIVE]:
		var at := belt.to_global(Belt.place_of(l, belt.clock).origin)
		if belt.region_at(at) < 0 or belt.safe(at):
			check(false, "%s is in the belt" % l[0])
	e.on = true
	e._wait = 0.1
	await steps(60 * 10)
	check(e.groups.is_empty() and e._queue.is_empty(), "nobody turns up there")
	alone(belt.to_global(Belt.plane() * Vector3(0, 1500, 0)))
	await steps(60 * 5)
	check(e.groups.is_empty(), "nor far above the belt")
	alone(belt.to_global(Belt.plane() * Vector3(-Belt.SAFE + 30.0, 0, 0)))
	await steps(5)
	alone(belt.to_global(Belt.plane() * Vector3(-(Belt.SAFE + Belt.INNER) / 2.0, 0, 0)))
	await steps(5)
	check(f.radio.log[-1].text == "You are leaving the safe zone.", "you get a message when you leave the safe zone")
	await steps(60 * 5)
	check(e.groups.is_empty(), "between it and the belt there is nobody either")
	alone(belt.to_global(Belt.plane() * Vector3(-Belt.INNER - 1000.0, 0, 0)))
	await steps(60 * 10)
	check(e.groups.size() >= 1, "but in the belt they do")
	e.on = false
	for i in 1800:
		if e.groups.all(func(g: Dictionary) -> bool: return g.coming == 0):
			break
		await physics_frame
	for i in 20:
		if e.groups.size() < 3 and e.spawn("hunters", "red", {"fighter": 1}):
			break
	for i in 1800:
		if e.groups[-1].coming == 0:
			break
		await physics_frame
	var g: Dictionary = e.groups[-1]
	check(g.kind == "hunters" and g.alert, "hunters are after you")
	check(not belt.safe(g.crew[0].at()), "from outside")
	alone(belt.to_global(Belt.plane() * Vector3(-Belt.SAFE + 30.0, 0, 0)))
	await steps(60 * 3)
	check(not g.alert or not e.groups.has(g), "back in the safe zone they let you go")
	check(f.radio.log.any(func(l: Dictionary) -> bool: return l.text == "You are back in the safe zone."), "and you get a message again")
	main.toggle_mode()
	await steps(3)


## The way a ship loses its core in a fight.
func core_out(ship: Ship) -> void:
	for part in ship.parts.filter(func(p: Part) -> bool: return p.type == "core"):
		ship.shatter(ship.global_transform * part.center(), 2.5, 1.0)
	for part in ship.parts.filter(func(p: Part) -> bool: return p.type == "core"):
		ship.remove_part(part)


func in_the_hive() -> void:
	print("In the Hive")
	main.start_survival()
	await steps(5)
	var belt := f.belt
	var middle := belt.hive()
	var inside := belt._rocks.filter(func(o: Dictionary) -> bool: return belt.home_of(o).origin.distance_to(middle) < Belt.HIVE_SIZE)
	check(inside.size() == Belt.HIVE_COUNT, "%d rocks lie close together" % inside.size())
	var worth := func(some: Array) -> float:
		var sum := 0.0
		for o: Dictionary in some:
			var ore := Belt.ore_of(o)
			for i in Ore.VEINS:
				sum += pow(ore.veins[i].w / Belt.SIZES[o.size], 3.0) * Market.worth(Ore.KINDS[ore.kinds[i]])
		return sum / some.size()
	var around := belt._rocks.filter(func(o: Dictionary) -> bool: return o.zone == Belt.ZONES.size() - 1)
	check(worth.call(inside) > worth.call(around) * 1.8, "worth %.1f times those around it" % (worth.call(inside) / worth.call(around)))
	check(not e.in_hive(f.quarry().at), "it is far from home")
	main.hud.visible = true
	await process_frame
	await process_frame
	var mark: Array = f.markers.all().filter(func(p: Dictionary) -> bool: return p.name == Belt.HIVE_NAME)
	check(mark.size() == 1 and mark[0].shown and mark[0].held and mark[0].at.distance_to(belt.hive()) < 1.0 and f.markers.spot(mark[0]).is_finite(), "and marked on screen, in the list of places")
	alone(middle)
	await steps(5)
	check(f.quarry().at.distance_to(belt.hive()) < 30.0 and e.in_hive(f.quarry().at), "the marker leads there")
	e.on = false
	for one: Array in [["escort", {"fighter": 4}], ["convoy", {"miner": 2, "fighter": 2}]]:
		for i in 60:
			if e.spawn(one[0], "red", one[1]):
				break
			await steps(1)
	for i in 60 * 60:
		await physics_frame
		if e.groups.all(func(g: Dictionary) -> bool: return g.coming == 0):
			break
	var sizes := func() -> Array: return e.groups.map(func(g: Dictionary) -> int: return g.crew.size())
	check(sizes.call() == [5, 5], "there is room for large groups (%s)" % str(sizes.call()))
	await steps(60 * 30)
	check(sizes.call() == [5, 5], "that do not run into the rocks (%s)" % str(sizes.call()))
	var pilots: Array = e.groups[0].crew.duplicate()
	var had: int = main.survival.money
	var others: Pilot = pilots[1]
	core_out(others.ship)
	await steps(3)
	check(main.survival.money == had, "nothing is paid for a ship that you had no part in")
	var beaten: Pilot = pilots[0]
	var kind := beaten.kind
	f.loot.clear()
	e.struck(beaten.ship)
	core_out(beaten.ship)
	await steps(3)
	var kg := 0
	for p in f.loot.pieces:
		if Items.is_ore(p.id):
			kg += p.count
	check(main.survival.money == had + Encounters.REWARDS[kind].cash, "beating a %s pays $%d" % [kind, main.survival.money - had])
	check(kg >= Encounters.REWARDS[kind].kg.x, "and leaves %d kg of ore by the wreck" % kg)
	await steps(30)
	check(main.survival.money == had + Encounters.REWARDS[kind].cash, "it pays only once")
	for g in e.groups:
		for p: Pilot in g.crew:
			p.ship.queue_free()
	e.groups.clear()
	e.on = true
	e._wait = 0.1
	var most := 0
	for i in 60 * 150:
		await physics_frame
		most = maxi(most, e.groups.size())
		if most == Encounters.MOST and e.groups.all(func(g: Dictionary) -> bool: return g.coming == 0):
			break
	check(most == Encounters.MOST, "%d groups at a time" % most)
	e.on = false
	main.toggle_mode()
	await steps(3)
