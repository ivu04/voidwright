extends SceneTree
## Changing the home station at its desk.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/planner_tests.gd

class Errors extends Logger:
	var count := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1

var errors := Errors.new()
var failures := 0
var main: Node
var s: Survival
var a: Astronaut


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
	var folder := OS.get_cache_dir().path_join("voidwright-planner-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false # nobody interferes
	s = main.survival
	a = main.flight.astronaut
	await steps(5)
	main.start_survival()
	await steps(20)
	s.money = 50000
	untouched()
	await desk()
	await pieces()
	await mouse()
	await whole()
	await limits()
	await saving()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func these(one: StationPiece) -> Array[StationPiece]:
	return s.station.group(one)


func shift(x: float, z: float) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, 0, z))


## Turns pieces around the middle of the first one, as the view from above does.
func around(one: StationPiece, degrees: float, x: float, z: float) -> Transform3D:
	var to := StationPiece.place(one.at.origin.x + x, one.at.origin.y, one.at.origin.z + z, one.turned() + degrees)
	return to * one.at.affine_inverse()


func stand(at: Vector3, look: Vector3) -> void:
	a.enter_world(s.station.to_global(at), s.station.to_global(look), s.station.global_basis.y)


func untouched() -> void:
	print("Before anything is moved")
	var st := s.station
	var names := {}
	for f: Array in StationPiece.FIRST:
		for n: String in f[1]:
			names[n] = names.get(n, 0) + 1
	var all := 0
	for name: String in Station.PLACES:
		all += Station.PLACES[name].size()
	check(names.size() == all and names.values().all(func(n: int) -> bool: return n == 1), "everything belongs to one piece (%d of %d)" % [names.size(), all])
	var bad := []
	for one in st.pieces:
		var why := st.trouble(one.kind, one.at, [one] as Array[StationPiece])
		if why:
			bad.append("%s at %s: %s" % [one.kind, one.at.origin, why])
	check(bad.is_empty(), "every piece could be put back where it is (%s)" % "; ".join(bad))
	for i in Station.SPOTS.size():
		check(st.spots[i][0].distance_to(Station.SPOTS[i][0]) < 0.02 and st.spots[i][1] == Station.SPOTS[i][1], "%s is used from where it was" % st.spots[i][1])
	check(s.outposts.all(func(o: Station) -> bool: return o.count_of("planner") == 0), "the other stations have no station desk")


func desk() -> void:
	print("The desk")
	stand(Vector3(26.7, 0.9, -8.6), Vector3(28.6, 1.4, -8.6))
	await steps(3)
	check(s.prompt() == "F  change the station" and s.use() and s.planner.visible and s.screen_open(), "F opens it (%s)" % s.prompt())
	check(s.planner.camera.current, "with the view from above")
	s.close_screens()
	check(not s.planner.visible and a._camera.current, "and it closes again")


func pieces() -> void:
	print("Pieces")
	var st := s.station
	var count := st.parts.size()
	var owners := st.get_shape_owners().size()
	var kids := st.get_child_count()
	var crate := st.first_piece("crate_teal")
	st.containers[crate.key].add("ore_iron", 50)
	check(s.sell_trouble(crate) == "Empty it first", "a full container can't be sold")
	var home := crate.at
	check(s.move_pieces([crate] as Array[StationPiece], shift(3, 1)), "a container can be moved")
	check(crate.at.origin.is_equal_approx(home.origin + Vector3(3, 0, 1)) and st.containers[crate.key].count("ore_iron") == 50, "with what is in it")
	check(crate.parts.all(func(p: Part) -> bool: return p in st.near(st.to_local(st.to_global(p.center())))), "and is found where it is now")
	check(st.near(home.origin + Vector3(0, 0.6, 0)).all(func(p: Part) -> bool: return p.distance_to(home.origin + Vector3(0, 0.6, 0)) > 0.3), "and not where it was")
	s.move_pieces([crate] as Array[StationPiece], shift(-3, -1))
	check(st.parts.size() == count and st.get_shape_owners().size() == owners and st.get_child_count() == kids, "nothing is left over")
	st.containers[crate.key].take(0, 50)
	var silo := st.first_piece("silo")
	check(s.move_trouble(these(silo), shift(8, 0)).contains("in the way"), "two silos don't fit in one place")
	var money := s.money
	var at := StationPiece.place(-6, 0, -12, 0)
	check(s.buy_piece("walkway", at) and s.money == money - 150, "a walkway beside the landing pad is bought (%s)" % s.buy_trouble("walkway", StationPiece.place(-12, 0, -12, 0)))
	await steps(2)
	var hit := st.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(st.to_global(Vector3(-3, 1, -13.5)), st.to_global(Vector3(-3, -1, -13.5))))
	check(hit.get("collider") == st, "and can be walked on")
	check(s.buy_trouble("walkway", at) == "Walkway is in the way", "but only once")
	check(s.sell_piece(st.pieces[-1]) and s.money == money - 75, "half the money comes back")
	check(st.parts.size() == count and st.get_child_count() == kids, "and it is gone")
	s.money = 10
	check(s.buy_trouble("pad", StationPiece.place(-31, 0, 0, 0)).begins_with("It costs"), "without money there is no landing pad")
	s.money = 50000


