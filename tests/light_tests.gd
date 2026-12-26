extends SceneTree
## Lights on ships, and rooms that are dark without them.
## Run with: godot --headless --fixed-fps 60 --path . -s tests/light_tests.gd

var failures := 0
var errors := Errors.new()
var world := Node3D.new()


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
	root.add_child(world)
	_run.call_deferred()


func _run() -> void:
	parts()
	await buttons()
	saving()
	await rooms()
	fitting()
	check(errors.count == 0, "no script errors (%d)" % errors.count)
	print("%d failures" % failures)
	quit(1 if failures else 0)


func clear() -> void:
	for c in world.get_children():
		c.free()


func parts() -> void:
	print("Parts")
	for type: String in ShipLight.TYPES.keys() + ["antenna"]:
		check(Parts.model(type).get_surface_count() > 0 and Parts.MOUNT_ON[type] == "point", "%s has a model and goes on a small hard point" % type)
		check(Items.DEFS.has("part_" + type) and Market.DEVICES.has(type), "%s can be bought and carried" % type)
	check(ShipLight.clean("light_bar", {"on": 1, "color": 99, "bright": -4, "mode": "x"}) == {"on": true, "color": 6, "bright": ShipLight.FAINTEST, "mode": "steady"}, "bad settings are put right")
	check(Parts.legal_size("light_bar", Vector3(99, 9, 9)).x == 6.0 and Parts.legal_size("light_bar", Vector3(2.0, 0, 0)).x == 2.0, "a light bar can be made up to 6 m long")
	var bar := Part.create("light_bar", Transform3D(), Vector3(5.2, 0, 0))
	check(bar.bounds.size.x > 5.0 and ShipLight.spots(bar).size() == 4, "a long bar shines along its whole length")
	check(ShipLight.beat("steady", 0.7) == 1.0 and ShipLight.beat("blink", 0.7) == 0.0 and ShipLight.beat("flash", 0.05) == 1.0, "they blink")
	LightModels.body("antenna", Vector3(0.2, 0.2, 1.1)) # as for its picture
	check(Parts.model("antenna").get_aabb().size.z > 5.9, "its picture does not make it short")
	check(Parts.DEFS.antenna.size.z >= 6.0, "the antenna is long")


## A room of plates on beams, 3 m wide inside, with a core in it. `front` is false to leave one side open.
func room(front := true) -> Ship:
	var s := Ship.new()
	for x: float in [-1.6, 1.6]:
		for y: float in [-1.6, 1.6]:
			s.add_part(Part.create("beam", Transform3D(Basis(), Vector3(x, y, 0)), Vector3(0.2, 0.2, 3.4)))
		for z: float in [-1.6, 1.6]:
			s.add_part(Part.create("beam", Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(x, 0, z)), Vector3(0.2, 0.2, 3.0)))
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		if way != Vector3.FORWARD or front:
			var turn := Basis() if way.y != 0.0 else Basis(Vector3.RIGHT, PI / 2.0) if way.z != 0.0 else Basis(Vector3.BACK, PI / 2.0)
			s.add_part(Part.create("plate", Transform3D(turn, way * 1.75), Vector3(3.4, 0.1, 3.4)))
	s.add_part(Part.create("core", Transform3D(Basis(), Vector3(0, -1.2, 0))), false)
	return s


## Puts a light on the beam at the top right of the room, looking down.
func hang(s: Ship, type := "light_round") -> Array[Part]:
	var point := Part.create("point", Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(1.6, 1.485, 0)))
	s.add_part(point)
	var light := Part.create(type, Parts.mounted(type, point.xform))
	s.add_part(light)
	return [point, light]


func buttons() -> void:
	print("Buttons")
	var s := room()
	var made := hang(s)
	var light := made[1]
	s.refresh()
	world.add_child(s)
	await steps(3)
	check(s.lights.is_lit(light) and light.live.lamps[0].visible, "a light has power and shines by itself")
	s.lights.toggle(light)
	await steps(2)
	check(not light.live.lamps[0].visible, "it can be switched off")
	s.lights.toggle(light)
	var switches: Array[Part] = []
	for y: float in [-0.5, 0.5]:
		var point := Part.create("point", Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(1.485, y, 1.6)))
		s.add_part(point)
		var button := Part.create("button", Parts.mounted("button", point.xform))
		s.add_part(button)
		s.add_line(Lines.make("cable", point, 0, made[0], 0, [Vector3(1.3, y, 0.8)] as Array[Vector3]))
		switches.append(button)
	s.refresh()
	await steps(2)
	check(s.lights.buttons_of(light).size() == 2, "a cable from a button makes it work the light")
	check(not s.lights.is_lit(light), "and then the button decides")
	s.hinges.press(switches[0], true)
	s.hinges.press(switches[0], false)
	await steps(2)
	check(s.lights.is_lit(light) and switches[1].setup.on, "a press lights it, and the other switch goes along")
	s.hinges.press(switches[1], true)
	s.hinges.press(switches[1], false)
	await steps(2)
	check(not s.lights.is_lit(light), "the other switch puts it out")
	s.lights.toggle(light)
	s.remove_part(s.parts.filter(func(p: Part) -> bool: return p.type == "core")[0])
	s.refresh()
	await steps(2)
	check(not s.lights.is_lit(light), "without power there is no light")
	clear()


