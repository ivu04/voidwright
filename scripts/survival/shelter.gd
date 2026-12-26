class_name Shelter
extends RefCounted
## The hangars of the stations, where nothing gets damaged: no crash, no shot and no overload
## breaks a ship there. Building, welding and the grinder in the hand still work.

const INSIDE := AABB(Vector3(50.5, -1.5, -38.0), Vector3(53.0, 21.5, 36.0)) # the whole hangar in the space of Station.HANGAR, walls and both openings included

static var stations: Array[Station] = []


static func covers(at: Vector3) -> bool:
	for station in stations:
		if is_instance_valid(station) and INSIDE.has_point(station.to_hangar(at)):
			return true
	return false
