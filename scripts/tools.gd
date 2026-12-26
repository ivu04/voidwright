class_name Tools
extends Node3D
## What the astronaut holds: a laser that burns voxel cuts, a hammer that cracks
## parts into shards, a pistol that fires bullets, a welder, a grinder that takes pieces apart,
## and tools that lay cables and pipes. They work on any ship, wreck or rock in reach.

signal message(text: String)

enum {LASER, HAMMER, PISTOL, WELDER, WIRE, PIPE, NONE, HAND, PAINT, GRINDER}

const LASER_RANGE := 40.0
const LASER_WIDTH := 0.35 # radius of the cut
const LASER_DAMAGE := 70.0 # each burn, at the centre of the beam
const LASER_DEVICE_DAMAGE := 12.0
const LASER_EVERY := 3 # physics steps between burns
const REST_ANGLE := 0.25 # how the pickaxe is held
const HAMMER_REACH := 2.8
const HAMMER_RADIUS := 0.65
const HAMMER_FORCE := 3.0
const HAMMER_SHARDS := 12
const HAMMER_KICK := 3.5 # m/s given to the shards
const HAMMER_PUSH := 25.0
const SWING_TIME := 0.55
const STRIKE_AT := 0.22 # seconds into the swing
const PISTOL_EVERY := 0.16 # seconds, however fast you click
const PISTOL_KICK := 0.05 # m/s the shot pushes you back when nothing holds you
const PALM := Vector3(0, -0.08, 0.065) # the middle of the handle, which is the origin of every model but the pickaxe
const LASER_TIP := PALM + Vector3(0, 0.07, -0.31)
const MUZZLE := PALM + Vector3(0, 0.075, -0.17)
const WELD_REACH := 2.5
const BUILD_TIP := "Hold  build it"
const WORK_REACH := 4.0 # for a whole piece at once
const TORCH := PALM + Vector3(0, 0.076, -0.28)
const GRIND_REACH := 2.8
const GRIND_PAUSE := 0.3 # seconds between one piece and the next
const DISC := PALM + Vector3(0, -0.049, -0.152) # the middle of the grinder's disc
const DISC_SPEED := 70.0 # radians a second
const GRINDER_TURN := Vector3(0.8, 0.1, 0.45) # held with its nose up, so that the disc can be seen
const GRINDER_PLACE := Vector3(-0.02, 0.03, 0.02) # and nearer to the eye
const DISC_FRONT := DISC + Vector3(0, 0, -0.115)
const SIDE_HANDLE := PALM + Vector3(-0.1, 0, -0.14) # of the grinder, for the left hand
const HOLD := Vector3(0.25, -0.2, -0.52) # in front of the eye
const RIGHT_TURN := Basis(Vector3(-0.447, -0.894, 0), Vector3(0, 0, -1), Vector3(0.894, -0.447, 0)) # the right hand on the body of the grinder, thumb ahead
const RIGHT_SLEEVE := Vector3(-0.35, 0.35, 0.0)
const WRIST := Vector3(0.0411, -0.0745, 0.1305) # of the hand that holds them
const PICKAXE_WRIST := Vector3(0.0386, 0.0, 0.0728)
const LEFT_TURN := Vector3(0.1, -0.35, -PI / 2.0) # the left hand on it, palm down
const LEFT_SLEEVE := Vector3(-0.35, -0.95, 0.0)
const HAND_WRIST := Vector3(0.0, -0.03, 0.08)
const HAND_TURN := Vector3(1.75, 0.2, 0.0) # the bare hand, fingers ahead and palm down
const ONLY_TOOLS := 2 # visual layer, so the helmet lamp does not dazzle on them

var current := LASER
var stowed := false # out of sight while the arm screen is up
var boosted := false # there is a laser cell in the suit
var carrying := false # the hand is full, with the plug of the station's tether
var welder := Welder.new()
var lines := LineTool.new() # for both the wire tool and the pipe tool
var hand := MagnetHand.new()
var auto := AutoWeld.new()
var gun := PaintGun.new()
var clock := -1.0 # how far the welding of a whole piece is, 0..1, or -1
var tip := "" # what the welder would do here, for the line under the crosshair

