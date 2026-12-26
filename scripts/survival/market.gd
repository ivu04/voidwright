class_name Market
extends RefCounted
## What things cost at the station. All the numbers of the survival economy are here.

const START_MONEY := 10500 # buys a Mole, see tests/survival_tests.gd
## $ for a kilogram. The first five are in the ground of Ceres, the others further and further out, see Belt.
const ORE := {"ore_ice": 1, "ore_iron": 2, "ore_salt": 2, "ore_silicon": 3, "ore_copper": 4,
	"ore_nickel": 6, "ore_titanium": 12, "ore_gold": 25, "ore_uranium": 30, "ore_platinum": 45}
const FINDS := {"data_core": 1500, "meteorite": 400, "whisky": 120} # the station buys these, but has none to sell
const USED := 0.5 # what a component sells for, as a share of its price
const LITRES := 20.0 # of fuel for $1
## What a refinery makes, 20 kinds: what it takes in kilograms of ore, and how many seconds. The item of each is
## "comp_" and its name. All that a working ship needs is found on Ceres; what comes from further out is only
## for armor and the big weapons.
const COMPONENTS := {
	"steel": {"time": 1.0, "ore_iron": 2},
	"girder": {"time": 1.0, "ore_iron": 3},
	"bolts": {"time": 0.5, "ore_iron": 1},
	"tube": {"time": 1.0, "ore_iron": 2},
	"wire": {"time": 0.5, "ore_copper": 2},
	"coil": {"time": 2.0, "ore_copper": 4, "ore_iron": 1},
	"bearing": {"time": 2.0, "ore_iron": 3},
	"motor": {"time": 3.0, "ore_iron": 4, "ore_copper": 5},
	"circuit": {"time": 3.0, "ore_silicon": 2, "ore_copper": 1},
	"computer": {"time": 6.0, "ore_silicon": 5, "ore_copper": 4},
	"sensor": {"time": 3.0, "ore_silicon": 3, "ore_copper": 2},
	"pane": {"time": 2.0, "ore_silicon": 4},
	"cell": {"time": 3.0, "ore_salt": 5, "ore_copper": 3},
	"heat": {"time": 5.0, "ore_salt": 8, "ore_copper": 4, "ore_iron": 2},
	"coolant": {"time": 1.5, "ore_ice": 8},
	"nozzle": {"time": 4.0, "ore_iron": 8, "ore_copper": 4},
	"armor": {"time": 2.5, "ore_iron": 6, "ore_nickel": 1},
	"lens": {"time": 8.0, "ore_silicon": 10, "ore_gold": 1},
	"rail": {"time": 8.0, "ore_copper": 8, "ore_titanium": 4},
	"capacitor": {"time": 10.0, "ore_copper": 4, "ore_uranium": 1, "ore_platinum": 1},
}
const REFINED := 1.2 # what a component sells for, next to the ore in it
const LOOSE := 1.2 # how many more components a device takes when the hangar builds it from them, next to the crafting table
const RAW := 1.5 # how much more ore everything takes when it is built straight from ore, next to the refinery
const CRAFT_TIME := 1.0 # seconds at the crafting table for each component in it
## What a device costs in cash, and the components it is made of.
const DEVICES := {
	"core": {"cash": 500, "make": {"steel": 4, "bolts": 4, "wire": 2, "circuit": 2, "computer": 2, "sensor": 1, "cell": 1}},
	"seat": {"cash": 100, "make": {"steel": 3, "tube": 2, "bolts": 2, "wire": 1}},
	"reactor": {"cash": 900, "make": {"steel": 12, "tube": 4, "bolts": 6, "wire": 3, "coil": 3, "heat": 4, "coolant": 2}},
	"thruster": {"cash": 300, "make": {"steel": 4, "tube": 3, "bolts": 3, "wire": 1, "nozzle": 1, "motor": 1, "circuit": 1}},
	"heavy": {"cash": 2400, "make": {"steel": 30, "tube": 24, "bolts": 16, "wire": 8, "coil": 4, "nozzle": 8, "motor": 8, "circuit": 4}},
	"huge": {"cash": 7000, "make": {"steel": 90, "tube": 72, "bolts": 48, "wire": 24, "coil": 12, "nozzle": 24, "motor": 24, "circuit": 12}},
	"cold": {"cash": 40, "make": {"steel": 1, "tube": 2, "bolts": 1, "wire": 1}},
	"nozzle_point": {"cash": 10, "make": {"steel": 1, "bolts": 1}},
	"dock": {"cash": 350, "make": {"steel": 12, "tube": 2, "bolts": 8, "wire": 2, "bearing": 1, "motor": 2, "circuit": 2}},
	"jet": {"cash": 100, "make": {"bolts": 2, "nozzle": 1}},
	"gyro": {"cash": 400, "make": {"steel": 2, "bearing": 4, "coil": 1, "motor": 3, "computer": 1}},
	"tank": {"cash": 160, "make": {"steel": 10, "tube": 4, "bolts": 4, "coolant": 3}},
	"crate": {"cash": 120, "make": {"steel": 6, "bolts": 4}},
	"hardpoint": {"cash": 25, "make": {"steel": 2, "bolts": 1}},
	"access": {"cash": 60, "make": {"steel": 2, "tube": 1, "bolts": 2, "wire": 1}},
	"drill": {"cash": 500, "make": {"steel": 8, "bolts": 4, "bearing": 3, "coil": 2, "motor": 3, "sensor": 1}},
	"grinder": {"cash": 700, "make": {"steel": 8, "bolts": 4, "wire": 1, "bearing": 4, "motor": 3}},
	"cannon": {"cash": 450, "make": {"steel": 4, "tube": 6, "bolts": 4, "wire": 2, "bearing": 2, "motor": 2, "circuit": 1, "armor": 3}},
	"railgun": {"cash": 900, "make": {"steel": 10, "tube": 4, "bolts": 6, "coil": 4, "circuit": 2, "coolant": 1, "rail": 3, "capacitor": 2}},
	"laser": {"cash": 800, "make": {"steel": 10, "tube": 2, "bolts": 4, "wire": 5, "coil": 4, "computer": 1, "sensor": 1, "cell": 2, "lens": 3}},
	"cannon_swivel": {"cash": 950, "make": {"steel": 7, "tube": 6, "bolts": 7, "wire": 4, "bearing": 5, "motor": 5, "circuit": 3, "sensor": 1, "armor": 3}},
	"railgun_swivel": {"cash": 1700, "make": {"steel": 14, "tube": 4, "bolts": 9, "wire": 2, "coil": 4, "bearing": 4, "motor": 4, "circuit": 4, "sensor": 1, "coolant": 1, "rail": 3, "capacitor": 2}},
	"laser_swivel": {"cash": 1500, "make": {"steel": 13, "tube": 2, "bolts": 7, "wire": 7, "coil": 4, "bearing": 3, "motor": 3, "circuit": 2, "computer": 1, "sensor": 2, "cell": 2, "lens": 3}},
	"pdc": {"cash": 1100, "make": {"steel": 8, "tube": 8, "bolts": 6, "wire": 3, "bearing": 5, "motor": 4, "circuit": 2, "sensor": 2, "armor": 5}},
	"pdc_rail": {"cash": 1700, "make": {"steel": 12, "tube": 4, "bolts": 8, "coil": 5, "bearing": 5, "motor": 4, "circuit": 3, "sensor": 2, "coolant": 1, "rail": 4, "capacitor": 3}},
	"targeter": {"cash": 900, "make": {"steel": 3, "bolts": 3, "wire": 3, "circuit": 4, "computer": 4, "sensor": 3}},
	"barrel": {"cash": 60, "make": {"steel": 1, "bolts": 1, "wire": 1, "bearing": 2}},
	"ram": {"cash": 220, "make": {"steel": 4, "tube": 6, "bolts": 4, "wire": 1, "bearing": 4, "motor": 1}},
	"point": {"cash": 5, "make": {"bolts": 1}},
	"button": {"cash": 12, "make": {"bolts": 1, "wire": 1}},
	"light_bar": {"cash": 55, "make": {"steel": 1, "bolts": 1, "wire": 1, "pane": 2}},
	"light_round": {"cash": 30, "make": {"bolts": 1, "wire": 1, "pane": 1}},
	"light_square": {"cash": 30, "make": {"bolts": 1, "wire": 1, "pane": 1}},
	"beacon": {"cash": 40, "make": {"bolts": 1, "wire": 1, "pane": 1, "circuit": 1}},
	"antenna": {"cash": 50, "make": {"steel": 1, "tube": 3, "bolts": 1, "wire": 1}},
	"panel": {"cash": 40, "make": {"steel": 1, "bolts": 3, "wire": 2}},
	"panel_bend": {"cash": 15, "make": {"bolts": 1, "wire": 1}},
	"screen": {"cash": 120, "make": {"bolts": 2, "wire": 2, "circuit": 2, "pane": 1}},
}
## The same for beams and plates, for each unit of mass. A 4 m beam is about 2.
const STRUCTURE := {
	"beam": {"cash": 15.0, "make": {"girder": 1.0, "bolts": 0.5}}, "corner": {"cash": 15.0, "make": {"girder": 1.0, "bolts": 0.5}}, "angled": {"cash": 15.0, "make": {"girder": 1.0, "bolts": 0.5}},
	"plate": {"cash": 9.0, "make": {"steel": 0.9, "bolts": 0.2}}, "triangle": {"cash": 9.0, "make": {"steel": 0.9, "bolts": 0.2}},
	"armor": {"cash": 11.0, "make": {"armor": 0.45, "bolts": 0.3}}, "glass": {"cash": 16.0, "make": {"pane": 0.7, "steel": 0.3}},
	"grate": {"cash": 9.0, "make": {"steel": 0.6, "tube": 0.3, "bolts": 0.2}},
}
const LINES := {"cash": 8, "make": {"wire": 1, "bolts": 0.5}} # each cable or pipe
## What the crafting table makes besides devices, by item.
const TOOLS := {
	"laser": {"steel": 2, "circuit": 2, "coil": 1, "cell": 2, "pane": 1},
	"hammer": {"steel": 2, "tube": 1},
	"pistol": {"steel": 2, "tube": 1, "bolts": 2, "bearing": 1},
	"welder": {"steel": 1, "tube": 1, "coil": 1, "cell": 1, "circuit": 1},
	"wiretool": {"steel": 1, "wire": 4, "motor": 1},
	"pipetool": {"steel": 1, "tube": 3, "motor": 1},
	"paintgun": {"steel": 1, "tube": 1, "motor": 1, "sensor": 1},
	"grinder": {"steel": 2, "motor": 1, "bearing": 1, "cell": 1, "circuit": 1},
}


