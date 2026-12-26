class_name HingeSet
extends RefCounted
## All hinges and buttons of a ship: which button works which hinge, and moving what hangs
## on the hinges. The ship calls find() when it changes and step() every physics step.

signal pressed(button: Part)
signal ordered(button: Part) # a command that is not about the ship alone
signal stopped(hinge: Hinge) # it was moving and is not any more

const SHAPES_EVERY := 3 # physics steps between updates of the collision shapes, which are slow
const STUCK := 0.6 # seconds before the player hears about it

var ship: Ship
var all: Array[Hinge] = []
var buttons: Array[Part] = []
var source := false # there is something on the ship that gives power
var moving := {} # parts on the moving side of a hinge that turns now

var _turns := [] # [{part: true}, Transform3D] of the last step, for whoever stands there
var _beads: Beads # welds and lines that move are drawn apart from those that do not
var _tubes: MeshInstance3D
var _welds: Array[Dictionary] = []
var _lines: Array[Dictionary] = []
var _corners := [] # for each of the lines, which of its corners move: [Array of bool]
var _sides := {} # hinge -> {part: true}
var _wait := 0
var _pull := Vector3.ZERO
var _stuck := {} # hinge -> seconds
var _drawn := 0


func _init(of: Ship) -> void:
	ship = of


# --- What there is ------------------------------------------------------------------------------

## Pairs up the halves. Called before anything else is worked out about the ship.
func find() -> void:
	var before := {}
	for h in all:
		before[h.a] = h
	all.clear()
	buttons.clear()
	source = false
	var turning: Array[Part] = []
	for part in ship.parts:
		if part.type in PushButton.TYPES:
			buttons.append(part)
		elif part.type in Hinge.HALVES.values():
			turning.append(part)
		source = source or Parts.stat(part.type, "power") > 0.0
	if turning.is_empty():
		return
	for part in ship.parts:
		if not Hinge.HALVES.has(part.type):
			continue
		for other in turning:
			if Hinge.fits(part, other) and not ship._torn.has([part, other]):
				var h: Hinge = before.get(part)
				if h == null:
					h = Hinge.new()
					h.ship = ship
					h.a = part
				h.b = other
				var now := Hinge.angle_of(part, other)
				if absf(now - h.angle) > 0.05: # or it is only a rounding error
					h.angle = clampf(snappedf(now, 0.01), 0.0, Parts.stat(part.type, "most"))
				h.dress()
				all.append(h)
				break


## Which button works which hinge, once it is known what is connected to what.
func wire() -> void:
	for h in all:
		h.buttons.clear()
		var net: int = ship._nets.cable.get(h.a, 0)
		for button in buttons:
			if button.setup.does == "" and ship._nets.cable.get(button, -1) == net:
				h.buttons.append(button)
	_line_up()


## Finds hinges that hold the same door. They share settings and buttons and turn as one.
func _line_up() -> void:
	for h in all:
		h.leader = h
		h.mates.clear()
	var held := {} # what holds what, worked out once because it is slow on a big ship
	for h in all:
		if h.leader != h:
			continue
		var line := all.filter(func(o: Hinge) -> bool: return o != h and o.leader == o and o.mates.is_empty() and o.a.type == h.a.type and h.in_line(o))
		if line.is_empty():
			continue
		line.append(h)
		if held.is_empty():
			held = ship._links_now if not ship._links_now.is_empty() else ship.links()
		var pins := {}
		for o: Hinge in line:
			for half: Array in [[o.a, o.b], [o.b, o.a]]:
				pins[half[0]] = held[half[0]]
				held[half[0]] = held[half[0]].filter(func(p: Part) -> bool: return p != half[1])
		var door := Ship.reached(h.b, held)
		held.merge(pins, true)
		if door.has(h.a):
			continue
		for o in line:
			if o == h or door.has(o.a) == door.has(o.b):
				continue
			o.leader = h
			h.mates.append(o)
			o.a.setup = h.a.setup
			for button in o.buttons:
				if not h.buttons.has(button):
					h.buttons.append(button)
		for o in h.mates:
			o.buttons = h.buttons


func of(part: Part) -> Hinge:
	for h in all:
		if h.a == part or h.b == part:
			return h
	return null


## The other half of a hinge.
func partner(part: Part) -> Part:
	var h := of(part)
	return null if h == null else h.b if h.a == part else h.a


func worked_by(button: Part) -> Array[Hinge]:
	return all.filter(func(h: Hinge) -> bool: return h.leader == h and h.buttons.has(button))


# --- Buttons ----------------------------------------------------------------------------------------