var _astronaut: Astronaut
var _models: Array[Node3D] = []
var _hand: Node3D # what is seen of the hand while it carries something else
var _beam := MeshInstance3D.new()
var _spot := OmniLight3D.new()
var _sparks := CPUParticles3D.new()
var _arc := OmniLight3D.new()
var _fill := OmniLight3D.new() # a little light on the tool in your hand, from the helmet
var _firing := false
var _length := 0.0 # of the beam, from the eye
var _touching := false
var _wait := 0
var _last_ship: Ship # where the beam was at the last burn, to join it to the next
var _last_at := Vector3.ZERO
var _swing := -1.0 # seconds since the swing began, or -1
var _recoil := 0.0 # 1 right after a pistol shot, back to 0
var _reload := 0.0
var _halted := false # a hologram that can not be built is being pointed at
var _hint := ""
var _hint_for: Part
var _hint_wait := 0
var _grinding := false # the grinder turns
var _rested := 0.0 # seconds until the grinder takes on the next piece
var _spin := 0.0 # of its disc, 0..1
var _built_on: Ship # got a new weld, a cable or a pipe since the last step
var _pulled := false # the trigger is still down from the last shot


func _init(astronaut: Astronaut) -> void:
	_astronaut = astronaut


func _ready() -> void:
	top_level = true
	_models = [_model(["laser"]), _model(["pickaxe"]), _model(["pistol", "pistol_slide"]), _model(["welder"]), _model(["wiretool"]), _model(["pipetool"]), Node3D.new(), _bare_hand(), _model(["paintgun"]), _model(["grinder", "grinder_disc"])]
	_hand = _model([])
	for m: Node3D in _models + [_hand]:
		add_child(m)
	_build_beam()
	add_child(welder)
	add_child(lines)
	add_child(hand)
	add_child(gun)
	hand.message.connect(message.emit)
	lines.message.connect(message.emit)
	lines.laid.connect(func(_at: Vector3, on: Ship) -> void:
		_recoil = 0.6
		_built_on = on)
	welder.message.connect(message.emit)
	welder.finished.connect(func() -> void:
		if is_instance_valid(welder.ship):
			welder.ship.refresh() # now it counts
			_built_on = welder.ship)


func select(tool: int) -> void:
	if tool == current:
		return
	current = tool
	auto.stop()
	hand.let_go()
	welder.cancel()
	lines.put_away()
	_swing = -1.0


## Puts everything away, for leaving the test range or sitting down.
func rest() -> void:
	auto.stop()
	hand.let_go()
	clock = -1.0
	tip = ""
	welder.cancel()
	welder.visible = false
	lines.put_away()
	_firing = false
	_grinding = false
	gun.rest()
	_swing = -1.0
	_last_ship = null


func burning() -> bool:
	return _firing


func grinding() -> bool:
	return _grinding


func touching() -> bool:
	return _touching


## Where the beam ends, and the ship it burned last.
func spot() -> Vector3:
	return _astronaut.eye() - _astronaut.head_basis().z * _length


func burned_ship() -> Ship:
	return _last_ship if is_instance_valid(_last_ship) else null


