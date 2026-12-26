class_name WhiteShips
extends RefCounted
## The designs of the ships a player begins with, as they are put together. All have rooms
## that keep their air, with doors. This is slow, so the game loads them ready-made, see
## Starters; after a change here they have to be made again with tests/bake_ships.gd.

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

const WHITE := Color("e9ebea")
const LIGHT := Color("b9c0c6")
const GREY := Color("4a4e54")
const ORANGE := Color("f0641e")
const YELLOW := Color("f2b51d")
const BONE := Color("d9d6cc")
const DARK := Color("26282c")
const AMBER := Color("d08a0c")


static func build(index: int) -> Ship:
	if index == 3:
		return CapitalShip.build() # has its lights already
	var ship: Ship = [kestrel, talon, mole][index].call()
	ShipLights.fit(ship)
	return ship


static func _yard(half_width: float, floor_y: float) -> TightYard:
	var f := TightYard.new(half_width, floor_y)
	f.outside = [WHITE, 0]
	f.inside = [LIGHT, 0]
	f.trim = [GREY, 1]
	f.weld = 0.04
	return f


## A short beam on the outside of the hull, with a device on it that looks outwards.
static func _pad(f: TightYard, type: String, m: float, y: float, z: float) -> Part:
	f.stick(Vector3(m * (f.w + 0.2), y - 0.4, z), Vector3(m * (f.w + 0.2), y + 0.4, z))
	return f.mount(type, Vector3(m * (f.w + 0.3), y + f.level, z), X * m)


## The long antenna for the radio, lying over the roof so that the ship gets no taller: on a short
## post, pointing forwards. `foot` is on top of a beam.
static func antenna(f: FrameYard, foot: Vector3) -> void:
	f.bar(foot, foot + Y * 0.5)
	lock_antenna(f, foot + Y * 0.35, -Z)


## The same on the side of an upright beam that is there already.
static func lock_antenna(f: FrameYard, at: Vector3, way: Vector3) -> void:
	var point := f.add("point", Transform3D(Basis.looking_at(way, Y), at + way * 0.115))
	f.add("antenna", Parts.mounted("antenna", point.xform))


## A console on the bracket of a seat: the chat, how the ship is doing, and buttons that fly it.
## `extra` are the four that depend on the ship: two in the middle on top, two at the far right,
## each [command, text, colour]. Without `wings` it is only the part in the middle.
static func console(f: FrameYard, seat: Part, extra: Array, wings := true) -> void:
	var low := _lock(f, "panel", seat, Vector3.ZERO)
	_lock(f, "screen", low, Vector3(0.4, 0, 0)).setup = PanelScreen.clean({"show": "chat"})
	_lock(f, "screen", low, Vector3(-0.4, 0, 0)).setup = PanelScreen.clean({"show": "ship"})
	_button(f, low, Vector3(0.1, 0.1, 0), extra[0])
	_button(f, low, Vector3(-0.1, 0.1, 0), extra[1])
	_button(f, low, Vector3(0.1, -0.1, 0), ["full", "FULL", 2])
	_button(f, low, Vector3(-0.1, -0.1, 0), ["cut", "CUT", 0])
	if not wings:
		return
	var left := _lock(f, "panel_bend", low, Vector3(0.6, 0, 0)) # the pilot's left, panels look back at them
	var right := _lock(f, "panel_bend", low, Vector3(-0.6, 0, 0))
	var far_left := _lock(f, "panel_bend", left, Vector3(0, 0.1, 0))
	var far_right := _lock(f, "panel_bend", right, Vector3(0, 0.1, 0))
	_button(f, left, Vector3(0.1, 0, 0), ["left", "LEFT", 6])
	_button(f, left, Vector3(-0.1, 0, 0), ["turn_left", "TURN L", 5])
	_button(f, far_left, Vector3(0.1, 0, 0), ["forward", "FWD", 6])
	_button(f, far_left, Vector3(-0.1, 0, 0), ["back", "BACK", 6])
	_button(f, right, Vector3(0.1, 0, 0), ["turn_right", "TURN R", 5])
	_button(f, right, Vector3(-0.1, 0, 0), ["right", "RIGHT", 6])
	_button(f, far_right, Vector3(0.1, 0, 0), extra[2])
	_button(f, far_right, Vector3(-0.1, 0, 0), extra[3])


static func _lock(f: FrameYard, type: String, on: Part, point: Vector3) -> Part:
	return f.add(type, Panels.place(type, on, point))


static func _button(f: FrameYard, on: Part, point: Vector3, does: Array) -> void:
	_lock(f, "button", on, point).setup = PushButton.clean({"does": does[0], "text": does[1], "color": does[2], "mode": "hold"})


# --- Mole --------------------------------------------------------------------------

## Its hull, as in WEDGE.
const SHELL := [[-3.2, 0.6, 0.15, -0.6, 0.21, 0.18, 0.18, 0.15], [-1.1, 1.35, 1.3, -1.1, 0.63, 0.54, 0.48, 0.4],
	[0.5, 1.45, 1.5, -1.15, 0.7, 0.6, 0.48, 0.4], [3.45, 1.05, 1.3, -1.15, 0.49, 0.42, 0.42, 0.35]]