func press(button: Part, down: bool) -> void:
	if button.live.get("down", false) == down:
		return
	button.live["down"] = down
	if button.setup.does:
		_order(button, down)
		return
	var near := worked_by(button)
	if down:
		match button.setup.mode:
			"switch":
				button.setup.on = not button.setup.on
				for h in near: # several switches for one thing work like those of a staircase
					for other in h.buttons:
						if other.setup.mode == "switch":
							other.setup.on = button.setup.on
							PushButton.dress(other)
			"timer":
				button.live["left"] = PushButton.TIME
		ship.lights.pressed(button)
		pressed.emit(button)
	for h in near:
		h.leader.test = -1.0
	PushButton.dress(button)


## A button that gives a command, or that presses others by their name.
func _order(button: Part, down: bool) -> void:
	var does: String = button.setup.does
	if does == Commands.OTHER:
		for other in named(button):
			press(other, down)
	elif down and Commands.kind(does) == Commands.FLY:
		if button.setup.mode == "switch":
			button.setup.on = not button.setup.on
		elif button.setup.mode == "timer":
			button.live["left"] = PushButton.TIME
	elif down and not ship.freeze and ship.linked(button) and not Commands.order(ship, does):
		ordered.emit(button)
	if down:
		pressed.emit(button)
	PushButton.dress(button)


## The buttons that a button presses by their name.
func named(button: Part) -> Array[Part]:
	return buttons.filter(func(b: Part) -> bool: return b != button and b.setup.does != Commands.OTHER and b.setup.text == button.setup.to)


## Keeps the lamps right, and tells the ship what the buttons ask for.
func _command() -> void:
	var fly: Array[Part] = []
	for button in buttons:
		var does: String = button.setup.does
		if does == "":
			continue
		if Commands.kind(does) == Commands.FLY:
			fly.append(button)
			continue
		var lit := named(button).any(PushButton.is_on) if does == Commands.OTHER else ship.linked(button) and Commands.lit(ship, does)
		if lit != button.live.get("lit", false):
			button.live["lit"] = lit
			PushButton.dress(button)
	ship.panel = Commands.pushes(ship, fly)


# --- Every step ---------------------------------------------------------------------------------------

func step(delta: float) -> void:
	_turns.clear()
	if buttons.is_empty():
		ship.panel = [Vector3.ZERO, Vector3.ZERO, false]
		if all.is_empty():
			return
	else:
		_command()
	for button in buttons:
		if button.live.get("left", 0.0) > 0.0:
			button.live.left -= delta
			if button.live.left <= 0.0:
				PushButton.dress(button)
	# Everything on board is left behind when the ship speeds up or turns.
	_pull = _pull.lerp(-(ship.global_basis.inverse() * ship.acceleration) if ship.is_inside_tree() else Vector3.ZERO, 1.0 - exp(-12.0 * delta))
	var ended: Array[Hinge] = []
	var going := false
	for h in all:
		if h.leader != h:
			continue
		if not h.wants():
			if _sides.has(h):
				ended.append(h)
			_stuck.erase(h)
			continue
		var by := h.step(delta, _pull)
		var held := h.locked or h.blocked != null or h.weak
		_stuck[h] = _stuck.get(h, 0.0) + delta if held else 0.0
		if by == 0.0:
			if _sides.has(h):
				ended.append(h)
			continue
		going = true
		if not _sides.has(h) or _drawn != ship._revision:
			_sides[h] = _set_of(h.side)
			_part_ways()
		_turn(h, by)
	if going:
		_draw()
		_wait -= 1
	if not ended.is_empty() or (going and _wait <= 0):
		_wait = SHAPES_EVERY
		_reshape()
	for h in ended:
		_sides.erase(h)
	if not ended.is_empty():
		if _sides.is_empty():
			_come_together()
		else:
			_part_ways()
		for h in ended:
			stopped.emit(h)


## Why a hinge does not do what it is told, or "".
func trouble(h: Hinge) -> String:
	h = h.leader
	if h.locked:
		return "Both halves are also joined somewhere else, so it can't turn"
	if _stuck.get(h, 0.0) < STUCK:
		return ""
	if h.blocked:
		return "Something is in the way: %s" % Parts.DEFS[h.blocked.type].name.to_lower()
	return "It is not strong enough: give it more torque" if h.weak else ""


## The motion of the place where someone stands, as it was in the last step, or null.
func carry(point: Vector3) -> Variant:
	for t: Array in _turns:
		for part: Part in t[0]:
			if part.within(point, Astronaut.RADIUS + 0.2):
				return t[1]
	return null


## How fast the fastest hinge turns, as a share of what it can do, and where: [share, place].
func busiest() -> Array:
	var out := [0.0, Vector3.ZERO]
	for h: Hinge in _sides:
		var share := absf(h.speed) / Parts.stat(h.a.type, "fastest")
		if share > out[0]:
			out = [share, h.pin()]
	return out


static func _set_of(parts: Array[Part]) -> Dictionary:
	var out := {}
	for part in parts:
		out[part] = true
	return out


