extends SceneTree
## People who visit the home station.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/visitor_tests.gd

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
	var folder := OS.get_cache_dir().path_join("voidwright-visitors-%d" % OS.get_process_id())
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
	s.visitors.on = false # they come when they are asked
	s.message.connect(func(text: String) -> void: said.append(text))
	await steps(20)
	s.money = 50000
	ways()
	await visit()
	await cut_off()
	await trouble()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


var said: Array[String] = []


func stand(at: Vector3, look: Vector3) -> void:
	a.enter_world(s.station.to_global(at), s.station.to_global(look), s.station.global_basis.y)


## Steps until something is so. Returns whether it came to that.
func until(so: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if so.call():
			return true
		await physics_frame
	return so.call()


func ways() -> void:
	print("Ways")
	var start := Time.get_ticks_usec()
	var paths := s.visitors.paths()
	print("  the grid takes %.1f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	var door := Vector3(14, 0, -16.5)
	for one in s.station.pieces:
		if one.kind in ["terminal", "store"] or one.kind in Station.CONTAINERS:
			start = Time.get_ticks_usec()
			var goal := one.at * Vector3(0, 0, 1.0) if one.kind == "terminal" else one.box.get_center() * Vector3(1, 0, 1)
			var way := paths.way(door, goal, 0.8 if one.kind == "terminal" else 4.0)
			check(not way.is_empty(), "from the landing pad to a %s: %d corners, %.1f ms" % [one.kind, way.size(), (Time.get_ticks_usec() - start) / 1000.0])
			var bad := 0
			for i in way.size() - 1:
				for k in 20:
					var p := way[i].lerp(way[i + 1], k / 20.0) + Vector3(0, 1.0, 0)
					if s.station.near(p).any(func(part: Part) -> bool: return part.distance_to(p) < 0.12):
						bad += 1
			check(bad == 0, "and it goes through nothing (%d)" % bad)
	check(paths.way(door, Vector3(-40, 0, -16)).is_empty(), "nobody walks where there is no floor")


func visit() -> void:
	print("A visit")
	var v := s.visitors
	stand(Vector3(26.0, 0.9, -5), Vector3(8.5, 3, -16.5))
	var count: int = main.flight.ships().size()
	check(v.invite(), "somebody sets out")
	check(not v.invite(), "and nobody else as long as there is one landing pad")
	var one: Dictionary = v.visits[0]
	check(await until(func() -> bool: return one.stage == "coming", 30), "the ship is made")
	check(await until(func() -> bool: return one.stage == "here", 40), "and lands")
	var ship: Ship = one.ship
	var box := s.station.global_transform.affine_inverse() * ship.global_transform * Printer.box_of(ship)
	check(absf(box.position.y - 0.02) < 0.02, "on the pad (%.2f m over it)" % box.position.y)
	check(not one.people.is_empty(), "%d people get out" % one.people.size())
	check(not ship in s.my_ships(), "it is not one of yours")
	var pad := s.station.first_piece("pad")
	check(s.piece_stuck(s.station.group(pad)).contains(one.name), "the pad is not moved under it")
	var who: Visitor = one.people[0]
	var from := who.position
	await steps(120)
	check(who.position.distance_to(from) > 1.5, "%s walks" % who.title)
	# Up to them, from the front.
	var ahead := -who.transform.basis.z
	stand(who.position + ahead * 1.6 + Vector3(0, 0.07, 0), who.position + Vector3(0, 0.45, 0))
	await steps(2)
	check(s.prompt() == "F  talk to %s" % who.title and s.greet() and s.talk.visible, "F talks to them (%s)" % s.prompt())
	from = who.position
	await steps(60)
	check(who.position.distance_to(from) < 0.05, "and they stop for that")
	var id: String = who.goods.id
	var money := s.money
	var had := s.have(id)
	var many: int = s.talk.most(who.goods, true)
	s.talk.deal(who.goods, true)
	check(many > 0 and s.have(id) == had + many and s.money == money - many * who.goods.price, "you can buy %d %s from them" % [many, id])
	check(who.goods.price > Market.worth(id), "for more than the station pays")
	check(s.talk.most(who.wish, false) == mini(who.wish.count, s.have(who.wish.id)), "they only take what you have")
	s.give(who.wish.id, 5)
	money = s.money
	many = s.talk.most(who.wish, false)
	s.talk.deal(who.wish, false)
	check(many > 0 and s.money == money + many * who.wish.price and who.wish.price > Market.worth(who.wish.id), "and pay more than the station")
	for i in 40:
		check_news(v.news())
	s.close_screens()
	check(not who.talking and s.talk.person == null, "then they go on")
	stand(Vector3(26.0, 0.9, -5), Vector3(8.5, 3, -16.5))
	money = s.money
	var carried := [false]
	var gone := await until(func() -> bool:
		carried[0] = carried[0] or one.people.any(func(p: Visitor) -> bool: return p.carrying)
		return one.stage == "up", 420)
	check(gone, "they go back on board (%s, %d people)" % [one.stage, one.people.size()])
	check(carried[0], "and carried crates")
	check(s.money > money and s.money - money == one.earned, "you earned your share ($%d)" % (s.money - money))
	check(await until(func() -> bool: return v.visits.is_empty(), 40), "they fly away")
	await steps(3)
	check(main.flight.ships().size() == count and v.people().is_empty(), "and nothing is left of them")
	check(not said.any(func(t: String) -> bool: return t.contains("can't find")), "nobody got lost")


func check_news(text: String) -> void:
	if text.is_empty() or text.contains("%") or text.contains("  "):
		check(false, "news: " + text)


## Without a way to the shop they say so, and leave.
func cut_off() -> void:
	print("Without a way")
	var v := s.visitors
	var st := s.station
	for kind: String in ["bridge"]:
		check(s.sell_piece(st.first_piece(kind)), "the way to the shop is gone")
	for one: StationPiece in st.pieces.filter(func(p: StationPiece) -> bool: return p.kind == "walkway"):
		s.sell_piece(one)
	v.invite()
	var one: Dictionary = v.visits[0]
	check(await until(func() -> bool: return one.stage == "here", 70), "they land")
	check(await until(func() -> bool: return said.any(func(t: String) -> bool: return t.contains("can't find a way")), 5), "and say that they can't get to a terminal")
	check(await until(func() -> bool: return v.visits.is_empty(), 200), "and leave again")


func trouble() -> void:
	print("Trouble")
	var v := s.visitors
	var ship := Starters.make(2)
	ship.set_meta("name", "Mine")
	main.flight.take_in(ship, s.station.global_transform * Transform3D(Basis(), s.station.first_piece("pad").at * Visitors.SPOT + Vector3(0, 3.0, 0)))
	await steps(3)
	check(not v.invite(), "nobody lands on your ship")
	main.flight.take_out(ship)
	await steps(3)
	check(v.invite(), "when it is gone they do")
	var one: Dictionary = v.visits[0]
	await until(func() -> bool: return one.stage == "here", 70)
	var seat: Part = one.ship.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0]
	a.sit(one.ship, seat)
	await steps(3)
	check(not a.seated(), "you can't fly off with their ship")
	one.ship.remove_part(one.ship.parts[-1])
	await steps(3)
	check(v.visits.is_empty() and said.any(func(t: String) -> bool: return t.contains("was damaged")), "when it breaks they are gone")
	await steps(30)
	for other: Ship in main.flight.ships():
		if other.has_meta("npc"):
			main.flight.take_out(other)
	await steps(3)
	v.invite()
	await steps(3)
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	s.visitors.on = false
	await steps(5)
	check(v.visits.is_empty(), "a new start begins without visitors")
	stand(Vector3(26.0, 0.9, -5), Vector3(8.5, 3, -16.5))
	v.invite()
	one = v.visits[0]
	await until(func() -> bool: return one.stage == "coming", 30)
	stand(Vector3(60, 2000, 0), Vector3(60, 3000, 0))
	await steps(5)
	check(v.visits.is_empty(), "far away nobody needs them")