## A small miner, the least that can do the work: one drill at the bow, a cabin with the crate
## behind the seat, and the machines in two pods beside it. Its door is at the stern and folds down
## into stairs. The first ship in survival mode.
static func mole() -> Ship:
	const FLOOR := -0.65
	const DOOR := 3.35
	const OUT := 2.75 # the middle of a pod
	const SHELF := -0.55
	const SWEPT := Vector3(0, 0, 0.6) # how far the pods lie back
	var f := TightYard.new(1.2, 0.0)
	f.weld = 0.035
	f.fine = true
	var white := [[BONE, 1], [BONE, 1]]
	var dark := [[DARK, 1], [DARK, 1]]
	var yellow := [[AMBER, 1], [AMBER, 1]]
	f.outside = dark[0]
	f.inside = [LIGHT, 0]
	f.trim = [GREY, 1]
	var none := [[1.0, ""]]
	var pane := [[0.06, "plate"], [0.94, "glass"], [1.0, "plate"]]
	f.hull(_rows(SHELL), {"skip": {1: [1, 2, 6, 7]}, "skin": {[0, 0]: pane, [1, 0]: pane, [7, 0]: pane}, "coats": _paint(white, white, dark)})
	f.wall(_section(SHELL[0]), SHELL[0][0], -Z, [], "plate", dark)
	_stern(f, SHELL[-1], FLOOR, dark)

	# The cabin.
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(0.7 * m, FLOOR - 0.2, -1.7), Vector3(0.7 * m, FLOOR - 0.2, 3.25))
	for z: float in [-1.6, -0.6, 0.4, 1.6, 2.4]:
		f.bar(Vector3(-1.0, FLOOR - 0.2, z), Vector3(1.0, FLOOR - 0.2, z))
	var solid := []
	for piece: Array in [[-1.8, 0.0, 0.8], [0.0, 1.8, 1.1], [1.8, DOOR - 0.1, 0.85]]:
		solid.append(f.slab("plate", Vector3(-piece[2], FLOOR - 0.1, piece[0]), Vector3(piece[2], FLOOR, piece[1]), Y, [f.inside, f.inside]))
	f.bar(Vector3(-0.5, FLOOR + 0.1, -0.6), Vector3(0.5, FLOOR + 0.1, -0.6))
	f.bar(Vector3(0.15, FLOOR + 0.1, 1.6), Vector3(1.05, FLOOR + 0.1, 1.6))
	f.level = FLOOR
	var seat := f.stand("seat", Vector3(0, 0.2, -0.6))
	console(f, seat, [["dampers", "DAMP", 3], ["storage", "CARGO", 4], ["lights", "LIGHTS", 1], ["fire", "DRILL", 0]], false)
	var crate := f.stand("crate", Vector3(0.6, 0.2, 1.6))
	f.level = 0.0

	# The pods, with the machines on a shelf, and what joins them to the cabin.
	var pod := [[-2.7, 0.1, -0.12, -0.32, 0.04, 0.04, 0.04, 0.04], [-0.9, 0.42, 0.45, -0.62, 0.17, 0.17, 0.17, 0.17], [0.75, 0.7, 1.0, -0.9, 0.3, 0.3, 0.3, 0.3],
		[3.3, 0.7, 1.0, -0.9, 0.3, 0.3, 0.3, 0.3], [3.8, 0.62, 0.9, -0.8, 0.27, 0.27, 0.27, 0.27]]
	var engines := []
	var gas := []
	var access: Part
	var reactor: Part
	var tank: Part
	var core: Part
	for m: float in [1.0, -1.0]:
		var port := m < 0.0 # the side with the access port
		var first := f.ship.parts.size()
		f.hull(_rows(pod, OUT * m), {"open": [0], "skin": {[6, 2]: [[0.631, "plate"], [0.925, ""], [1.0, "plate"]]} if port else {}, "coats": _paint(white, dark, dark)})
		f.slab("plate", Vector3((OUT - 0.1) * m, -0.32, -2.8), Vector3((OUT + 0.1) * m, -0.12, -2.7), -Z, yellow)
		f.wall(_section(pod[4], OUT * m), pod[4][0], Z, [], "plate", dark)
		f.bar(Vector3(OUT * m, -0.1, -0.85), Vector3(OUT * m, -0.25, 0.78))
		f.bar(Vector3((OUT - 0.6) * m, -0.3, 0.78), Vector3((OUT + 0.6) * m, -0.3, 0.78))
		f.bar(Vector3((OUT - 0.35) * m, -0.1, -0.8), Vector3((OUT + 0.35) * m, -0.1, -0.8))
		for z: float in [1.4, 2.3, 2.95]:
			f.bar(Vector3((OUT - 0.65) * m, SHELF, z), Vector3((OUT + 0.7) * m, SHELF, z))
			f.bar(Vector3((OUT - 0.6) * m, -0.6, z), Vector3((OUT - 0.6) * m, 0.7, z))
		for h: float in [0.44, -0.3]:
			f.bar(Vector3((OUT - 0.55) * m, h, 3.8), Vector3((OUT + 0.55) * m, h, 3.8))
			engines.append(f.mount("thruster", Vector3(OUT * m, h, 3.9), Z))
		f.panel(Vector3(3.13 * m, 0.85, 1.7), Vector3(3.13 * m, 0.85, 3.75), Vector3(3.95 * m, 1.8, 3.2), Vector3(3.95 * m, 1.8, 3.8), Vector3(m, -0.75, 0), [[1.0, "plate"]], 0.0, 0.1, yellow)
		if port:
			f.slab("plate", Vector3(3.45 * m, -0.6, 2.36), Vector3(3.55 * m, -0.41, 3.11), X * m, dark)
			f.slab("plate", Vector3(3.45 * m, 0.33, 2.36), Vector3(3.55 * m, 0.7, 3.11), X * m, dark)
			access = f.access(Vector3(3.55 * m, -0.04, 2.735), X * m)
		_leg(f, 3.05 * m, -0.45, -0.8, [1.4, 2.3], dark, AMBER) # below the beam at the edge of the pod
		f.bar(Vector3(3.35 * m, 0.45, 1.4), Vector3(3.6 * m, 0.45, 1.4))
		f.bar(Vector3(3.35 * m, SHELF, 1.4), Vector3(3.35 * m, 0.45, 1.4))
		gas += _jets(f, Vector3(3.7 * m, 0.45, 1.5), [0.0])
		if port:
			reactor = f.put("reactor", Vector3(-OUT, 0.05, 1.65))
		else:
			tank = f.put("tank", Vector3(OUT, -0.03, 1.85))
			core = f.put("core", Vector3(OUT, -0.05, 2.97))
		f.move(first, SWEPT)
		# Swept spars between it and the cabin, with a skin.
		for z: float in [0.8, 1.4, 2.3, 2.95]:
			var side: float = _between(SHELL, z)[1] - 0.1
			f.bar(Vector3(side * m, -0.65, z), Vector3(side * m, 0.75, z))
			for h: float in [SHELF, 0.55]:
				f.bar(Vector3(side * m, h, z), Vector3((OUT - 0.6) * m, h, z) + SWEPT)
		first = f.ship.parts.size()
		for up: float in [1.0, -1.0]:
			var y := 0.65 * up
			f.panel(Vector3(1.05 * m, y, 0.65), Vector3(1.05 * m, y, 3.1), Vector3(2.15 * m, y, 0.65) + SWEPT, Vector3(2.15 * m, y, 3.1) + SWEPT, Y * up, [[1.0, "plate"]], 0.0, 0.1, white if up > 0.0 else dark)
		solid.append_array(f.ship.parts.slice(first))
		f.panel(Vector3(1.35 * m, 0.65, 0.65), Vector3(2.1 * m, 0.65, 0.65) + SWEPT, Vector3(1.35 * m, -0.65, 0.65), Vector3(2.1 * m, -0.65, 0.65) + SWEPT, Vector3(0.8 * m, 0, -1), [[1.0, "plate"]], 0.0, 0.1, dark)
		f.panel(Vector3(1.1 * m, 0.65, 3.1), Vector3(2.1 * m, 0.65, 3.1) + SWEPT, Vector3(1.1 * m, -0.65, 3.1), Vector3(2.1 * m, -0.65, 3.1) + SWEPT, Vector3(-0.6 * m, 0, 1), [[1.0, "plate"]], 0.0, 0.1, dark)

	for h: float in [-0.35, -0.2, -0.05]:
		f.bar(Vector3(-0.5, h, -3.2), Vector3(0.5, h, -3.2))
	f.bar(Vector3(0, -0.4, -3.0), Vector3(0, FLOOR - 0.2, -1.7))
	engines.push_front(f.mount("drill", Vector3(0, -0.2, -3.3), -Z))

	for m: float in [1.0, -1.0]:
		_leg(f, 0.7 * m, -0.75, -1.15, [-1.6, -1.0], dark, AMBER)
		if m > 0.0:
			f.bar(Vector3(-1.25, -0.3, -2.3), Vector3(1.25, -0.3, -2.3))
		gas += _jets(f, Vector3(1.35 * m, -0.3, -2.3), [0.0])
	f.bar(Vector3(0, 1.2, 3.3), Vector3(0, 1.85, 3.3))
	lock_antenna(f, Vector3(0, 1.74, 3.3), -Z)
	_stairs(f, Transform3D(Basis(), Vector3(0, FLOOR, DOOR)), yellow, 1.7)

	f.cable(seat, core)
	f.cable(core, reactor)
	f.chain(reactor, tank, engines)
	f.branches(tank, gas)
	f.pipe(crate, tank)
	f.pipe(crate, access)
	f.pipe(crate, seat)
	_hang(f, solid)
	return f.finish()


