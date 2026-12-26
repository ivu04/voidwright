class_name Survival
extends Node
## Survival mode: Ceres with a station on it and a belt around it with three more, money, and ships that have to be paid for.
## What the home station can do, the others can too: you deal with the one that is nearest to you.
## It runs inside the flight. The game is saved in user://survival.json.
## Creative mode is the same world, but nothing costs anything there, any ship
## can be spawned (see Spawner), and it is not saved.

signal message(text: String)
signal edit_design(blueprint: Array)

const SAVE_EVERY := 60.0 # seconds
const NEAR := 130.0 # metres from the middle of the station
const GONE := 150000.0
const PLENTY := 1_000_000_000 # $ in creative mode
const BESIDE := 60.0 # metres from your ship: near enough to be put back there

var file := "user://survival.json"
var flight: Flight
var station: Station # the one at home
var creative := false
var rock: BigRock # Ceres
var outposts: Array[Station] = [] # the stations in the belt, neither friend nor foe. Metas: "id", "name"
var tether: Tether # connects one ship to the station
var running := false
var money := 0
var design := {} # the last design from the shipyard: {"name", "ship"}
var rooms: Array[StorageRoom] = [] # the storage of the other stations
var building := {} # what the robots are at: {"name", "ship", "at": which station}
var steps := {} # what the player did so far, for the hints
var trade: TradeScreen
var hangar: HangarScreen
var works_screen: WorksScreen
var panel: SurvivalPanel
var spawner: Spawner
var spawn: SpawnScreen
var planner: PlannerScreen # where the station is changed
var visitors: Visitors # people who come to the station at home
var talk: TalkScreen
var clip: ShipClip # copies ships in creative mode

var _sandbox_suit: Array = []
var _wait := 0.0
var _fitted := {} # modules in the suit: id -> true


func _init(in_flight: Flight, library: ShipLibrary) -> void:
	flight = in_flight
	flight.opened_chest.connect(_open_box)
	flight.bag.changed.connect(_fit_modules)
	trade = TradeScreen.new(self)
	hangar = HangarScreen.new(self, library)
	works_screen = WorksScreen.new(self)
	planner = PlannerScreen.new(self)
	visitors = Visitors.new(self)
	talk = TalkScreen.new(self)
	panel = SurvivalPanel.new(self)
	spawner = Spawner.new(self)
	spawn = SpawnScreen.new(self, library)
	clip = ShipClip.new(self)


func _ready() -> void:
	for screen: Node in [panel, trade, hangar, works_screen, planner, talk, visitors, spawner, spawn]:
		add_child(screen)
	flight.add_child(clip)


func has_game() -> bool:
	return FileAccess.file_exists(file)


## Enters the station, with everything as it was the last time. Creative mode always begins anew.
func start(in_creative := false) -> void:
	creative = in_creative
	var data := {} if creative else _read()
	running = true
	money = PLENTY if creative else int(data.get("money", Market.START_MONEY))
	design = data.get("design", {})
	steps = data.get("steps", {})
	_sandbox_suit = flight.bag.to_data()
	flight.bag.load_data(data.get("suit"))
	var turned := float(data.get("belt", 0.0)) # seconds that the belt went round so far
	if int(data.get("ground", 0)) < 3:
		_move_along(data)
	var world := SurvivalWorld.new(turned)
	station = world.station
	rock = world.rock
	outposts = world.outposts
	Gravity.source = rock
	Gravity.station = station
	Shelter.stations = stations()
	flight.enter_survival(self, world, turned)
	station.from_layout(data.get("station"))
	for place in stations():
		place.printer.sound = flight.sound
		place.printer.done.connect(_made)
		place.printer.mended.connect(_mended)
		place.works.sound = flight.sound
		var saved_works: Variant = data.get("works")
		place.works.from_data(saved_works.get(place.get_meta("id", "home")) if saved_works is Dictionary else null)
	tether = Tether.new(flight.astronaut)
	tether.lost.connect(func(why: String) -> void:
		message.emit(why)
		_tether_sound("release"))
	station.add_child(tether)
	tether.transform = station.shift("hose")
	var inside: Array[Ship] = []
	for saved: Variant in data.get("ships", []):
		if saved is Dictionary and saved.get("ship") is Array and Ship._numbers(saved.get("at"), 12):
			var ship := unpack(saved)
			flight.take_in(ship, above_ground(ship, station.global_transform * _to_place(saved.at)))
			inside.append(ship)
	building = data.get("building", {})
	if building.get("ship") is Array: # the robots worked on while we were away
		var ship := Ship.new()
		ship.load_blueprint(building.ship)
		ship.plan = RepairPlan.of(ship)
		_name(ship, building.get("name", "Ship"))
		var yard := stations()[clampi(int(building.get("at", 0)), 0, outposts.size())]
		flight.take_in(ship, yard.printer.global_transform * yard.printer.berth(ship))
	building = {}
	flight.markers.from_data(data.get("markers"))
	var cargo: Variant = data.get("containers")
	for place in stations():
		Station.fill(place.containers, cargo.get(place.get_meta("id", "home")) if cargo is Dictionary else null)
	flight.field.from_data(data.get("holograms"), inside, station.global_transform)
	rooms.clear()
	var saved_rooms: Variant = data.get("rooms")
	for outpost in outposts:
		var at := Transform3D(Basis(Vector3.UP, PI), StorageRoom.PLACE)
		var room := StorageRoom.new(outpost.get_meta("id"), StorageRoom.LEGS.map(func(leg: Vector3) -> float: return outpost.drop(at * leg, 1.6)))
		add_room(room, outpost.global_transform * at)
		flight.belt.carry(room, outposts.find(outpost))
		room.from_data(saved_rooms.get(room.id) if saved_rooms is Dictionary else null)
	flight.docks.from_data(data.get("docks"), inside)
	flight.feet.from_data(data.get("feet"), inside)
	_place_person(data.get("person", {}), inside)
	_plug_again(data.get("tether"), inside)
	panel.visible = true
	visitors.start()
	_wait = SAVE_EVERY


