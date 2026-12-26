class_name Beams
extends Node3D
## The beams of ship lasers and mining drills: what they burn, and how they look.
## A drill also draws in ore, see Loot.

const REACH := {"laser": 220.0, "drill": 14.0}
const WIDTH := {"laser": 0.3, "drill": 0.6} # radius of the cut
const DAMAGE := {"laser": 90.0, "drill": 80.0}
const DEVICE_DAMAGE := {"laser": 16.0, "drill": 10.0}
const COLOR := {"laser": Color(0.35, 0.75, 1.0), "drill": Color(1.0, 0.45, 0.15)}
const EVERY := 3 # physics steps between burns
const SUCK := 16.0 # metres from the mouth of a drill
const SIDEWAYS := 0.55 # cosine of how far to the side it still pulls

var intakes: Array[Dictionary] = [] # drills that are sucking: {"at", "dir", "v", "stores", "quiet"}, quiet if it is not the player's
var _guns := {} # Part -> {"ship", "rod", "spot", "sparks", "on", "wait", "last_ship", "last_at"}
static var _looks := {}


## Called while a gun is on, once a step.
func fire(flight: Flight, from: Vector3, dir: Vector3, ship: Ship, gun: Part) -> void:
	if not _guns.has(gun) or _guns[gun].ship != ship:
		_guns[gun] = _make(ship, Swivel.kind(gun.type))
	var kind := Swivel.kind(gun.type)
	var g: Dictionary = _guns[gun]
	g.on = 2
	var found := flight.first_hit(from, dir, REACH[kind], ship.get_rid())
	var length: float = found.get("t", REACH[kind])
	var end := from + dir * length
	if kind == "drill":
		var stores: Array[Inventory] = []
		for crate in ship.crates_for(gun):
			stores.append(crate.store)
		intakes.append({"at": from, "dir": dir, "v": Astronaut._velocity_at(ship, from), "stores": stores, "quiet": ship != flight.flown()})
	flight.snip(from, dir, length, 0.05, ship.get_rid())
	_draw(g, ship, from, end, not found.is_empty())
	if found.is_empty():
		g.last_ship = null
		return
	g.wait -= 1
	if g.wait > 0:
		return
	g.wait = EVERY
	var target: Ship = found.ship
	if target.has_meta("npc") and ship == flight.flown():
		flight.encounters.struck(target)
	var at := target.to_local(end + dir * 0.03)
	var points := PackedVector3Array()
	if is_instance_valid(g.last_ship) and g.last_ship == target:
		var gap: float = g.last_at.distance_to(at)
		if gap < 3.0: # one line, not a row of dots
			var count := ceili(gap / WIDTH[kind])
			for i in range(1, count):
				points.append(g.last_at.lerp(at, float(i) / count))
	points.append(at)
	g.last_ship = target
	g.last_at = at
	if flight.shielded(target, end, ship == flight.flown()):
		return
	target.cut_soon(points, DAMAGE[kind], DEVICE_DAMAGE[kind], WIDTH[kind])


## Called at the start of every step: what was not fired in the last one goes dark.
func step() -> void:
	intakes.clear()
	for gun: Part in _guns.keys():
		var g: Dictionary = _guns[gun]
		if not is_instance_valid(g.ship) or not is_instance_valid(g.rod):
			_guns.erase(gun)
			continue
		g.on -= 1
		if g.on <= 0:
			g.rod.visible = false
			g.spot.visible = false
			g.sparks.emitting = false
			g.last_ship = null
			g.wait = 0


## Whether a beam is on for one of the guns of this ship.
func on_ship(ship: Ship) -> bool:
	return ship != null and _guns.values().any(func(g: Dictionary) -> bool: return g.on > 0 and is_same(g.ship, ship))


func clear() -> void:
	_guns.clear() # the nodes belong to the ships
	intakes.clear()


static func _glow(color: Color) -> StandardMaterial3D:
	if not _looks.has(color):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color.lerp(Color.WHITE, 0.35)
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 5.0
		_looks[color] = m
	return _looks[color]


static func _make(ship: Ship, type: String) -> Dictionary:
	var color: Color = COLOR[type]
	var rod := MeshInstance3D.new()
	var tube := CylinderMesh.new()
	tube.top_radius = 0.045 if type == "laser" else 0.03
	tube.bottom_radius = tube.top_radius
	tube.height = 1.0
	tube.radial_segments = 8
	tube.material = _glow(color)
	rod.mesh = tube
	rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var spot := OmniLight3D.new()
	spot.light_color = color
	spot.light_energy = 3.0
	spot.omni_range = 5.0
	var sparks := CPUParticles3D.new()
	var bit := BoxMesh.new()
	bit.size = Vector3.ONE * 0.04
	bit.material = _glow(Color(1.0, 0.5, 0.2))
	sparks.mesh = bit
	sparks.emitting = false
	sparks.local_coords = false
	sparks.amount = 36
	sparks.lifetime = 0.5
	sparks.spread = 180.0
	sparks.gravity = Vector3.ZERO
	sparks.initial_velocity_min = 1.0
	sparks.initial_velocity_max = 6.0
	for node: Node3D in [rod, spot, sparks]:
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # it moves with the ship, and its length jumps
		ship.add_child(node)
	return {"ship": ship, "rod": rod, "spot": spot, "sparks": sparks, "on": 0, "wait": 0, "last_ship": null, "last_at": Vector3.ZERO}


static func _draw(g: Dictionary, ship: Ship, from: Vector3, end: Vector3, touching: bool) -> void:
	var a := ship.to_local(from)
	var b := ship.to_local(end)
	var along := b - a
	if along.length() < 0.05:
		along = Vector3.FORWARD * 0.05
	var way := along.normalized()
	var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var width := randf_range(0.85, 1.15)
	g.rod.visible = true
	g.rod.transform = Transform3D(Basis(side * width, along, side.cross(way) * width), (a + b) / 2.0)
	g.spot.visible = touching
	g.spot.position = b - way * 0.3
	g.sparks.emitting = touching
	g.sparks.position = b - way * 0.1