# --- Kestrel ----------------------------------------------------------------------

## Its hull and one of its two booms, as in WEDGE.
const BODY := [[-8.0, 0.24, -0.15, -0.51, 0.1, 0.07, 0.1, 0.07], [-4.6, 0.95, 0.5, -0.9, 0.55, 0.385, 0.5, 0.35],
	[-2.2, 1.3, 1.6, -1.1, 0.75, 0.525, 0.7, 0.49], [0.6, 1.3, 1.548, -1.1259, 0.75, 0.525, 0.7, 0.49], [3.2, 1.3, 1.5, -1.15, 0.75, 0.525, 0.7, 0.49], [5.4, 0.95, 1.25, -1.2, 0.5, 0.35, 0.45, 0.315]]
const BOOM := [[-5.0, 0.15, 0.08, -0.22, 0.05, 0.05, 0.05, 0.05], [-1.2, 0.75, 0.75, -0.8, 0.25, 0.25, 0.25, 0.25],
	[1.2, 1.0787, 1.0995, -1.0713, 0.3596, 0.3596, 0.3596, 0.3596], [3.4, 1.38, 1.42, -1.32, 0.46, 0.46, 0.46, 0.46], [6.0, 1.38, 1.42, -1.32, 0.46, 0.46, 0.46, 0.46]]


