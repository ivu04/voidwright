class_name Flight
extends Node3D
## The test range: board the ship, fly it, shoot and ram things, fight a drone.

signal message(text: String)
signal opened_chest(part: Part, stores: Array[Inventory])
signal gained(id: String, count: int)
signal asked_arm # the screen on the arm
signal asked_storage # all that the ship carries
signal asked_radio # to read and write messages
signal asked_bar(index: int) # one of the bars with parts
signal asked_paint # the menu of the paint gun

const BOLT_SPEED := 260.0
const BOLT_LIFE := 2.5
const SHOT_DAMAGE := 110.0
const SHOT_SPREAD := 0.4
const BULLET_SPEED := 380.0
const NUDGE := 0.4 # m/s a shot pushes the person in the suit back
const NUDGE_REST := 15 # physics steps until the next shot does it again
const BULLET_DAMAGE := 110.0
const BULLET_DEVICE_DAMAGE := 22.0
const BULLET_SPREAD := 0.12
const BULLET_DEPTH := 0.07 # how far the hole goes in below the surface
const SLUG_SPEED := 1100.0
const SLUG_DAMAGE := 260.0
const SLUG_DEVICE_DAMAGE := 260.0
const SLUG_SPREAD := 0.32
const SLUG_DEPTH := 4.0 # metres it goes on inside what it hits
const ROUND_SPEED := 420.0 # of a PDC: many small ones
const ROUND_DAMAGE := 90.0
const ROUND_DEVICE_DAMAGE := 30.0
const ROUND_SPREAD := 0.17
const ROUND_LIFE := 1.0
const MAX_WRECKS := 40
const SCRAP := 3 # parts; a piece this small goes by itself after a while, if nobody is near it
const SCRAP_LIFE := 45.0 # seconds
const SCRAP_NEAR := 25.0 # metres
const SHIFT_DISTANCE := 1500.0 # how far to go before the world is moved back to the origin

var player: Ship # the ship you built
var astronaut := Astronaut.new()
var active := false
var show_stress := false
var stick := Vector2.ZERO # virtual stick moved by the mouse
var look := Basis() # or this, if the ship follows the mouse: how its pilot looks, and wants it to lie
var _looks_from: Part # the seat that is for, or null
var _spry := Vector3.ZERO # how fast that ship can start to turn around each axis of the seat, rad/s²
var _spry_at := -1000 # the step in which that was looked up
var _rolling := false
var enemies: Array[Ship] = [] # drones called with H
var frigate: Ship # holds its position and lets itself be shot at

var sound := Sound.new()
var bag := Inventory.new(Inventory.SUIT)
var slot := 0 # which of the number keys is in hand; the one after the last is the bare hand
var field := FieldBuilder.new(self) # holograms, and what is placed next
var loot := Loot.new()
var beams := Beams.new()
var grinder := Grinder.new(self)
var markers := Markers.new(self)
var encounters := Encounters.new(self) # other people's ships that turn up
var radio := Radio.new(self) # what they say, and what you say to them
var gunnery := Gunnery.new(self) # aims the PDCs
var docks := Docks.new(self) # ships that hold on to each other
var feet := Feet.new(self) # landing feet that hold on to what is under them
var carriers := Carriers.new(self) # drones that ride on ships
var listing := false # the list of parts lies over everything
var busy := false # a screen is open, so the keys and the mouse are for that
const AHEAD := 6 # steps
var _listed: Array[Ship] = [] # see _list_ships()
var _middles := PackedVector3Array()
var _reaches := PackedFloat32Array()
var deposits: Deposits # the ore in the caves of Ceres, or null in the test range
var belt: Belt # around Ceres, or null in the test range
var survival: Survival # what runs the station, or null in the test range
var _chests: Array[Array] = [] # [entry in the blueprint, part] for each storage part of the player's ship
var _set_up: Array[Array] = [] # the same for hinges and buttons
var _finger: Array = [] # [ship, button] while a button is held down
var at_hand: Part # the button or screen you look at from the seat, see _reach()

var _effects := Effects.new()
var _space := Node3D.new()
var _wrecks: Array[Ship] = []
var _pilots := {} # drone -> Pilot
var _nudged := -1000 # the physics step in which a shot last pushed the person in the suit
var _shots: Array[Dictionary] = []
var _shot_mesh: Mesh
var _bullet_mesh: Mesh
var _slug_mesh: Mesh
var _round_mesh: Mesh
var _told_safe := 0.0 # when the player may hear again that nothing breaks in a hangar
var _tool_held := false # the left button went down while the mouse was already ours


func _ready() -> void:
	visible = false
	add_child(_space)
	add_child(_effects)
	Wreck.warm()
	Crew.warm()
	add_child(loot)
	add_child(beams)
	add_child(grinder)
	add_child(field)
	field.message.connect(message.emit)
	field.built.connect(func(_part: Part) -> void: sound.play_close("place", -5.0))
	loot.collected.connect(func(id: String, count: int) -> void:
		gained.emit(id, count)
		sound.play_close("place", -14.0))
	bag.changed.connect(_hold)
	add_child(markers)
	add_child(sound)
	sound.process_mode = Node.PROCESS_MODE_ALWAYS
	docks.message.connect(message.emit)
	feet.message.connect(message.emit)
	carriers.message.connect(message.emit)
	add_child(astronaut)
	astronaut.message.connect(message.emit)
	_shot_mesh = _streak(Vector3(0.08, 0.08, 3.0), 4.0)
	_bullet_mesh = _streak(Vector3(0.012, 0.012, 1.1), 2.5)
	_round_mesh = _streak(Vector3(0.04, 0.04, 2.4), 4.0, Color(1.0, 0.8, 0.3))
	_slug_mesh = _streak(Vector3(0.06, 0.06, 14.0), 6.0, Color(0.35, 0.75, 1.0))


static func _streak(size: Vector3, glow: float, color := Color(1.0, 0.55, 0.15)) -> Mesh:
	var streak := BoxMesh.new()
	streak.size = size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color.lerp(Color(1.0, 1.0, 0.7), 0.4)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = glow
	streak.material = mat
	return streak