func _turn(h: Hinge, by: float) -> void:
	var t := h.turn(by)
	var here: Dictionary = _sides[h]
	for part in h.side:
		if ship.shadow:
			ship.shadow.loosen(part)
		part.xform = (t * part.xform).orthonormalized()
		if ship.blocks:
			ship.blocks.touch(part)
		if part.node:
			part.node.transform = part.xform
	for w in _welds:
		if here.has(w.a):
			w.from = t * w.from
			w.to = t * w.to
	for l in ship.latches:
		if here.has(l.a) and here.has(l.b):
			l.from = t * l.from
			l.to = t * l.to
	for i in _lines.size():
		var l := _lines[i]
		for k in range(1 if l.i >= 0 else 0, l.path.size() - (1 if l.k >= 0 else 0)):
			if here.has(_corners[i][k]):
				l.path[k] = t * l.path[k]
	h._middle = t * h._middle
	h.angle += by
	h.dress()
	for o in h.mates:
		o.angle = Hinge.angle_of(o.a, o.b)
		o.dress()
	_turns.append([here, t])


## Splits what is drawn into what moves and what stays.
func _part_ways() -> void:
	_drawn = ship._revision
	moving.clear()
	for h: Hinge in _sides:
		moving.merge(_sides[h])
	_welds = ship.welds.filter(func(w: Dictionary) -> bool: return moving.has(w.a))
	_lines.clear()
	_corners.clear()
	for l in ship.lines:
		var goes := Lines.moves_with(l, moving)
		if not goes and l.i < 0 and l.k < 0:
			goes = l.path.any(func(p: Vector3) -> bool: return moving.has(_nearest(p)))
		if goes:
			_lines.append(l)
			_corners.append(l.path.map(func(p: Vector3) -> Part: return _nearest(p)))
	ship.draw_welds()
	ship._lines_changed = true
	ship._draw_lines()


## Whether a cable or a pipe is on the move, and so not drawn by the ship.
func draws(line: Dictionary) -> bool:
	return _lines.any(func(l: Dictionary) -> bool: return is_same(l, line))


## The part that a corner of a cable goes along with.
func _nearest(point: Vector3) -> Part:
	var best: Part
	var gap := INF
	for part in ship.parts:
		var d := part._bounds_gap(part.xform.affine_inverse() * point)
		if d < gap:
			gap = d
			best = part
	return best


func _draw() -> void:
	if _beads == null:
		_beads = ship._bead_node()
		_tubes = MeshInstance3D.new()
		ship.add_child(_tubes)
	_beads.visible = not _welds.is_empty()
	if _beads.visible:
		_beads.draw(_welds)
	for l in _lines:
		if l.i >= 0:
			l.path[0] = Lines.port(l.a, l.i)[0]
		if l.k >= 0:
			l.path[-1] = Lines.port(l.b, l.k)[0]
	_tubes.mesh = null if _lines.is_empty() else Lines.mesh(_lines)


## Brings the collision shapes and the balance of the ship up to date.
func _reshape() -> void:
	ship._edit_shapes()
	for part: Part in moving:
		if part.shape_owner >= 0:
			ship.shape_owner_set_transform(part.shape_owner, part.xform)
	var before := ship.center_of_mass
	ship.balance()
	if not ship.freeze and ship.is_inside_tree(): # nothing pushed on it, so its middle stays where it was
		ship.global_position -= ship.global_basis * (ship.center_of_mass - before)


func _come_together() -> void:
	moving.clear()
	_welds = []
	_lines.clear()
	_corners.clear()
	if _beads:
		_beads.visible = false
		_tubes.mesh = null
	ship._seams.clear()
	ship._lines_changed = true
	ship.refresh()


# --- The shipyard ----------------------------------------------------------------------------------------

func warnings() -> Array[String]:
	var out: Array[String] = []
	var loose := 0
	for h in all:
		if h.leader != h:
			continue
		if Ship.reached(h.b, ship.links(h.together())).has(h.a):
			out.append("A hinge can't turn: its two halves are also joined another way")
		if h.buttons.is_empty():
			loose += 1
	if loose > 0:
		out.append("%d hinge(s) without a cable to a button" % loose)
	elif not all.is_empty() and not source:
		out.append("No power for the hinges: add a core or a reactor")
	var idle := buttons.filter(func(p: Part) -> bool: return p.setup.does == "" and worked_by(p).is_empty() and ship.lights.worked_by(p).is_empty()).size()
	if idle > 0:
		out.append("%d button(s) not wired to a hinge or a light" % idle)
	var dead := ship.parts.filter(func(p: Part) -> bool: return (p.type == "screen" or (p.type == "button" and Commands.is_command(p.setup.does))) and not ship.linked(p)).size()
	if dead > 0:
		out.append("%d button(s) or screen(s) of the controls without a way to the core: put their panel on the seat, or lay a cable" % dead)
	return out
