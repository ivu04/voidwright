class_name Starters
extends RefCounted
## The ships a player can begin with. WhiteShips puts them together, which is slow, so the game
## loads them ready-made from ships/. Below are the tools for laying their cables and pipes.

const NAMES := ["Kestrel", "Talon", "Mole", "Meridian"]
const SMALL := 3 # that many of them fit into the ship printer

static var _plans := {} # index -> blueprint


static func make(index: int) -> Ship:
	var s := Ship.new()
	s.load_blueprint(blueprint(index))
	s.refresh()
	return s


static func blueprint(index: int) -> Array:
	if not _plans.has(index):
		_plans[index] = JSON.parse_string(FileAccess.get_file_as_string(baked(index)))
	return _plans[index].duplicate(true)


## Where a ship lies ready-made, see tests/bake_ships.gd.
static func baked(index: int) -> String:
	return "res://ships/white-%s.json" % (NAMES[index] as String).to_lower()


# --- Tools ------------------------------------------------------------------------

static func _add(s: Ship, type: String, x: Vector3, y: Vector3, z: Vector3, at: Vector3, size := Vector3.ZERO) -> void:
	s.add_part(Part.create(type, Transform3D(Basis(x, y, z), at), size))


## A straight beam whose middle line runs from `a` to `b`.
static func _bar(s: Ship, a: Vector3, b: Vector3, up := Vector3.UP) -> void:
	var z := (b - a).normalized()
	if absf(z.dot(up)) > 0.95:
		up = Vector3.BACK
	var x := up.cross(z).normalized()
	_add(s, "beam", x, z.cross(x), z, (a + b) / 2.0, Vector3(0, 0, a.distance_to(b)))


static func _put(s: Ship, type: String, at: Vector3, degrees := Vector3.ZERO) -> Part:
	s.add_part(Part.create(type, Transform3D(Basis.from_euler(degrees * PI / 180.0), at)))
	return s.parts[-1]


## A hard point whose back lies at `at` and that looks towards `out`, with a device on it.
static func _mount(s: Ship, type: String, at: Vector3, out: Vector3, up := Vector3.UP) -> Part:
	if absf(out.dot(up)) > 0.9:
		up = Vector3.BACK
	var point := Transform3D(Basis.looking_at(out, up), at + out * 0.18)
	s.add_part(Part.create("hardpoint", point))
	var made := s.parts[-1]
	s.add_part(Part.create(type, Parts.mounted(type, point)), false)
	return made


## A cable or pipe between two parts. It is laid once the ship is complete, see _connect().
static func _lay(jobs: Array, kind: String, a: Part, b: Part) -> void:
	jobs.append([kind, a, b])


## Lays the cables and pipes through the beams, each between the ports that are closest
## to each other and still free.
static func _connect(s: Ship, jobs: Array) -> void:
	var router := Router.new(s)
	for job: Array in jobs:
		if job[0] == "branch":
			_branch(s, router, job[1], job[2])
			continue
		var kind: String = job[0]
		var a: Part = job[1]
		var b: Part = job[2]
		var best := []
		var least := INF
		for i in Parts.PORTS[a.type].size():
			for k in Parts.PORTS[b.type].size():
				if not (_fits(a, i, kind) and _fits(b, k, kind) and s.port_free(a, i) and s.port_free(b, k)):
					continue
				var d: float = Lines.port(a, i)[0].distance_to(Lines.port(b, k)[0])
				if d < least:
					least = d
					best = [i, k]
		assert(not best.is_empty(), "no free port")
		var over: Array[Vector3] = []
		if job.size() > 3:
			over = job[3]
		s.add_line(Lines.make(kind, a, best[0], b, best[1], router.between(kind, a, best[0], b, best[1], over)))
	s.wired = true


## A pipe from a part to the nearest spot on the pipes that end at one of the others.
static func _branch(s: Ship, router: Router, part: Part, others: Array) -> void:
	var port: Vector3 = Lines.port(part, 0)[0]
	var end := []
	for l in s.lines:
		if l.kind != "pipe" or not (others.has(l.a) or others.has(l.b)):
			continue
		var there := Lines.branch(l, port, port + Vector3.UP * 0.01)
		if end.is_empty() or port.distance_to(there[3]) < port.distance_to(end[3]):
			end = there
	s.add_line(Lines.between("pipe", [part, 0], end, router.leg("pipe", Lines.port(part, 0), [end[3], Vector3.ZERO], [part])))


## On a hard point, two ports are for cables and two for pipes, so that a chain can go on.
static func _fits(part: Part, port: int, kind: String) -> bool:
	return Parts.takes(part.type, port, kind) and (part.type != "hardpoint" or (port < 2) == (kind == "cable"))


## Runs a cable and a pipe through a row of hard points.
static func _chain(jobs: Array, head: Part, tank: Part, points: Array) -> void:
	for i in points.size():
		_lay(jobs, "cable", points[i - 1] if i > 0 else head, points[i])
		_lay(jobs, "pipe", points[i - 1] if i > 0 else tank, points[i])