func launch(blueprint: Array) -> void:
	active = true
	_tool_held = false
	visible = true
	stick = Vector2.ZERO
	player = Ship.new()
	player.load_blueprint(blueprint)
	var chests := player.parts.filter(func(p: Part) -> bool: return p.store != null)
	_chests.clear()
	for entry: Variant in blueprint:
		if entry is Dictionary and entry.get("t") is String and Parts.DEFS.get(entry.t, {}).has("slots") and _chests.size() < chests.size():
			_chests.append([entry, chests[_chests.size()]])
	var settable := player.parts.filter(func(p: Part) -> bool: return not p.setup.is_empty())
	_set_up.clear()
	for entry: Variant in blueprint:
		if entry is Dictionary and entry.get("t") is String and not Parts.settings(entry.t).is_empty() and _set_up.size() < settable.size():
			_set_up.append([entry, settable[_set_up.size()]])
	# Everybody gets all the tools for now.
	for id: String in Items.TOOLS:
		if bag.count(id) == 0:
			bag.add(id, 1)
	choose(slot)
	_enter(player, Vector3.ZERO)
	# Sections that were never welded on drift off straight away.
	player._after_loss()
	player.plan = RepairPlan.of(player)
	carriers.outfit(player)
	frigate = Shipyard.frigate()
	_enter(frigate, Vector3(14, -5, -95), Vector3(0.12, 1.1, 0.1))
	for i in 7:
		var angle := i * 0.9 + 0.5
		var at := Vector3(sin(angle) * (70.0 + i * 16.0), sin(i * 2.3) * 28.0, -cos(angle) * (70.0 + i * 16.0) - 40.0)
		_enter(Shipyard.asteroid(3.5 + (i % 3) * 1.2, i + 11), at, Vector3(i, i * 2, 0))
	_enter(Shipyard.asteroid(4.2, 4), Vector3(-30, 4, -18), Vector3(1, 2, 0)) # one close by, to mine
	# Start outside, a few metres from the nearest seat, looking at it.
	var start := player.center_of_mass + Vector3(0, -player.radius() - 3.0, 0)
	var goal := player.center_of_mass
	for p in player.parts:
		if p.type == "seat":
			goal = p.xform * Vector3(0, 0, -0.75) # head height above the deck it is on
			start = goal + Vector3(0, -7.0, 0) + _way_in(goal)
			goal = start + Vector3(0, 7.0, 0)
			break
	astronaut.enter_world(start, goal)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Starts at the station instead of in the test range. Everything in it is put there by `by`.
## `clock` is how many seconds the belt went round already.
func enter_survival(by: Survival, world: SurvivalWorld, clock := 0.0) -> void:
	survival = by
	active = true
	_tool_held = false
	visible = true
	stick = Vector2.ZERO
	for id: String in Items.TOOLS:
		if bag.count(id) == 0:
			bag.add(id, 1)
	choose(slot)
	for body: Ship in world.bodies():
		world.remove_child(body)
		take_in(body, body.transform)
	belt = Belt.new(self, clock)
	belt.transform = by.rock.transform
	_space.add_child(belt)
	deposits = Deposits.new(self, by.rock)
	by.rock.add_child(deposits)
	for i in world.larger.size():
		belt.carry(world.larger[i], i)
	for i in world.outposts.size():
		belt.carry(world.outposts[i], i)
	belt.step(0.0)
	world.free()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Takes a ship out of the world, without a trace.
func take_out(ship: Ship) -> void:
	enemies.erase(ship)
	_pilots.erase(ship)
	_wrecks.erase(ship)
	encounters.forget(ship)
	docks.forget(ship)
	feet.forget(ship)
	if ship == player:
		player = null
	if ship == frigate:
		frigate = null
	if astronaut.ship == ship and not astronaut.seated():
		astronaut.step_off()
	ship.queue_free()


## Puts a ship into the world as it is. One that stands still keeps level with the belt around it.
func take_in(ship: Ship, at: Transform3D) -> void:
	ship.transform = at
	if not ship is Fixed and ship.linear_velocity == Vector3.ZERO:
		ship.linear_velocity = Orbits.flow(at * ship.center_of_mass)
	_track(ship)
	ship.show_stress = show_stress
	_space.add_child(ship)


func add_to_space(node: Node3D) -> void:
	_space.add_child(node)


## Holds everything still while something else is on screen, and goes on again.
func pause(on: bool) -> void:
	active = not on
	visible = not on
	_tool_held = false
	stick = Vector2.ZERO
	process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	let_go()
	if on:
		sound.rest()
		beams.clear()
		grinder.clear()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


## How far along the ship to float so that the way up to the seat is open for the whole
## body, which lies along the ship. Zero if nothing is.
func _way_in(goal: Vector3) -> Vector3:
	for i in 17:
		var shift := Vector3(0, 0, i * 0.2)
		var free := true
		for k in 12:
			if not free:
				break
			var from := goal + shift + Vector3(0, -7.0, (k - 5.5) * 0.16)
			var hit := player.pick(player.global_transform * from, player.global_basis.y)
			free = free and (hit.is_empty() or hit.t > 6.1)
		if free:
			return shift
	return Vector3.ZERO


func finish() -> void:
	active = false
	busy = false
	for chest in _chests: # what is stored stays with the ship
		chest[0]["c"] = chest[1].store.to_data()
	_chests.clear()
	for pair in _set_up: # and what was set on the arm screen
		pair[0]["u"] = pair[1].setup.duplicate()
	_set_up.clear()
	_finger = []
	field.clear()
	loot.clear()
	beams.clear()
	grinder.clear()
	visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for child in _space.get_children():
		child.queue_free()
	_shots.clear()
	_effects.clear()
	sound.rest()
	_wrecks.clear()
	enemies.clear()
	_pilots.clear()
	docks.clear()
	feet.clear()
	carriers.clear()
	encounters.clear()
	radio.clear()
	gunnery.clear()
	markers.clear()
	frigate = null
	astronaut.enter_world(Vector3.ZERO, Vector3.UP)
	player = null


func _enter(ship: Ship, at: Vector3, tilt := Vector3.ZERO) -> void:
	ship.position = at
	ship.rotation = tilt
	_track(ship)
	ship.show_stress = show_stress
	_space.add_child(ship)


func _track(ship: Ship) -> void:
	if not ship is Fixed and not ship.has_type("rock"):
		ship.rooms = RoomLight.new(ship)
		if ship.parts.size() >= FarShip.LEAST:
			ship.far = FarShip.new(ship)
		if ship.parts.size() >= PartBlocks.LEAST:
			ship.blocks = PartBlocks.new(ship)
		if ship.parts.size() >= ShipShadow.LEAST:
			ship.shadow = ShipShadow.new(ship)
	ship.split_off.connect(_on_split)
	ship.part_lost.connect(_on_part_lost)
	ship.fired.connect(_on_fired)
	ship.beamed.connect(func(from: Vector3, dir: Vector3, by: Ship, gun: Part) -> void:
		if gun.type == "grinder":
			grinder.fire(by, gun, get_physics_process_delta_time())
		else:
			beams.fire(self, from, dir, by, gun))
	ship.line_cut.connect(_on_line_cut)
	ship.mined.connect(_on_mined)
	ship.spilled.connect(_on_spilled)
	ship.cracked.connect(_on_cracked)
	ship.bumped.connect(_on_bumped)
	ship.debris.connect(_effects.debris)
	ship.wrecked.connect(_effects.wreck)
	ship.chipped.connect(_on_chipped)
	ship.snapped.connect(_on_snapped)
	ship.hinges.pressed.connect(func(button: Part) -> void: sound.play("tick", ship.to_global(button.xform.origin), ship, 0.0, 0.8))
	ship.hinges.ordered.connect(_on_ordered.bind(ship))
	ship.hinges.stopped.connect(func(hinge: Hinge) -> void: sound.play("joint", ship.to_global(hinge.pin()), ship, -10.0, 1.2 if hinge.a.type == "barrel" else 0.8))


func _on_snapped(at: Vector3, _ship: Ship) -> void:
	_effects.burst(at, 0.5, Color(1.0, 0.9, 0.6))
	sound.play("snap", at, _ship, 1.0)
	if _ship == flown() or _ship == player:
		message.emit("Structure failure")