## The item that a device is while it lies in storage.
static func item(type: String) -> String:
	return "part_" + type


## The item that a component is.
static func component(name: String) -> String:
	return "comp_" + name


## The components in one part, {name: how many}, without rounding.
static func recipe(type: String, mass: float) -> Dictionary:
	var out := {}
	if DEVICES.has(type):
		out = DEVICES[type].get("make", {}).duplicate()
	elif STRUCTURE.has(type):
		for name: String in STRUCTURE[type].make:
			out[name] = STRUCTURE[type].make[name] * mass
	return out


## What it takes to make one of an item: {id: how many}. Ore for a component, components for what
## the crafting table makes, and nothing for all else.
static func needs(id: String) -> Dictionary:
	var out := {}
	if id.begins_with("comp_"):
		for key: String in COMPONENTS[id.trim_prefix("comp_")]:
			if key != "time":
				out[key] = COMPONENTS[id.trim_prefix("comp_")][key]
		return out
	var make: Dictionary = TOOLS[id] if TOOLS.has(id) else DEVICES.get(id.trim_prefix("part_"), {}).get("make", {})
	for name: String in make:
		out[component(name)] = make[name]
	return out


## Seconds that a module of the first level is busy with one.
static func seconds(id: String) -> float:
	if id.begins_with("comp_"):
		return COMPONENTS[id.trim_prefix("comp_")].time
	return needs(id).values().reduce(func(sum: float, n: int) -> float: return sum + n, 0.0) * CRAFT_TIME


