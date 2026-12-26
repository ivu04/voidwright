extends SceneTree
## The belt: how it goes round Ceres, and everything that has to keep level with it.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/orbit_tests.gd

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


var f: Flight
var s: Survival
var belt: Belt


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-orbit-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	s = main.survival
	f.encounters.on = false # nobody interferes
	await steps(5)
	begin()
	await steps(10)
	layout()
	circles()
	await a_real_rock()
	await a_ship_there()
	await a_person_there()
	await on_a_station()
	await far_out()
	await saved_there()
	await from_before(folder.path_join("survival.json"), true)
	await from_before(folder.path_join("survival.json"), false)
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func begin() -> void:
	main.start_survival()
	belt = f.belt


## Lets the belt go on without the rest of the world.
func wind(seconds: float) -> void:
	belt.step(seconds)


func far(place: Vector3) -> float:
	return place.distance_to(s.rock.global_position)


func layout() -> void:
	print("The belt")
	var many := belt._rocks.size()
	check(many > 3000, "%d rocks" % many)
	var stray := belt._rocks.filter(func(o: Dictionary) -> bool:
		var r := Vector2(o.at.origin.x, o.at.origin.z).length()
		return r - Belt.SIZES[o.size] < o.ring.from or r + Belt.SIZES[o.size] > o.ring.to)
	check(stray.is_empty(), "none of them reaches out of its ring")
	var last := 0.0
	var apart := true
	for ring in belt._rings:
		if ring.moon_of < 0:
			apart = apart and ring.from >= last - 0.1
			last = ring.to
	check(apart and last > 99000.0, "and the rings lie side by side, up to %.1f km out" % (last / 1000.0))
	var reach := 0.0
	for row: Array in Belt._skins:
		for i in row.size():
			for v: Vector3 in row[i].get_faces():
				reach = maxf(reach, v.length() / Belt.SIZES[i])
	check(reach < Belt.BULGE, "rocks are no larger than they are taken for (%.2f)" % reach)
	check(BigRock.top_of("giant_1") < 300.0, "Halden Post stands on %.0f m of rock" % (BigRock.top_of("giant_1") * 2.0))
	check(belt._rocks.filter(func(o: Dictionary) -> bool: return o.ring.moon_of == 0).size() == Belt.MOONS, "that has %d moons" % Belt.MOONS)


func circles() -> void:
	print("Going round")
	var some := range(0, belt._rocks.size(), 97).map(func(i: int) -> Dictionary: return belt._rocks[i]).filter(func(o: Dictionary) -> bool: return o.ring.moon_of < 0)
	var was := some.map(func(o: Dictionary) -> Vector3: return belt.home_of(o).origin)
	var posts := s.outposts.map(func(o: Station) -> Vector3: return o.global_position)
	var turned := s.outposts[0].global_basis
	var clock := belt.clock
	wind(600.0)
	var steady := true
	var least := INF
	for i in some.size():
		var now := belt.home_of(some[i]).origin
		steady = steady and absf(far(now) - far(was[i])) < 0.1
		least = minf(least, now.distance_to(was[i]))
	check(steady and least > 200.0, "in ten minutes every rock goes on by %.0f m or more, as far from Ceres as before" % least)
	for i in 3:
		check(s.outposts[i].global_position.distance_to(posts[i]) > 200.0, "%s by %.0f m" % [s.outposts[i].get_meta("name"), s.outposts[i].global_position.distance_to(posts[i])])
	check(s.outposts[0].global_basis.is_equal_approx(turned), "without turning")
	check(s.station.linear_velocity == Vector3.ZERO and Orbits.flow(s.station.world_center()) == Vector3.ZERO, "Ceres and home stay where they are")
	wind(clock - belt.clock)
	# One round of Ceres, in steps: the larger ones never meet anything, because all of a ring goes at one pace.
	var close := INF
	for k in 12:
		wind(9000.0)
		for i in Belt.LARGE.size():
			for o in belt._rocks_near(belt._where[i], 600.0):
				close = minf(close, belt.home_of(o).origin.distance_to(belt.to_global(belt._where[i])) - BigRock.top_of(Belt.LARGE[i][0]) - Belt.SIZES[o.size] * Belt.BULGE)
	check(close > 5.0, "nothing ever comes closer to a larger asteroid than %.0f m" % close)
	wind(clock - belt.clock)