func _on_line_cut(at: Vector3, kind: String, ship: Ship) -> void:
	_effects.burst(at, 0.35, Color(0.6, 0.85, 1.0) if kind == "cable" else Color(1.0, 0.7, 0.4))
	if ship == flown() or ship == player:
		message.emit("A %s was cut" % kind)


## The ship under the astronaut's control right now, or null.
func flown() -> Ship:
	return astronaut.flying()


func _on_split(piece: Ship) -> void:
	piece.show_stress = show_stress
	astronaut.on_split(piece)
	_track(piece)
	if not piece.has_meta("built"): # what the player cut off is not cleared away
		piece.set_meta("adrift", Engine.get_physics_frames())
		_wrecks.append(piece)
	# Damage can be reported while physics is busy, so add the body afterwards.
	_space.add_child.call_deferred(piece)
	if _wrecks.size() > MAX_WRECKS:
		_clear_wrecks()


## Takes wreckage out of the game: what is far away, small scrap that has been adrift for a
## while, and if there is still too much, the smallest pieces first. A piece that you hold, stand
## on or have moved by hand stays, and so does one with something in its storage.
func _clear_wrecks() -> void:
	var me := astronaut.global_position
	var now := Engine.get_physics_frames()
	var kept: Array[Ship] = []
	var loose: Array[Ship] = []
	for w: Variant in _wrecks:
		if not is_instance_valid(w) or w.is_queued_for_deletion() or w.has_meta("built"):
			continue
		if not w.is_inside_tree(): # it has only just come off
			kept.append(w)
			continue
		var gap: float = w.global_position.distance_to(me) - w.radius()
		if gap > Encounters.GONE and w != astronaut.ship:
			w.queue_free()
			continue
		kept.append(w)
		if w == astronaut.ship or w == astronaut.seat_ship or w.has_meta("handled") or w.cargo()[0] > 0.0:
			continue
		if w.parts.size() <= SCRAP and gap > SCRAP_NEAR and now - w.get_meta("adrift", now) > SCRAP_LIFE * Engine.physics_ticks_per_second:
			kept.erase(w)
			w.queue_free()
			continue
		loose.append(w)
	if kept.size() > MAX_WRECKS:
		var size := func(w: Ship) -> int: return mini(w.parts.size(), SCRAP + 1) # larger ones go by age
		loose.sort_custom(func(a: Ship, b: Ship) -> bool:
			return size.call(a) < size.call(b) or size.call(a) == size.call(b) and a.get_meta("adrift", 0) < b.get_meta("adrift", 0))
		for w: Ship in loose.slice(0, kept.size() - MAX_WRECKS):
			kept.erase(w)
			w.queue_free()
	_wrecks = kept


func _on_part_lost(at: Vector3, type: String, ship: Ship) -> void:
	var big := Parts.stat(type, "blast") > 0.0
	_effects.burst(at, 3.5 if big else 1.0, Color(0.5, 1.0, 0.6) if big else Color(1.0, 0.55, 0.2))
	sound.play("blast_big" if big else "blast", at, ship, 3.0 if big else -2.0)
	if big:
		var gap := at.distance_to(astronaut.global_position)
		if gap < 12.0:
			astronaut.push(at, 9.0 * (1.0 - gap / 12.0))
	astronaut.on_part_lost.call_deferred(ship)
	if type == "core":
		_core_gone(ship)


func _core_gone(ship: Ship) -> void:
	if enemies.has(ship):
		enemies.erase(ship)
		encounters.leave_behind(ship)
		message.emit("Drone destroyed")
	elif ship.has_meta("npc"):
		pass # nobody tells you
	elif survival:
		if ship.has_meta("name"):
			message.emit("Core destroyed: %s no longer answers" % ship.get_meta("name"))
	elif ship == player:
		message.emit("Core destroyed: the ship no longer answers. Tab returns to the shipyard")
	elif ship == frigate:
		frigate = null
		message.emit("Frigate disabled: its core is gone")


func _on_mined(at: Vector3, id: String, kg: float, ship: Ship) -> void:
	loot.spill(id, kg, at, Astronaut._velocity_at(ship, at), (at - ship.world_center()).normalized() * 1.2)


func _on_spilled(at: Vector3, stacks: Array, ship: Ship) -> void:
	for s: Dictionary in stacks:
		loot.drop(s.id, s.count, at, Astronaut._velocity_at(ship, at) + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 1.5)


## A piece was ground down. What it was made of and what lay in it goes into `stores`, and what
## has no room there floats off.
func grind_down(ship: Ship, part: Part, stores: Array[Inventory], quiet := false) -> void:
	var at := ship.to_global(part.center())
	var v := Astronaut._velocity_at(ship, at)
	var out := grinder.take_out(part)
	var stacks := ship.grind_away(part)
	for id: String in out:
		var left: int = out[id]
		while left > 0: # as many stacks as it takes
			stacks.append({"id": id, "count": mini(left, Items.DEFS[id].stack), "scrap": true})
			left -= stacks[-1].count
	for s: Dictionary in stacks:
		var left: int = s.count
		for store in stores:
			if left > 0:
				left = store.add(s.id, left)
		if left < s.count and not quiet:
			gained.emit(s.id, s.count - left)
		if left > 0:
			loot.drop(s.id, left, at, v + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.4)
			loot.pieces[-1]["scrap"] = s.has("scrap")
	_effects.burst(at, 0.35, Color(1.0, 0.75, 0.4))
	sound.play("snap", at, ship if is_instance_valid(ship) else null, -6.0, 1.3)
	astronaut.on_part_lost(ship)
	if part.type == "core":
		_core_gone(ship)


## Takes what lies under a number key in hand. The one after the last is the bare hand.
func choose(index: int) -> void:
	slot = index
	field.put_away()
	_hold()


## Takes a part, or a tool from the parts menu, in hand.
func take_part(id: String) -> void:
	if survival:
		survival.let_go()
	field.take(id)
	_hold()


## The kinds of guns on a ship, in the order of the number keys.
static func guns_of(ship: Ship) -> Array:
	return Parts.GUNS.filter(func(type: String) -> bool: return ship.has_type(type))


func choose_gun(ship: Ship, index: int) -> void:
	var guns := guns_of(ship)
	if index < guns.size():
		ship.weapon = guns[index]


func _hold() -> void:
	astronaut.tools.select(field.tool() if field.on else Tools.HAND if slot == Inventory.QUICK else Items.tool(bag.slots[slot].get("id", "")))


## The next number key with something on it.
func _next_slot(way: int) -> void:
	const ALL := Inventory.QUICK + 1
	for i in range(1, ALL + 1):
		var at := posmod(slot + way * i, ALL)
		if at == Inventory.QUICK or not bag.slots[at].is_empty():
			choose(at)
			return


## Turns the hologram or the piece in hand, as the same keys do in the shipyard.
func _turn_piece(code: Key, fine: bool) -> void:
	if field.placing():
		field.rotate_part({KEY_R: Vector3.UP, KEY_T: Vector3.RIGHT, KEY_Y: Vector3.BACK}[code], fine)
	elif astronaut.tools.hand.holding():
		var view := astronaut.head_basis()
		astronaut.tools.hand.turn({KEY_R: view.y, KEY_T: view.x, KEY_Y: view.z}[code], deg_to_rad(15.0 if fine else 90.0))


