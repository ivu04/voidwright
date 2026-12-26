class_name Crew
extends RefCounted
## Whoever sits in the seat of a ship that is not yours. They wear the colours of their
## faction, never get up, and slump in their straps once the ship can no longer be flown.
## Part.pilot of the seat holds the faction, or nothing for an empty seat, and Part.slain whether a
## hit on the seat killed them, see Ship._hurt_device(). The ship itself is none the worse for that.

const SUITS := {"red": [Color(0.86, 0.20, 0.16), Color(0.30, 0.10, 0.10)], "blue": [Color(0.20, 0.42, 0.90), Color(0.12, 0.18, 0.34)],
	"orange": [Color(0.95, 0.52, 0.14), Color(0.32, 0.20, 0.10)], "green": [Color(0.36, 0.62, 0.34), Color(0.14, 0.24, 0.15)], "sand": [Color(0.86, 0.76, 0.56), Color(0.32, 0.27, 0.19)], "teal": [Color(0.20, 0.66, 0.66), Color(0.10, 0.25, 0.27)]} # what the suit and the cloth in its joints are tinted with
const MODELS := ["body", "thigh", "shin", "upper", "fore", "hand_l", "hand_r"]
const VISIBLE := 220.0 # metres
const LIFE := 20.0 # hit points that the seat may lose before whoever sits in it dies
const PLACE := Vector3(0, 0, -0.1) # in the seat, as for the player, see Astronaut

static var _bodies := {}


## Puts someone in a seat, or takes them out with "".
static func seat(ship: Ship, part: Part, side: String) -> void:
	part.pilot = side if SUITS.has(side) else ""
	part.slain = false
	if part.node:
		dress(part, ship.answers(part))


## Shows who sits in a seat. `awake` is whether the seat still flies the ship.
static func dress(part: Part, awake: bool) -> void:
	var body: MeshInstance3D = part.node.get_node_or_null("pilot")
	if part.pilot.is_empty():
		if body:
			body.free()
		return
	if body == null:
		body = MeshInstance3D.new()
		body.name = "pilot"
		body.position = PLACE
		body.visibility_range_end = VISIBLE
		part.node.add_child(body)
	body.mesh = mesh(part.pilot, awake and not part.slain)


## A person in a seat, as one mesh. Putting it together is slow, so tests/bake_ships.gd does
## it once.
static func mesh(side: String, awake := true) -> ArrayMesh:
	var key := [side, awake]
	if not _bodies.has(key):
		var looks := {}
		for model: String in MODELS:
			var from := Looks.mesh("astronaut", model)
			for i in from.get_surface_count():
				looks[from.surface_get_material(i).resource_name] = from.surface_get_material(i)
		var out: ArrayMesh = load(baked(awake)).duplicate()
		for i in out.get_surface_count():
			var name := out.surface_get_name(i)
			var look: Material = looks[name]
			if name == "tex_suit" or name.begins_with("tex_cloth"):
				look = look.duplicate()
				look.albedo_color = SUITS[side][0 if name == "tex_suit" else 1]
			out.surface_set_material(i, look)
		_bodies[key] = out
	return _bodies[key]


## Gets everybody ready ahead, also as they float out of a wreck, because a fight is a bad moment for it.
static func warm() -> void:
	for side: String in Factions.SIDES: # not the visitors of a station, they come in peace
		for awake: bool in [true, false]:
			mesh(side, awake)


static func baked(awake: bool) -> String:
	return "res://ships/crew-%s.res" % ("awake" if awake else "asleep")


static func build(awake: bool) -> ArrayMesh:
	var tools := {} # material name -> SurfaceTool
	var add := func(model: String, at: Transform3D) -> void:
		var from := Looks.mesh("astronaut", model)
		for i in from.get_surface_count():
			var name := from.surface_get_material(i).resource_name
			if not tools.has(name):
				tools[name] = SurfaceTool.new()
			tools[name].append_from(from, i, at)
	var lean := Transform3D() if awake else Transform3D(Basis(Vector3.BACK, 0.16) * Basis(Vector3.RIGHT, -0.42), Vector3(0.05, 0, 0.02))
	add.call("body", lean)
	for m: float in [-1.0, 1.0]:
		var thigh := Transform3D(Basis(Vector3.RIGHT, 1.45) * Basis(Vector3.BACK, 0.0 if awake else m * 0.12), Astronaut.HIP * Vector3(m, 1, 1))
		add.call("thigh", thigh)
		add.call("shin", thigh * Transform3D(Basis(Vector3.RIGHT, -1.4 if awake else -1.15 - m * 0.1), Vector3(0, -Astronaut.THIGH, 0)))
		var shoulder := lean * (Astronaut.SHOULDER * Vector3(m, 1, 1))
		var hand := Vector3(m * 0.3, 0.0, -0.3) if awake else shoulder + Vector3(m * 0.05, -0.36, -0.30 + m * 0.05)
		var arm := Astronaut.arm(shoulder, hand, m)
		add.call("upper", arm[0])
		add.call("fore", arm[1])
		add.call("hand_l" if m < 0.0 else "hand_r", arm[2])
	var out := ArrayMesh.new()
	for name: String in tools:
		tools[name].commit(out)
		out.surface_set_name(out.get_surface_count() - 1, name)
		out.surface_set_material(out.get_surface_count() - 1, null)
	return out