## A lonely rock in the first region.
func lonely() -> Dictionary:
	for o in belt._rocks:
		if o.ring.moon_of < 0 and o.size == 4 and belt._rocks_near(belt.to_local(belt.home_of(o).origin), 60.0).all(func(x: Dictionary) -> bool: return x == o or belt.home_of(x).origin.distance_to(belt.home_of(o).origin) > 60.0) \
				and range(Belt.LARGE.size()).all(func(i: int) -> bool: return belt.to_global(belt._where[i]).distance_to(belt.home_of(o).origin) > 500.0):
			return o
	return {}


func a_real_rock() -> void:
	print("A rock close by")
	var o := lonely()
	f.astronaut.enter_world(belt.home_of(o).origin + Vector3(0, 40, 0), belt.home_of(o).origin)
	await steps(60)
	var ship: Ship = o.ship
	check(ship != null, "becomes real")
	var at := ship.global_position
	await steps(600)
	var moved := ship.global_position.distance_to(at)
	check(moved > 10.0 and belt.home_of(o).origin.distance_to(ship.global_position) < 0.3, "it goes on along its orbit (%.0f m, off by %.2f)" % [moved, belt.home_of(o).origin.distance_to(ship.global_position)])
	check(ship.global_basis.orthonormalized().is_equal_approx(belt.home_of(o).basis) or ship.global_basis.z.angle_to(belt.home_of(o).basis.z) < 0.02, "and turns with it")
	ship.apply_central_impulse(Vector3(6, 0, 0) * ship.mass)
	var most := 0.0
	for i in 90:
		await steps(60)
		most = maxf(most, belt.home_of(o).origin.distance_to(ship.global_position))
	var off := belt.home_of(o).origin.distance_to(ship.global_position)
	check(most > 15.0 and off < 1.0, "a knock throws it %.0f m out of it, and it comes back (%.2f m off)" % [most, off])


func a_ship_there() -> void:
	print("A ship in the belt")
	var o := lonely()
	var ship := Ship.new()
	ship.load_blueprint(Starters.blueprint(2))
	f.take_in(ship, Transform3D(Basis(), belt.home_of(o).origin + belt.global_basis * Belt.plane().y * 60.0))
	await steps(30)
	var gap := ship.world_center() - belt.home_of(o).origin
	var fuel := tanks(ship)
	await steps(1200)
	var now := ship.world_center() - belt.home_of(o).origin
	check(now.distance_to(gap) < 4.0, "keeps its place beside a rock (moved %.1f m in 20 s)" % now.distance_to(gap))
	check((ship.linear_velocity - ship.flow).length() < 0.2, "and shows no speed")
	check(fuel - tanks(ship) < 1.0, "without burning fuel for it (%.1f l)" % (fuel - tanks(ship)))
	ship.move_input = Vector3(0, 0, -1)
	await steps(120)
	ship.move_input = Vector3.ZERO
	await steps(900)
	check((ship.linear_velocity - ship.flow).length() < 0.3 and ship.flow.length() > 1.0, "the dampers stop it beside the rocks, not beside Ceres")
	ship.queue_free()


static func tanks(ship: Ship) -> float:
	return ship.parts.reduce(func(sum: float, p: Part) -> float: return sum + (p.fuel if p.type == "tank" else 0.0), 0.0)


