extends SceneTree
## The button at the hangar's desk that sends a whole ship to the refinery and the crafting table.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/parts_tests.gd

class Errors extends Logger:
	var count := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_SCRIPT:
			count += 1

var errors := Errors.new()
var failures := 0


func check(ok: bool, what: String) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func kilos(ore: Dictionary) -> int:
	return ore.values().reduce(func(sum: int, n: int) -> int: return sum + n, 0)


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := OS.get_cache_dir().path_join("voidwright-parts-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var main: Node = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	main.flight.encounters.on = false
	for i in 5:
		await physics_frame
	main.start_survival()
	for i in 60:
		await physics_frame
	var s: Survival = main.survival
	var works := s.station.works
	works.tray.deep = 100 # room for all the ore
	s.hangar.open()
	var h := s.hangar
	for name: String in ["Mole", "Kestrel"]:
		print(name)
		works.tray.slots.fill({})
		works.tray.deep = 100
		h.show_design(name)
		var raw := kilos(h._offers.craft.ore)
		check(h._parts.visible and h._parts.disabled and h._parts_note.text.begins_with("Missing"), "without ore it says what is missing")
		var plan := s.parts_plan(h._bill)
		for id: String in plan.ore:
			works.tray.add(id, plan.ore[id])
		h.refresh()
		check(not h._parts.disabled, "with just enough ore it can begin (%s)" % h._parts_note.text)
		check(absf(kilos(plan.ore) / float(raw) - 0.667) < 0.02, "that is a third less than from raw ore (%d, %d kg)" % [kilos(plan.ore), raw])
		h._parts.pressed.emit()
		check(works.tray.empty() and works.busy(), "all of it is set aside and at work")
		works.tray.deep = 1 # what comes out has to fit as in the game
		check(h._parts.disabled and not s.make_parts(h._bill), "a second press orders nothing twice (%s)" % h._parts_note.text)
		check(works.short("crafter"), "the crafting table waits for components")
		var seconds := 0
		while works.busy() and seconds < 6000:
			seconds += 1
			for kind: String in Works.KINDS:
				works.step_kind(kind, 1.0)
			if seconds == 300: # in the middle: saved and loaded again
				var data: Dictionary = JSON.parse_string(JSON.stringify(works.to_data()))
				var other := Station.new()
				root.add_child(other)
				other.works.from_data(data)
				check(str(other.works.to_data().orders) == str(works.to_data().orders), "a saved game keeps the orders")
				other.queue_free()
		print("    done after %d s, foretold %d s" % [seconds, plan.time])
		h.refresh()
		check(h._offers.craft.can and h._offers.craft.ore.is_empty(), "then it is built of parts, with no raw ore (%s)" % h._parts_note.text)
		check(h.way == "craft" and s.money == Market.START_MONEY, "and without money")
	print("Taking orders back")
	works.tray.slots.fill({})
	works.tray.deep = 1000
	works.tray.add("comp_steel", 5)
	for id: String in Market.ORE:
		works.tray.add(id, 9000)
	h.show_design("Mole")
	var before := s.have("comp_steel")
	var ore := s.have("ore_iron")
	h._parts.pressed.emit()
	for kind: String in ["crafter", "refinery"]:
		while not works.orders[kind].is_empty():
			var left: int = works.orders[kind].size()
			s.unmake(kind, 0)
			if works.orders[kind].size() == left:
				break
	check(s.have("comp_steel") == before and s.have("ore_iron") == ore, "gives back just what they took")
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for f in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(f))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)
