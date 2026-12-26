class_name Items
extends RefCounted
## Everything that can lie in a slot: the tools, and ore by the kilogram.

const DEFS := {
	"laser": {"name": "Laser", "stack": 1, "tool": Tools.LASER, "models": ["laser"]},
	"hammer": {"name": "Pickaxe", "stack": 1, "tool": Tools.HAMMER, "models": ["pickaxe"]},
	"pistol": {"name": "Pistol", "stack": 1, "tool": Tools.PISTOL, "models": ["pistol", "pistol_slide"]},
	"welder": {"name": "Welder", "stack": 1, "tool": Tools.WELDER, "models": ["welder"]},
	"wiretool": {"name": "Wire tool", "stack": 1, "tool": Tools.WIRE, "models": ["wiretool"]},
	"pipetool": {"name": "Pipe tool", "stack": 1, "tool": Tools.PIPE, "models": ["pipetool"]},
	"paintgun": {"name": "Paint gun", "stack": 1, "tool": Tools.PAINT, "models": ["paintgun"]},
	"grinder": {"name": "Grinder", "stack": 1, "tool": Tools.GRINDER, "models": ["grinder", "grinder_disc"]},
	"ore_iron": {"name": "Iron ore", "stack": 50, "ore": true},
	"ore_copper": {"name": "Copper ore", "stack": 50, "ore": true},
	"ore_ice": {"name": "Ice", "stack": 50, "ore": true},
	"ore_uranium": {"name": "Uranium ore", "stack": 50, "ore": true},
	"ore_silicon": {"name": "Silicon", "stack": 50, "ore": true},
	"ore_salt": {"name": "Salt", "stack": 50, "ore": true},
	"ore_nickel": {"name": "Nickel ore", "stack": 50, "ore": true},
	"ore_titanium": {"name": "Titanium ore", "stack": 50, "ore": true},
	"ore_gold": {"name": "Gold ore", "stack": 50, "ore": true},
	"ore_platinum": {"name": "Platinum ore", "stack": 50, "ore": true},
	# Devices, for survival mode. What they cost is in Market.
	"part_core": {"name": "Core", "stack": 5, "part": "core"},
	"part_seat": {"name": "Seat", "stack": 5, "part": "seat"},
	"part_reactor": {"name": "Reactor", "stack": 5, "part": "reactor"},
	"part_thruster": {"name": "Engine", "stack": 5, "part": "thruster"},
	"part_heavy": {"name": "Large engine", "stack": 1, "part": "heavy"},
	"part_huge": {"name": "Extra large engine", "stack": 1, "part": "huge"},
	"part_cold": {"name": "Cold gas thruster", "stack": 20, "part": "cold"},
	"part_nozzle_point": {"name": "Pipe hard point", "stack": 20, "part": "nozzle_point"},
	"part_dock": {"name": "Connector", "stack": 5, "part": "dock"},
	"part_jet": {"name": "Maneuvering", "stack": 10, "part": "jet"},
	"part_gyro": {"name": "Gyro", "stack": 5, "part": "gyro"},
	"part_tank": {"name": "Fuel tank", "stack": 5, "part": "tank"},
	"part_crate": {"name": "Storage", "stack": 5, "part": "crate"},
	"part_hardpoint": {"name": "Hard point", "stack": 20, "part": "hardpoint"},
	"part_access": {"name": "Access port", "stack": 10, "part": "access"},
	"part_drill": {"name": "Mining drill", "stack": 5, "part": "drill"},
	"part_grinder": {"name": "Ship grinder", "stack": 5, "part": "grinder"},
	"part_cannon": {"name": "Autocannon", "stack": 5, "part": "cannon"},
	"part_railgun": {"name": "Railgun", "stack": 5, "part": "railgun"},
	"part_cannon_swivel": {"name": "Swivel autocannon", "stack": 5, "part": "cannon_swivel"},
	"part_railgun_swivel": {"name": "Swivel railgun", "stack": 5, "part": "railgun_swivel"},
	"part_laser_swivel": {"name": "Swivel laser", "stack": 5, "part": "laser_swivel"},
	"part_pdc": {"name": "Autocannon PDC", "stack": 5, "part": "pdc"},
	"part_pdc_rail": {"name": "Railgun PDC", "stack": 5, "part": "pdc_rail"},
	"part_targeter": {"name": "Targeting computer", "stack": 5, "part": "targeter"},
	"part_barrel": {"name": "Barrel hinge", "stack": 10, "part": "barrel"},
	"part_ram": {"name": "Ram hinge", "stack": 5, "part": "ram"},
	"part_point": {"name": "Small hard point", "stack": 20, "part": "point"},
	"part_button": {"name": "Button", "stack": 20, "part": "button"},
	"part_light_bar": {"name": "Light bar", "stack": 20, "part": "light_bar"},
	"part_light_round": {"name": "Round light", "stack": 20, "part": "light_round"},
	"part_light_square": {"name": "Square light", "stack": 20, "part": "light_square"},
	"part_beacon": {"name": "Beacon", "stack": 20, "part": "beacon"},
	"part_antenna": {"name": "Long antenna", "stack": 10, "part": "antenna"},
	"part_panel": {"name": "Control panel", "stack": 10, "part": "panel"},
	"part_panel_bend": {"name": "Angled panel", "stack": 20, "part": "panel_bend"},
	"part_screen": {"name": "Screen", "stack": 10, "part": "screen"},
	"part_laser": {"name": "Ship laser", "stack": 5, "part": "laser"},
	# Components, which a refinery makes of ore. The models are in models/components.glb.
	"comp_steel": {"name": "Steel plate", "stack": 100, "comp": true},
	"comp_girder": {"name": "Steel girder", "stack": 100, "comp": true},
	"comp_bolts": {"name": "Bolts", "stack": 100, "comp": true},
	"comp_tube": {"name": "Steel tube", "stack": 100, "comp": true},
	"comp_wire": {"name": "Copper wire", "stack": 100, "comp": true},
	"comp_coil": {"name": "Copper coil", "stack": 50, "comp": true},
	"comp_bearing": {"name": "Bearing", "stack": 50, "comp": true},
	"comp_motor": {"name": "Electric motor", "stack": 50, "comp": true},
	"comp_circuit": {"name": "Circuit board", "stack": 50, "comp": true},
	"comp_computer": {"name": "Computer", "stack": 50, "comp": true},
	"comp_sensor": {"name": "Sensor", "stack": 50, "comp": true},
	"comp_pane": {"name": "Glass pane", "stack": 50, "comp": true},
	"comp_cell": {"name": "Power cell", "stack": 50, "comp": true},
	"comp_heat": {"name": "Reactor cell", "stack": 50, "comp": true},
	"comp_coolant": {"name": "Coolant", "stack": 50, "comp": true},
	"comp_nozzle": {"name": "Engine nozzle", "stack": 50, "comp": true},
	"comp_armor": {"name": "Armor plate", "stack": 50, "comp": true},
	"comp_lens": {"name": "Laser lens", "stack": 50, "comp": true},
	"comp_rail": {"name": "Magnet rail", "stack": 50, "comp": true},
	"comp_capacitor": {"name": "Capacitor", "stack": 50, "comp": true},
	# What is found in the storage rooms of other stations. The models are in models/loot.glb.
	"card_supply": {"name": "Supply card", "stack": 1, "loot": true},
	"card_assay": {"name": "Assay card", "stack": 1, "loot": true},
	"card_impound": {"name": "Impound card", "stack": 1, "loot": true},
	"mod_jets": {"name": "Jet booster", "stack": 1, "loot": true, "about": "your suit jets are stronger while you carry it"},
	"mod_magnet": {"name": "Ore magnet", "stack": 1, "loot": true, "about": "loose ore comes to you from further away while you carry it"},
	"mod_laser": {"name": "Laser cell", "stack": 1, "loot": true, "about": "your hand laser cuts wider and faster while you carry it"},
	"data_core": {"name": "Data core", "stack": 5, "loot": true},
	"whisky": {"name": "Earth whisky", "stack": 10, "loot": true},
	"meteorite": {"name": "Meteorite", "stack": 5, "loot": true},
}
const TOOLS := ["laser", "hammer", "pistol", "welder", "wiretool", "pipetool", "paintgun", "grinder"]

