class_name Orbits
extends RefCounted
## How everything in the belt goes round Ceres. What drifts there without doing anything stays level with
## the rocks around it: `flow` is the velocity that counts as standing still at a place, and `pull` is
## what keeps something that moves like that on its circle. Both are zero near Ceres and outside the belt.

const PACE := 5.0 # m/s, at PACE_AT metres from the middle of Ceres. Further out it is slower, as it would be
const PACE_AT := 8000.0

static var belt: Belt # what goes round, or null


## Radians per second of a circle around Ceres.
static func rate(r: float) -> float:
	return PACE * sqrt(PACE_AT / r) / r


static func flow(place: Vector3) -> Vector3:
	return at(place)[0]


## [flow, pull], in m/s and m/s².
static func at(place: Vector3) -> Array:
	return belt.orbit_at(place) if is_instance_valid(belt) and belt.is_inside_tree() else [Vector3.ZERO, Vector3.ZERO]
