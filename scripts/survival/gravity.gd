class_name Gravity
extends RefCounted
## The weak pull of Ceres. It only reaches a little way up from the ground; past that, and
## everywhere else, there is none.

const PULL := 0.28 # m/s², as on the real Ceres
const TOP := 20.0 # metres above the ground where it ends
const FADE := 5.0 # and over how many metres it does

static var source: BigRock # what pulls, or null
static var station: Station # it keeps its hangar free of it, so that ships can hover in and out


## Metres per second squared at a place in the world.
static func at(place: Vector3) -> Vector3:
	if not is_instance_valid(source) or not source.is_inside_tree():
		return Vector3.ZERO
	var p := source.to_local(place)
	if p.length() > source.radius() + TOP:
		return Vector3.ZERO
	if is_instance_valid(station) and station.in_hangar(place):
		return Vector3.ZERO
	var way := p.normalized()
	var over := p.length() - source.height(way)
	if over >= TOP:
		return Vector3.ZERO
	return source.global_basis * -source.level_up(p) * PULL * clampf((TOP - over) / FADE, 0.0, 1.0)