## A gunship: a cabin with a long nose, and a boom on each side with a large engine at its end, two
## guns at its front and the machines inside. Its door is at the stern and folds down into stairs.
static func kestrel() -> Ship:
	const FLOOR := -0.7
	const DOOR := 5.3
	const SWEPT := Vector3(0, 0, 1.3) # how far the booms lie back
	const OUT := 4.6 # the middle of a boom
	const HIGH := 0.05 # and of its engine
	const SHELF := -0.75
	var f := TightYard.new(1.2, 0.0)
	f.weld = 0.05
	f.fine = true
	var white := [[BONE, 1], [BONE, 1]]
	var dark := [[DARK, 1], [DARK, 1]]
	var orange := [[ORANGE, 1], [ORANGE, 1]]
	f.outside = dark[0]
	f.inside = [LIGHT, 0]
	f.trim = [GREY, 1]
	var pane := [[0.1, "plate"], [0.93, "glass"], [1.0, "plate"]]
	f.hull(_rows(BODY), {"open": [0], "skip": {2: [1, 2, 6, 7]}, "coats": _paint(white, white, dark),
		"skin": {[0, 1]: pane, [1, 1]: pane, [7, 1]: pane}})
	f.wall(_section(BODY[1], 0.0), -4.6, Z, [], "plate", [[DARK, 0], [DARK, 0]])
	f.slab("plate", Vector3(-0.24, -0.51, -8.1), Vector3(0.24, -0.15, -8.0), -Z, dark)
	_stern(f, BODY[-1], FLOOR, dark)

	# The cabin.
	for z: float in [-3.2, -1.9, -0.75, 0.6, 1.8, 3.0, 4.2]:
		f.bar(Vector3(-1.0, FLOOR - 0.2, z), Vector3(1.0, FLOOR - 0.2, z))
	var solid := []
	for piece: Array in [[-3.2, -2.2, 0.85], [-2.2, 0.6, 1.0], [0.6, 3.2, 1.0], [3.2, DOOR - 0.1, 0.8]]:
		solid.append(f.slab("plate", Vector3(-piece[2], FLOOR - 0.1, piece[0]), Vector3(piece[2], FLOOR, piece[1]), Y, [f.inside, f.inside]))
	for h: float in [0.1, 0.3]:
		f.bar(Vector3(-0.5, FLOOR + h, -1.9), Vector3(0.5, FLOOR + h, -1.9))
	for z: float in [1.8, 3.0]:
		f.bar(Vector3(0.2, FLOOR + 0.1, z), Vector3(1.05, FLOOR + 0.1, z))
	f.level = FLOOR
	var seat := f.stand("seat", Vector3(0, 0.4, -1.9))
	console(f, seat, [["dampers", "DAMP", 3], ["storage", "CARGO", 4], ["lights", "LIGHTS", 1], ["fire", "FIRE", 0]], false)
	var crate := f.stand("crate", Vector3(0.55, 0.2, 1.8))
	var core := f.stand("core", Vector3(0.55, 0.2, 3.0))
	f.level = 0.0
	# A ridge along the roof.
	for z: float in [-0.75, 1.8, 3.0]:
		f.bar(Vector3(-0.8, 1.38, z), Vector3(0.8, 1.38, z))
	f.hull(_rows([[-1.9, 0.35, 1.72, 1.5, 0.1, 0.05, 0.0, 0.0], [-0.6, 0.5, 2.0, 1.5, 0.2, 0.1, 0.0, 0.0], [4.4, 0.35, 1.75, 1.3, 0.1, 0.05, 0.0, 0.0]]),
		{"open": [0, 1], "skin": {[4, -1]: [[1.0, ""]]}, "coats": _paint(dark, dark, dark)})
	f.slab("plate", Vector3(-0.35, 1.5, -2.0), Vector3(0.35, 1.72, -1.9), -Z, dark)
	f.slab("plate", Vector3(-0.35, 1.3, 4.4), Vector3(0.35, 1.75, 4.5), Z, dark)

	var engines := []
	var access: Part
	var reactors := []
	var tanks := []
	var lines := [[], []]
	var gas := [[], []]
	for side in 2:
		var m: float = [1.0, -1.0][side]
		# The boom.
		var first := f.ship.parts.size()
		f.hull(_rows(BOOM, OUT * m), {"open": [0, 4], "coats": _paint(white, dark, dark),
			"skin": {} if side == 0 else {[6, 3]: [[0.058, "plate"], [0.342, ""], [1.0, "plate"]]}})
		f.slab("plate", Vector3((OUT - 0.15) * m, -0.22, -5.1), Vector3((OUT + 0.15) * m, 0.08, -5.0), -Z, dark)
		for z: float in [1.9, 2.8, 3.6, 4.05, 4.5]:
			var half: float = _between(BOOM, z)[1]
			f.bar(Vector3((OUT - half + 0.15) * m, SHELF, z), Vector3((OUT + half - 0.15) * m, SHELF, z))
		f.bar(Vector3(OUT * m, SHELF - 0.1, 1.7), Vector3(OUT * m, SHELF - 0.1, 4.7))
		reactors.append(f.put("reactor", Vector3((OUT - 0.49) * m, -0.15, 4.0)))
		tanks.append(f.put("tank", Vector3((OUT + 0.52) * m, -0.23, 4.0)))
		if side == 0:
			tanks.append(f.put("tank", Vector3(OUT * m, -0.23, 2.35)))
		else:
			reactors.append(f.put("reactor", Vector3(OUT * m, -0.15, 2.35)))
		var spots: Array[Vector2] = []
		for h: float in [-0.7, 0.0, 0.7]:
			f.bar(Vector3((OUT - 1.2) * m, HIGH + h, 4.9), Vector3((OUT + 1.2) * m, HIGH + h, 4.9))
			for x: float in [-0.7, 0.0, 0.7]:
				spots.append(Vector2(x, h))
		for x: float in [-1.22, -0.35, 0.35, 1.22]:
			f.bar(Vector3(OUT * m + x, -0.85, 4.9), Vector3(OUT * m + x, 0.95, 4.9))
		engines.append(f.heavy(Vector3(OUT * m, HIGH, 5.0), spots))
		for z: float in [0.6, 1.8, 3.0, 4.2]:
			var half: float = _between(BOOM, z)[1] - 0.1
			var last := z if z < 4.0 else 4.41 # clear of the access port
			f.bar(Vector3((OUT - half) * m, -0.75, z), Vector3((OUT - half) * m, 0.7, z))
			f.bar(Vector3((OUT + half) * m, -0.85, last), Vector3((OUT + half) * m, 0.9, last))
			f.bar(Vector3((OUT - half) * m, 0.6, z), Vector3((OUT + half) * m, 0.6, last))
		f.move(first, SWEPT)
		# What joins it to the cabin: swept spars above and below, with a skin.
		for up: float in [1.0, -1.0]:
			var a0 := Vector3(1.05 * m, 0.25 + 0.4 * up, -0.9)
			var a1 := Vector3(1.05 * m, 0.25 + 0.4 * up, 4.4)
			var b0 := Vector3(3.7 * m, 0.1 + 0.3 * up, 0.5) + SWEPT
			var b1 := Vector3(3.45 * m, 0.1 + 0.3 * up, 4.8) + SWEPT
			var a := a0.lerp(a1, 0.51)
			var b := Vector3(3.7 * m, b0.y, 1.8) + SWEPT
			first = f.ship.parts.size()
			f.panel(a0, a, b0, b, Vector3(0, up, 0), [[1.0, "plate"]], 0.0, 0.1, white if up > 0.0 else dark)
			f.panel(a, a1, a.lerp(b, 0.9057), b1, Vector3(0, up, 0), [[1.0, "plate"]], 0.0, 0.1, white if up > 0.0 else dark)
			solid.append_array(f.ship.parts.slice(first))
			for t: float in [0.012, 0.986]:
				var from := a0.lerp(a1, t)
				var to := b0.lerp(b1, t)
				var near := from.lerp(to, ((_between(BODY, from.z)[1] - 0.1) * m - from.x) / (to.x - from.x))
				var far := from.lerp(to, ((OUT - _between(BOOM, to.z - SWEPT.z)[1] + 0.1) * m - from.x) / (to.x - from.x))
				f.bar(near - Y * 0.1 * up, far - Y * 0.1 * up)
		for t: float in [0.35, 0.7]: # what holds the front spars together, and a second pair behind them
			var low := Vector3(1.2 * m, -0.05, -0.87).lerp(Vector3((OUT - 0.85) * m, -0.1, 0.52) + SWEPT, t)
			f.bar(low, low + Y * 0.62)
			low += Z * 0.55
			f.bar(low, low + Y * 0.62)
		for up: float in [1.0, -1.0]:
			f.bar(Vector3(1.2 * m, 0.25 + 0.3 * up, -0.35), Vector3((OUT - 0.95) * m, 0.1 + 0.2 * up, 1.1) + SWEPT)
		f.bar(Vector3(1.2 * m, -0.9, -0.35), Vector3(1.2 * m, 0.95, -0.35))
		for z: float in [-0.75, 0.6, 1.8, 3.0, 4.2]:
			var x: float = _between(BODY, z)[1] - 0.1
			f.bar(Vector3(x * m, -0.9, z), Vector3(x * m, 0.95, z))
			f.bar(Vector3(0.9 * m, -0.9, z), Vector3(x * m, -0.9, z))
			if z < 0.0:
				continue
			for up: float in [1.0, -1.0]:
				f.bar(Vector3(x * m, 0.25 + 0.3 * up, z), Vector3((OUT - _between(BOOM, z)[1] + 0.1) * m, 0.1 + 0.2 * up, z) + SWEPT)
		var edge := Vector3(1.1 * m, 0, -1)
		f.facet(Vector3(1.3 * m, 0.65, -0.9), Vector3(1.3 * m, -0.15, -0.9), Vector3(3.75 * m, 0.4, 0.5) + SWEPT, edge, 0.1, dark)
		f.facet(Vector3(1.3 * m, -0.15, -0.9), Vector3(3.75 * m, 0.4, 0.5) + SWEPT, Vector3(3.75 * m, -0.2, 0.5) + SWEPT, edge, 0.1, dark)
		f.panel(Vector3(1.12 * m, 0.64, 4.45), Vector3(3.25 * m, 0.42, 5.96), Vector3(1.12 * m, -0.14, 4.45), Vector3(3.25 * m, -0.18, 5.96), Vector3(-0.708 * m, 0, 1), [[1.0, "plate"]], 0.0, 0.1, dark)
		first = f.ship.parts.size()
		# Fins and wings, which go through the skin to the beams.
		f.panel(Vector3(5.30 * m, 1.15, 3.3), Vector3(5.30 * m, 1.15, 5.9), Vector3(6.30 * m, 3.4, 5.2), Vector3(6.30 * m, 3.4, 6.6), Vector3(m, -0.48, 0), [[1.0, "plate"]], 0.0, 0.1, orange)
		f.bar(Vector3(5.43 * m, -0.5, 1.8), Vector3(5.70 * m, -0.5, 3.1))
		f.panel(Vector3(5.65 * m, -0.45, 1.6), Vector3(5.65 * m, -0.45, 4.85), Vector3(7.60 * m, -0.7, 3.9), Vector3(7.60 * m, -0.7, 4.84), Vector3(0.125 * m, 1, 0), [[1.0, "plate"]], 0.0, 0.1, orange)
		# A gun on each side of the boom, on a pod of its own.
		for way: float in [1.0, -1.0]:
			var x := OUT + 1.2 * way
			f.lean = true
			var pod := [[-0.9, 0.4, 0.05, -0.75, 0.12, 0.12, 0.12, 0.12, x], [0.35, 0.325, -0.025, -0.675, 0.0975, 0.0975, 0.0975, 0.0975, OUT + 0.95 * way], [1.6, 0.25, -0.1, -0.6, 0.075, 0.075, 0.075, 0.075, OUT + 0.7 * way]]
			f.hull(pod.map(func(at: Array) -> Array: return [at[0], _section(at, at[8] * m)]), {"open": [2], "coats": _paint(dark, dark, dark)})
			f.lean = false
			for part: Part in f.ship.parts.slice(-40): # slivers beside the beams, which only break
				if part.type == "triangle" and part.size.x < 0.06:
					f.ship.remove_part(part)
			f.wall(_section(pod[0], x * m), pod[0][0], -Z, [], "plate", dark)
			f.bar(Vector3((x - 0.3) * m, -0.35, -0.9), Vector3((x + 0.3) * m, -0.35, -0.9))
			lines[side].append(f.mount("cannon", Vector3(x * m, -0.35, -1.0), -Z))
		for h: float in [-0.15, -0.55]:
			f.bar(Vector3((OUT - 1.3) * m, h, -0.4), Vector3((OUT + 1.3) * m, h, -0.4))
		for way: float in [1.0, -1.0]:
			f.bar(Vector3((OUT + 0.75 * way) * m, -0.7, -0.4), Vector3((OUT + 0.75 * way) * m, 0.65, -0.4))
		for z: float in [0.25, 0.6, 0.95]:
			f.bar(Vector3((OUT - 1.15) * m, -0.35, z), Vector3((OUT + 1.15) * m, -0.35, z))
		_leg(f, 5.20 * m, -0.75, -1.2, [3.6, 4.5], dark, ORANGE)
		for spot: Array in [[5.3, 0.82, 2.88], [5.7, 0.86, 5.3]]:
			f.bar(Vector3(spot[0] * m, spot[1], spot[2]), Vector3(6.2 * m, spot[1], spot[2]))
			gas[side] += _jets(f, Vector3(6.3 * m, spot[1], spot[2]), [0.0])
		if side == 1:
			f.slab("plate", Vector3(-6.08, -0.86, 3.55), Vector3(-5.98, -0.25, 4.29), -X, dark)
			f.slab("plate", Vector3(-6.08, 0.49, 3.55), Vector3(-5.98, 0.96, 4.29), -X, dark)
			access = f.access(Vector3(-6.08, 0.12, 3.92), -X)
		f.move(first, SWEPT)
		# The front wings, which the guns fire below, and what else is on the nose.
		f.bar(Vector3(0.62 * m, 0.0, -5.6), Vector3(0.96 * m, 0.0, -3.9))
		f.panel(Vector3(0.7 * m, 0.05, -5.7), Vector3(0.7 * m, 0.05, -3.8), Vector3(2.3 * m, 0.25, -4.5), Vector3(2.3 * m, 0.25, -3.8), Vector3(-0.125 * m, 1, 0), [[1.0, "plate"]], 0.0, 0.1, orange)
		_leg(f, 0.6 * m, -0.8, -1.0, [-3.2, -2.3], dark, ORANGE)
		if side == 0:
			f.bar(Vector3(-0.75, -0.1, -6.4), Vector3(0.75, -0.1, -6.4))
		f.bar(Vector3(0.3 * m, 0.05, -6.3), Vector3(0.3 * m, -0.65, -6.3))
		gas[side] += _jets(f, Vector3(0.85 * m, -0.1, -6.4), [-0.28, 0.0, 0.28])
	f.bar(Vector3(0, 1.4, 4.3), Vector3(0, 2.35, 4.3)) # the antenna lies along the ridge
	lock_antenna(f, Vector3(0, 2.25, 4.3), -Z)
	_stairs(f, Transform3D(Basis(), Vector3(0, FLOOR, DOOR)), orange, 1.7)

	f.cable(seat, core)
	f.cable(core, reactors[0])
	f.cable(reactors[0], reactors[1])
	f.cable(reactors[1], reactors[2])
	f.pipe(tanks[0], tanks[1])
	f.pipe(tanks[1], tanks[2])
	for side in 2:
		var tank: Part = tanks[side * 2]
		f.chain(reactors[side], tank, lines[side])
		f.cable(reactors[side], engines[side][4])
		f.pipe(tank, engines[side][4])
		f.branches(tank, gas[side])
	f.pipe(crate, tanks[1])
	f.pipe(crate, access)
	f.pipe(crate, seat)
	_hang(f, solid)
	return f.finish()