## In games from before version 16.17 the three other stations stood closer to Ceres, and nothing moved. In
## 16.17 all stood on raised ground. What was left at one of them goes along to where it is now.
static func _move_along(data: Dictionary) -> void:
	const WERE := [Vector3(-638.8427, 560.65, 234.9536), Vector3(682.9484, 800.2626, 754.7499), Vector3(-1686.463, 599.7577, -134.7219)] # from the home station
	# Before the belt was made larger: [distance from Ceres, height over the plane, height of the ground], the last also from before 16.23.1.
	const SMALL := [[1400.0, -20.0, 145.0], [3300.0, 40.0, 156.0], [6600.0, -30.0, 151.0]]
	const SMALL_CERES := 520.0
	const RAISED := 152.0 - 521.0
	const REACH := 300.0
	var world_rock := Transform3D(Basis(), Vector3(-60.0, BigRock.SHAPES.ceres.plateau - Station.FEET, 17.0)).affine_inverse()
	var clock := float(data.get("belt", 0.0))
	var things := []
	for key: String in ["ships", "holograms"]:
		if data.get(key) is Array:
			things.append_array(data[key])
	things.append(data.get("person"))
	if data.get("markers") is Dictionary and data.markers.get("own") is Array:
		things.append_array(data.markers.own)
	for thing: Variant in things:
		if not (thing is Dictionary and thing.get("at") is Array and thing.at.size() in [3, 12]):
			continue
		var first: int = thing.at.size() - 3 # the place comes last, see _numbers_of()
		if not Ship._numbers(thing.at, thing.at.size()):
			continue
		var at := Vector3(thing.at[first], thing.at[first + 1], thing.at[first + 2])
		for i in WERE.size():
			var place := Belt.place_of(Belt.LARGE[i], clock).origin
			var was: Vector3 = WERE[i]
			if data.has("belt"):
				var far: float = SMALL[i][0]
				var turn := -Orbits.PACE * sqrt(1000.0 / far) / far * clock
				was = Belt.plane() * Belt._start_of(["", far, Belt.LARGE[i][2], SMALL[i][1]]).rotated(Vector3.UP, turn) + Vector3(0, SMALL[i][2] - SMALL_CERES if data.has("ground") else RAISED, 0)
			if at.distance_to(was + Vector3(60, 6, -17)) < REACH:
				var shape: Dictionary = BigRock.SHAPES[Belt.LARGE[i][0]]
				at += world_rock * (place + Vector3(-60.0, shape.plateau - Station.FEET, 17.0)) - was
				break
		for k in 3:
			thing.at[first + k] = at[k]


func _place_person(where: Dictionary, ships: Array[Ship]) -> void:
	var pad := station.global_transform * station.shift("pad") * (Station.PAD + Vector3(8.5, 0.88, 10.0))
	flight.astronaut.enter_world(pad, station.global_transform * Vector3(42.0, 4.0, -8.0), station.global_basis.y)
	var index := int(where.get("ship", -1))
	if index >= 0 and index < ships.size():
		for part in ships[index].parts:
			if part.type == "seat":
				flight.astronaut.sit(ships[index], part)
				return
	elif Ship._numbers(where.get("at"), 12):
		var at := _to_place(where.at)
		var here := station.global_transform * at
		if rock.deep.open_at(rock.to_local(here.origin)) or at.origin.distance_to(station.center_of_mass) < NEAR or outposts.any(func(o: Station) -> bool: return o.world_center().distance_to(here.origin) < NEAR) \
				or ships.any(func(s: Ship) -> bool: return s.world_center().distance_to(here.origin) < BESIDE + s.radius()):
			var p := rock.to_local(here.origin)
			var sunk := rock.height(p.normalized()) + 1.0 - p.length()
			if sunk > 0.0 and not rock.deep.open_at(p): # in a hole that is gone
				here.origin += rock.global_basis * p.normalized() * sunk
			flight.astronaut.enter_world(here.origin, here.origin - here.basis.z, here.basis.y)


## Holes are not saved, and the ground has changed since older versions, so a ship that would be in
## the ground is put on top of it.
func above_ground(ship: Ship, at: Transform3D) -> Transform3D:
	var sunk := 0.0
	var up := Vector3.ZERO
	for part in ship.parts:
		var p := rock.global_transform.affine_inverse() * (at * part.center())
		if p.length() < rock.radius() + 5.0 and not rock.deep.open_at(p):
			sunk = maxf(sunk, rock.height(p.normalized()) + part.extent().length() * 0.5 - p.length())
			up = rock.global_basis * p.normalized()
	if sunk > 0.0 and station.to_local(at * ship.center_of_mass).y < 0.0: # what stands on the station's floor stays there
		at.origin += up * (sunk + 0.5)
	return at


## The tether goes back where it was: [number of the ship, place of the port on it].
func _plug_again(where: Variant, ships: Array[Ship]) -> void:
	if not Ship._numbers(where, 4) or where[0] < 0 or where[0] >= ships.size():
		return
	var ship := ships[int(where[0])]
	for part in ship.parts:
		if Tether.fits(part) and part.xform.origin.distance_to(Vector3(where[1], where[2], where[3])) < 0.05:
			_move_tether(ship.world_center())
			tether.plug(ship, part)
			return


## Saves and gives the suit back to the test range.
func stop() -> void:
	if not running:
		return
	close_screens()
	save()
	running = false
	creative = false
	for place in stations():
		place.printer.abort()
	panel.visible = false
	flight.bag.load_data(_sandbox_suit)
	flight.survival = null
	spawner.clear()
	visitors.clear()
	clip.cancel()
	station = null
	outposts = []
	rock = null
	Gravity.source = null
	Shelter.stations = []
	tether = null
	rooms.clear()


