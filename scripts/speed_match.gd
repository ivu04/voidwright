class_name SpeedMatch
extends RefCounted
## What the dampers of a ship or a suit keep level with after Ctrl + Z: another ship, a station or an
## asteroid, also one so far away that Belt only draws a copy of it. Without one it is Orbits.flow().

const FAR := 8000.0 # metres to look for something
const FAR_ROCKS := 2500.0 # the same for the small rocks of the belt
const BESIDE := 0.03 # radians that you may look past it

var body: Ship # null for a rock that is only a copy now
var rock := {} # its entry in Belt, or empty
var belt: Belt
var title := ""


## What somebody at `from` looks at, or null. `but` is their own ship.
static func aimed(flight: Flight, from: Vector3, dir: Vector3, but: Ship = null) -> SpeedMatch:
	var skip := but.get_rid() if but else RID()
	var hit := flight.first_hit(from, dir, FAR, skip)
	var best: float = hit.get("t", INF)
	var found: Ship = hit.get("ship")
	var far_rock := {}
	var the_belt: Belt = flight.belt if is_instance_valid(flight.belt) else null
	if the_belt:
		for o in the_belt._rocks_near(the_belt.to_local(from), FAR_ROCKS):
			if o.gone or o.ship != null:
				continue
			var at := the_belt.home_of(o).origin
			var t := (at - from).dot(dir)
			if t > 0.0 and t < minf(best, FAR_ROCKS) and at.distance_to(from + dir * t) < Belt.SIZES[o.size]:
				best = t
				far_rock = o
	if best == INF: # just beside something is good enough
		var least := BESIDE
		for s: Ship in flight.ships():
			if s != but:
				var off := _past(s.world_center() - from, dir, s.radius())
				if off < least:
					least = off
					found = s
		if the_belt:
			for o in the_belt._rocks_near(the_belt.to_local(from), FAR_ROCKS):
				if not o.gone and o.ship == null:
					var way := the_belt.home_of(o).origin - from
					var off := _past(way, dir, Belt.SIZES[o.size])
					if off < least and way.length() < FAR_ROCKS:
						least = off
						far_rock = o
	if found == null and far_rock.is_empty():
		return null
	var made := SpeedMatch.new()
	made.belt = the_belt
	made.rock = far_rock
	if far_rock.is_empty():
		made.body = found
		if the_belt:
			for o in the_belt._live:
				if is_same(o.ship, found):
					made.rock = o
		made.title = name_of(flight, found)
	else:
		made.title = _asteroid(Belt.ore_of(far_rock))
	return made


static func _past(way: Vector3, dir: Vector3, size: float) -> float:
	return way.angle_to(dir) - asin(minf(size / maxf(way.length(), 0.01), 1.0))


## What kind of thing it is, in words.
static func name_of(flight: Flight, ship: Ship) -> String:
	if ship.has_meta("name"):
		return ship.get_meta("name")
	if ship is Station:
		return "Home station"
	if ship is BigRock:
		return "Ceres" if ship == Gravity.source else "Large asteroid"
	if ship is Fixed:
		return "Station"
	if ship.parts.size() == 1 and ship.parts[0].type == "rock":
		return _asteroid(ship.parts[0].ore)
	if ship == flight.player:
		return "Your ship"
	if ship.has_meta("npc"):
		return "Other ship"
	return "Ship" if ship.has_type("core") else "Wreck"


static func _asteroid(ore: Ore) -> String:
	if ore == null:
		return "Asteroid"
	var counts := {}
	for kind in ore.kinds:
		counts[kind] = counts.get(kind, 0) + 1
	var most: int = ore.kinds[0]
	for kind: int in counts:
		if counts[kind] > counts[most]:
			most = kind
	return "Asteroid (%s)" % Items.title(Ore.KINDS[most]).trim_suffix(" ore").to_lower()


## What speeds are measured against at a place when nothing is matched.
static func usual(place: Vector3) -> String:
	if not is_instance_valid(Orbits.belt) or not Orbits.belt.is_inside_tree():
		return "open space"
	var p := Orbits.belt.to_local(place)
	for i in Belt.LARGE.size():
		if p.distance_to(Orbits.belt._where[i]) - BigRock.top_of(Belt.LARGE[i][0]) < (Belt.HOLD + Belt.LET_GO) / 2.0:
			return "Large asteroid"
	return "Ceres" if Orbits.flow(place) == Vector3.ZERO else "the belt"


## Whether it is still there. A rock of the belt turns real when you come close, and back.
func alive() -> bool:
	if not rock.is_empty():
		if not is_instance_valid(belt) or rock.gone:
			return false
		var real: Variant = rock.ship
		body = real if is_instance_valid(real) else null
		return true
	return is_instance_valid(body) and body.is_inside_tree() and not body.is_queued_for_deletion() and not body.parts.is_empty()


## These ask for alive() first.
func velocity() -> Vector3:
	return body.linear_velocity if body else belt._pace_of(rock, belt.home_of(rock).origin)


func place() -> Vector3:
	return body.get_global_transform_interpolated() * body.center_of_mass if body else belt.home_of(rock).origin


func size() -> float:
	return body.radius() if body else Belt.SIZES[rock.size]