## What a click would do, for the line under the crosshair.
func hint() -> String:
	if field.placing():
		return ""
	return astronaut.tools.hand.hint() if astronaut.tools.current == Tools.HAND else astronaut.tools.tip


## The component being looked at, or the seat you sit in, or null.
func aimed_at_setup() -> Part:
	if astronaut.seated():
		return at_hand if at_hand else astronaut.seat
	if astronaut.target.is_empty() or not is_instance_valid(astronaut.ship) or astronaut.ship is Fixed:
		return null
	var part: Part = astronaut.target.part
	if Hinge.is_half(part.type):
		var hinge := astronaut.ship.hinges.of(part)
		return hinge.a if hinge else null
	return part if Parts.is_component(part.type) else null


## The button or screen on a panel that you look at from the seat, while the camera is free.
func _reach() -> Part:
	const ARM := 1.6 # metres
	if busy or not astronaut.seated() or not astronaut.roaming or astronaut.outside():
		return null
	var eye := astronaut.camera_transform()
	var found := astronaut.seat_ship.pick(eye.origin, -eye.basis.z)
	return found.part if not found.is_empty() and found.t < ARM and Panels.DEVICES.has(found.part.type) else null


## Presses a button and keeps the finger on it, or uses a screen.
func _touch(ship: Ship, part: Part) -> void:
	let_go()
	if part.type == "screen":
		sound.play("tick", ship.to_global(part.xform.origin), ship, -4.0, 1.2)
		PanelScreen.touch(part, self)
		return
	_finger = [ship, part]
	ship.hinges.press(part, true)
	if part.setup.does == Commands.OTHER:
		if ship.hinges.named(part).is_empty():
			message.emit("There is no button named %s" % part.setup.to)
	elif part.setup.does:
		if not ship.has_type("core"):
			message.emit("This ship has no flight computer")
		elif not ship.linked(part):
			message.emit("No way from this button to a flight computer: put its panel on the seat, or lay a cable")
	elif ship.hinges.worked_by(part).is_empty() and ship.lights.worked_by(part).is_empty():
		message.emit("No cable from this button to a hinge or a light")
	elif not ship.hinges.source:
		message.emit("No power: the ship has no core and no reactor")


## A button gave an order that takes more than the ship itself.
func _on_ordered(button: Part, ship: Ship) -> void:
	match button.setup.does:
		"dock": docks.toggle(ship)
		"drones": carriers.order(ship)
		"storage", "arm", "radio":
			let_go()
			at_hand = null
			if astronaut.seated():
				{"storage": asked_storage, "arm": asked_arm, "radio": asked_radio}[button.setup.does].emit()
			else:
				message.emit("This one is for whoever sits in the seat")


## Takes the finger off a button.
func let_go() -> void:
	if not _finger.is_empty() and is_instance_valid(_finger[0]):
		_finger[0].hinges.press(_finger[1], false)
	_finger = []


## Lets go of a stack, just in front of the astronaut.
func throw_out(stack: Dictionary) -> void:
	var way := -astronaut.head_basis().z
	loot.drop(stack.id, stack.count, astronaut.eye() + way * 0.8 - astronaut.head_basis().y * 0.2, astronaut.velocity + way * 1.2, true)


## Whether an open storage part or access port is still there, and close enough.
func can_reach(part: Part) -> bool:
	if astronaut.seated():
		return astronaut.seat == part
	return is_instance_valid(astronaut.ship) and astronaut.ship.parts.has(part) and part.distance_to(astronaut.ship.to_local(astronaut.eye())) < Astronaut.REACH + 1.0


## What a part opens onto: an access port shows the storage it has a pipe to, a seat all of it.
func stores_of(part: Part, ship: Ship) -> Array[Inventory]:
	var out: Array[Inventory] = []
	if part.type in ["access", "seat", "crate", "chest"]:
		for crate in ship.storage_from(part) + docks.crates_beyond(part, ship):
			out.append(crate.store)
	return out


func _on_cracked(at: Vector3, type: String, ship: Ship) -> void:
	_effects.burst(at, 0.4, Color(1.0, 0.8, 0.5))
	match type:
		"glass": sound.play("glass", at, ship, -4.0)
		"rock": sound.play("rock", at, ship, -2.0)
		_: sound.play("hit", at, ship, -4.0, 0.85)


func _on_chipped(at: Vector3, _type: String, ship: Ship) -> void:
	_effects.burst(at, 0.35, Color(1.0, 0.7, 0.35))
	sound.play("hit", at, ship, -9.0, 1.25)


## Whether nothing can be damaged there, because it is in a hangar. Tells the player now and then.
func shielded(ship: Ship, at: Vector3, tell := true) -> bool:
	if not ship.safe_at(at):
		return false
	if tell and Part.clock > _told_safe:
		_told_safe = Part.clock + 8.0
		message.emit("Nothing gets damaged inside the hangar")
	return true


func _on_bumped(at: Vector3, speed: float, ship: Ship) -> void:
	# Either ship can report it, so take the one we would hear it through.
	if speed < Ship.CRASH_SPEED or shielded(ship, at, ship == flown()):
		speed = minf(speed, Ship.CRASH_SPEED)
		sound.play("step", at, ship, lerpf(-14.0, 0.0, speed / Ship.CRASH_SPEED), 0.7)
	else:
		sound.play("snap", at, ship, clampf(speed * 0.2 - 3.0, -2.0, 3.0), 0.8)
		sound.play("blast", at, ship, clampf(speed * 0.3 - 9.0, -8.0, 0.0), 0.7)


func _on_fired(from: Vector3, direction: Vector3, ship: Ship, gun := "cannon") -> void:
	if gun == "pdc":
		_launch(_round_mesh, from, direction, {"v": direction * ROUND_SPEED + ship.linear_velocity, "from": ship.get_rid(), "bullet": false, "round": true}, ship)
		_shots[-1].life = ROUND_LIFE
		sound.play("gun", from, ship, -9.0, 1.7)
		return
	if gun in ["railgun", "pdc_rail"]:
		_launch(_slug_mesh, from, direction, {"v": direction * SLUG_SPEED + ship.linear_velocity, "from": ship.get_rid(), "bullet": false, "slug": true}, ship)
		_effects.burst(from, 0.5, Color(0.4, 0.8, 1.0))
		sound.play("railgun", from, ship)
		return
	_launch(_shot_mesh, from, direction, {"v": direction * BOLT_SPEED + ship.linear_velocity, "from": ship.get_rid(), "bullet": false}, ship)
	sound.play("gun", from, ship, -2.0)


## A pistol shot. `flash` is where the muzzle is, which only matters for the looks.
func fire_bullet(from: Vector3, direction: Vector3, carried: Vector3, flash: Vector3) -> void:
	_launch(_bullet_mesh, from, direction, {"v": direction * BULLET_SPEED + carried, "from": RID(), "bullet": true})
	_effects.flash(flash)
	sound.play_close("pistol", -3.0)