# --- Saving -------------------------------------------------------------------------------

func _read() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file)) if has_game() else null
	return data if data is Dictionary else {}


func save() -> void:
	if not running or creative:
		return
	var home := station.global_transform.affine_inverse()
	var ships := (my_ships() + builds()).filter(func(s: Ship) -> bool: return s.world_center().distance_to(station.global_position) < GONE or (flight.astronaut.seated() and s in flight.docks.cluster(flight.astronaut.seat_ship)))
	var person := {}
	var a := flight.astronaut
	if a.seated() and ships.has(a.seat_ship):
		person = {"ship": ships.find(a.seat_ship)}
	else:
		person = {"at": _numbers_of(home * Transform3D(a._view, a.global_position))}
	var data := {"version": 1, "money": money, "suit": flight.bag.to_data(), "design": design, "building": building, "steps": steps, "person": person, "belt": flight.belt.clock, "ground": 3,
		"holograms": flight.field.to_data(ships, home), "rooms": {}, "containers": {}, "works": {}, "markers": flight.markers.to_data(), "docks": flight.docks.to_data(ships), "feet": flight.feet.to_data(ships),
		"ships": ships.map(func(s: Ship) -> Dictionary:
			var out := pack(s)
			out["at"] = _numbers_of(home * s.global_transform)
			return out)}
	for place in stations():
		data.containers[place.get_meta("id", "home")] = Station.contents(place.containers)
	for room in rooms:
		data.rooms[room.id] = room.to_data()
	for place in stations():
		data.works[place.get_meta("id", "home")] = place.works.to_data()
	if station.edited:
		data["station"] = station.layout()
	if tether.port and ships.has(tether.ship):
		var at := tether.port.xform.origin
		data["tether"] = [ships.find(tether.ship), at.x, at.y, at.z]
	var fresh := file + ".new" # so that a crash halfway never costs the game
	var f := FileAccess.open(fresh, FileAccess.WRITE)
	if f == null:
		message.emit("The game could not be saved")
		return
	var stored := f.store_string(JSON.stringify(data))
	f.close()
	if stored:
		DirAccess.rename_absolute(fresh, file)


## Throws the saved game away, for a new start.
func forget() -> void:
	if has_game():
		DirAccess.rename_absolute(file, file + ".old")


static func _numbers_of(t: Transform3D) -> Array:
	var out := []
	for v: Vector3 in [t.basis.x, t.basis.y, t.basis.z, t.origin]:
		out.append_array([v.x, v.y, v.z])
	return out


static func _to_place(n: Array) -> Transform3D:
	return Transform3D(Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5]), Vector3(n[6], n[7], n[8]), Vector3(n[9], n[10], n[11])).orthonormalized()


## A ship as it is saved: its blueprint and what is in its tanks. Damaged parts are saved as
## whole ones, so what is left of a part that broke into several counts once.
static func pack(ship: Ship) -> Dictionary:
	var data := ship.to_blueprint()
	var fuel := []
	var first := {}
	var now := [] # new number of each part, by the old one
	var out := []
	for i in ship.parts.size():
		var part := ship.parts[i]
		var key := [part.type, part.xform, part.size]
		if not part.whole and first.has(key):
			now.append(first[key])
			continue
		first[key] = out.size()
		now.append(out.size())
		out.append(data[i])
		data[i]["n"] = part.slot
		if part.type == "tank":
			fuel.append(snappedf(part.fuel, 0.1))
	var line := 0
	for entry: Dictionary in data.slice(ship.parts.size()):
		if entry.has("weld"):
			entry.weld = [now[entry.weld[0]], now[entry.weld[1]]]
		elif entry.has("line"):
			entry["n"] = ship.lines[line].get("slot", -1)
			line += 1
			entry.line = [now[entry.line[0]], entry.line[1], now[entry.line[2]], entry.line[3]]
		out.append(entry)
	var saved := {"name": ship.get_meta("name", "Ship"), "ship": out, "fuel": fuel}
	if ship.plan:
		saved["plan"] = ship.plan.data
	if ship.has_meta("built"):
		saved["built"] = true
	return saved


static func unpack(saved: Dictionary) -> Ship:
	var ship := Ship.new()
	ship.load_blueprint(saved.ship)
	fit_out(ship, saved)
	return ship


## The rest of a saved ship, once its blueprint is loaded.
static func fit_out(ship: Ship, saved: Dictionary) -> void:
	_name(ship, str(saved.get("name", "Ship")))
	ship.plan = RepairPlan.new(saved.plan) if saved.get("plan") is Array else RepairPlan.of(ship) # older games have none
	if saved.get("built"):
		ship.set_meta("built", true)
	var fuel: Array = saved.get("fuel", []) if saved.get("fuel") is Array else []
	for part in ship.parts:
		if part.type == "tank" and not fuel.is_empty():
			part.fuel = clampf(float(fuel.pop_front()), 0.0, Parts.stat("tank", "fuel"))
	ship.refresh()


static func _name(ship: Ship, name: String) -> void:
	ship.set_meta("name", name)


# --- The stations ----------------------------------------------------------------------------

## All of them, the one at home first.
func stations() -> Array[Station]:
	var out: Array[Station] = [station]
	out.append_array(outposts)
	return out


func nearest(at: Vector3) -> Station:
	var best := station
	for post in outposts:
		if post.world_center().distance_squared_to(at) < best.world_center().distance_squared_to(at):
			best = post
	return best


static func title_of(place: Station) -> String:
	return place.get_meta("name", "the station")


## Where the robots are at work for you, or null.
func worksite() -> Station:
	for place in stations():
		if place.printer.busy():
			return place
	return null


# --- What is yours -----------------------------------------------------------------------------

