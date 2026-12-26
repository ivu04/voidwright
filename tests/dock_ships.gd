extends RefCounted
## A mother ship and a small miner with connectors, for tests and pictures.

const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK


## A cold gas thruster on its pipe hard point, whose back lies at `at`.
static func gas(s: Ship, at: Vector3, out: Vector3, up := Vector3.UP) -> Part:
	if absf(out.dot(up)) > 0.9:
		up = Vector3.BACK
	var point := Transform3D(Basis.looking_at(out, up), at + out * 0.05)
	s.add_part(Part.create("nozzle_point", point))
	var made := s.parts[-1]
	s.add_part(Part.create("cold", Parts.mounted("cold", point)), false)
	return made


## Straight pipes from one tank to all of these: the first from port to port, the others branch off it.
static func pipes(s: Ship, tank: Part, port: int, points: Array) -> void:
	var none: Array[Vector3] = []
	var first := Lines.make("pipe", tank, port, points[0], 0, none)
	s.add_line(first)
	for p: Part in points.slice(1):
		var here: Vector3 = Lines.port(p, 0)[0]
		s.add_line(Lines.between("pipe", [p, 0], Lines.branch(first, here, here + Y * 0.01), none))


static func frame(s: Ship, half: Vector2, front: float, back: float, every: float) -> void:
	for m: float in [1.0, -1.0]:
		for h: float in [1.0, -1.0]:
			var from := front
			while from < back - 0.01: # no beam is longer than the workshop allows
				var to := minf(from + 8.0, back)
				Starters._bar(s, Vector3(half.x * m, half.y * h, from), Vector3(half.x * m, half.y * h, to))
				from = to
	var at := front + 0.1
	while at < back + 0.01:
		for m: float in [1.0, -1.0]:
			Starters._bar(s, Vector3(-half.x + 0.1, half.y * m, at), Vector3(half.x - 0.1, half.y * m, at))
			Starters._bar(s, Vector3(half.x * m, -half.y + 0.1, at), Vector3(half.x * m, half.y - 0.1, at))
		at += every


static func miner() -> Ship:
	var s := Ship.new()
	var jobs := []
	frame(s, Vector2(0.9, 0.9), -2.0, 2.0, 1.9)
	for k in 5:
		Starters._bar(s, Vector3(-0.8, -0.9, -1.2 + k * 0.6), Vector3(0.8, -0.9, -1.2 + k * 0.6))
	var seat := Starters._put(s, "seat", Vector3(0, -0.1, -1.1))
	var core := Starters._put(s, "core", Vector3(-0.4, -0.4, 0.2))
	var reactor := Starters._put(s, "reactor", Vector3(0.35, -0.3, 0.9))
	var tank := Starters._put(s, "tank", Vector3(-0.35, -0.38, 1.3))
	var crate := Starters._put(s, "crate", Vector3(0.0, 1.5, 1.1))
	Starters._bar(s, Vector3(-0.8, 0.9, 1.1), Vector3(0.8, 0.9, 1.1))
	Starters._put(s, "gyro", Vector3(0.45, -0.4, 0.0))
	var main := []
	for m: float in [1.0, -1.0]:
		main.append(Starters._mount(s, "thruster", Vector3(0.9 * m, 0.0, 2.0), Z))
	var drill := Starters._mount(s, "drill", Vector3(0, -1.0, -1.9), -Z)
	var dock := Starters._mount(s, "dock", Vector3(1.0, 0.0, 0.0), X)
	var points := []
	for m: float in [1.0, -1.0]:
		points.append(gas(s, Vector3(0.9 * m, 0.9, -2.0), -Z))
		points.append(gas(s, Vector3(0.9 * m, -0.9, -2.0), -Z))
		for at: float in [-1.6, 1.6]:
			points.append(gas(s, Vector3(1.0 * m, 0.9, at), X * m, Y))
			points.append(gas(s, Vector3(0.9 * m, 1.0, at), Y))
			points.append(gas(s, Vector3(0.9 * m, -1.0, at), -Y))
	Starters._lay(jobs, "cable", seat, core)
	Starters._lay(jobs, "cable", core, reactor)
	Starters._chain(jobs, core, tank, main)
	Starters._lay(jobs, "cable", core, drill)
	Starters._lay(jobs, "pipe", crate, drill)
	Starters._lay(jobs, "pipe", crate, dock)
	Starters._lay(jobs, "pipe", crate, seat)
	Starters._lay(jobs, "pipe", tank, dock) # one net for ore and propellant
	Starters._connect(s, jobs)
	pipes(s, tank, 0 if s.port_free(tank, 0) else 2 if s.port_free(tank, 2) else 3, points)
	s.set_meta("name", "Mite")
	s.refresh()
	return s