func step(delta: float, flight: Flight, trigger: bool) -> void:
	if _astronaut.seated() or carrying:
		rest()
		return
	if _built_on:
		flight.built_on(_built_on)
		_built_on = null
	var eye := _astronaut.eye()
	var dir := -_astronaut.head_basis().z
	clock = -1.0
	tip = ""
	if current == HAND:
		hand.idle = flight.field.placing()
		hand.step(delta, flight, trigger)
	_firing = trigger and current == LASER
	if _firing:
		_burn(flight, eye, dir)
	else:
		_last_ship = null
		_wait = 0
	welder.visible = current == WELDER
	if current == WELDER:
		_weld(delta, flight, eye, dir, trigger)
	if current == PAINT:
		gun.step(delta, flight, eye, dir, trigger, trigger and not _pulled)
		tip = gun.tip
	else:
		gun.rest()
	_grinding = trigger and current == GRINDER
	if current == GRINDER:
		_grind(delta, flight, eye, dir)
	if current in [WIRE, PIPE]:
		lines.kind = "cable" if current == WIRE else "pipe"
		lines.step(flight, eye, dir, trigger)
	_reload -= delta
	if current == PISTOL and trigger and not _pulled and _reload <= 0.0:
		_shoot(flight, eye, dir)
	_pulled = trigger
	if current != HAMMER:
		return
	if _swing < 0.0:
		if trigger:
			_swing = 0.0
		return
	var before := _swing
	_swing += delta
	if before < STRIKE_AT and _swing >= STRIKE_AT:
		_strike(flight, eye, dir)
	if _swing >= SWING_TIME:
		_swing = -1.0


func _burn(flight: Flight, eye: Vector3, dir: Vector3) -> void:
	var found := flight.first_hit(eye, dir, LASER_RANGE)
	flight.snip(eye, dir, found.get("t", LASER_RANGE), 0.02)
	_touching = not found.is_empty()
	_length = found.t if _touching else LASER_RANGE
	if not _touching:
		_last_ship = null
		return
	_wait -= 1
	if _wait > 0:
		return
	_wait = LASER_EVERY
	var ship: Ship = found.ship
	var at := ship.to_local(eye + dir * (_length + 0.02))
	# Fill in between burns, so a moving beam leaves one line and not a row of dots.
	var points := PackedVector3Array()
	if is_instance_valid(_last_ship) and _last_ship == ship:
		var gap := _last_at.distance_to(at)
		if gap < 1.0:
			var count := ceili(gap / LASER_WIDTH)
			for i in range(1, count):
				points.append(_last_at.lerp(at, float(i) / count))
	points.append(at)
	_last_ship = ship
	_last_at = at
	var more := 1.5 if boosted else 1.0
	if flight.shielded(ship, eye + dir * _length):
		return
	ship.cut_soon(points, LASER_DAMAGE * more, LASER_DEVICE_DAMAGE * more, LASER_WIDTH * more)


## Held on a piece of any ship or wreck, the grinder takes it apart, and what it was made of goes
## into the suit. A piece that was only begun stays as it is.
func _grind(delta: float, flight: Flight, eye: Vector3, dir: Vector3) -> void:
	_touching = false
	_rested -= delta
	var found := flight.first_hit(eye, dir, GRIND_REACH)
	if found.is_empty():
		return
	var ship: Ship = found.ship
	var part: Part = found.part
	var trouble := Grinder.trouble(ship, part)
	if trouble:
		if _grinding and not _pulled:
			message.emit(trouble)
		return
	if part.ground > 0.0:
		clock = part.ground
	if not _grinding:
		var gives := Grinder.gives(part)
		tip = "Hold  grind it down" + (" for " + gives if gives else "")
		return
	_length = found.t
	_touching = true
	if _rested > 0.0:
		return
	if ship.has_meta("npc"):
		flight.encounters.struck(ship)
	var done := Grinder.work(part, delta)
	clock = part.ground
	if done:
		_rested = GRIND_PAUSE
		flight.grind_down(ship, part, [flight.bag])


## The bullet leaves the muzzle but goes where the crosshair is.
func _shoot(flight: Flight, eye: Vector3, dir: Vector3) -> void:
	_reload = PISTOL_EVERY
	_recoil = 1.0
	var muzzle := eye + _astronaut.head_basis() * (HOLD + MUZZLE)
	var found := flight.first_hit(eye, dir, 300.0)
	var far: float = found.get("t", 300.0)
	var from := muzzle if far > 1.5 else eye # up close the muzzle may be inside the wall
	flight.fire_bullet(from, (eye + dir * far - from).normalized(), _astronaut.velocity, muzzle)
	if not _astronaut.grounded:
		_astronaut.velocity -= dir * PISTOL_KICK