# --- Talon ------------------------------------------------------------------------

const DECK := -0.3 # how high its floor is
## Its flat hull: [z, half width, top, bottom, what the upper corners lose, what the lower ones lose].
const WEDGE := [[-5.2, 0.9, 0.38, -0.3, 0.275, 0.15, 0.29, 0.13], [-2.4, 2.1, 1.1, -0.6, 1.28, 0.7, 1.33, 0.6],
	[1.6, 3.4, 1.65, -0.85, 2.11, 1.15, 2.11, 0.95], [2.9, 3.2, 1.6, -0.85, 2.02, 1.1, 2.11, 0.95]]
## The canopy and the spine behind it.
const SPINE := [[-3.6, 0.58, 0.92, 0.6, 0.1, 0.12, 0.0, 0.0], [-2.2, 0.8, 1.85, 1.08, 0.15, 0.18, 0.0, 0.0], [-0.6, 0.82, 2.1, 1.3, 0.25, 0.3, 0.0, 0.0],
	[2.9, 0.62, 2.05, 1.2, 0.25, 0.3, 0.0, 0.0], [4.6, 0.58, 1.95, 1.15, 0.25, 0.3, 0.0, 0.0]]


## The row of numbers at a place between two rows.
static func _between(rows: Array, z: float) -> Array:
	for i in rows.size() - 1:
		if z <= rows[i + 1][0] or i == rows.size() - 2:
			var t: float = (z - rows[i][0]) / (rows[i + 1][0] - rows[i][0])
			return range(rows[i].size()).map(func(k: int) -> float: return lerpf(rows[i][k], rows[i + 1][k], t))
	return []


static func _section(row: Array, x := 0.0) -> PackedVector2Array:
	return FrameYard.outline(row[1], row[2], row[3], Vector2(row[4], row[5]), Vector2(row[6], row[7]), x)


static func _rows(rows: Array, x := 0.0) -> Array:
	return rows.map(func(row: Array) -> Array: return [row[0], _section(row, x)])


## A place on the outside of the flat hull, above or below.
static func _skin(x: float, z: float, up: bool) -> Vector3:
	var r := _between(WEDGE, z)
	var out: float = maxf(0.0, absf(x) - (r[1] - r[4 if up else 6]))
	return Vector3(x, r[2] - out * r[5] / r[4] if up else r[3] + out * r[7] / r[6], z)