## Ships that can fly. Wreckage does not count.
func my_ships() -> Array:
	return flight.ships().filter(func(s: Ship) -> bool: return not s is Fixed and s.has_type("core") and s.has_meta("name") and not s.has_meta("npc"))


## What was built or cut off by hand and has no core, and ships that lost theirs.
func builds() -> Array:
	return flight.ships().filter(func(s: Ship) -> bool: return not s is Fixed and (s.has_meta("built") or s.plan) and not s.has_type("core") and not s.has_meta("npc"))


## The ship on the tether, or null.
func tethered() -> Ship:
	return tether.ship if tether and tether.port and is_instance_valid(tether.ship) else null


## Where your things lie: the storage that the tether gets to first, then the suit, then the cargo
## containers of the station you are at.
func stores() -> Array[Inventory]:
	var out: Array[Inventory] = []
	if tethered():
		out = flight.stores_of(tether.port, tether.ship)
	out.append(flight.bag)
	out.append_array(containers_here())
	return out


## The cargo containers of the station that you stand at.
func containers_here() -> Array[Inventory]:
	var out: Array[Inventory] = []
	var here := flight.astronaut.global_position
	var place := nearest(here)
	if place and place.world_center().distance_to(here) < NEAR:
		out.assign(place.containers.values())
	return out


## The refinery and the crafting table that are near you, or null.
func works() -> Works:
	if not running:
		return null
	var here := nearest(flight.astronaut.global_position)
	return here.works if here.world_center().distance_to(flight.astronaut.global_position) < NEAR else null


## Everything that the station can take from: the stores, and last the tray of its works.
func _sources() -> Array[Inventory]:
	var out := stores()
	if works():
		out.append(works().tray)
	return out


func have(id: String) -> int:
	return _sources().reduce(func(sum: int, s: Inventory) -> int: return sum + s.count(id), 0)


func room(id: String) -> int:
	return stores().reduce(func(sum: int, s: Inventory) -> int: return sum + s.room(id), 0)


func take(id: String, count: int) -> void:
	for s in _sources():
		for i in s.slots.size():
			if count > 0 and s.slots[i].get("id", "") == id:
				count -= s.take(i, count).count


func give(id: String, count: int) -> void:
	for s in stores():
		if count > 0:
			count = s.add(id, count)


# --- Trading -------------------------------------------------------------------------------------

## Sells or buys all at once: id -> how many.
func sell(list: Dictionary) -> int:
	var sum := 0
	for id: String in list:
		var count := mini(list[id], have(id))
		take(id, count)
		sum += count * Market.worth(id)
	money += sum
	if sum > 0:
		steps["sold"] = true
		flight.sound.play_close("cash", -6.0)
		save()
	return sum


func buy(list: Dictionary) -> bool:
	var sum := 0
	for id: String in list:
		sum += list[id] * Market.price(id)
		if list[id] > room(id):
			return false
	if sum > money or sum == 0:
		return false
	money -= sum
	for id: String in list:
		give(id, list[id])
	flight.sound.play_close("cash", -6.0)
	save()
	return true


## The tanks that the tether gets to.
func tanks() -> Array[Part]:
	return tether.ship.tanks_for(tether.port) if tethered() else [] as Array[Part]


## What it would cost to fill the tanks of the ship on the tether: [litres, $].
func fuel_wanted() -> Array:
	var litres := 0.0
	for tank in tanks():
		litres += Parts.stat("tank", "fuel") - tank.fuel
	return [litres, ceili(litres / Market.LITRES)]


func refuel() -> void:
	var want := fuel_wanted()
	if want[1] == 0:
		message.emit("The tanks are full" if not tanks().is_empty() else "No tank is connected")
		return
	if money <= 0:
		message.emit("No money for fuel")
		return
	var pay := mini(want[1], money)
	var litres := minf(pay * Market.LITRES, want[0])
	money -= pay
	message.emit("%s L of fuel for %s" % [Market.number(roundi(litres)), Market.cash(pay)])
	_tether_sound("hose")
	for tank in tanks():
		var more := minf(Parts.stat("tank", "fuel") - tank.fuel, litres)
		tank.fuel += more
		litres -= more
	tether.ship.refresh() # its engines answer again
	save()


# --- The refinery and the crafting table --------------------------------------------------------------

## What a list of things to make still lacks: {id: how many}.
func lacking(list: Dictionary) -> Dictionary:
	var out := {}
	var needs := Works.needs(list)
	for id: String in needs:
		if have(id) < needs[id]:
			out[id] = needs[id] - have(id)
	return out


## Hands a list to the works, id -> how many, and sets aside what it takes.
func make(list: Dictionary) -> bool:
	var at := works()
	if at == null or Works.needs(list).is_empty() or not lacking(list).is_empty():
		return false
	var needs := Works.needs(list)
	for id: String in needs:
		take(id, needs[id])
	for id: String in list:
		if list[id] > 0:
			at.order(id, list[id])
	flight.sound.play_close("place", -6.0)
	save()
	return true


## Takes an order back. What was set aside for it goes into the tray, or to you if that is full.
func unmake(kind: String, index: int) -> void:
	var at := works()
	if at == null or index >= at.orders[kind].size():
		return
	var gone: Dictionary = at.orders[kind][index]
	var back := Works.set_aside(gone).duplicate()
	for id: String in back:
		if at.tray.room(id) + room(id) < back[id]: # nearly: several things may want the same free slot
			message.emit("There is no room for what would come back")
			return
	at.cancel(kind, index)
	for id: String in back:
		var left := at.tray.add(id, back[id])
		if left > 0:
			_give_or_drop(id, left)
	save()


func _give_or_drop(id: String, count: int) -> void:
	for s in stores():
		if count > 0:
			count = s.add(id, count)
	if count > 0:
		flight.throw_out({"id": id, "count": count})