## Follows the crosshair with the ball. Held on a hologram it makes that real, and held on a
## piece that touches a beam it welds the whole piece on.
func _weld(delta: float, flight: Flight, eye: Vector3, dir: Vector3, trigger: bool) -> void:
	var press := trigger and not _pulled
	var found := flight.first_hit(eye, dir, WORK_REACH)
	if auto.running:
		var on := not found.is_empty() and is_instance_valid(auto.ship) and auto.ship.parts.has(auto.part) \
			and auto.part.distance_to(auto.ship.to_local(eye + dir * (found.t as float))) < 0.4
		if trigger and on:
			auto.step(delta)
			if not auto.running:
				_built_on = auto.ship
			clock = auto.share()
			welder.lend(true, delta, auto.tip(eye + dir * (found.t as float)) if auto.running else Welder.NOWHERE)
			return
		auto.stop()
		if trigger:
			welder.lend(true, delta)
			return
	if welder.first == Welder.NOWHERE:
		var plan := flight.field.aimed_plan(eye, dir, WORK_REACH)
		if not plan.is_empty() and (found.is_empty() or plan.t < found.t + 0.03):
			# A hologram that can't be built must not keep the piece behind it from being welded.
			if press and not found.is_empty() and flight.field.trouble(plan.site, plan.plan) \
					and flight.start_weld(found.ship, found.part, auto):
				welder.lend(true, delta)
				return
			_build(delta, flight, plan, eye + dir * (plan.t as float), trigger, press)
			if not trigger and tip != BUILD_TIP and not found.is_empty():
				var hint := _piece_hint(flight, found)
				if hint:
					tip = hint
			return
		if press and not found.is_empty() and flight.start_weld(found.ship, found.part, auto):
			welder.lend(true, delta)
			return
		if not trigger and not found.is_empty():
			tip = _piece_hint(flight, found)
	if not found.is_empty() and found.t > WELD_REACH:
		found = {}
	if found.is_empty():
		welder.step(welder.ship if is_instance_valid(welder.ship) else null, Welder.NOWHERE, trigger, delta)
		return
	var at: Vector3 = eye + dir * found.t
	var ship: Ship = found.ship
	if trigger:
		ship = flight.ship_to_weld(at, ship, welder)
	if welder.first != Welder.NOWHERE and is_instance_valid(welder.ship) and ship != welder.ship:
		welder.step(welder.ship, Welder.NOWHERE, trigger, delta) # still waiting for a point on the first ship
		return
	welder.step(ship, ship.to_local(at), trigger, delta)
	if not welder.ok and not trigger:
		welder.ok = flight.loose_end(at, ship) != null


## Welds at a hologram.
func _build(delta: float, flight: Flight, plan: Dictionary, at: Vector3, trigger: bool, press: bool) -> void:
	var trouble := flight.field.trouble(plan.site, plan.plan) if press or not trigger or _halted else ""
	_halted = trigger and trouble != ""
	if press and trouble:
		message.emit(trouble)
	if not trigger or _halted:
		tip = trouble if trouble else BUILD_TIP
		welder.lend(trigger, delta)
		if plan.plan.done > 0.0:
			clock = plan.plan.done
		return
	clock = flight.field.work(plan.site, plan.plan, delta)
	welder.lend(true, delta, at)
	if clock >= 1.0:
		_halted = true # look again before the next one


## What can be done with the piece under the crosshair. Looked up a few times a second.
func _piece_hint(flight: Flight, found: Dictionary) -> String:
	_hint_wait -= 1
	if _hint_wait > 0 and _hint_for == found.part:
		return _hint
	_hint_wait = 12
	_hint_for = found.part
	_hint = ""
	if not found.ship is Fixed and not found.ship.has_type("rock"):
		if not found.ship.open_runs(found.part).is_empty() or not flight.touching(found.ship, found.part).is_empty():
			_hint = "Hold  weld it on"
	return _hint