func _launch(mesh: Mesh, from: Vector3, direction: Vector3, shot: Dictionary, by: Ship = null) -> void:
	shot["yours"] = by != null and not by.has_meta("npc") and not enemies.has(by)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_space.add_child(node)
	var up := Vector3.UP if absf(direction.y) < 0.95 else Vector3.RIGHT
	node.global_transform = Transform3D(Basis.looking_at(direction, up), from)
	shot["node"] = node
	shot["life"] = BOLT_LIFE
	_shots.append(shot)


## What others see of the player and shoot at: the ship they fly or stand on, or else the
## person: {"ship" (or null), "at", "v"}.
func quarry() -> Dictionary:
	var ship := astronaut.seat_ship if astronaut.seated() else astronaut.ship
	if is_instance_valid(ship) and not ship is Fixed and not ship.has_type("rock") and not ship.has_meta("npc") and ship.has_type("core"):
		if astronaut.seated() or ship.world_center().distance_to(astronaut.global_position) < ship.radius() + 1.0:
			return {"ship": ship, "at": ship.world_center(), "v": ship.linear_velocity}
	return {"ship": null, "at": astronaut.global_position, "v": astronaut.velocity}


func call_drone() -> void:
	var drone := Factions.make(Factions.SIDES.pick_random(), "fighter")
	drone.set_meta("npc", true) # not one of yours
	var target := quarry()
	var way := (target.ship as Ship).global_basis.z if target.ship else astronaut.head_basis().z
	_enter(drone, target.at - way.normalized() * 140.0 + Vector3(0, 25, 0))
	drone.look_at(target.at)
	enemies.append(drone)
	_pilots[drone] = Pilot.new(drone, self)
	message.emit("Hostile drone inbound")