## Moves things from the tray to your suit, and what does not fit there to the ship on the tether.
## All of it, or one kind.
func collect(only := "") -> void:
	var at := works()
	if at == null:
		return
	var to := stores()
	to.erase(flight.bag)
	to.push_front(flight.bag) # the suit first, then the ship on the tether and the cargo containers
	for i in at.tray.slots.size():
		for s in to:
			if only == "" or at.tray.slots[i].get("id", "") == only:
				at.tray.send(i, s)
	save()


## All stations work on, wherever you are.
func _work(delta: float) -> void:
	for place in stations():
		for kind: String in Works.KINDS:
			if not place.works.busy(kind):
				continue
			place.works.step_kind(kind, delta)
			if not place.works.busy(kind):
				steps["refined" if kind == "refinery" else "crafted"] = true
				message.emit("%s at %s is done" % ["The refinery" if kind == "refinery" else "The crafting table", title_of(place)])


# --- Changing the station --------------------------------------------------------------------------

## Whether something is where pieces stand or will stand.
static func _in_zones(zones: Array[AABB], at: Vector3) -> bool:
	return zones.any(func(z: AABB) -> bool: return z.has_point(at))


static func _zone(box: AABB) -> AABB:
	return box.grow(0.5).expand(box.end + Vector3(0, 3.0, 0))


func _ship_in(zones: Array[AABB]) -> Ship:
	for s: Ship in flight.ships():
		if s is Fixed or s.world_center().distance_to(station.world_center()) > s.radius() + station.radius():
			continue
		for part in s.parts:
			if _in_zones(zones, station.to_local(s.to_global(part.center()))):
				return s
	return null


func _person_in(zones: Array[AABB]) -> bool:
	return _in_zones(zones, station.to_local(flight.astronaut.global_position))


## Why a piece can't be moved or sold now, wherever it goes, or "".
func piece_stuck(these: Array[StationPiece]) -> String:
	for one in these:
		if one.kind == "hangar" and station.printer.busy():
			return "The robots are at work in the hangar"
		if one.kind == "hose" and tether.get_parent() == station and not tether.at_home():
			return "Unplug the tether first"
	var zones: Array[AABB] = []
	zones.assign(these.map(func(p: StationPiece) -> AABB: return _zone(p.box)))
	var ship := _ship_in(zones)
	return "%s is in there or on it. Move it away first" % ship.get_meta("name", "Something") if ship else ""


## Why pieces can't be moved in this way, or "".
func move_trouble(these: Array[StationPiece], by: Transform3D) -> String:
	var zones: Array[AABB] = []
	for one in these:
		var to := by * one.at
		var why := station.trouble(one.kind, to, these)
		if why:
			return why
		zones.append(_zone(StationPiece.around(StationPiece.boxes_at(one.kind, to))))
	return _way_trouble(zones, these)


func _way_trouble(zones: Array[AABB], these: Array[StationPiece] = []) -> String:
	var ship := _ship_in(zones)
	if ship:
		return "%s is in the way" % ship.get_meta("name", "Something")
	if _person_in(zones) and not these.any(func(p: StationPiece) -> bool: return _zone(p.box).has_point(station.to_local(flight.astronaut.global_position))):
		return "You are standing there"
	return ""


func move_pieces(these: Array[StationPiece], by: Transform3D) -> bool:
	if piece_stuck(these) or move_trouble(these, by):
		return false
	var a := flight.astronaut
	var me := station.global_transform.affine_inverse() * Transform3D(a._view, a.global_position)
	var along := these.any(func(p: StationPiece) -> bool: return _zone(p.box).has_point(me.origin))
	station.move(these, by)
	if along: # whoever stands on it goes with it
		var to := station.global_transform * by * me
		a.enter_world(to.origin, to.origin - to.basis.z, station.global_basis.y)
	_station_changed()
	return true


## Why a new piece can't be put somewhere, or "".
func buy_trouble(kind: String, at: Transform3D) -> String:
	if not creative and money < StationPiece.price(kind):
		return "It costs %s, and you have %s" % [Market.cash(StationPiece.price(kind)), Market.cash(money)]
	var why := station.trouble(kind, at)
	return why if why else _way_trouble([_zone(StationPiece.around(StationPiece.boxes_at(kind, at)))])


func buy_piece(kind: String, at: Transform3D) -> bool:
	if not StationPiece.KINDS[kind].has("price") or buy_trouble(kind, at):
		return false
	if not creative:
		money -= StationPiece.price(kind)
	if StationPiece.KINDS[kind].has("works"):
		station.works.add(kind, 1, at)
	else:
		station.put(StationPiece.new(kind, at))
		station._changed()
	_station_changed()
	return true


## Why a piece can't be taken away, or "".
func sell_trouble(one: StationPiece) -> String:
	var name: String = one.info("name")
	if one.info("keep") and station.count_of(one.kind) < 2:
		return "%s has to stay: the station needs one" % name
	if station.group(one).size() > 1:
		return "Something still stands there. Move that first"
	if station.containers.has(one.key) and not station.containers[one.key].empty():
		return "Empty it first"
	if one.info("works") and station.works.module_of(one).id != "":
		return "It is still at work"
	if _person_in([_zone(one.box)]):
		return "You are standing there"
	return piece_stuck([one])


func sell_piece(one: StationPiece) -> bool:
	if sell_trouble(one):
		return false
	if not creative:
		money += int(StationPiece.price(one.kind) * StationPiece.BACK)
	if one.info("works"):
		station.works.remove(one)
	else:
		station.remove(one)
	_station_changed()
	return true


func _station_changed() -> void:
	station.edited = true
	if tether.get_parent() == station:
		tether.transform = station.shift("hose")
	save()


# --- Building by hand ------------------------------------------------------------------------------

## Whether a place in the world is in the hangar, where parts can be paid for with money.
func in_hangar(at: Vector3) -> bool:
	return nearest(at).in_hangar(at)