## A miner that is wide and flat: two drills between two prongs at the bow, a cabin under a canopy in
## the middle, and a large engine on each side. Its door is at the stern between the engines, and
## folds down into stairs.
static func talon() -> Ship:
	var f := TightYard.new(1.2, 0.0)
	f.weld = 0.035
	f.fine = true
	var white := [[BONE, 1], [BONE, 1]] # both sides alike, as the edges show
	var dark := [[DARK, 1], [DARK, 1]]
	var orange := [[ORANGE, 1], [ORANGE, 1]]
	f.outside = dark[0]
	f.inside = [LIGHT, 0]
	f.trim = [GREY, 1]
	var none := [[1.0, ""]]
	const DOOR := 4.5 # the plane of its posts
	const OUT := 1.98 # the middle of an engine
	const HIGH := 0.32

	# The flat hull. It has no roof where the canopy is.
	f.hull(_rows(WEDGE), {"open": [0], "skip": {1: [0]}, "skin": {[0, 1]: none, [0, 2]: none}, "coats": _paint(white, dark, dark)})
	var pane := [[0.08, "plate"], [0.94, "glass"], [1.0, "plate"]]
	var spine := {[4, -1]: none}
	for k: int in [0, 1, 7]:
		spine[[k, 0]] = [[0.2, "plate"], [1.0, "glass"]]
		spine[[k, 1]] = [[0.94, "glass"], [1.0, "plate"]]
	for k: int in [2, 6]:
		spine[[k, 1]] = pane
	f.hull(_rows(SPINE), {"open": [0], "skip": {1: [0, 1, 2, 4, 6, 7], 2: [4], 3: [4], 4: [4]}, "bare": {0: [2, 3, 6, 7], 1: [3, 6]}, "skin": spine, "coats": _paint(dark, dark, dark)})
	var cuts := [-2.4, -2.2, -0.6, 1.6, 2.9]
	for m: float in [1.0, -1.0]:
		for i in 4:
			var ends := []
			for z: float in [cuts[i], cuts[i + 1]]:
				var r := _between(WEDGE, z)
				var x: float = _between(SPINE, z)[1]
				ends.append_array([Vector3(minf(x, r[1] - r[4] - 0.05) * m, r[2], z), Vector3((r[1] - r[4]) * m, r[2], z)])
			f.panel(ends[0], ends[1], ends[2], ends[3], Y, [[1.0, "plate"]], 0.0, 0.1, white)

	# The cabin: floor, walls and what carries them.
	var rails := [[0.7, -2.3, -0.4], [1.2, -0.4, 2.9], [0.5, 2.9, DOOR - 0.1]] # [x, from, to]
	for rail: Array in rails:
		for m: float in [1.0, -1.0]:
			f.bar(Vector3(rail[0] * m, DECK - 0.2, rail[1]), Vector3(rail[0] * m, DECK - 0.2, rail[2]))
	f.bar(Vector3(-1.3, DECK - 0.2, -0.5), Vector3(1.3, DECK - 0.2, -0.5))
	for at: Array in [[-1.6, 0.6], [-1.2, 0.6], [0.95, 1.1], [1.6, 1.1], [2.2, 1.1], [2.8, 1.1], [3.7, 0.4]]:
		f.bar(Vector3(-at[1], DECK - 0.2, at[0]), Vector3(at[1], DECK - 0.2, at[0]))
	for m: float in [1.0, -1.0]: # out to the frames of the hull
		for z: float in [1.6, 2.8]:
			f.bar(Vector3(1.3 * m, DECK - 0.2, z), Vector3(2.0 * m, DECK - 0.2, z))
	var solid := [] # plates that hold more than themselves
	for piece: Array in [[-2.2, 0.4, 1.25], [0.4, 2.9, 1.25], [2.9, DOOR - 0.1, 0.7]]:
		solid.append(f.slab("plate", Vector3(-piece[2], DECK - 0.1, piece[0]), Vector3(piece[2], DECK, piece[1]), Y, [f.inside, f.inside]))
	for m: float in [1.0, -1.0]:
		var walls := [-2.2, -0.6, 1.6, 2.9]
		for i in 3:
			var a: Vector3 = _skin(1.25 * m, walls[i], true)
			var b: Vector3 = _skin(1.25 * m, walls[i + 1], true)
			f.panel(Vector3(a.x, DECK - 0.1, a.z), a, Vector3(b.x, DECK - 0.1, b.z), b, X * m, [[1.0, "plate"]], 0.0, 0.1, [f.inside, f.inside])
		for z: float in [-0.5, 0.95, 1.6, 2.2, 2.8]:
			f.bar(Vector3(1.15 * m, DECK, z), Vector3(1.15 * m, _skin(1.15, z, true).y - 0.2, z))
	# Long beams take the push of the engines to the bow, so that the skin does not have to.
	for m: float in [1.0, -1.0]:
		f.bar(Vector3(1.2 * m, DECK - 0.2, 2.8), Vector3(0.8 * m, -0.8, 3.25))
		f.bar(Vector3(1.2 * m, DECK - 0.2, -0.4), Vector3(1.6 * m, -0.1, -2.7))
		f.bar(Vector3(3.0 * m, 0.3, 1.5), Vector3(3.0 * m, 0.3, 4.8))
		f.bar(Vector3(1.4 * m, 1.45, 1.5), Vector3(1.4 * m, 1.45, 4.8))
		f.bar(Vector3(1.05 * m, 0.95, -0.5), Vector3(1.4 * m, 1.45, 1.5))
	for h: float in [0.1, 0.3]:
		f.bar(Vector3(-0.5, DECK + h, -1.2), Vector3(0.5, DECK + h, -1.2))
	f.level = DECK
	var seat := f.stand("seat", Vector3(0, 0.4, -1.2))
	console(f, seat, [["dampers", "DAMP", 3], ["storage", "CARGO", 4], ["lights", "LIGHTS", 1], ["fire", "DRILL", 0]], false)
	f.level = 0.0

	# Engine housings, and slopes that lead the hull over to them.
	var housing := [[3.0, 1.28, 1.75, -1.1, 0.3, 0.3, 0.3, 0.3], [4.9, 1.28, 1.75, -1.1, 0.3, 0.3, 0.3, 0.3], [6.0, 1.28, 1.62, -0.98, 0.3, 0.3, 0.3, 0.3]]
	var engines := []
	var reactors := []
	var tanks := []
	var crates := []
	var brains := []
	for m: float in [1.0, -1.0]:
		var gap := {} if m < 0.0 else {[2, 0]: [[0.279, "plate"], [0.668, ""], [1.0, "plate"]]} # for the access port
		f.hull(_rows(housing, OUT * m), {"open": [2], "skin": gap, "coats": _paint(white, dark, dark)})
		f.wall(_section(housing[0], OUT * m), 3.0, -Z, [], "plate", dark)
		for up: bool in [true, false]:
			var s := 1.0 if up else -1.0
			var tall := 1.75 if up else -1.1
			var from := -0.2 if up else 0.5
			var near := _skin(1.5 * m, from, up)
			var far := _skin(2.2 * m, from, up)
			var top_near := Vector3(1.0 * m, tall, 3.0)
			var top_far := Vector3(2.96 * m, tall, 3.0)
			var corner := Vector3(3.26 * m, tall - 0.3 * s, 3.0)
			var coats: Array = white if up else dark
			f.facet(near, far, top_far, Vector3(0, s, -0.2), 0.1, coats)
			f.facet(near, top_far, top_near, Vector3(0, s, -0.2), 0.1, coats)
			f.facet(far, top_far, corner, Vector3(m, s, -0.3), 0.1, coats)
			f.facet(far, corner, Vector3(3.26 * m, 0.5 if up else 0.1, 3.0), Vector3(m, 0.3 * s, -0.3), 0.1, coats)
			f.facet(near, top_near, Vector3(0.8 * m, 1.6 if up else -0.85, 3.0), Vector3(-m, 0.5 * s, 0), 0.1, coats)
			for line: Array in [[near, top_near + X * m * 0.2], [far, top_far - X * m * 0.2]]:
				var down := Vector3(0, -0.1 * s, 0)
				f.bar(line[0].lerp(line[1], 0.04) + down, line[1] + down)
		# Machines inside, on two shelves.
		for z: float in [3.6, 4.2]:
			for h: float in [-0.8, 0.45]:
				f.bar(Vector3(0.9 * m, h, z), Vector3(3.06 * m, h, z))
		for h: float in [-0.8, 0.45]:
			for x: float in [0.8, 3.16]:
				f.bar(Vector3(x * m, h, 3.2), Vector3(x * m, h, 4.8))
		reactors.append(f.put("reactor", Vector3(1.45 * m, -0.2, 3.9)))
		tanks.append(f.put("tank", Vector3(2.5 * m, -0.28, 3.9)))
		brains.append(f.put("gyro", Vector3(1.45 * m, 0.95, 3.9)))
		brains.append(f.put("gyro" if m > 0.0 else "core", Vector3(2.45 * m, 0.95, 3.9)))
		var spots: Array[Vector2] = []
		for h: float in [-0.75, 0.0, 0.75]:
			f.bar(Vector3(0.9 * m, HIGH + h, 4.9), Vector3(3.06 * m, HIGH + h, 4.9))
			for x: float in [-0.75, 0.0, 0.75]:
				spots.append(Vector2(x, h))
		engines.append(f.heavy(Vector3(OUT * m, HIGH, 5.0), spots))
		# Fins and wings, which go through the skin to the beams.
		f.panel(Vector3(2.86 * m, 1.65, 3.5), Vector3(2.86 * m, 1.65, 5.9), Vector3(3.6 * m, 3.2, 5.6), Vector3(3.6 * m, 3.2, 6.8), Vector3(m, -0.48, 0), [[1.0, "plate"]], 0.0, 0.1, orange)
		f.panel(Vector3(3.1 * m, 0.4, 1.7), Vector3(3.1 * m, 0.4, 5.5), Vector3(4.9 * m, 0.1, 4.5), Vector3(4.9 * m, 0.1, 5.5), Vector3(0.17 * m, 1, 0), [[1.0, "plate"]], 0.0, 0.1, dark)
		# Ore, in the thick of the wings.
		for z: float in [0.95, 2.2]:
			f.bar(Vector3(1.25 * m, -0.37, z), Vector3(2.2 * m, -0.37, z))
			crates.append(f.put("crate", Vector3(1.85 * m, 0.23, z)))
	f.slab("plate", Vector3(3.26, -0.8, 3.53), Vector3(3.36, 0.54, 4.27), X, dark)
	f.slab("plate", Vector3(3.26, 1.28, 3.53), Vector3(3.36, 1.45, 4.27), X, dark)
	var access := f.access(Vector3(3.36, 0.91, 3.9), X)
	f.bar(Vector3(0, 1.8, 4.3), Vector3(0, 2.4, 4.3)) # the antenna lies along the spine
	lock_antenna(f, Vector3(0, 2.28, 4.3), -Z)
	_stairs(f, Transform3D(Basis(), Vector3(0, DECK, DOOR)), orange)
	f.panel(Vector3(-0.33, 1.95, DOOR + 0.1), Vector3(0.33, 1.95, DOOR + 0.1), Vector3(-0.455, 1.8, DOOR + 0.1), Vector3(0.455, 1.8, DOOR + 0.1), Z, [[1.0, "plate"]], 0.0, 0.1, dark)
	f.slab("plate", Vector3(-0.6, -0.95, DOOR + 0.1), Vector3(0.6, DECK - 0.2, DOOR + 0.2), Z, dark)
	f.slab("plate", Vector3(-0.6, -0.95, 2.9), Vector3(0.6, -0.8, DOOR + 0.1), -Y, dark)

	# The bow: two prongs, and the drills between them.
	for h: Array in [[-5.1, 0.04, 0.8], [-3.7, 0.1, 1.6], [-2.6, 0.1, 1.9]]:
		f.bar(Vector3(-h[2], h[1], h[0]), Vector3(h[2], h[1], h[0]))
	var gas := [[], []]
	for m: float in [1.0, -1.0]:
		var claw := [[-7.1, 0.12, 0.0, -0.22, 0.05, 0.05, 0.05, 0.05, 0.92], [-5.85, 0.34, 0.26, -0.38, 0.17, 0.17, 0.12, 0.12, 1.14]]
		var arm := [[-5.85, 0.36, 0.28, -0.4, 0.17, 0.17, 0.12, 0.12, 1.14], [-2.4, 0.5, 0.62, -0.5, 0.25, 0.25, 0.18, 0.18, 1.75], [-0.6, 0.35, 0.5, -0.25, 0.17, 0.17, 0.12, 0.12, 2.25]]
		for part: Array in [[claw, _paint(orange, orange, dark)], [arm, _paint(white, dark, dark)]]:
			f.hull(part[0].map(func(r: Array) -> Array: return [r[0], _section(r, r[8] * m)]), {"open": [0, 1, 2], "coats": part[1]})
		f.wall(_section(claw[0], 0.92 * m), -7.1, -Z, [], "plate", dark)
		f.wall(_section(arm[0], 1.14 * m), -5.85, -Z, [], "plate", dark)
		f.bar(Vector3(1.1 * m, -0.06, -6.6), Vector3(1.2 * m, -0.06, -5.0))
		f.bar(Vector3(1.2 * m, -0.06, -5.0), Vector3(1.7 * m, 0.0, -2.7))
	var devices := []
	for x: float in [0.36, -0.36]:
		devices.append(f.mount("drill", Vector3(x, 0.04, -5.2), -Z))

	# Feet, and the thrusters that turn and brake the ship.
	for m: float in [1.0, -1.0]:
		_leg(f, 0.6 * m, -0.4, -0.7, [-2.4, -1.6], dark, ORANGE)
		_leg(f, 2.86 * m, -0.7, -1.0, [4.2, 4.9], dark, ORANGE) # below the beam at the edge of the housing
		var bow := Vector3(2.18 * m, 0.0, -4.0)
		f.bar(Vector3(1.4 * m, 0.0, -4.0), Vector3(2.08 * m, 0.0, -4.0))
		gas[0] += _jets(f, bow, [-0.28, 0.0, 0.28])
		var stern := Vector3(3.46 * m, 1.0, 5.4)
		f.bar(Vector3(3.2 * m, 1.0, 4.95), Vector3(3.4 * m, 1.0, 4.95))
		f.bar(Vector3(3.2 * m, 0.55, 4.95), Vector3(3.42 * m, 0.96, 4.95))
		gas[1] += _jets(f, stern, [0.0])

	var core: Part = brains[3]
	f.cable(seat, core)
	f.cable(core, reactors[1])
	f.cable(reactors[1], reactors[0])
	f.chain(reactors[1], tanks[1], devices)
	for i in 2:
		f.cable(reactors[i], engines[i][4])
		f.pipe(tanks[i], engines[i][4])
		f.branches(tanks[i], gas[i])
	f.pipe(tanks[0], tanks[1])
	for i in crates.size():
		f.pipe(crates[i], crates[i - 1] if i > 0 else tanks[0])
	f.pipe(crates[0], seat)
	f.pipe(crates[-1], access)
	_hang(f, solid)
	return f.finish()