## What a ship takes, a row for each kind of part: {"type", "name", "needs", "cash", "make": {component: how many},
## "plain": {id: kg}}. "make" is not rounded, and "plain" is ore for what has no components.
static func bill(ship: Ship) -> Array[Dictionary]:
	var rows := {}
	for part in ship.parts:
		if part.type in Hinge.HALVES.values():
			continue # comes with the other half
		var type := "crate" if part.type == "chest" else part.type
		if not rows.has(type):
			rows[type] = {"type": type, "name": Parts.DEFS[type].name, "needs": 0, "cash": 0.0, "make": {}, "plain": {}}
		var row: Dictionary = rows[type]
		row.needs += 1
		if DEVICES.has(type):
			_add(row, DEVICES[type], 1.0)
		elif STRUCTURE.has(type):
			_add(row, STRUCTURE[type], part.mass())
	if not ship.lines.is_empty():
		rows["lines"] = {"type": "lines", "name": "Cables, pipes", "needs": ship.lines.size(), "cash": 0.0, "make": {}, "plain": {}}
		_add(rows.lines, LINES, ship.lines.size())
	var out: Array[Dictionary] = []
	for type: String in ["beam", "corner", "angled", "plate", "triangle", "armor", "glass", "grate"] + DEVICES.keys() + ["lines"]:
		if rows.has(type):
			rows[type].cash = ceili(rows[type].cash)
			out.append(rows[type])
	return out