## How a part would be paid for by whoever builds it by hand: with the component if it is in
## the suit or with all the loose components, in the hangar with money, and anywhere else with
## what there is of components in the suit and raw ore for the rest.
## {"part": bool, "cash", "ore": {id: kg}, "parts": {id: count}}
func bill_for(type: String, mass: float, at: Vector3) -> Dictionary:
	return bill_row(Market.cost(type, mass), at)


## The same for a row of a bill.
func bill_row(price: Dictionary, at: Vector3) -> Dictionary:
	var bill := Market.build_from([price], flight.bag.count)
	bill["part"] = bill.parts.has(Market.item(price.type))
	bill["cash"] = 0
	if not bill.ore.is_empty() and in_hangar(at) and money >= price.cash:
		return {"part": false, "cash": price.cash, "ore": {}, "parts": {}}
	return bill


## What is missing to build a part here, or "".
func short_of(type: String, mass: float, at: Vector3) -> String:
	return short_for(Market.cost(type, mass), at)


func short_for(price: Dictionary, at: Vector3) -> String:
	if creative:
		return ""
	var bill := bill_row(price, at)
	var short: Array[String] = []
	for id: String in bill.ore:
		if flight.bag.count(id) < bill.ore[id]:
			short.append("%d kg of %s" % [bill.ore[id] - flight.bag.count(id), Items.title(id).to_lower()])
	return "" if short.is_empty() else "Your suit is short of " + " and ".join(short)


func pay_for(type: String, mass: float, at: Vector3) -> void:
	pay_row(Market.cost(type, mass), at)


func pay_row(price: Dictionary, at: Vector3) -> void:
	if creative:
		return
	var bill := bill_row(price, at)
	money -= bill.cash
	for id: String in bill.parts:
		_take_from_suit(id, bill.parts[id])
	for id: String in bill.ore:
		_take_from_suit(id, bill.ore[id])


func _take_from_suit(id: String, count: int) -> void:
	for i in flight.bag.slots.size():
		if count > 0 and flight.bag.slots[i].get("id", "") == id:
			count -= flight.bag.take(i, count).count


# --- The tether ----------------------------------------------------------------------------------

func _tether_sound(name: String) -> void:
	var from: Station = tether.get_parent()
	flight.sound.play(name, from.to_global(from.shift("hose") * (Station.SPOTS[3][0] as Vector3)), from, -2.0)


## There is one tether for all stations: while it hangs in its post, that is the post nearest to you.
func _move_tether(near: Vector3) -> void:
	var best := nearest(near)
	if tether.get_parent() != best:
		tether.reparent(best, false)
		tether.transform = best.shift("hose")


## The part under the crosshair that the tether goes into, or null.
func _socket() -> Part:
	var a := flight.astronaut
	if not running or a.seated() or a.target.is_empty() or not is_instance_valid(a.ship) or a.ship is Fixed or not Tether.fits(a.target.part):
		return null
	return a.target.part


## What there is to do with the tether here, or "".
func _tether_prompt() -> String:
	var socket := _socket()
	var spot := _spot()
	if tether.carried:
		if socket:
			return "F  plug in the tether      R  let it go"
		if spot == "tether":
			return "F  put the tether back"
		if spot or not flight.astronaut.target.is_empty() and flight.astronaut.target.part.type == "seat":
			return ""
		return "Take the tether to the access port of a ship      R  let it go"
	if socket and socket == tether.port:
		return "F  open the ship's storage      R  unplug the tether"
	if spot != "tether":
		return ""
	if not tethered():
		return "F  take the tether"
	var name: String = tether.ship.get_meta("name", "The ship")
	var want := fuel_wanted()
	return ("F  fill the tanks of %s for %s" % [name, Market.cash(want[1])] if want[1] > 0 else "%s is connected, %s" % [name, "its tanks are full" if not tanks().is_empty() else "but its access port has no pipe to a tank"]) + "      R  unplug the tether"


## The F key with the plug in hand. Returns whether it did something.
func plug_in() -> bool:
	var socket := _socket()
	if socket == null or not tether.carried:
		return false
	tether.plug(flight.astronaut.ship, socket)
	steps["tethered"] = true
	flight.sound.play_close("place", -6.0)
	flight.sound.play_close("charge", -10.0)
	var crates := flight.stores_of(socket, tether.ship).size()
	message.emit("%s is connected to the station" % tether.ship.get_meta("name", "The ship") if crates + tanks().size() > 0 else "Connected, but this access port has no pipe to storage or a tank")
	save()
	return true


## Lets go of the plug, if it is in hand.
func let_go() -> void:
	if tether.carried:
		tether.release()
		_tether_sound("release")


## The R key: lets go of the plug, or pulls it out from either end.
func unplug() -> void:
	if not running or flight.astronaut.seated() or tether.at_home():
		return
	if tether.carried or _spot() == "tether" or (_socket() and _socket() == tether.port):
		tether.release()
		_tether_sound("release")


func _physics_process(delta: float) -> void:
	if running and flight.active:
		_work(delta)
		if tether.port and nearest(flight.astronaut.global_position) != tether.get_parent():
			tether.release() # you have gone to another station, which needs it now
		if tether.at_home():
			_move_tether(flight.astronaut.global_position)
		tether.step(flight.ships())