## All of it with the mouse, as a player does.
func mouse() -> void:
	print("With the mouse")
	var p := s.planner
	var st := s.station
	stand(Vector3(26.7, 0.9, -8.6), Vector3(28.6, 1.4, -8.6))
	p.open()
	await steps(2)
	var aim := func(at: Vector3) -> void:
		p._on_map = true
		p._mouse = p.camera.unproject_position(st.to_global(at))
	var silo := st.first_piece("silo")
	aim.call(silo.box.get_center() * Vector3(1, 0, 1) + Vector3(0, silo.box.end.y, 0))
	check(p.piece_at(p._mouse) == silo, "it points at a silo")
	aim.call(Vector3(37, 0, -31.5))
	check(p.take(silo), "and picks it up")
	aim.call(Vector3(30, 0, -50))
	check(p.put_down() and Vector2(silo.at.origin.x - 30, silo.at.origin.z + 50).length() < 1.5, "and puts it down elsewhere (%s)" % silo.at.origin)
	p.take_new("walkway")
	aim.call(Vector3(-3.4, 0, -13))
	check(p.put_down(), "a new walkway")
	var one := st.pieces[-1]
	check(one.kind == "walkway" and absf(one.plan().end.x) < 0.01, "snaps to the edge of the landing pad (%s)" % one.plan())
	aim.call(Vector3(-8, 0, -13))
	p.turn()
	check(p.put_down() and is_equal_approx(absf(st.pieces[-1].turned()), 90.0) and absf(st.pieces[-1].plan().end.x + 6.0) < 0.01, "the next one is turned and snaps to the first (%s)" % st.pieces[-1].plan())
	p.drop()
	p.look(true)
	var terminal := st.first_piece("terminal")
	aim.call(terminal.box.get_center())
	check(p.piece_at(p._mouse) == terminal, "from the inside it gets to a terminal under the roof")
	p.look(false)
	check(p.piece_at(p._mouse) != terminal, "and from the outside not")
	p.look(true)
	p.take(terminal)
	aim.call(terminal.at.origin + Vector3(-1.0, 0, 2.0))
	check(p.put_down() and st.spots[0][0].distance_to(terminal.at * Vector3(0, 1.44, 0.3)) < 0.01 and absf(terminal.at.origin.y - 0.06) < 0.03, "which can be moved in the room and used there (%s %s)" % [terminal.at.origin, p._what.text])
	p.take_new("crate_red")
	aim.call(Vector3(-20, 0, 30))
	check(not p.put_down() and p.held.why == "It has to stand on something", "a container can't float")
	s.close_screens()
	check(p.held.is_empty(), "closing puts everything away")