## Which side of a hull of eight faces gets which paint.
static func _paint(top: Array, side: Array, below: Array) -> Dictionary:
	return {0: top, 1: top, 7: top, 2: side, 6: side, 3: below, 4: below, 5: below}


## The skin hangs on the frame, and does not hold it together, except for the plates in `solid`.
static func _hang(f: FrameYard, solid: Array) -> void:
	for part in f.ship.parts:
		if part.type in ["plate", "triangle", "glass"] and not f.leaves.has(part) and not solid.has(part):
			f.loose[part] = true


## A landing leg on two posts at `ends`, from beams in the hull at the height `top` down to the foot.
## The posts stick out below the foot, so that the ship lands on them and not on an edge of the foot,
## which would bend the leg off. `skin` is where the hull ends. Returns the foot.
static func _leg(f: TightYard, x: float, top: float, skin: float, ends: Array, coats: Array, foot: Color) -> Part:
	for z: float in ends:
		f.bar(Vector3(x, top, z), Vector3(x, -2.04, z))
	f.bar(Vector3(x, -1.8, ends[0] + 0.1), Vector3(x, -1.8, ends[1] - 0.1))
	for side: float in [1.0, -1.0]:
		f.slab("plate", Vector3(x + 0.1 * side, skin, ends[0] - 0.1), Vector3(x + 0.2 * side, -1.7, ends[1] + 0.1), X * side, coats)
	for side: float in [1.0, -1.0]:
		f.slab("plate", Vector3(x + 0.1 * side, -2.0, ends[0] - 0.2), Vector3(x + 0.3 * side, -1.9, ends[1] + 0.2), -Y, [[DARK, 2], [foot, 1]])
	var middle := f.slab("plate", Vector3(x - 0.1, -2.0, ends[0] + 0.1), Vector3(x + 0.1, -1.9, ends[1] - 0.1), -Y, [[DARK, 2], [foot, 1]])
	middle.foot = 0.3 # it grips, see Feet
	return middle


