class_name LoadTest
extends RefCounted
## The shipyard's structure test: the ship with full tanks and storage, at full thrust
## each way, turning as hard as it can each way, and with every engine burning at once.
##
## A load of 1.0 breaks a part. As in aircraft, it has to hold SAFETY times the load of
## the test, and a good design has a MARGIN on top of that.

const SAFETY := 1.5
const MARGIN := 0.25
const THRUST := [["Forward", Vector3.FORWARD], ["Braking", Vector3.BACK], ["Right", Vector3.RIGHT],
	["Left", Vector3.LEFT], ["Up", Vector3.UP], ["Down", Vector3.DOWN]]
const TURNS := [["pitch up", Vector3.RIGHT], ["pitch down", Vector3.LEFT], ["yaw left", Vector3.UP],
	["yaw right", Vector3.DOWN], ["roll left", Vector3.BACK], ["roll right", Vector3.FORWARD]]

enum {GOOD, THIN, BAD} # grades

var parts: Array[Part] = []
var names: Array[String] = []
var cases: Array[Structure] = []
var burning: Array = [] # for each case, [part, 0..1] of the engines that fire
var mass := 0.0 # of the loaded ship
var _spins: Array[Vector3] = []
var _task := -1
# The worst of all cases, for every part and joint:
var part_load: Array[float] = []
var part_case: Array[int] = []
var joint_load: Array[float] = []
var part_most: Array[PackedFloat32Array] = []


## Works out the loads right here, and starts the sums on worker threads.
func _init(ship: Ship) -> void:
	parts = ship.parts.duplicate()
	ship.loaded = true # so that the thrusters are balanced around where its weight really is
	ship.balance()
	mass = ship.mass
	var base := Structure.from_copies(parts, ship._weld_list(), true)
	for t: Array in THRUST:
		_fly(ship, base, t[0], t[1], Vector3.ZERO)
	for t: Array in TURNS:
		_fly(ship, base, title(t[0]), Vector3.ZERO, t[1])
	for t: Array in TURNS:
		_fly(ship, base, "Forward and %s" % t[0], Vector3.FORWARD, t[1])
	var all := base.again()
	var fires := []
	var k := 0
	for i in parts.size():
		if parts[i].type in Parts.ENGINES:
			all.forces[i] = ship._pushes[k]
			if ship._pushes[k] != Vector3.ZERO:
				fires.append([parts[i], 1.0])
			k += 1
	_add("Every engine at once", all, Vector3.ZERO, fires)
	ship.loaded = false
	ship.balance()
	ship._throttles.fill(0.0)
	_task = WorkerThreadPool.add_group_task(func(i: int) -> void: cases[i].solve(_spins[i]), cases.size())


## A turn is tested as it is stopped or reversed: at full speed, with the thrusters at full power.
func _fly(ship: Ship, base: Structure, name: String, way: Vector3, turn: Vector3) -> void:
	var s := base.again()
	ship._throttles.fill(0.0)
	ship.apply_command(way, turn * 1e5, s.forces, s.torques, 40)
	var fires := []
	for i in ship._thrusters.size():
		if ship._throttles[i] > 0.0 and ship._pushes[i] != Vector3.ZERO:
			fires.append([ship._thrusters[i], ship._throttles[i]])
	_add(name, s, turn * ship.turn_rate(), fires)


func _add(name: String, s: Structure, spin: Vector3, fires: Array) -> void:
	names.append(name)
	cases.append(s)
	_spins.append(spin)
	burning.append(fires)


static func title(name: String) -> String:
	return name[0].to_upper() + name.substr(1)


## True once the results are there.
func done() -> bool:
	if _task < 0:
		return true
	if not WorkerThreadPool.is_group_task_completed(_task):
		return false
	wait()
	return true


func wait() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_task = -1
	part_load = cases[0].part_load.duplicate()
	joint_load = cases[0].joint_load.duplicate()
	part_case.resize(parts.size())
	part_case.fill(0)
	for i in parts.size():
		part_most.append(cases[0].part_most[i].duplicate())
	for c in range(1, cases.size()):
		var s := cases[c]
		for i in parts.size():
			if s.part_load[i] > part_load[i]:
				part_load[i] = s.part_load[i]
				part_case[i] = c
			for kind in Structure.FORCES.size():
				part_most[i][kind] = maxf(part_most[i][kind], s.part_most[i][kind])
		for j in joint_load.size():
			joint_load[j] = maxf(joint_load[j], s.joint_load[j])


## The load of each part in one case, or the worst of all with -1. The same for the next two.
func loads(case: int) -> Array[float]:
	return part_load if case < 0 else cases[case].part_load


func welds(case: int) -> Array[float]:
	return joint_load if case < 0 else cases[case].joint_load


func most(case: int) -> Array[PackedFloat32Array]:
	return part_most if case < 0 else cases[case].part_most


## {"load", "case"} of whatever is closest to breaking, hull and welds too.
func worst() -> Dictionary:
	var out := {"load": 0.0, "case": ""}
	for c in cases.size():
		var load: float = cases[c].worst().load
		if load > out.load:
			out = {"load": load, "case": names[c].to_lower()}
	return out


static func is_beam(part: Part) -> bool:
	return part.type in Structure.BEAMS


## [good, thin, bad] numbers of beams, hull pieces and welds.
func count(case: int) -> Dictionary:
	var out := {"beams": [0, 0, 0], "hull": [0, 0, 0], "welds": [0, 0, 0]}
	var load := loads(case)
	for i in parts.size():
		if is_beam(parts[i]):
			out.beams[grade(load[i])] += 1
		elif parts[i].type in Structure.SHEETS:
			out.hull[grade(load[i])] += 1
	for l in welds(case):
		out.welds[grade(l)] += 1
	return out


## The grade of the worst beam or weld in one case.
func case_grade(case: int) -> int:
	var n := count(case)
	return BAD if n.beams[BAD] + n.welds[BAD] > 0 else THIN if n.beams[THIN] + n.welds[THIN] > 0 else GOOD


## What is left above the safety factor, as a share: 0.25 is 25% stronger than it has to be.
static func margin(load: float) -> float:
	return 1.0 / maxf(load * SAFETY, 1e-4) - 1.0


static func grade(load: float) -> int:
	var m := margin(load)
	return BAD if m < 0.0 else THIN if m < MARGIN else GOOD