## The right button: a step back, or, with the welder on a piece, cutting it free.
func right_click(flight: Flight) -> void:
	if carrying:
		return
	var eye := _astronaut.eye()
	var dir := -_astronaut.head_basis().z
	if current == WELDER:
		if welder.first != Welder.NOWHERE:
			welder.cancel()
			return
		auto.stop()
		if flight.field.cancel_aimed(eye, dir):
			return
		var found := flight.first_hit(eye, dir, WORK_REACH)
		if found.is_empty() or found.ship is Fixed or found.ship.has_type("rock"):
			return
		var at := eye + dir * (found.t as float)
		if found.ship.free_part(found.part):
			flight.cut_loose(at, found.ship)
			_hint_wait = 0
		else:
			message.emit("No welds hold this piece")
	elif current in [WIRE, PIPE]:
		lines.back()
	elif current == PAINT:
		flight.asked_paint.emit()


func welding() -> bool:
	return welder.burning()


func _strike(flight: Flight, eye: Vector3, dir: Vector3) -> void:
	var found := flight.first_hit(eye, dir, HAMMER_REACH)
	if found.is_empty():
		return
	var ship: Ship = found.ship
	var at: Vector3 = eye + dir * found.t
	flight.struck(at, found.part)
	if flight.shielded(ship, at):
		return
	ship.apply_impulse(dir * HAMMER_PUSH, at - ship.global_position)
	if not _astronaut.grounded:
		_astronaut.velocity -= dir * 0.5 # nothing to brace against
	ship.shatter(at, HAMMER_RADIUS, HAMMER_FORCE, HAMMER_SHARDS, dir * HAMMER_KICK)


# --- Looks ----------------------------------------------------------------------

func _process(delta: float) -> void:
	var shown := _astronaut.visible and not _astronaut.seated() and not stowed
	visible = shown
	hand.show_pull(global_transform * Vector3(-0.01, -0.06, -0.02), shown and current == HAND and not carrying)
	_hand.visible = carrying
	for i in _models.size():
		_models[i].visible = i == current and not carrying
	for model: Node3D in _models + [_hand]:
		for m: Node3D in model.get_children():
			m.visible = not m.name.begins_with("sleeve") or not _astronaut.outside()
	var firing := shown and _firing
	_beam.visible = firing
	_spot.visible = firing and _touching
	var arc_on := shown and welding()
	var biting := shown and _grinding and _touching
	_sparks.emitting = (firing and _touching) or arc_on or biting
	_arc.visible = arc_on
	gun.draw(shown and current == PAINT and not carrying, _models[PAINT].global_transform)
	if current == PAINT:
		gun.fill(_models[PAINT].get_node("paintgun"))
	_fill.visible = shown and not _astronaut.outside()
	if arc_on:
		_arc.global_position = welder.arc()
		_arc.light_energy = randf_range(1.5, 5.0)
		_sparks.global_position = welder.arc()
	if not shown:
		return
	var view := _astronaut.eye_transform()
	if _astronaut.outside():
		global_transform = _astronaut.hand_transform()
	else:
		global_transform = view * Transform3D(Basis(), HOLD)
		_fill.global_position = view * Vector3(-0.35, 0.45, 0.1)
	_recoil = move_toward(_recoil, 0.0, delta * 7.0)
	var kick := _recoil * _recoil
	_models[PISTOL].transform = Transform3D(Basis(Vector3.RIGHT, 0.2 * kick), Vector3(0, 0.02 * kick, 0.04 * kick))
	_models[PISTOL].get_node("pistol_slide").position.z = PALM.z + 0.045 * clampf(_recoil * 3.0 - 1.6, 0.0, 1.0)
	for tool: int in [WIRE, PIPE]:
		_models[tool].position.z = 0.02 * kick
	_models[HAMMER].transform = _swing_pose()
	# The wrist does most of the swing, so the arm keeps pointing back to the shoulder.
	var sleeve: Node3D = _models[HAMMER].get_node("sleeve")
	sleeve.basis = _models[HAMMER].basis.inverse() * _pose(REST_ANGLE + (_models[HAMMER].basis.get_euler().x - REST_ANGLE) * 0.3)
	_sparks.scale_amount_min = 0.25 if biting else 1.0
	_sparks.scale_amount_max = 0.6 if biting else 1.0
	_turn_disc(delta, biting, view)
	if _astronaut.outside():
		global_position += _astronaut.within_reach(wrist()) - wrist() # the arm is only so long
	if not firing:
		return
	_spot.light_energy = 2.0
	_models[LASER].position = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.0015
	var from := global_transform * LASER_TIP
	var to := view.origin - view.basis.z * _length
	var along := to - from
	if along.length() < 0.05:
		_beam.visible = false
		return
	var side := along.cross(view.basis.x if absf(along.normalized().dot(view.basis.x)) < 0.9 else view.basis.y).normalized()
	var width := randf_range(0.85, 1.15)
	_beam.global_transform = Transform3D(Basis(side * width, along, side.cross(along.normalized()) * width), (from + to) / 2.0)
	_spot.global_position = to - along.normalized() * 0.15
	_sparks.global_position = _spot.global_position


