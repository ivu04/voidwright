extends SceneTree
## The storage rooms of the outer stations, walked through and looted.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/storage_tests.gd

var failures := 0
var errors := Errors.new()
var main: Node
var a: Astronaut
var s: Survival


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


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
		await process_frame


func stand(room: StorageRoom, at: Vector3, look: Vector3) -> void:
	a.enter_world(room.to_global(at), room.to_global(Vector3(look.x, at.y, look.z)), room.global_basis.y)
	await steps(20)
	# The feet have settled: look at it from there.
	var way := room.global_basis.inverse() * (room.to_global(look) - a.eye())
	a._pitch = asin(way.normalized().y)
	await steps(3)


## Walks ahead and returns how far it got.
func walk(room: StorageRoom, from: Vector3, to: Vector3) -> float:
	a.enter_world(room.to_global(from), room.to_global(Vector3(to.x, from.y, to.z)), room.global_basis.y)
	await steps(20)
	Input.action_press("forward")
	await steps(int(from.distance_to(to) / Astronaut.WALK_SPEED * 60.0) + 40)
	Input.action_release("forward")
	return (room.to_local(a.global_position) - from).dot((to - from).normalized())


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-storage-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false # nobody interferes
	await steps(5)
	tables()
	main.start_survival()
	s = main.survival
	a = main.flight.astronaut
	await steps(30)
	check(s.rooms.size() == 3, "every other station has a storage room (%d)" % s.rooms.size())
	for room in s.rooms:
		await visit(room)
	var before := JSON.stringify(s.rooms.map(func(r: StorageRoom) -> Dictionary: return r.to_data()))
	main.toggle_mode()
	await steps(5)
	main.start_survival()
	await steps(30)
	check(JSON.stringify(s.rooms.map(func(r: StorageRoom) -> Dictionary: return r.to_data())) == before, "what was taken stays gone, and open vaults stay open")
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


func tables() -> void:
	print("Tables")
	var cards := {}
	for id: String in StorageRoom.KINDS:
		var kind: Dictionary = StorageRoom.KINDS[id]
		check(kind.boxes.size() == StorageRoom.BOXES.size(), "%s fills every box" % id)
		for i in kind.boxes.size():
			for entry: Array in kind.boxes[i][1]:
				check(Items.DEFS.has(entry[0]), "%s is a thing" % entry[0])
				if entry[0].begins_with("card_"):
					check(i < StorageRoom.IN_VAULT, "%s is not locked in" % entry[0])
					check(entry[0] != kind.card, "%s is at another station" % entry[0])
					cards[entry[0]] = true
	check(StorageRoom.KINDS.values().all(func(k: Dictionary) -> bool: return cards.has(k.card)), "there is a card for every vault")
	check(Market.worth("data_core") > 0 and Market.worth("card_assay") == 0, "finds can be sold, cards can't")


func visit(room: StorageRoom) -> void:
	print("Room ", room.id)
	var bag: Inventory = main.flight.bag
	var far := await walk(room, Vector3(7.8, 1.0, 3.0), Vector3(7.8, 1.0, -4.0))
	check(far > 6.5 and a.ship == room and a.grounded, "you walk in from the landing pad (%.1f m)" % far)
	far = await walk(room, Vector3(8.0, 1.0, -3.9), Vector3(13.0, 1.0, -3.9))
	check(far < 3.0, "the vault is shut (%.1f m)" % far)
	for i in StorageRoom.IN_VAULT:
		var box := room.boxes[i]
		var out := Basis(Vector3.UP, deg_to_rad(StorageRoom.BOXES[i][2])).z
		var middle := box.xform.origin
		await stand(room, Vector3(middle.x, 1.0, middle.z) + out * 1.3, middle)
		check(a.target.get("part") == box, "box %d is within reach" % i)
		await key(KEY_F)
		check(main.inventory.visible and main.inventory.chest == box, "F opens it")
		check(not box.store.empty(), "and there is something in it")
		main.inventory._take_all.pressed.emit()
		check(box.store.empty() or main.flight.bag.slots.all(func(o: Dictionary) -> bool: return not o.is_empty()), "all of it fits in the suit, until that is full")
		main.inventory.close()
		await steps(2)
	await stand(room, Vector3(9.3, 1.0, -2.4), StorageRoom.READER)
	var card: String = room.kind.card
	while bag.count(card) > 0:
		s._take_from_suit(card, 1)
	check(s.prompt().begins_with("Locked. It takes the"), "the door says what it takes (%s)" % s.prompt())
	await key(KEY_F)
	check(not room.unlocked, "without the card it stays shut")
	for i in range(Inventory.QUICK, Inventory.SUIT): # what was taken so far is put away
		bag.take(i)
	bag.add(card, 1)
	check(s.prompt().begins_with("F  open the vault"), "with it there is a way in (%s)" % s.prompt())
	await key(KEY_F)
	check(room.unlocked and bag.count(card) == 0, "the card opens it and is gone")
	await steps(150)
	far = await walk(room, Vector3(8.0, 1.0, -3.9), Vector3(13.0, 1.0, -3.9))
	check(far > 4.5, "you walk into the vault (%.1f m)" % far)
	var last := room.boxes[-1]
	await stand(room, Vector3(13.3, 1.0, last.xform.origin.z), last.xform.origin)
	check(a.target.get("part") == last, "the vault boxes are within reach")
	await key(KEY_F)
	main.inventory._take_all.pressed.emit()
	main.inventory.close()
	check(last.store.empty(), "and can be emptied")
	match room.id:
		"npc_1": check(a.boost > 1.0, "the jet booster works")
		"npc_3": check(a.tools.boosted, "the laser cell works")
		"npc_2": check(bag.count("mod_magnet") == 1, "the ore magnet is yours")
