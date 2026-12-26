class_name Factions
extends RefCounted
## The ships of the red and the blue faction. Putting one together takes seconds, so they are
## made once by tests/bake_ships.gd and read from ships/ in the game. Run that again after a
## change to FactionShips or to anything it builds with.

const SIDES := ["red", "blue"]
const KINDS := ["fighter", "miner", "frigate"]
const NAMES := {
	"red fighter": "Razor", "red miner": "Ox", "red frigate": "Bulwark",
	"blue fighter": "Swift", "blue miner": "Heron", "blue frigate": "Halcyon",
}
const CARGO := {"miner": 240, "frigate": 480} # kg of ore on board

static var _plans := {} # file -> [blueprint, mesh of its lines]


## A new ship with its crew in the seats, fuel in the tanks and something in the hold.
static func make(side: String, kind: String) -> Ship:
	var job := begin(side, kind)
	go_on(job)
	return job.ship


## The same bit by bit, so that the game does not stall: call go_on() until it returns true,
## and then take job.ship.
## Without a crew the seats and the hold are empty.
static func begin(side: String, kind: String, crew := true) -> Dictionary:
	var file := baked(side, kind)
	if not _plans.has(file):
		var lines: ArrayMesh = load(file + ".res")
		for i in lines.get_surface_count():
			lines.surface_set_material(i, Looks.paint(lines.surface_get_name(i)))
		_plans[file] = [JSON.parse_string(FileAccess.get_file_as_string(file + ".json")), lines]
	var ship := Ship.new()
	ship.drawn_lines = _plans[file][1]
	return {"ship": ship, "side": side, "kind": kind, "crew": crew, "loading": ship.start_loading(_plans[file][0])}


## Works on it for about this many milliseconds. Returns whether the ship is finished.
static func go_on(job: Dictionary, most := INF) -> bool:
	if not job.ship.go_on_loading(job.loading, most):
		return false
	dress(job.ship, job.side, job.kind, job.crew, job.crew)
	return true


## Where a finished ship is, without the ending.
static func baked(side: String, kind: String) -> String:
	return "res://ships/%s-%s" % [side, kind]


## The same ship put together from the start.
static func build(side: String, kind: String) -> Ship:
	var ship := FactionShips.build(side, kind)
	ShipLights.fit(ship)
	dress(ship, side, kind, false)
	return ship


static func dress(ship: Ship, side: String, kind: String, loaded := true, crew := true) -> void:
	ship.set_meta("faction", side)
	ship.set_meta("kind", kind)
	ship.set_meta("name", NAMES[side + " " + kind])
	var stores: Array[Inventory] = []
	for part in ship.parts:
		match part.type:
			"seat":
				Crew.seat(ship, part, side if crew else "")
			"tank":
				part.fuel = Parts.stat("tank", "fuel")
			"crate":
				stores.append(part.store)
	if not loaded or stores.is_empty():
		return
	var left: int = CARGO.get(kind, 0)
	while left > 0:
		var count := mini(randi_range(30, 80), left)
		stores.pick_random().add(["ore_iron", "ore_iron", "ore_copper", "ore_ice", "ore_silicon", "ore_nickel"].pick_random(), count)
		left -= count