## What the refinery and the crafting table have to do so that a bill can be paid without raw ore, which would
## take more of it. What you have and what is on its way counts. Returns {"craft", "refine", "ore", "short":
## id -> how many, "time": seconds}.
func parts_plan(rows: Array[Dictionary]) -> Dictionary:
	var at := works()
	var craft := {}
	var refine := {}
	var hull := {} # component -> how many the hangar itself takes
	for row in rows:
		var id := Market.item(row.type)
		if Market.DEVICES.has(row.type):
			var some: int = row.needs - have(id) - at.coming(id)
			if some > 0:
				craft[id] = some
		else:
			for name: String in row.make:
				hull[name] = hull.get(name, 0.0) + row.make[name]
	var demand := at.awaited()
	for name: String in hull:
		demand[Market.component(name)] = demand.get(Market.component(name), 0) + ceili(hull[name] - 0.001)
	var table := Works.needs(craft)
	for id: String in table:
		demand[id] = demand.get(id, 0) + table[id]
	for id: String in demand:
		var some: int = demand[id] - have(id) - at.coming(id)
		if some > 0:
			refine[id] = some
	var time := {"refinery": at.waiting("refinery"), "crafter": at.waiting("crafter")}
	for list: Dictionary in [craft, refine]:
		for id: String in list:
			var kind := Works.kind_for(id)
			time[kind] += Market.seconds(id) * list[id] / maxi(at.speed(kind), 1)
	return {"craft": craft, "refine": refine, "ore": Works.needs(refine), "short": lacking(refine), "time": maxf(time.refinery, time.crafter)}


## Orders all of that at once. The crafting table begins each piece when its components are there.
func make_parts(rows: Array[Dictionary]) -> bool:
	var at := works()
	if at == null:
		return false
	var plan := parts_plan(rows)
	if plan.craft.is_empty() and plan.refine.is_empty() or not plan.short.is_empty():
		return false
	for id: String in plan.ore:
		take(id, plan.ore[id])
	var left: Dictionary = plan.refine.duplicate()
	for id: String in plan.craft:
		var needs := Works.needs({id: plan.craft[id]})
		var held := {}
		for part: String in needs:
			held[part] = mini(have(part), needs[part])
			take(part, held[part])
			var some := mini(left.get(part, 0), needs[part] - held[part])
			if some > 0: # in the order in which they are crafted, so that the table does not wait for all of it
				at.order(part, some)
				left[part] -= some
		at.order_ahead(id, plan.craft[id], held)
	for id: String in left:
		if left[id] > 0:
			at.order(id, left[id])
	flight.sound.play_close("place", -6.0)
	save()
	return true


# --- The hangar --------------------------------------------------------------------------------------

## The ways to pay for a bill. For each: {"can", "short" (text), "cash", "ore": {id: kg}, "parts": {id: count}}.
func offers(rows: Array[Dictionary]) -> Dictionary:
	var sum := Market.total(rows)
	var buy_all := {"cash": sum, "ore": {}, "parts": {}}
	var craft := Market.build_from(rows, have)
	craft["cash"] = 0
	var mine := {"cash": sum, "ore": {}, "parts": {}}
	for row in rows:
		var id := Market.item(row.type)
		var some := mini(have(id), row.needs) if Market.DEVICES.has(row.type) else 0
		if some > 0:
			mine.parts[id] = some
			mine.cash -= some * Market.price(id)
	for offer: Dictionary in [buy_all, craft, mine]:
		var short: Array[String] = []
		if offer.cash > money:
			short.append("%s short" % Market.cash(offer.cash - money))
		for id: String in offer.ore:
			if have(id) < offer.ore[id]:
				short.append("%s kg %s short" % [Market.number(offer.ore[id] - have(id)), Items.title(id).to_lower().trim_suffix(" ore")])
		offer["short"] = ", ".join(short)
		offer["can"] = short.is_empty()
	if mine.parts.is_empty():
		mine.can = false
		mine.short = "No ship pieces in storage"
	return {"buy": buy_all, "craft": craft, "mine": mine}


## Why the robots can't start now, or "".
func hangar_busy() -> String:
	var at_work := worksite()
	var yard := nearest(flight.astronaut.global_position)
	if at_work:
		return "The robots are still at work" if at_work == yard else "The robots at %s are still at work for you" % title_of(at_work)
	for s: Ship in flight.ships():
		var at := yard.to_hangar(s.world_center())
		if not s is Fixed and s.mass > 5.0 and at.distance_to(Printer.BED + Vector3(0, 6, 0)) < 12.0 + s.radius():
			return "Fly the ship that is in the hangar out first"
	return ""


## A ship of yours in this hangar that is not what its blueprint says, or null.
func to_mend() -> Ship:
	var yard := nearest(flight.astronaut.global_position)
	var best: Ship = null
	for s: Ship in my_ships() + builds():
		if s.plan == null or s.has_meta("mending") or not Shelter.INSIDE.has_point(yard.to_hangar(s.world_center())) or s.plan.needs(s).is_empty():
			continue
		if best == null or s.mass > best.mass:
			best = s
	return best


## Why the robots can't repair a ship now, or "".
func mend_trouble(ship: Ship) -> String:
	var at_work := worksite()
	if at_work:
		return "The robots are still at work" if at_work == nearest(flight.astronaut.global_position) else "The robots at %s are still at work for you" % title_of(at_work)
	if not is_instance_valid(ship):
		return "The ship is gone"
	if flight.docks.cluster(ship).size() > 1:
		return "Disconnect it from the other ship first"
	return ""


## Pays and lets the robots put back what a ship has lost.
func mend(ship: Ship, offer: Dictionary) -> bool:
	if not offer.can or mend_trouble(ship):
		return false
	_pay(offer)
	nearest(flight.astronaut.global_position).printer.mend(ship)
	flight.sound.play_close("cash", -6.0)
	message.emit("%s is being repaired" % ship.get_meta("name", "Your ship"))
	save()
	return true


func _mended(ship: Ship) -> void:
	message.emit("%s is whole again" % ship.get_meta("name", "Your ship"))
	save()


func _pay(offer: Dictionary) -> void:
	money -= offer.cash
	for id: String in offer.ore:
		take(id, offer.ore[id])
	for id: String in offer.parts:
		take(id, offer.parts[id])