## What one part takes, as a row of a bill.
static func cost(type: String, mass: float) -> Dictionary:
	var row := {"type": type, "needs": 1, "cash": 0.0, "make": {}, "plain": {}}
	if DEVICES.has(type):
		_add(row, DEVICES[type], 1.0)
	elif STRUCTURE.has(type):
		_add(row, STRUCTURE[type], mass)
	row.cash = ceili(row.cash)
	return row


## What a grinder gets out of a part, in items and their fractions: all the components that are in it.
static func salvage(type: String, mass: float) -> Dictionary:
	for half: String in Hinge.HALVES:
		if type == Hinge.HALVES[half]:
			type = half
	if type == "chest":
		type = "crate"
	var out := {}
	var from := recipe(type, mass)
	for name: String in from:
		out[component(name)] = from[name]
	return out


static func _add(row: Dictionary, price: Dictionary, times: float) -> void:
	for key: String in price:
		if key == "cash":
			row.cash += price.cash * times
		elif key == "make":
			for name: String in price.make:
				row.make[name] = row.make.get(name, 0.0) + price.make[name] * times
		else:
			row.plain[key] = row.plain.get(key, 0.0) + price[key] * times


## How to build all that is on some rows without money: with the devices that are ready, then with
## components, and what is missing of those with raw ore, which takes the most.
## `have` says how many there are of an item. Returns {"parts": {id: count}, "ore": {id: kg}}.
static func build_from(rows: Array[Dictionary], have: Callable) -> Dictionary:
	var parts := {}
	var plain := {} # component -> how many the crafting table would take
	var loose := {} # and how many it takes here
	var ore := {}
	for row in rows:
		var left := 1.0
		var device := DEVICES.has(row.type)
		if device:
			var ready := mini(have.call(item(row.type)), row.needs)
			if ready > 0:
				parts[item(row.type)] = ready
			left = 1.0 - float(ready) / row.needs
		for name: String in row.make:
			if left > 0.0:
				plain[name] = plain.get(name, 0.0) + row.make[name] * left
				loose[name] = loose.get(name, 0.0) + row.make[name] * left * (LOOSE if device else 1.0)
		for id: String in row.plain:
			if left > 0.0:
				ore[id] = ore.get(id, 0.0) + row.plain[id] * left
	for name: String in plain:
		var want := ceili(loose[name] - 0.001)
		var some := mini(have.call(component(name)), want)
		if some > 0:
			parts[component(name)] = some
		for id: String in needs(component(name)):
			if some < want:
				ore[id] = ore.get(id, 0.0) + plain[name] * (1.0 - float(some) / want) * needs(component(name))[id] * RAW
	for id: String in ore:
		ore[id] = ceili(ore[id] - 0.001)
	return {"parts": parts, "ore": ore}


## The cash for all rows.
static func total(rows: Array[Dictionary]) -> int:
	return rows.reduce(func(sum: int, row: Dictionary) -> int: return sum + row.cash, 0)


## What you get for one of these.
static func worth(id: String) -> int:
	if ORE.has(id):
		return ORE[id]
	if FINDS.has(id):
		return FINDS[id]
	if id.begins_with("comp_"):
		var ore := needs(id)
		return int(REFINED * ore.keys().reduce(func(sum: int, k: String) -> int: return sum + ore[k] * ORE[k], 0))
	return int(price(id) * USED)


static func price(id: String) -> int:
	return DEVICES.get(id.trim_prefix("part_"), {}).get("cash", 0)


## 12345 as "$12,345".
static func cash(amount: int) -> String:
	return ("-$" if amount < 0 else "$") + number(absi(amount))


static func number(amount: int) -> String:
	var digits := str(amount)
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(-3)
	return digits + out