static var pictures := {} # id -> Texture2D, once they are drawn
static var _lumps := {} # id -> Mesh


static func is_ore(id: String) -> bool:
	return DEFS[id].has("ore")


## Which tool this is, or Tools.NONE.
static func tool(id: String) -> int:
	return DEFS[id].get("tool", Tools.NONE) if DEFS.has(id) else Tools.NONE


static func title(id: String) -> String:
	return DEFS[id].name


## "12 kg", "x3", or nothing for a single thing.
static func amount(id: String, count: int) -> String:
	return "%d kg" % count if is_ore(id) else "x%d" % count if count > 1 else ""


static func meshes(id: String) -> Array:
	if is_ore(id):
		return [_lump(id)]
	if DEFS[id].has("part"):
		return [Parts.model(DEFS[id].part)]
	if DEFS[id].has("comp"):
		return [Looks.mesh("components", id)]
	if DEFS[id].has("loot"):
		return [Looks.mesh("loot", id)]
	return DEFS[id].models.map(func(name: String) -> Mesh: return Looks.mesh("tools", name))


## A broken piece of ore, a bit less than a metre across: a few lumps grown together.
static func _lump(id: String) -> Mesh:
	if not _lumps.has(id):
		var dice := RandomNumberGenerator.new()
		dice.seed = hash(id)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		for i in 5:
			var size := 0.34 if i == 0 else dice.randf_range(0.16, 0.24)
			var solid := Convex.from_box(AABB(-Vector3.ONE, Vector3.ONE * 2.0))
			const FACES := 18
			for k in FACES: # spread evenly, then shaken a little
				var y := 1.0 - (k + 0.5) * 2.0 / FACES
				var way := Vector3(cos(k * 2.4) * sqrt(1.0 - y * y), y, sin(k * 2.4) * sqrt(1.0 - y * y))
				way = (way + Vector3(dice.randfn(), dice.randfn(), dice.randfn()) * 0.22).normalized()
				solid = solid.clip(Plane(way, size * dice.randf_range(0.8, 1.05)))
			var start := points.size()
			solid.add_triangles(points, normals)
			var shift := Vector3.ZERO if i == 0 else Vector3(dice.randfn(), dice.randfn(), dice.randfn()).normalized() * 0.27
			for k in range(start, points.size()):
				points[k] += shift
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = normals
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		m.surface_set_material(0, Ore.solid(Ore.KINDS.find(id)).material())
		_lumps[id] = m
	return _lumps[id]