## Closes a hull at its last row, around a door of _stairs() with a top of 1.7 whose sill is at the height `sill`.
static func _stern(f: TightYard, row: Array, sill: float, coats: Array) -> void:
	const HALF := 0.52
	var z: float = row[0]
	f.slab("plate", Vector3(-HALF, sill + 1.85, z), Vector3(HALF, row[2], z + 0.1), Z, coats)
	f.slab("plate", Vector3(-HALF, row[3], z), Vector3(HALF, sill - 0.2, z + 0.1), Z, coats)
	for m: float in [1.0, -1.0]:
		var edge := [Vector3((row[1] - row[4]) * m, row[2], z), Vector3(row[1] * m, row[2] - row[5], z),
			Vector3(row[1] * m, row[3] + row[7], z), Vector3((row[1] - row[6]) * m, row[3], z)]
		for i in 3:
			f.panel(Vector3(HALF * m, edge[i].y, z), edge[i], Vector3(HALF * m, edge[i + 1].y, z), edge[i + 1], Z, [[1.0, "plate"]], 0.0, 0.1, coats)


## Cold gas thrusters on a short beam along the ship: two each up, down and outwards, and one forwards
## at each of these heights. Returns their hard points.
static func _jets(f: FrameYard, at: Vector3, forward: Array) -> Array:
	var out := []
	var m := signf(at.x)
	f.bar(at - Z * 0.4, at + Z * 0.4)
	if forward.size() > 1:
		f.bar(at + Vector3(0, -0.4, -0.5), at + Vector3(0, 0.4, -0.5))
	for z: float in [-0.1, 0.25]:
		for up: float in [1.0, -1.0]:
			out.append(f.gas(at + Vector3(0, 0.1 * up, z), Y * up))
		out.append(f.gas(at + Vector3(0.1 * m, 0, z), X * m))
	for h: float in forward:
		out.append(f.gas(at + Vector3(0, h, -0.6 if forward.size() > 1 else -0.4), -Z))
	return out


## The door of the small ships: a leaf that lies in the skin of the hull, turns on two hinges at the sill
## and folds down with its steps on top. In `at` the origin is the middle of the sill between the
## posts, X leads along the sill, Y up and Z out of the ship. A button inside and one outside.
static func _stairs(f: TightYard, at: Transform3D, coats: Array, top := 1.95) -> void:
	const OPEN := 118.0
	const POST := 0.5
	var bar := func(a: Vector3, b: Vector3) -> Part: return f.bar(at * a, at * b)
	for m: float in [1.0, -1.0]:
		bar.call(Vector3(POST * m, -0.5, 0), Vector3(POST * m, top + 0.15, 0))
	bar.call(Vector3(0.1 - POST, -0.4, 0), Vector3(POST - 0.1, -0.4, 0))
	bar.call(Vector3(0.1 - POST, top + 0.05, 0), Vector3(POST - 0.1, top + 0.05, 0))
	for h: float in [-0.2, 0.0]: # the sill, which the leaf closes against
		bar.call(Vector3(-0.18, h, 0), Vector3(0.18, h, 0))
	var fixed: Array[Part] = []
	for m: float in [1.0, -1.0]:
		# The pin runs along X of a hinge, its halves along Z, and it opens towards Y.
		var a := f.add("barrel", Transform3D(at.basis * Basis(X, Z, -Y), at * Vector3(0.29 * m, -0.1475, 0)))
		a.setup = Hinge.clean("barrel", {"closed": 0.0, "open": OPEN, "torque": 1.0, "speed": 0.5, "hold": true})
		fixed.append(a)
	for a in fixed:
		f.leaves[f.add("barrel_b", Hinge.other_side("barrel", a.xform))] = fixed[0]
	var leaf := f.slab("plate", at * Vector3(-POST, 0.1, 0.1), at * Vector3(POST, top - 0.1, 0.2), at.basis.z, coats)
	f.leaves[leaf] = fixed[0]
	var frame: Variant = f.trim
	f.trim = [YELLOW, 1]
	for h: float in [0.395, 0.75, 1.1, 1.45]:
		f.leaves[bar.call(Vector3(-0.36, h, 0), Vector3(0.36, h, 0))] = fixed[0]
	f.trim = frame
	var spots := []
	for side: float in [-1.0, 1.0]:
		var out := at.basis.z * side
		var point := f.add("point", Transform3D(Basis.looking_at(out, Y), at * Vector3(POST if side < 0.0 else 0.0, 1.2 if side < 0.0 else top + 0.06, 0) + out * 0.115))
		f.add("button", Parts.mounted("button", point.xform)).setup = PushButton.clean({"mode": "timer", "text": "STAIRS", "color": 3})
		spots.append(point)
	f.cable(spots[0], fixed[0])
	f.cable(spots[1], spots[0])
	f.cable(fixed[0], fixed[1])
