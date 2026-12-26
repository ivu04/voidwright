class_name AutoWeld
extends RefCounted
## Welding a whole piece on by pointing at it and holding the button. All of its open seams
## grow at once and are done after TIME. Let go halfway and the welds stay half as long;
## holding again goes on from there.

const TAP := 0.1 # shorter than this leaves nothing
const TIME := 2.0 # seconds for a piece with nothing welded yet

var ship: Ship
var part: Part # the one that was pointed at
var running := false
var _runs: Array = [] # [weld, where it starts, where it will end]
var _before := 0.0 # the share that was welded already
var _t := 0.0 # 0..1 of what is left


func begin(on: Ship, what: Part) -> bool:
	ship = on
	part = what
	_runs.clear()
	var left := 0.0
	for run: Array in ship.open_runs(part):
		var bead := Weld.make(run[2], run[3], run[0], run[0], Weld.RADIUS, Part.clock)
		_runs.append([bead, run[0], run[1]])
		left += maxf(run[0].distance_to(run[1]), Weld.RADIUS)
	if _runs.is_empty():
		return false
	var done := 0.0
	for w in ship.welds:
		if w.a == part or w.b == part:
			done += Weld.length(w)
		# Only what belongs to the same seams counts, but close is good enough for a clock.
	_before = clampf(done / (done + left), 0.0, 0.95)
	_t = 0.0
	running = true
	for run: Array in _runs:
		ship.welds.append(run[0])
	return true


## How far the clock has gone round.
func share() -> float:
	return lerpf(_before, 1.0, _t)


func step(delta: float) -> void:
	if not running:
		return
	if not is_instance_valid(ship) or not ship.parts.has(part):
		running = false
		return
	_t = minf(_t + delta / (TIME * (1.0 - _before)), 1.0)
	for run: Array in _runs:
		run[0].to = run[1].lerp(run[2], _t)
		run[0].done = Part.clock
	ship.draw_welds()
	if _t >= 1.0:
		stop()


## Ends it. What is welded by now counts; what is not held by anything comes loose again.
func stop() -> void:
	if not running:
		return
	running = false
	if not is_instance_valid(ship):
		return
	if _t * TIME < TAP:
		ship.welds = ship.welds.filter(func(w: Dictionary) -> bool: return not _runs.any(func(r: Array) -> bool: return is_same(r[0], w)))
	ship.come_apart()


## Where one of the beads is growing, in the world: the one nearest to a place.
func tip(near: Vector3) -> Vector3:
	var best := near
	var gap := INF
	for run: Array in _runs:
		var p := ship.to_global(run[0].to)
		if p.distance_to(near) < gap:
			gap = p.distance_to(near)
			best = p
	return best