func a_person_there() -> void:
	print("In a suit")
	var o := lonely()
	var a := f.astronaut
	a.enter_world(belt.home_of(o).origin + belt.global_basis * Belt.plane().y * 60.0, belt.home_of(o).origin)
	await steps(30)
	var gap := a.global_position - belt.home_of(o).origin
	await steps(1200)
	var now := a.global_position - belt.home_of(o).origin
	check(now.distance_to(gap) < 6.0 and a.relative_speed < 0.5, "you float along with the rocks (moved %.1f m)" % now.distance_to(gap))
	var mark: Dictionary = f.markers.add(a.global_position)
	var before := f.markers.home() * (mark.at as Vector3) - belt.home_of(o).origin
	await steps(300)
	check((f.markers.home() * (mark.at as Vector3) - belt.home_of(o).origin).distance_to(before) < 0.5, "so does a marker of yours")


func on_a_station() -> void:
	print("At Halden Post")
	var post := s.outposts[0]
	var a := f.astronaut
	a.enter_world(post.to_global(Vector3(61.9, 0.9, -11.6)), post.to_global(Station.SPOTS[2][0]), post.global_basis.y)
	a.velocity -= post.global_basis.y * 0.5 # down to the floor
	var ship := Ship.new()
	ship.load_blueprint(Starters.blueprint(2))
	f.take_in(ship, post.global_transform * Transform3D(Basis(), Printer.BED + Vector3(0, 7, 0) - ship.center_of_mass))
	await steps(60)
	var here := post.to_local(a.global_position)
	var berth := post.to_local(ship.world_center())
	var was := post.global_position
	await steps(1200)
	check(post.global_position.distance_to(was) > 60.0, "it goes round, %.0f m in 20 s" % post.global_position.distance_to(was))
	check(a.ship == post and a.grounded and post.to_local(a.global_position).distance_to(here) < 0.1, "you stand still on its deck (%.2f m)" % post.to_local(a.global_position).distance_to(here))
	check(post.to_local(ship.world_center()).distance_to(berth) < 0.5, "a ship in the hangar stays there (%.2f m)" % post.to_local(ship.world_center()).distance_to(berth))
	check(ship.parts.size() > 10 and post.linear_velocity.distance_to(ship.linear_velocity) < 0.2, "unharmed")
	var bumps := []
	ship.bumped.connect(func(_at: Vector3, speed: float, _s: Ship) -> void: bumps.append(speed))
	ship.dampers = false
	ship.apply_central_impulse(Vector3(0, -1.5, 0) * ship.mass)
	await steps(500)
	check(not bumps.is_empty() and bumps.max() < 2.5 and ship.parts.size() > 10, "it can touch down there as softly as anywhere (%s m/s)" % [bumps.slice(0, 3)])
	ship.dampers = true
	await steps(60)
	berth = post.to_local(ship.world_center())
	# The origin shift, which moves the world by 1500 m at once.
	var parts := ship.parts.size()
	var rel := ship.linear_velocity - post.linear_velocity
	for node: Node3D in f._space.get_children():
		if node is Fixed:
			node.jump(Vector3(1500, 0, 0))
		else:
			node.global_position += Vector3(1500, 0, 0)
	a.shift(Vector3(1500, 0, 0))
	await steps(120)
	check(ship.parts.size() == parts and (ship.linear_velocity - post.linear_velocity).distance_to(rel) < 0.2 and post.to_local(ship.world_center()).distance_to(berth) < 0.5, "also when the world is moved back to the origin")
	check(a.ship == post and post.to_local(a.global_position).distance_to(here) < 0.1, "like you")
	var room: StorageRoom = s.rooms[0]
	check(room.global_position.distance_to(post.global_transform * StorageRoom.PLACE) < 0.1, "the storage room goes with it")
	ship.queue_free()


func far_out() -> void:
	print("Far out")
	var a := f.astronaut
	var t := 0
	for hive: bool in [false, true]:
		a.enter_world(belt.hive() if hive else s.outposts[2].global_position + Vector3(0, 300, 0), s.rock.global_position)
		await steps(200)
		check(far(a.global_position) > 5000.0 and a.relative_speed < 1.0, "%.1f km from Ceres, %d rocks are real" % [far(a.global_position) / 1000.0, belt._live.size()])
		var slow := 0
		for i in 120:
			t = Time.get_ticks_usec()
			await physics_frame
			slow = maxi(slow, Time.get_ticks_usec() - t)
		print("        slowest step %.1f ms" % (slow / 1000.0))
	check(belt.region_at(a.global_position) == Belt.REGIONS.size() - 1, "the Hive is in %s" % Belt.REGIONS[-1].name)
	a.enter_world(s.station.to_global(Vector3(42, 4, -8)), s.rock.global_position)
	await steps(600)
	check(belt._live.is_empty(), "they are copies again when nobody is there (%d left)" % belt._live.size())


