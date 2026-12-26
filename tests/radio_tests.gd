extends SceneTree
## Talking to other ships: warnings, answers, the antenna and the page on the arm screen.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/radio_tests.gd

var failures := 0
var errors := preload("res://tests/survival_tests.gd").Errors.new()
var main: Node
var f: Flight
var e: Encounters
var r: Radio
var mine: Ship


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
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 7)
	var folder := OS.get_cache_dir().path_join("voidwright-radio-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival.json")
	root.add_child(main)
	f = main.flight
	e = f.encounters
	r = f.radio
	await steps(5)
	words()
	await warning()
	await talking()
	await miners()
	await battle()
	await hunters()
	await antenna()
	await page()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	quit(1 if failures else 0)


## In a new place with a ship of your own and one group.
func afresh(kind: String, numbers := {}, with_antenna := false) -> Dictionary:
	if f.active:
		main.toggle_mode()
	main.toggle_mode()
	e.on = false
	await steps(3)
	mine = Starters.make(0)
	check(mine.has_type("antenna"), "your ship comes with an antenna")
	if not with_antenna:
		for part in mine.parts.filter(func(p: Part) -> bool: return p.type == "antenna"):
			mine.remove_part(part)
	mine.refresh()
	f.take_in(mine, Transform3D(Basis(), Vector3(0, 900, 0)))
	f.astronaut.sit(mine, mine.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	await steps(2)
	var done := false
	for i in 20:
		done = done or e.spawn(kind, "red", numbers)
	check(done, "%s turns up" % kind)
	for i in 1800:
		if e.groups.all(func(g: Dictionary) -> bool: return g.coming == 0):
			break
		await physics_frame
	return e.groups[0]


## Puts your ship beside theirs, as fast as they are.
func beside(g: Dictionary, far: float) -> void:
	var p: Pilot = g.crew[0]
	mine.global_position += p.at() + p.ship.global_basis.y.normalized() * far - mine.world_center()
	mine.linear_velocity = p.ship.linear_velocity
	mine.angular_velocity = Vector3.ZERO


## Stays there until something happens, or for so many seconds. Returns how many it took.
func stay(g: Dictionary, far: float, most: float, until: Callable) -> float:
	for i in int(most * 60):
		if g.crew.is_empty() or until.call():
			return i / 60.0
		beside(g, far)
		await physics_frame
	return most


## Whether the last thing somebody else said is one of the lines about this.
func said(g: Dictionary, about: String) -> bool:
	var entries := r.log.filter(func(l: Dictionary) -> bool: return not l.mine and not l.note)
	if entries.is_empty():
		return false
	for from: Dictionary in [RadioMind.LINES[g.kind], RadioMind.UNARMED, RadioMind.ANYONE]:
		if entries[-1].text in from.get(about, []):
			return true
	return false


func words() -> void:
	print("What it is about")
	for row: Array in [["Hello.", "hello"], ["Who are you?", "who"], ["I'm leaving.", "leaving"], ["I mean no harm.", "sorry"], ["Leave, or I shoot.", "threat"], ["DON'T SHOOT!!", "sorry"],
		["ok i'll leave", "leaving"], ["i will kill you", "threat"], ["can i buy ore", "trade"], ["thanks", "thanks"], ["blah", "other"], ["", "other"], ["this", "other"]]:
		check(r.mind.topic(row[0]) == row[1], "\"%s\" is about %s" % row)
	for kind: String in Encounters.KINDS:
		for about: String in ["hail", "warn", "again", "good", "angry", "hit", "loss", "busy", "calm", "dared", "hurry", "safe"] + RadioMind.TOPICS.keys() + ["other"]:
			if about == "warn" and kind == "hunters": # they never do
				continue
			if r.mind.line(kind, true, about).is_empty() or r.mind.line(kind, false, about).is_empty():
				check(false, "%s have something to say about %s" % [kind, about])


func warning() -> void:
	print("Too close")
	var g: Dictionary = await afresh("patrol", {"fighter": 2})
	check(r.contacts.is_empty() and not r.on_air, "without an antenna there is nobody")
	await stay(g, 200, 4, func() -> bool: return g.warned)
	check(g.warned and not g.alert and said(g, "warn"), "they see you and tell you to go: %s" % (r.log[-1].text if r.log else "nothing"))
	check(r.contacts.size() == 1 and r.contacts[0].name == "Red patrol", "now you can talk to them")
	await stay(g, 200, 8, func() -> bool: return g.alert)
	check(not g.alert, "they wait")
	var left: float = g.patience
	mine.linear_velocity += (mine.world_center() - g.crew[0].at()).normalized() * 40.0
	mine.dampers = false
	await steps(120)
	check(g.patience == left, "as long as you move away")
	mine.global_position += Vector3(0, 700, 0)
	await steps(60 * 6)
	check(not g.warned and said(g, "good"), "out of sight they are content: %s" % r.log[-1].text)
	var first := await stay(g, 200, 60, func() -> bool: return g.warned)
	check(said(g, "again"), "the next time they are less patient: %s" % r.log[-1].text)
	var took := await stay(g, 200, 60, func() -> bool: return g.alert)
	check(g.alert and took < 10.0, "and attack after %.1f s (seen after %.1f s)" % [took, first])
	check(said(g, "angry"), r.log[-1].text)


func talking() -> void:
	print("Answers")
	var g: Dictionary = await afresh("escort", {"fighter": 1})
	check(not r.send({}, "Hello"), "there is nobody to talk to")
	await stay(g, 200, 6, func() -> bool: return g.warned)
	var c: Dictionary = r.contacts[0]
	var before := r.log.size()
	check(r.send(c, "  I'm leaving. "), "you can answer")
	check(r.log[-1].mine and r.log[-1].text == "I'm leaving.", "it is in the log")
	await stay(g, 200, 4, func() -> bool: return r.log.size() >= before + 2)
	check(said(g, "leaving") and g.promised and g.patience > Encounters.PATIENCE, "they wait longer: %s" % r.log[-1].text)
	r.send(c, "sorry")
	r.send(c, "sorry!")
	before = r.log.size()
	await stay(g, 200, 4, func() -> bool: return false)
	check(r.log.size() == before + 1 and said(g, "hurry"), "only once, and with one answer: %s" % r.log[-1].text)
	r.send(c, "who are you [b]")
	await stay(g, 200, 4, func() -> bool: return r.log[-1].mine == false)
	check(said(g, "who"), "they say who they are: %s" % r.log[-1].text)
	check(not g.alert, "still peaceful")
	r.send(c, "Leave, or I shoot.")
	await stay(g, 200, 4, func() -> bool: return g.alert)
	check(g.alert, "threats have an end: %s" % r.log[-1].text)
	r.send(c, "sorry")
	await steps(200)
	check(r.log.any(func(l: Dictionary) -> bool: return l.text in RadioMind.ANYONE.busy), "after that it is too late")
	g = await afresh("patrol", {"fighter": 2})
	await stay(g, 200, 4, func() -> bool: return g.warned)
	e.struck(g.crew[0].ship)
	check(g.alert and said(g, "hit"), "shots end the talk: %s" % r.log[-1].text)


func miners() -> void:
	print("Miners without a guard")
	var g: Dictionary = await afresh("diggers", {"miner": 1, "fighter": 0})
	await stay(g, 80, 5, func() -> bool: return g.warned)
	check(said(g, "warn") and r.log[-1].text in RadioMind.UNARMED.warn, "they ask you to go: %s" % r.log[-1].text)
	r.send(r.contacts[0], "This is mine now, or else!")
	await stay(g, 80, 5, func() -> bool: return g.age >= Encounters.STAY)
	check(g.age >= Encounters.STAY and not g.alert and said(g, "threat"), "and give in: %s" % r.log[-1].text)
	var from: Vector3 = g.crew[0].at()
	mine.global_position += Vector3(0, 600, 0)
	await steps(60 * 15)
	check(g.crew[0].at().distance_to(from) > 60.0, "they leave (%.0f m)" % g.crew[0].at().distance_to(from))


func battle() -> void:
	print("A battle")
	var g: Dictionary = await afresh("battle", {"frigate": 0, "fighter": 2})
	await stay(g, 200, 6, func() -> bool: return g.warned)
	check(g.warned and said(g, "warn"), "they tell you to stay out: %s" % r.log[-1].text)
	var left: float = g.patience
	await stay(g, 200, 5, func() -> bool: return g.alert)
	check(not g.alert and (g.foe == null or g.patience == left), "but have no time for you")


func hunters() -> void:
	print("Hunters")
	var g: Dictionary = await afresh("hunters", {"fighter": 1})
	check(g.alert and r.contacts.is_empty(), "nobody announces them")
	await stay(g, 200, 5, func() -> bool: return not r.contacts.is_empty())
	e.struck(g.crew[0].ship)
	await steps(30)
	check(g.alert, "they are after you at once")


func antenna() -> void:
	print("The antenna")
	var g: Dictionary = await afresh("escort", {"fighter": 1}, true)
	await steps(20)
	var far: float = Radio._far(g, mine.world_center())
	check(r.on_air and r.contacts.size() == 1, "in contact at %.0f m" % far)
	check(far > Encounters.SEE_SHIP and not g.warned, "though they can't see you")
	await steps(60 * 8)
	check(said(g, "hail") and not g.alert, "they noticed as well: %s" % r.log[-1].text)
	check(g.seen_at.distance_to(mine.world_center()) > 300.0, "but don't know where you are")
	check(r.log.all(func(l: Dictionary) -> bool: return not RegEx.create_from_string("\\d").search(l.text)), "nothing tells you where they are")
	r.send(r.contacts[0], "Hello.")
	await steps(200)
	check(said(g, "hello"), "you can talk: %s" % r.log[-1].text)
	r.send(r.contacts[0], "I will destroy you")
	await steps(200)
	check(said(g, "threat") and not g.alert, "threats do nothing from here: %s" % r.log[-1].text)
	mine.global_position += (mine.world_center() - g.crew[0].at()).normalized() * (Radio.RANGE + 60.0 - Radio._far(g, mine.world_center()))
	await steps(20)
	check(r.contacts.size() == 1, "a little past the end it holds")
	mine.global_position += (mine.world_center() - g.crew[0].at()).normalized() * 120.0
	await steps(20)
	check(r.contacts.is_empty() and r.log[-1].text == "Contact lost: Red escort", "then it is gone")
	mine.global_position -= (mine.world_center() - g.crew[0].at()).normalized() * 400.0
	await steps(20)
	check(r.contacts.size() == 1 and r.on_air, "and back again")
	f.astronaut.stand()
	await steps(5)
	check(r.station() == mine, "it works from beside the ship")
	for part in mine.parts.filter(func(p: Part) -> bool: return p.type == "antenna"):
		mine.remove_part(part)
	mine.refresh()
	await steps(60 * 27)
	check(not r.on_air and r.contacts.is_empty(), "without the antenna you hear nobody")


func page() -> void:
	print("The page")
	var g: Dictionary = await afresh("patrol", {"fighter": 1})
	var arm: ArmScreen = main.arm
	await stay(g, 200, 4, func() -> bool: return g.warned)
	check(main.hud.radio._left.size() >= 1, "what they say is on the screen")
	var u := InputEventKey.new()
	u.physical_keycode = KEY_J
	u.keycode = KEY_J
	u.pressed = true
	root.push_input(u)
	for i in 80:
		beside(g, 200)
		await process_frame
	check(arm.opened and arm.tab == "radio" and arm.page is RadioPage, "J opens the radio")
	if not arm.page is RadioPage:
		return
	var p: RadioPage = arm.page
	check(is_same(p.chosen, r.contacts[0]) and p._field.has_focus(), "ready to answer")
	for c in "Hug":
		for down: bool in [true, false]:
			var k := InputEventKey.new()
			k.keycode = OS.find_keycode_from_string(c.to_upper())
			k.physical_keycode = k.keycode
			k.unicode = c.unicode_at(0) if down else 0
			k.pressed = down
			root.push_input(k)
		await process_frame
	check(arm.opened and p._field.text == "Hug", "typing works: %s" % p._field.text)
	p._field.text_submitted.emit(p._field.text)
	check(r.log[-1].mine and r.log[-1].text == "Hug" and p._field.text == "", "and Enter sends it")
	await process_frame
	check(p._log.get_parsed_text().contains("Hug"), "it is on the page")
	p._presets[0].pressed.emit()
	check(r.log[-1].text == Radio.PRESETS[0], "so do the ready-made ones")
	mine.global_position += Vector3(0, 3500, 0)
	await steps(60 * 30)
	p.show_values()
	check(r.contacts.is_empty() and p._send.disabled and p._nobody.visible, "with nobody there you can't send")
	arm.put_away()