func saving() -> void:
	print("Saving")
	var s := room()
	var light := hang(s, "light_bar")[1]
	light.setup.merge({"color": ShipLight.GREEN, "bright": 0.35, "mode": "blink", "on": false}, true)
	s.refresh()
	var copy := Ship.new()
	copy.load_blueprint(JSON.parse_string(JSON.stringify(s.to_blueprint())))
	var same: Array = copy.parts.filter(func(p: Part) -> bool: return p.type == "light_bar")
	check(same.size() == 1 and same[0].setup == light.setup and copy.groups().size() == s.groups().size(), "a light keeps its settings in a saved ship")
	s.free()
	copy.free()


func level(s: Ship, at: Vector3) -> Array:
	var job := RoomLight.new(s).find_now()
	var c := Vector3i(((at - job.from) / job.cell).floor())
	var i: int = c.x + c.y * job.count.x + c.z * job.count.x * job.count.y
	return [job.level[i], job.glow[i].length()]


func rooms() -> void:
	print("Rooms")
	var open := room(false)
	var closed := room()
	for s: Ship in [open, closed]:
		s.refresh()
	check(level(closed, Vector3.ZERO)[0] == 0.0, "no light gets into a closed room")
	var half: float = level(open, Vector3(0, 0, -1.2))[0]
	check(half > 0.3 and level(open, Vector3(0, 0, 1.2))[0] < half, "through an opening it does, and it fades (%.2f)" % half)
	hang(closed)
	closed.refresh()
	var lit := level(closed, Vector3.ZERO)
	check(lit[0] == 0.0 and lit[1] > 0.02, "a lamp lights the closed room (%.2f)" % lit[1])
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.make_current()
	closed.rooms = RoomLight.new(closed)
	world.add_child(closed)
	for i in 240:
		await physics_frame
		if not closed.rooms.grid.is_empty():
			break
	check(closed.rooms.room_of(Vector3.ZERO) > 0 and closed.rooms.room_of(Vector3(0, 0, 9)) == 0, "the game knows what is indoors")
	check(closed.parts[0].node.layers == RoomLight.INDOORS and not closed.rooms._probes.is_empty(), "and shows it")
	closed.rooms = null
	open.free()
	clear()


func fitting() -> void:
	print("Ships")
	for i in Starters.NAMES.size():
		look_over(Starters.NAMES[i], Starters.make(i))
	for side: String in Factions.SIDES:
		for kind: String in Factions.KINDS:
			look_over("%s %s" % [side, kind], Factions.make(side, kind))


func look_over(name: String, s: Ship) -> void:
	var lamps := s.parts.filter(func(p: Part) -> bool: return ShipLight.is_light(p.type))
	var red := lamps.filter(func(p: Part) -> bool: return p.type == "light_round" and p.setup.color == ShipLight.RED)
	var green := lamps.filter(func(p: Part) -> bool: return p.type == "light_round" and p.setup.color == ShipLight.GREEN)
	check(red.size() == 1 and green.size() == 1 and red[0].xform.origin.x < -0.5 and green[0].xform.origin.x > 0.5, "%s: red on the left, green on the right" % name)
	check(lamps.any(func(p: Part) -> bool: return p.type == "beacon"), "it has a beacon")
	check(lamps.all(func(p: Part) -> bool: return Overlap.first(p, p.xform, s) == null), "no light is inside something else (%d lights)" % lamps.size())
	check(s.groups().size() == 1, "none is loose")
	var job := RoomLight.new(s).find_now()
	# Rooms that a person fits into, not what is between two walls: places with 1.5 m of the same room all around.
	# The red frigate has a hollow bow that is open in front, which needs no lamp. A fighter has just its cockpit.
	var outside := {} # rooms that much light from space falls into
	for i in job.rooms.size():
		if job.level[i] > 0.5:
			outside[job.rooms[i]] = true
	var open := {} # room -> [such places, those without light]
	for z in range(1, job.count.z - 1):
		for y in range(1, job.count.y - 1):
			for x in range(1, job.count.x - 1):
				var i: int = x + job.count.x * (y + job.count.y * z)
				var r: int = job.rooms[i]
				if r == 0:
					continue
				var free := true
				for k in 27:
					free = free and job.rooms[i + k % 3 - 1 + job.count.x * (k / 3 % 3 - 1 + job.count.y * (k / 9 - 1))] == r
				if free:
					var room: Array = open.get_or_add(r, [0, 0])
					room[0] += 1
					room[1] += 1 if job.glow[i].length() < 0.002 and job.level[i] < 0.5 else 0
	check((open.size() > 0 or "fighter" in name) and open.keys().all(func(r: int) -> bool: return outside.has(r) or open[r][1] <= open[r][0] * 0.05), "light in all of its rooms (%s)" % str(open.values()))
	s.free()