func whole() -> void:
	print("The large pieces")
	var st := s.station
	var hangar := st.first_piece("hangar")
	var group := these(hangar)
	var kinds := group.map(func(p: StationPiece) -> String: return p.kind)
	check("desk" in kinds and "refinery" in kinds and "crafter" in kinds, "the hangar takes along what stands in it")
	var by := around(hangar, 90.0, 20.0, -48.0)
	check(s.move_pieces(group, by), "it can be moved and turned (%s)" % s.move_trouble(group, by))
	var desk := st.first_piece("desk")
	stand(desk.at * Vector3(1.9, 0.9, 0), desk.at * Vector3(0, 1.5, 0))
	await steps(3)
	check(s.prompt() == "F  build a ship", "its desk works there (%s)" % s.prompt())
	var bed := st.printer.to_global(Printer.BED + Vector3(0, 5, 0))
	check(st.in_hangar(bed) and Shelter.covers(bed) and not st.in_hangar(st.to_global(Printer.BED + Vector3(0, 5, 0))), "the hangar is where it stands now")
	s.money = 1000000
	var ship := Starters.make(0)
	var offer := {"can": true, "cash": 100, "ore": {}, "parts": {}}
	check(s.order("Test", ship.to_blueprint(), offer), "it takes an order")
	ship.free()
	check(s.piece_stuck(these(hangar)) == "The robots are at work in the hangar", "and stays while the robots work")
	for i in 700:
		st.printer.advance(0.1)
		if not st.printer.busy():
			break
	await steps(5)
	check(s.my_ships().size() == 1 and st.in_hangar(s.my_ships()[0].world_center()), "the ship is printed in it")
	check(s.piece_stuck(these(hangar)).contains("Move it away"), "and is not moved with the hangar")
	main.flight.take_out(s.my_ships()[0])
	await steps(3)
	var pad := st.first_piece("pad")
	stand(Vector3(15, 0.9, -20), Vector3(15, 0.9, -30))
	await steps(3)
	var before := st.to_local(a.global_position)
	check(s.move_pieces(these(pad), shift(0, -8)), "the landing pad can be moved (%s %s)" % [s.move_trouble(these(pad), shift(0, -8)), s.piece_stuck(these(pad))])
	check(st.to_local(a.global_position).distance_to(before + Vector3(0, 0, -8)) < 0.3, "and you with it")
	check(s.tether.position.is_equal_approx(Vector3(0, 0, -8)), "and the tether")


func limits() -> void:
	print("What stays")
	var st := s.station
	for kind: String in StationPiece.KINDS:
		if StationPiece.KINDS[kind].has("keep") and st.count_of(kind) == 1:
			check(not s.sell_piece(st.first_piece(kind)), "the last %s can't be sold" % kind)
	check(s.sell_trouble(st.first_piece("shop")).begins_with("Something still"), "nor a shop with an office on it")
	check(s.buy_trouble("silo", StationPiece.place(400, 0, 0, 0)) == "That is too far from the station", "nor can it go far away")
	check(s.buy_piece("refinery", st.first_piece("pad").at * StationPiece.place(15, 0, -10, 90)) and st.works.speed("refinery") == 2, "a second refinery makes it twice as fast")


func saving() -> void:
	print("Saving")
	var before := {}
	for p in s.station.pieces:
		before[p.kind] = before.get(p.kind, []) + [p.at]
	var key := s.station.first_piece("crate_red").key
	s.station.containers[key].add("ore_iron", 30)
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	await steps(10)
	var lost := []
	for kind: String in before:
		for at: Transform3D in before[kind]:
			if not s.station.pieces.any(func(p: StationPiece) -> bool: return p.kind == kind and p.at.origin.distance_to(at.origin) < 0.01 and p.at.basis.x.distance_to(at.basis.x) < 0.01):
				lost.append([kind, at])
	check(lost.is_empty(), "the station comes back as it was (%s)" % [lost])
	check(s.station.containers[key].count("ore_iron") == 30, "with its cargo")
	check(s.station.works.speed("refinery") == 2 and s.station.works.modules.size() == 3, "and its refineries")
	check(s.outposts[0].count_of("walkway") == 12 and s.outposts[0].first_piece("hangar").at.is_equal_approx(StationPiece.home("hangar")), "the other stations did not change")