static func mother(engine := "huge") -> Ship:
	var s := Ship.new()
	var jobs := []
	const BACK := 8.0
	frame(s, Vector2(2.4, 1.44), -8.0, BACK, 3.95) # the rows of hard points for the engine lie right on it
	for k in 7: # floor
		Starters._bar(s, Vector3(-2.3, -1.44, -6.5 + k * 2.0), Vector3(2.3, -1.44, -6.5 + k * 2.0))
	for x: float in [-1.5, 0.0, 1.5]: # stringers that carry the push of the engine through the ship
		for y: float in [-1.64, 1.64]:
			Starters._bar(s, Vector3(x, y, -8.0), Vector3(x, y, 0.0))
			Starters._bar(s, Vector3(x, y, 0.0), Vector3(x, y, BACK))
		# Right behind the grid it stands on.
		Starters._bar(s, Vector3(x, -1.34, BACK - 0.3), Vector3(x, 1.34, BACK - 0.3))
		Starters._bar(s, Vector3(x, -1.44, 5.6), Vector3(x, -1.44, BACK - 0.2))
		Starters._bar(s, Vector3(x, 1.44, 4.05), Vector3(x, 1.44, BACK - 0.2))
	var seat := Starters._put(s, "seat", Vector3(0, -0.64, -6.5))
	var core := Starters._put(s, "core", Vector3(-1.2, -0.94, -4.5))
	var reactors := []
	for i in 6:
		reactors.append(Starters._put(s, "reactor", Vector3(-1.8 + i * 1.1 if i < 3 else 1.6, -0.84, 5.5 if i < 3 else 1.5 + (i - 3) * 2.0)))
	var tanks := []
	for i in 3:
		tanks.append(Starters._put(s, "tank", Vector3(-1.6, -0.92, -0.5 + i * 2.0 - 2.0)))
	var crates := []
	for i in 4:
		crates.append(Starters._put(s, "crate", Vector3(1.0, -0.84, -4.5 + i * 1.0)))
	for i in 3:
		Starters._put(s, "gyro", Vector3(0.2, -0.94, -0.5 + i * 2.0))
	# The large engine stands on a grid of beams at the back.
	var main := []
	for i in 5:
		var y := (i - 2) * 0.72
		if absf(y) < 1.4:
			Starters._bar(s, Vector3(-2.3, y, BACK - 0.1), Vector3(2.3, y, BACK - 0.1))
		for k: int in ([0, 2, 4] if engine == "huge" else [1, 2, 3]):
			if i in ([0, 2, 4] if engine == "huge" else [1, 2, 3]):
				var point := Transform3D(Basis.looking_at(Z, Y), Vector3((k - 2) * 0.72, y, BACK + 0.18))
				s.add_part(Part.create("hardpoint", point))
				main.append(s.parts[-1])
	s.add_part(Part.create(engine, Parts.mounted(engine, Transform3D(Basis.looking_at(Z, Y), Vector3(0, 0, BACK + 0.18)))), false)
	var small := []
	for m: float in [1.0, -1.0]:
		for at: float in [-7.0, 7.0]:
			small.append(Starters._mount(s, "thruster", Vector3(2.5 * m, 0 if at < 0 else 0, at * 1.129), X * m))
			small.append(Starters._mount(s, "thruster", Vector3(2.4 * m, 1.54, at), Y))
			small.append(Starters._mount(s, "thruster", Vector3(2.4 * m, -1.54, at), -Y))
		small.append(Starters._mount(s, "thruster", Vector3(2.4 * m, 0, -8.0), -Z))
	var docks := []
	for m: float in [1.0, -1.0]:
		Starters._bar(s, Vector3(2.4 * m, 0.0, -4.0), Vector3(2.4 * m, 0.0, 3.8))
		docks.append(Starters._mount(s, "dock", Vector3(2.5 * m, 0.0, 0.0), X * m))
	Starters._lay(jobs, "cable", seat, core)
	for i in 6:
		Starters._lay(jobs, "cable", reactors[i - 1] if i > 0 else core, reactors[i])
	for i in 2:
		Starters._lay(jobs, "pipe", tanks[i], tanks[i + 1])
	Starters._chain(jobs, core, tanks[0], [main[0]] + small.slice(0, 7))
	Starters._chain(jobs, core, tanks[2], small.slice(7))
	Starters._lay(jobs, "pipe", tanks[1], docks[0])
	Starters._lay(jobs, "pipe", docks[0], docks[1])
	Starters._lay(jobs, "pipe", crates[0], docks[1])
	Starters._lay(jobs, "pipe", crates[3], seat)
	Starters._connect(s, jobs)
	s.set_meta("name", "Carrack")
	s.refresh()
	return s