## The disc runs up and down, and throws sparks from where it meets the metal.
func _turn_disc(delta: float, biting: bool, view: Transform3D) -> void:
	_spin = move_toward(_spin, (0.7 if biting else 1.0) if _grinding else 0.0, delta * (4.0 if _grinding else 1.2))
	var model := _models[GRINDER]
	var shake := (0.0022 if biting else 0.0006) * _spin
	var turn_it := Basis() if _astronaut.outside() else Basis.from_euler(GRINDER_TURN)
	var held := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake + (Vector3(-0.02, 0.01, -0.05) if biting else Vector3.ZERO)
	model.transform = Transform3D(turn_it, PALM - turn_it * PALM + held + (Vector3.ZERO if _astronaut.outside() else GRINDER_PLACE))
	if current != GRINDER:
		return
	if _spin > 0.0:
		var disc: Node3D = model.get_node("grinder_disc")
		var turn := (disc.basis * Basis(Vector3.UP, -DISC_SPEED * _spin * delta)).orthonormalized()
		var middle := DISC - PALM
		disc.transform = Transform3D(turn, DISC - turn * middle)
	if biting:
		var hit := view.origin - view.basis.z * _length
		var tip_at := model.global_transform * DISC_FRONT
		_sparks.global_position = tip_at.lerp(hit, 0.6) if tip_at.distance_to(hit) < 0.8 else hit
		_spot.visible = true
		_spot.light_energy = randf_range(0.6, 1.8)
		_spot.global_position = _sparks.global_position + view.basis.z * 0.15


## Back over the shoulder, down hard, then slowly up again.
func _swing_pose() -> Transform3D:
	var angle := REST_ANGLE
	var forward := 0.0
	if _swing >= 0.0:
		var windup := STRIKE_AT * 0.6
		if _swing < windup:
			angle = lerpf(REST_ANGLE, 1.1, smoothstep(0.0, windup, _swing))
		elif _swing < STRIKE_AT:
			var t := (_swing - windup) / (STRIKE_AT - windup)
			angle = lerpf(1.1, -1.25, t * t)
			forward = t * 0.3
		else:
			var t := smoothstep(STRIKE_AT, SWING_TIME, _swing)
			angle = lerpf(-1.25, REST_ANGLE, t)
			forward = (1.0 - t) * 0.3
	return Transform3D(_pose(angle), Vector3(0, -0.12, -forward))


static func _pose(angle: float) -> Basis:
	return Basis(Vector3.RIGHT, angle) * Basis(Vector3.BACK, 0.15)


## A tool with the glove that holds it, and the sleeve you see from inside the suit.
func _model(pieces: Array[String]) -> Node3D:
	var tool := Node3D.new()
	var upright := "pickaxe" in pieces # held like a hammer, by its handle
	for piece: String in pieces + ["glove_up" if upright else "glove", "sleeve"] as Array[String]:
		var m := MeshInstance3D.new()
		m.name = piece
		m.mesh = Looks.mesh("astronaut" if piece == "sleeve" else "tools", piece)
		if piece in pieces:
			m.position = Vector3.ZERO if upright else PALM
		else:
			m.position = PICKAXE_WRIST if upright else WRIST
		m.layers = ONLY_TOOLS
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tool.add_child(m)
	if "grinder" in pieces:
		tool.get_node("glove").transform = Transform3D(RIGHT_TURN, grinder_grip())
		tool.get_node("sleeve").transform = Transform3D(Basis.from_euler(RIGHT_SLEEVE), grinder_grip())
		_left_hand(tool)
	return tool