## Pays and lets the robots begin.
func order(name: String, blueprint: Array, offer: Dictionary) -> bool:
	if not offer.can or hangar_busy():
		return false
	_pay(offer)
	var clean := blueprint.duplicate(true)
	for entry: Variant in clean: # nothing comes for free in a crate
		if entry is Dictionary:
			entry.erase("c")
	var ship := Ship.new()
	ship.load_blueprint(clean)
	ship.plan = RepairPlan.of(ship)
	_name(ship, name)
	var yard := nearest(flight.astronaut.global_position)
	building = {"name": name, "ship": clean, "at": stations().find(yard)}
	yard.printer.start(ship)
	flight.sound.play_close("cash", -6.0)
	message.emit("%s is being printed" % name)
	save()
	return true


func _made(ship: Ship) -> void:
	building = {}
	steps["built"] = true
	flight.take_in(ship, ship.transform)
	flight.player = ship
	message.emit("%s is ready. The launch gate is open" % ship.get_meta("name"))
	save()


# --- The storage rooms of other stations ---------------------------------------------------------------

## Puts a storage room into the world, at a place in it.
func add_room(room: StorageRoom, at: Transform3D) -> void:
	rooms.append(room)
	flight.take_in(room, at)
	room.opened_vault.connect(func() -> void:
		flight.sound.play("charge", room.to_global(StorageRoom.READER), room, -4.0)
		flight.sound.play("servo", room.to_global(StorageRoom.DOOR), room, 2.0, 0.6))


## The room whose locked vault door is being looked at, or null.
func _locked_door() -> StorageRoom:
	var a := flight.astronaut
	if not running or a.seated():
		return null
	for room in rooms:
		if a.ship == room and room.at_door(a.eye(), -a.head_basis().z):
			return room
	return null


func _vault_prompt() -> String:
	var room := _locked_door()
	if room == null:
		return ""
	var card: String = room.kind.card
	if flight.bag.count(card) > 0:
		return "F  open the vault with the %s" % Items.title(card).to_lower()
	return "Locked. It takes the %s%s" % [Items.title(card).to_lower(), _where_is(card)]


## " from ...", with the name of the station where a card was left.
func _where_is(card: String) -> String:
	for outpost in outposts:
		for box: Array in StorageRoom.KINDS[outpost.get_meta("id")].boxes:
			for entry: Array in box[1]:
				if entry[0] == card:
					return ", kept in a locker at %s" % outpost.get_meta("name", "another station")
	return ""


## The F key at the door of a vault. The reader keeps the card.
func _open_vault() -> bool:
	var room := _locked_door()
	if room == null:
		return false
	if flight.bag.count(room.kind.card) == 0:
		message.emit(_vault_prompt())
		return true
	_take_from_suit(room.kind.card, 1)
	room.unlock()
	message.emit("The vault is open")
	save()
	return true


func _open_box(part: Part, _stores: Array[Inventory]) -> void:
	if part.get_meta("title", "") == "Cargo container":
		flight.sound.play("remove", flight.astronaut.ship.to_global(part.center()), flight.astronaut.ship, -4.0, 0.7)
	for room in rooms:
		if part in room.boxes:
			room.show_open(part)
			flight.sound.play("remove", room.to_global(part.xform.origin), room, -4.0, 0.8)


func shut_boxes() -> void:
	for room in rooms:
		if is_instance_valid(room):
			room.show_open(null)


## Modules work for as long as they are in the suit.
func _fit_modules() -> void:
	for id: String in Items.DEFS:
		if not Items.DEFS[id].has("about"):
			continue
		var on := flight.bag.count(id) > 0
		if on and running and not _fitted.has(id):
			message.emit("%s: %s" % [Items.title(id), Items.DEFS[id].about])
		if on:
			_fitted[id] = true
		else:
			_fitted.erase(id)
	flight.astronaut.boost = 1.6 if _fitted.has("mod_jets") else 1.0
	flight.astronaut.tools.boosted = _fitted.has("mod_laser")


# --- Keys and screens ------------------------------------------------------------------------------------

func _spot() -> String:
	if not running or flight.astronaut.seated():
		return ""
	for place in stations():
		var spot := place.usable(flight.astronaut.eye(), -flight.astronaut.head_basis().z)
		if spot:
			return spot
	return ""


## The F key while you look at somebody, before anything behind them.
func greet() -> bool:
	var who := visitors.aimed()
	if who == null or tether.carried:
		return false
	talk.talk_to(who)
	return true


## What the F key would do here.
func prompt() -> String:
	if not running:
		return ""
	var about := _tether_prompt()
	if about:
		return about
	var who := visitors.aimed()
	if who:
		return "F  talk to %s" % who.title
	match _spot():
		"trade": return "F  trade"
		"hangar": return "F  build a ship"
		"refinery": return "F  refine ore"
		"crafter": return "F  craft"
		"planner": return "F  change the station"
	return _vault_prompt()


func use() -> bool:
	if _open_vault():
		return true
	match _spot():
		"trade": trade.open()
		"hangar": hangar.open()
		"refinery": works_screen.show_kind("refinery")
		"crafter": works_screen.show_kind("crafter")
		"planner": planner.open()
		"tether":
			if tether.carried:
				unplug()
			elif tethered():
				refuel()
			else:
				if flight.field.on:
					flight.choose(flight.slot) # puts the part away, the hand is needed
				tether.take()
				flight.sound.play_close("remove", -8.0)
		_: return false
	return true


func screen_open() -> bool:
	return trade.visible or hangar.visible or works_screen.visible or planner.visible or talk.visible or spawn.visible


func close_screens() -> void:
	trade.close()
	hangar.close()
	works_screen.close()
	planner.close()
	talk.close()
	spawn.close()


func _process(delta: float) -> void:
	if not running or not flight.active:
		return
	if flight.astronaut.seated() and flight.astronaut.seat_ship.has_type("drill") and flight.astronaut.seat_ship.trigger:
		steps["mined"] = true
	_wait -= delta
	if _wait <= 0.0:
		_wait = SAVE_EVERY
		save()