func saved_there() -> void:
	print("Saving at a station that moves")
	var post := s.outposts[1]
	f.astronaut.enter_world(post.to_global(Vector3(61.9, 0.9, -11.6)), post.to_global(Station.SPOTS[2][0]), post.global_basis.y)
	var ship := Ship.new()
	ship.load_blueprint(Starters.blueprint(2))
	ship.set_meta("name", "Digger")
	f.take_in(ship, post.global_transform * Transform3D(Basis(), Printer.BED + Vector3(0, 7, 0) - ship.center_of_mass))
	wind(100.0) # as if this was a while ago. What is loose is left behind, so it is put back
	ship.global_transform = post.global_transform * Transform3D(Basis(), Printer.BED + Vector3(0, 7, 0) - ship.center_of_mass)
	f.astronaut.enter_world(post.to_global(Vector3(61.9, 0.9, -11.6)), post.to_global(Station.SPOTS[2][0]), post.global_basis.y)
	await steps(30)
	var where := post.to_local(ship.world_center())
	var at: Vector3 = s.station.to_local(post.global_position)
	main.toggle_mode()
	await steps(5)
	begin()
	await steps(30)
	post = s.outposts[1]
	check(s.station.to_local(post.global_position).distance_to(at) < 10.0, "it is where it was")
	check(post.to_local(f.astronaut.global_position).distance_to(Vector3(61.9, 0.9, -11.6)) < 0.5, "you too")
	var mine := s.my_ships().filter(func(x: Ship) -> bool: return x.get_meta("name") == "Digger")
	check(mine.size() == 1 and post.to_local(mine[0].world_center()).distance_to(where) < 1.0, "and your ship")


func from_before(file: String, moving: bool) -> void:
	print("A game from %s" % ("16.26, with the smaller belt" if moving else "before the belt moved"))
	main.toggle_mode()
	await steps(5)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not moving:
		data.erase("ground")
	var post := Vector3(682.9484, 800.2626, 754.7499) # where Meridian Yard was, from the home station
	if moving:
		post = Belt.plane() * Vector3(cos(deg_to_rad(234.0)) * 3300.0, 40.0, sin(deg_to_rad(234.0)) * 3300.0).rotated(Vector3.UP, -5.0 * sqrt(1000.0 / 3300.0) / 3300.0 * data.belt) + Vector3(0, 156.0 - 520.0, 0)
		data.ground = 2
	else:
		data.erase("belt")
	var saved: Dictionary = data.ships.filter(func(x: Dictionary) -> bool: return x.name == "Digger")[0]
	var there := post + Printer.BED + Vector3(0, 7, 0)
	saved.at = [1, 0, 0, 0, 1, 0, 0, 0, 1, there.x, there.y, there.z]
	var me := post + Vector3(61.9, 0.9, -11.6)
	data.person = {"at": [1, 0, 0, 0, 1, 0, 0, 0, 1, me.x, me.y, me.z]}
	var out := FileAccess.open(file, FileAccess.WRITE)
	out.store_string(JSON.stringify(data))
	out.close()
	begin()
	await steps(10)
	var yard := s.outposts[1]
	var mine := s.my_ships().filter(func(x: Ship) -> bool: return x.get_meta("name") == "Digger")
	check(mine.size() == 1 and yard.to_local(mine[0].global_position).distance_to(Printer.BED) < 12.0, "a ship left at Meridian Yard is still there")
	check(yard.to_local(f.astronaut.global_position).distance_to(Vector3(61.9, 0.9, -11.6)) < 1.0, "and so are you")