## The other hand, on the grinder's side handle: the right glove in a mirror.
func _left_hand(tool: Node3D) -> void:
	for piece: String in ["glove", "sleeve"]:
		var m := MeshInstance3D.new()
		m.name = piece + "_left"
		m.mesh = Looks.mesh("astronaut" if piece == "sleeve" else "tools", piece)
		m.transform = Transform3D(Basis.from_euler(LEFT_SLEEVE) if piece == "sleeve" else Basis.from_euler(LEFT_TURN) * Basis.from_scale(Vector3(-1, 1, 1)), left_grip())
		m.layers = ONLY_TOOLS
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tool.add_child(m)


## Where the right wrist is on the grinder.
static func grinder_grip() -> Vector3:
	return PALM - RIGHT_TURN * (PALM - WRIST)


## Where the left wrist is on the grinder.
static func left_grip() -> Vector3:
	return SIDE_HANDLE - Basis.from_euler(LEFT_TURN) * ((PALM - WRIST) * Vector3(-1, 1, 1))


## Whether the tool takes both hands.
func two_handed() -> bool:
	return current == GRINDER and not carrying


## Where the left wrist is, in world space, for a tool that takes both hands.
func left_wrist() -> Vector3:
	return _models[current].global_transform * left_grip()


## The bare hand, open.
func _bare_hand() -> Node3D:
	var out := Node3D.new()
	for piece: String in ["hand_r", "sleeve"]:
		var m := MeshInstance3D.new()
		m.name = piece
		m.mesh = Looks.mesh("astronaut", piece)
		m.position = HAND_WRIST
		if piece == "hand_r":
			m.basis = Basis.from_euler(HAND_TURN)
		m.layers = ONLY_TOOLS
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.add_child(m)
	return out


## Where the wrist of the hand holding the tool is, in world space.
func wrist() -> Vector3:
	if carrying:
		return _hand.global_transform * WRIST
	return _models[current].global_transform * (PICKAXE_WRIST if current == HAMMER else HAND_WRIST if current == HAND else grinder_grip() if current == GRINDER else WRIST)


func _build_beam() -> void:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.45, 0.25)
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.25, 0.08)
	glow.emission_energy_multiplier = 5.0
	var rod := CylinderMesh.new()
	rod.top_radius = 0.022
	rod.bottom_radius = 0.022
	rod.height = 1.0
	rod.radial_segments = 8
	rod.material = glow
	_beam.mesh = rod
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spot.light_color = Color(1.0, 0.5, 0.2)
	_spot.light_energy = 2.0
	_spot.omni_range = 3.0
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE * 0.018
	spark.material = glow
	_sparks.mesh = spark
	_sparks.emitting = false
	_sparks.local_coords = false
	_sparks.amount = 28
	_sparks.lifetime = 0.45
	_sparks.spread = 180.0
	_sparks.gravity = Vector3.ZERO
	_sparks.initial_velocity_min = 0.8
	_sparks.initial_velocity_max = 4.0
	_arc.light_color = Color(0.65, 0.8, 1.0)
	_arc.omni_range = 4.0
	_fill.light_color = Color(1.0, 0.97, 0.92)
	_fill.light_energy = 0.5
	_fill.light_specular = 0.6
	_fill.light_size = 0.15
	_fill.omni_range = 2.5
	_fill.light_cull_mask = ONLY_TOOLS
	for node: Node3D in [_beam, _spot, _sparks, _arc, _fill]:
		node.top_level = true
		node.visible = node == _sparks
		add_child(node)
