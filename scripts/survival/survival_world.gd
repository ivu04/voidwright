class_name SurvivalWorld
extends Node3D
## Ceres with the station on it, turned so that the sun shines on the front, and the larger
## asteroids of its belt, three of them with a station of their own. The rest of the belt is Belt.

const SUN_AT := Vector3(-0.43, 0.57, 0.68) # where the sun should stand, seen from the station
const EARTH_AT := Vector3(0.75, 0.1, -0.65) # and the Earth, as far as it can

var rock := BigRock.new()
var station := Station.new(rock, true) # the home station
var larger: Array[BigRock] = []
var outposts: Array[Station] = []


## `clock` is how many seconds the belt went round already.
func _init(clock := 0.0) -> void:
	station.transform = place(rock)
	add_child(rock)
	add_child(station)
	for i in Belt.LARGE.size():
		var large: Array = Belt.LARGE[i]
		var one := BigRock.new(large[0], 21 + i, Belt.ZONES[Belt.zone_at(large[1])][1])
		one.transform = rock.transform * Belt.place_of(large, clock)
		one.moves()
		larger.append(one)
		add_child(one)
		if large.size() > 4:
			var post := Station.new(one)
			post.set_meta("id", large[4])
			post.set_meta("name", large[5])
			post.moves()
			post.transform = one.transform * Transform3D(Basis(), stands(one))
			outposts.append(post)
			add_child(post)


func bodies() -> Array:
	return [rock, station] + larger + outposts


## Puts Ceres in place. Returns where the home station goes.
static func place(rock_body: BigRock) -> Transform3D:
	var turn := _frame(Space.TO_SUN, Space.TO_EARTH) * _frame(SUN_AT, EARTH_AT).inverse()
	var at := Transform3D(turn, -(turn * Station.PAD)) # the landing pad is the middle of the world
	rock_body.transform = at * Transform3D(Basis(), -stands(rock_body))
	return at


## Where a station has its zero on a rock: at the top.
static func stands(rock_body: BigRock) -> Vector3:
	return Vector3(-60.0, rock_body.plateau - Station.FEET, 17.0)


static func _frame(a: Vector3, b: Vector3) -> Basis:
	var x := a.normalized()
	var y := (b - x * b.dot(x)).normalized()
	return Basis(x, y, x.cross(y))