func _physics_process(delta: float) -> void:
	if not active:
		return
	Parts.set_clock(Part.clock + delta)
	if is_instance_valid(belt):
		belt.step(delta)
		deposits.step()
		markers.step(delta)
		field.drift(delta)
	_list_ships()
	_move_shots(delta)
	enemies = enemies.filter(func(e: Variant) -> bool: return is_instance_valid(e))
	for e in enemies:
		_think(e, delta)
	encounters.step(delta)
	radio.step(delta)
	if Engine.get_physics_frames() % 60 == 0 and not _wrecks.is_empty():
		_clear_wrecks()
	gunnery.step(delta)
	carriers.step(delta)
	_listed.clear()
	var move := Vector3(
		Input.get_axis("left", "right"), Input.get_axis("down", "up"), Input.get_axis("forward", "back"))
	var roll := Input.get_axis("roll_right", "roll_left")
	if survival and survival.creative and Input.is_key_pressed(KEY_CTRL):
		move.y = maxf(move.y, 0.0) # C is for copying then
	if busy:
		move = Vector3.ZERO
		roll = 0.0
	astronaut.set_free(Input.is_key_pressed(KEY_ALT) and not busy)
	at_hand = _reach()
	var ship := flown()
	_check_match(ship)
	if ship:
		_control(ship, move, roll)
	else:
		_looks_from = null
	astronaut.aiming = _looks_from != null
	astronaut.aim = look
	docks.step(delta)
	feet.step(delta)
	var hand := astronaut.tools.hand
	astronaut.step(delta, ships().filter(func(s: Ship) -> bool: return s != hand.held) if hand.holding() else ships(), move, roll) # what you carry does not carry you
	if not astronaut.seated():
		field.step(astronaut.eye(), -astronaut.head_basis().z, astronaut.head_basis())
	loot.step(delta, ships(), astronaut, bag, beams.intakes)
	beams.step() # the ships fire after this
	grinder.step()
	field.show_repairs(delta, astronaut.tools.current == Tools.WELDER and not astronaut.seated(), astronaut.global_position)
	astronaut.tools.step(delta, self, not busy and _tool_held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	sound.ship_beam = beams.on_ship(ship)
	sound.ship_grinds = 2 if grinder.biting else 1 if grinder.turning else 0
	sound.follow(delta, ships(), astronaut)
	_recentre()


func ships() -> Array:
	return _space.get_children().filter(func(n: Node) -> bool: return n is Ship and not n.is_queued_for_deletion() and not n.parts.is_empty())


func _control(ship: Ship, move: Vector3, roll: float) -> void:
	var seat := astronaut.seat.xform.basis
	var guns := guns_of(ship)
	if not guns.is_empty() and not ship.weapon in guns:
		ship.weapon = guns[0]
	ship.manned = true
	ship.move_input = _tidy(seat * move)
	if Options.mouse_aim:
		ship.turn_input = seat * _follow_look(ship, roll)
	else:
		_looks_from = null
		ship.turn_input = seat * Vector3(-stick.y, -stick.x, roll)
	ship.trigger = not (survival and survival.clip.has_mouse()) and _finger.is_empty() and at_hand == null and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	ship.aim_point = ship.world_center() - ship.global_basis * seat.z * 200.0
	if ship.weapon in Swivel.TYPES:
		ship.mouse_point = Swivel.pointed(self, ship)


## Whether the ship you fly follows where you look.
func aiming() -> bool:
	return _looks_from != null


## How far to push the controls, seen from the seat, so that the ship comes to lie the way its pilot
## looks and stops there. Looking around with Alt leaves that way as it is.
func _follow_look(ship: Ship, roll: float) -> Vector3:
	const EAGER := 2.0 # rad/s for each radian that is left
	var now := (ship.global_basis * astronaut.seat.xform.basis).orthonormalized()
	if _looks_from != astronaut.seat:
		_looks_from = astronaut.seat
		look = now
		_spry_at = -1000
	var step := Engine.get_physics_frames()
	if step - _spry_at > 120: # this takes a while for a big ship
		_spry_at = step
		var seat := astronaut.seat.xform.basis
		for a in 3:
			var axis := Vector3.ZERO
			axis[a] = 1.0
			_spry[a] = maxf(minf(ship.turn_along(seat * axis), ship.turn_along(seat * -axis)), 0.02)
	var spin := now.inverse() * ship.angular_velocity
	_rolling = roll != 0.0 or (_rolling and absf(spin.z) > 0.05)
	if _rolling: # the view rolls along with the ship
		var ahead := -look.z
		var up := now.y - ahead * now.y.dot(ahead)
		if up.length() > 0.1:
			look = Basis.looking_at(ahead, up)
	_hold_look(now)
	var turn := (now.inverse() * look).get_rotation_quaternion()
	var off := turn.get_angle()
	if off > PI:
		off -= TAU
	if absf(off) < 0.0005:
		return Vector3(0, 0, roll)
	var axis := turn.get_axis() * signf(off)
	off = absf(off)
	var can := INF # rad/s² around that axis
	for a in 3:
		if absf(axis[a]) > 0.05:
			can = minf(can, _spry[a] / absf(axis[a]))
	var pace := minf(off * EAGER, sqrt(can * off)) # half of what it can, so that it stops in time
	var out := axis * minf(pace / ship.turn_rate(), 1.0)
	if _rolling:
		out.z = roll
	return out


## You can't look further away from the nose than this, so a slow ship draws the view along.
func _hold_look(now: Basis) -> void:
	var most := 2.4 if astronaut.third_person else 1.3 # radians
	var off := now.z.angle_to(look.z)
	if off > most:
		look = (Basis(look.z.cross(now.z).normalized(), off - most) * look).orthonormalized()


## What the speed of your ship or suit is matched to, or null.
func matched() -> SpeedMatch:
	var ship := flown()
	return ship.reference if ship else null if astronaut.seated() else astronaut.reference


func _check_match(ship: Ship) -> void:
	for who: Object in [ship, astronaut]:
		if who and who.reference and not who.reference.alive():
			message.emit("%s is gone, speed match off" % who.reference.title)
			who.reference = null


## Matches the speed of what you look at.
func match_speed() -> void:
	var ship := flown()
	if ship == null and astronaut.seated():
		return
	var eye := astronaut.camera_transform()
	var found := SpeedMatch.aimed(self, eye.origin, -eye.basis.z, ship)
	if found == null:
		message.emit("Look at a ship or an asteroid to match its speed")
		return
	var who: Object = ship if ship else astronaut
	who.dampers = true
	who.reference = found
	if ship == null:
		astronaut.jetpack = true
	message.emit("Matching speed with %s" % found.title)


## Turned seats leave tiny leftovers on the other axes, which would switch the dampers off.
static func _tidy(v: Vector3) -> Vector3:
	return v.snapped(Vector3.ONE * 0.001)


## Moves everything back when the astronaut gets far out, because positions
## lose precision a long way from the origin.
func _recentre() -> void:
	var offset := -astronaut.global_position
	if offset.length() < SHIFT_DISTANCE:
		return
	for node: Node3D in _space.get_children() + _effects.get_children() + loot.get_children() + sound.get_children().filter(func(n: Node) -> bool: return n is Node3D):
		if node is Fixed:
			node.jump(offset)
		else:
			node.global_position += offset
		node.reset_physics_interpolation()
	astronaut.shift(offset)
	encounters.shift(offset)
	markers.shift(offset)


func _think(e: Ship, delta: float) -> void:
	_pilots[e].attack(delta, quarry(), ships())


## Notes where all ships are, for the many rays that shots and other pilots need in one step.
## Only good until something moves.
func _list_ships() -> void:
	_listed.assign(ships())
	_middles.resize(_listed.size())
	_reaches.resize(_listed.size())
	for i in _listed.size():
		_middles[i] = _listed[i].world_center()
		_reaches[i] = _listed[i].radius()


## The ships whose surroundings a ray passes through.
func _along(from: Vector3, dir: Vector3, length: float, slack := 0.0) -> Array:
	if _listed.is_empty():
		return ships().filter(func(s: Ship) -> bool:
			var middle := s.world_center()
			return (from + dir * clampf((middle - from).dot(dir), 0.0, length)).distance_to(middle) <= s.radius() + slack)
	var out := []
	for i in _middles.size():
		var way := _middles[i] - from
		if (way - dir * clampf(way.dot(dir), 0.0, length)).length() <= _reaches[i] + slack:
			var ship: Variant = _listed[i]
			if is_instance_valid(ship) and not ship.is_queued_for_deletion() and not ship.parts.is_empty():
				out.append(ship)
	return out


## The nearest ship a ray meets and the distance to it, or an empty dictionary.
## `among` are the only ships to try, if given.
func first_hit(from: Vector3, dir: Vector3, length: float, skip := RID(), among: Variant = null) -> Dictionary:
	var best := {}
	var nearest := length
	for ship: Ship in _along(from, dir, length) if among == null else among:
		if ship.get_rid() == skip:
			continue
		var way := ship.world_center() - from
		if (way - dir * clampf(way.dot(dir), 0.0, nearest)).length() > ship.radius():
			continue
		var h := ship.pick(from, dir)
		if not h.is_empty() and h.t < nearest:
			nearest = h.t
			best = {"ship": ship, "t": nearest, "part": h.part}
	return best


## Cuts the cables and pipes that a round or a beam meets on its way.
func snip(from: Vector3, dir: Vector3, length: float, reach: float, but := RID(), among: Variant = null) -> void:
	for ship: Ship in _along(from, dir, length, 1.0) if among == null else among:
		if ship.get_rid() == but or ship.lines.is_empty():
			continue
		var way := ship.world_center() - from
		if (way - dir * clampf(way.dot(dir), 0.0, length)).length() <= ship.radius() + 1.0:
			ship.snip(from, dir, length, reach, among != null)


## Another ship that touches this one here, slow enough to weld to it, if either has a
## beam at that spot.
func loose_end(at: Vector3, hit_ship: Ship) -> Ship:
	const SLOW := 1.5 # m/s
	const NEAR := 0.06
	if hit_ship is Fixed or hit_ship.has_type("rock"):
		return null
	for other: Ship in ships():
		if other == hit_ship or other is Fixed or other.has_type("rock") or other.world_center().distance_to(at) > other.radius() + 1.0:
			continue
		var there := other.to_local(at)
		var touching := other.parts.filter(func(p: Part) -> bool: return p.within(there, NEAR))
		if touching.is_empty():
			continue
		var here := hit_ship.to_local(at)
		if not touching.any(Weld.is_beam) and not hit_ship.parts.any(func(p: Part) -> bool: return Weld.is_beam(p) and p.within(here, NEAR)):
			continue
		if (Astronaut._velocity_at(other, at) - Astronaut._velocity_at(hit_ship, at)).length() < SLOW:
			return other
	return null


## The ship nearby that things are held still against, other than `but`, or null.
func reference(but: Ship) -> Ship:
	var near := astronaut.ship
	return near if is_instance_valid(near) and near != but else null


## Loose pieces that touch a part of another ship, or would after being set straight, where
## one of the two is a beam: [{"ship", "at"}], with where that ship's space should be in
## the space of `ship`.
func touching(ship: Ship, part: Part) -> Array:
	const SLOW := 1.5 # m/s
	var out := []
	if ship is Fixed or ship.has_type("rock"):
		return out
	var middle := ship.to_global(part.center())
	for other: Ship in ships():
		if other == ship or other is Fixed or other.has_type("rock") or other.world_center().distance_to(middle) > other.radius() + part.extent().length() + 0.2:
			continue
		if (Astronaut._velocity_at(other, middle) - Astronaut._velocity_at(ship, middle)).length() > SLOW:
			continue
		var shift := ship.global_transform.affine_inverse() * other.global_transform
		var area := (part.xform * part.bounds).grow(0.12)
		for p in other.parts:
			if not (Weld.is_beam(p) or Weld.is_beam(part)) or not area.intersects(shift * p.xform * p.bounds):
				continue
			var copy := p.copy()
			copy.xform = settled(shift * p.xform, p, part)
			var beam := part if Weld.is_beam(part) else copy
			if not Weld.main_seams(beam, copy if beam == part else part).is_empty():
				out.append({"ship": other, "at": copy.xform * p.xform.affine_inverse()})
				break
	return out


## Where a piece lies flush against another one that it nearly touches: put straight if it
## is a few degrees off, and moved up to it.
static func settled(at: Transform3D, piece: Part, base: Part) -> Transform3D:
	const TILT := 0.16 # radians
	const NEAR := 0.1 # metres
	var here := base.xform.affine_inverse() * at
	here.basis = here.basis.orthonormalized()
	var square := MagnetHand.squared(here.basis)
	if Quaternion(square).angle_to(Quaternion(here.basis)) > TILT:
		return at
	here.basis = square
	if piece.whole and base.whole and not piece.type in ["corner", "angled", "triangle"] and not base.type in ["corner", "angled", "triangle"]:
		var box := here * piece.bounds
		var most := -INF
		var move := Vector3.ZERO
		for axis in 3:
			for side: float in [-1.0, 1.0]:
				var gap := box.position[axis] - base.bounds.end[axis] if side > 0.0 else base.bounds.position[axis] - box.end[axis]
				if gap > most:
					most = gap
					move = Vector3.ZERO
					move[axis] = -side * gap
		if most < NEAR and most > -NEAR:
			here.origin += move
	return base.xform * here


## Begins to weld a piece on, after joining it with what it touches. Returns false if there is
## nothing to weld.
func start_weld(ship: Ship, part: Part, by: AutoWeld) -> bool:
	if ship is Fixed or ship.has_type("rock"):
		return false
	for other: Dictionary in touching(ship, part):
		if not is_instance_valid(other.ship) or other.ship.is_queued_for_deletion():
			continue
		var gone: Ship = other.ship
		if _rank(ship) >= _rank(gone):
			gone.global_transform = ship.global_transform * other.at
		else:
			ship.global_transform = gone.global_transform * (other.at as Transform3D).affine_inverse()
		ship = join(ship, gone)
	return by.begin(ship, part)


## A piece was cut free.
func cut_loose(at: Vector3, ship: Ship) -> void:
	_effects.burst(at, 0.35, Color(1.0, 0.85, 0.5))
	sound.play_close("snap", -8.0, 1.3)
	if not is_instance_valid(ship):
		return
	message.emit("Cut free. Take it with your hand: 0")


## The ship at a world position, after joining on any other that touches there,
## so that a loose piece can be welded back.
func ship_to_weld(at: Vector3, hit_ship: Ship, welder: Welder) -> Ship:
	var other := loose_end(at, hit_ship)
	return join(hit_ship, other) if other else hit_ship


## Makes one ship of two. Returns the one that is left.
func join(one: Ship, two: Ship) -> Ship:
	var welder := astronaut.tools.welder
	var keep := one if _rank(one) >= _rank(two) else two
	var gone := two if keep == one else one
	if gone == frigate:
		frigate = null
	enemies.erase(gone)
	if astronaut.ship == gone:
		astronaut.move_over(keep)
	if welder.ship == gone:
		welder.move_over(keep)
	field.move_over(gone, keep)
	if gone.has_meta("built") and not keep.has_meta("name"):
		keep.set_meta("built", true)
		keep.set_meta("name", gone.get_meta("name"))
	var known := gone.plan != null
	keep.absorb(gone)
	if known and keep.plan == null and not keep.has_meta("npc"):
		keep.plan = RepairPlan.new()
		keep.plan.take_in(keep)
	return keep


## A ship was built on: that belongs to its blueprint from now on.
func built_on(ship: Ship) -> void:
	if is_instance_valid(ship) and ship.plan:
		ship.plan.take_in(ship)


func _rank(ship: Ship) -> float:
	return ship.mass + (1e7 if ship == player else 0.0) + (1e6 if ship == frigate or enemies.has(ship) else 0.0) + (1e5 if ship.has_type("core") else 0.0)


## A hammer blow.
func struck(at: Vector3, part: Part) -> void:
	_effects.burst(at, 0.4, Color(1.0, 0.85, 0.55))
	sound.play_close("rock" if part.type == "rock" else "hammer", -6.0) # felt through the arm


func _move_shots(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for s in _shots:
		var node: MeshInstance3D = s.node
		var from := node.global_position
		var length: float = s.v.length() * delta
		var dir: Vector3 = s.v.normalized()
		s.life -= delta
		# Tested against the exact shape, so shots pass through holes.
		s.wait = s.get("wait", 0) - 1
		if s.wait <= 0 or s.of != _listed.size(): # what it can meet in the next steps
			s.wait = AHEAD
			s.of = _listed.size()
			s.close = _along(from, dir, length * (AHEAD + 1), 25.0)
		var close: Array = s.close.filter(func(o: Variant) -> bool: return is_instance_valid(o) and not o.is_queued_for_deletion() and not o.parts.is_empty())
		var found := first_hit(from, dir, length, s.from, close)
		if _hits_person(s, from, dir, found.get("t", length)):
			node.queue_free()
			continue
		snip(from, dir, found.get("t", length), 0.01 if s.bullet else 0.04, s.from, close)
		if not found.is_empty():
			var target: Ship = found.ship
			var at: Vector3 = from + dir * found.t
			if shielded(target, at, s.bullet or s.get("yours", false)):
				_effects.burst(at, 0.15, Color(0.35, 0.75, 1.0)) # it fizzles out
				sound.play("hit", at, target, -12.0, 1.8)
				node.queue_free()
				continue
			if target.has_meta("npc") and (s.bullet or s.get("yours", false)):
				encounters.struck(target)
			target.apply_impulse(dir * (2.0 if s.bullet or s.has("round") else 12.0), at - target.global_position)
			_effects.burst(at, 0.1 if s.bullet else 0.2 if s.has("round") else 0.35, Color(1.0, 0.8, 0.45))
			sound.play("rock" if found.part.type == "rock" else "hit", at, target, -7.0 if s.bullet or s.has("round") else 0.0, 1.5 if s.bullet or s.has("round") else 1.0)
			if s.has("slug"):
				var path := PackedVector3Array()
				for k in int(SLUG_DEPTH / 0.25):
					path.append(target.to_local(at + dir * (0.05 + k * 0.25)))
				target.pierce_soon(path, SLUG_DAMAGE, SLUG_DEVICE_DAMAGE, SLUG_SPREAD)
				target.apply_impulse(dir * 80.0, at - target.global_position)
				_effects.burst(at, 1.2, Color(0.6, 0.85, 1.0))
			elif s.has("round"):
				target.pierce_soon([target.to_local(at + dir * 0.02), target.to_local(at + dir * 0.1)], ROUND_DAMAGE, ROUND_DEVICE_DAMAGE, ROUND_SPREAD)
			elif s.bullet:
				target.pierce_soon([target.to_local(at + dir * 0.02), target.to_local(at + dir * BULLET_DEPTH)], BULLET_DAMAGE, BULLET_DEVICE_DAMAGE, BULLET_SPREAD)
			else:
				target.hit_soon(target.to_local(at + dir * 0.03), SHOT_DAMAGE, SHOT_SPREAD)
			node.queue_free()
		elif s.life > 0.0:
			node.global_position = from + dir * length
			alive.append(s)
		else:
			node.queue_free()
	_shots = alive


## A shot from a ship that meets the person in the suit nudges them back.
func _hits_person(s: Dictionary, from: Vector3, dir: Vector3, length: float) -> bool:
	if s.bullet or astronaut.seated():
		return false
	var me := astronaut.global_position
	var near := Geometry3D.get_closest_point_to_segment(me, from, from + dir * length)
	if near.distance_to(me) > 0.6:
		return false
	if Engine.get_physics_frames() - _nudged > NUDGE_REST: # a burst does not add up to a shove
		_nudged = Engine.get_physics_frames()
		astronaut.push(me - dir, NUDGE)
	_effects.burst(near, 0.35, Color(1.0, 0.8, 0.45))
	sound.play_close("hit", -2.0)
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if busy and (event is InputEventMouse or event is InputEventKey and event.pressed):
		return # it is for the screen that is open. A list that is at its end lets the wheel through
	if survival and survival.clip.takes(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var by: Vector2 = event.relative * Options.mouse
		if astronaut.roaming:
			astronaut.turn_free(by)
		elif aiming():
			look = (look * Basis(Vector3.UP, -by.x * Astronaut.LOOK_SPEED) * Basis(Vector3.RIGHT, -by.y * Astronaut.LOOK_SPEED)).orthonormalized()
			_hold_look((flown().global_basis * astronaut.seat.xform.basis).orthonormalized())
			astronaut.aim = look
		elif flown():
			stick = (stick + by * 0.0035).limit_length(1.0)
		elif astronaut.tools.hand.holding() and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			astronaut.tools.hand.twist(by, astronaut.head_basis())
		else:
			astronaut.look(by)
	elif event is InputEventMouseButton and event.pressed:
		var ship := flown()
		var loose := Input.mouse_mode != Input.MOUSE_MODE_CAPTURED
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if at_hand and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
					_touch(astronaut.seat_ship, at_hand)
					return
				_tool_held = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not astronaut.seated()
				if _tool_held and field.placing():
					field.place()
			MOUSE_BUTTON_RIGHT:
				stick = Vector2.ZERO
				_looks_from = null # looks along the nose again
				if astronaut.seated() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					pass
				elif not field.placing():
					astronaut.tools.right_click(self)
				elif not field.cancel_aimed(astronaut.eye(), -astronaut.head_basis().z):
					choose(slot) # puts the part away
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if astronaut.roaming:
					astronaut.zoom(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
				elif ship:
					var way := 0.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -0.1
					ship.cruise = clampf(snappedf(ship.cruise + way, 0.1), 0.0, 1.0)
				elif field.placing() and (event.ctrl_pressed or event.shift_pressed):
					var way := 1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
					if event.ctrl_pressed and event.shift_pressed:
						field.resize(2, way * 0.1)
					else:
						field.resize(0 if event.ctrl_pressed else 1, way * 0.2)
				elif astronaut.tools.hand.holding():
					astronaut.tools.hand.pull(-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
				elif event.ctrl_pressed and astronaut.tools.current == Tools.WELDER:
					astronaut.tools.welder.thicken(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
				elif not astronaut.seated() and not field.on:
					_next_slot(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		if loose: # a click that opens a menu leaves the mouse to it
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif (event is InputEventKey and not event.pressed and event.physical_keycode == KEY_F) or (event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		let_go()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_V:
				if not astronaut.roaming:
					astronaut.third_person = not astronaut.third_person
			KEY_F:
				stick = Vector2.ZERO
				_tool_held = false
				if at_hand:
					_touch(astronaut.seat_ship, at_hand)
					return
				var before := astronaut.seated()
				var near := {} if before else loot.aimed(astronaut.eye(), -astronaut.head_basis().z)
				if not near.is_empty():
					if not loot.pick_up(near, bag):
						message.emit("The suit is full")
					return
				if not before and survival and (survival.plug_in() or survival.greet()):
					return
				if not before and not astronaut.target.is_empty():
					var part: Part = astronaut.target.part
					if part.type in ["access", "chest", "crate"]:
						var stores := stores_of(part, astronaut.ship)
						if stores.is_empty():
							message.emit("No pipe from this access port to any storage")
						else:
							opened_chest.emit(part, stores)
						return
					if ShipLight.is_light(part.type) and not astronaut.ship is Fixed:
						astronaut.ship.lights.toggle(part)
						sound.play("tick", astronaut.ship.to_global(part.xform.origin), astronaut.ship, -4.0, 1.1)
						if not astronaut.ship.hinges.source:
							message.emit("No power: the ship has no core and no reactor")
						return
					if part.type in PushButton.TYPES or part.type == "screen":
						_touch(astronaut.ship, part)
						return
				if not before and survival and survival.use():
					return
				astronaut.interact()
				if astronaut.seated() != before:
					sound.play_close("remove" if before else "place", -9.0)
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				if flown():
					choose_gun(flown(), event.physical_keycode - KEY_1)
				elif astronaut.seated():
					pass
				elif event.ctrl_pressed:
					asked_bar.emit(event.physical_keycode - KEY_1)
				else:
					choose(event.physical_keycode - KEY_1)
			KEY_9:
				if event.ctrl_pressed and not astronaut.seated():
					asked_bar.emit(8)
			KEY_0:
				if not astronaut.seated():
					choose(Inventory.QUICK)
			KEY_R, KEY_T, KEY_Y:
				var turning := field.placing() or astronaut.tools.hand.holding()
				if event.physical_keycode == KEY_R and survival and not turning:
					survival.unplug()
				elif not astronaut.seated():
					_turn_piece(event.physical_keycode, event.shift_pressed)
			KEY_N:
				if field.placing():
					field.snap = not field.snap
					message.emit("Snap %s" % ("on, to corners and every 10 cm" if field.snap else "off, place anywhere"))
			KEY_BACKSPACE: field.spin = Basis()
			KEY_G:
				if not busy:
					asked_arm.emit()
			KEY_P:
				if flown():
					docks.toggle(flown())
				elif not astronaut.seated() and not astronaut.target.is_empty() and astronaut.target.part.type == "dock":
					docks.toggle(astronaut.ship, astronaut.target.part)
			KEY_K:
				if flown():
					carriers.order(flown())
			KEY_X:
				if not astronaut.seated():
					astronaut.jetpack = not astronaut.jetpack
					message.emit("Jetpack %s" % ("on" if astronaut.jetpack else "off"))
			KEY_U:
				if not astronaut.seated() and not field.on and slot < Inventory.QUICK and not bag.slots[slot].is_empty():
					throw_out(bag.take(slot))
			KEY_B:
				astronaut.boots = not astronaut.boots
				message.emit("Magnetic boots %s" % ("on" if astronaut.boots else "off"))
			KEY_K:
				astronaut.switch_lamp()
			KEY_L:
				if not event.shift_pressed:
					if flown():
						feet.toggle(flown())
					else:
						message.emit("L works the landing feet from the pilot's seat. Stress colours are on Shift + L")
					return
				show_stress = not show_stress
				for s: Ship in ships():
					s.show_stress = show_stress
					if not show_stress:
						s.clear_stress_paint()
			KEY_H:
				if survival and not survival.creative:
					pass
				elif event.shift_pressed:
					if encounters.groups.is_empty() and encounters.spawn(encounters.some_kind()):
						message.emit("Someone is out there")
				else:
					call_drone()
			KEY_Z:
				var was := " and speed match" if matched() else ""
				if event.ctrl_pressed:
					match_speed()
				elif flown():
					flown().dampers = not flown().dampers
					message.emit("Dampers%s %s" % [was, "on" if flown().dampers else "off"])
				elif not astronaut.seated():
					astronaut.dampers = not astronaut.dampers
					message.emit("Suit dampers%s %s" % [was, "on" if astronaut.dampers else "off"])
