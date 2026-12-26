class_name Spawner
extends Node
## Creative mode: makes a ship out of a blueprint, a bit in each step so that the game does not
## stall, and puts it down near you.

const STEP := 8.0 # milliseconds that may go into it in one step
const SPARE := 6.0 # metres between you and the ship
const FURTHER: Array[float] = [0.0, 10.0, 25.0, 50.0, 90.0, 150.0] # and more, where there is no room

var game: Survival
var _jobs: Array[Dictionary] = [] # {"name", "ship", "go": works on it and returns whether it is finished}


func _init(of_game: Survival) -> void:
	game = of_game


## A ship from a blueprint.
func add(name: String, blueprint: Array) -> void:
	var ship := Ship.new()
	var loading := ship.start_loading(blueprint)
	_begin(name, ship, func() -> bool: return ship.go_on_loading(loading, STEP))


## A ship of one of the factions, with nobody in it.
func add_enemy(side: String, kind: String) -> void:
	var job := Factions.begin(side, kind, false)
	_begin(Factions.NAMES[side + " " + kind], job.ship, func() -> bool: return Factions.go_on(job, STEP))


func _begin(name: String, ship: Ship, go: Callable) -> void:
	_jobs.append({"name": name, "ship": ship, "go": go})
	game.message.emit("Spawning %s" % name)


func busy() -> bool:
	return not _jobs.is_empty()


func clear() -> void:
	for job in _jobs:
		job.ship.free()
	_jobs.clear()


func _exit_tree() -> void:
	clear()


func _physics_process(_delta: float) -> void:
	if _jobs.is_empty() or not game.running or not game.flight.active or not _jobs[0].go.call():
		return
	var job: Dictionary = _jobs.pop_front()
	var ship: Ship = job.ship
	if ship.parts.is_empty():
		ship.free()
		game.message.emit("This ship can't be read")
		return
	var at: Variant = _place_for(ship)
	if at == null:
		ship.free()
		game.message.emit("There is no room for %s here" % job.name)
		return
	put_down(ship, job.name, at)
	game.message.emit("%s is here" % job.name)


## A finished ship comes into the world, and is yours.
func put_down(ship: Ship, name: String, at: Transform3D) -> void:
	ship.set_meta("name", name)
	var a := game.flight.astronaut
	ship.linear_velocity = a.seat_ship.linear_velocity if a.seated() else Vector3.ZERO # or you would run into it
	game.flight.take_in(ship, at)
	ship._after_loss() # sections that were never welded on drift off straight away
	if ship.plan == null:
		ship.plan = RepairPlan.of(ship)
	game.flight.carriers.outfit(ship, true)
	game.flight.player = ship


## The way you look, or level with the ground if there is gravity.
func facing() -> Basis:
	var a := game.flight.astronaut
	var view := a.head_basis().orthonormalized()
	var up := view.y
	var ahead := -view.z
	var pull := Gravity.at(a.seat_ship.world_center() if a.seated() else a.global_position)
	if pull != Vector3.ZERO:
		up = -pull.normalized()
		ahead = ahead.slide(up)
		if ahead.length() < 0.1: # looking straight up or down
			ahead = view.y.slide(up)
		ahead = ahead.normalized()
	return Basis.looking_at(ahead, up)


## Where there is room for a ship, in front of you if possible and pointing the way you look, or null.
func _place_for(ship: Ship) -> Variant:
	var a := game.flight.astronaut
	var me := a.seat_ship.world_center() if a.seated() else a.global_position
	var gap := ship.radius() + SPARE + (a.seat_ship.radius() if a.seated() else 0.0)
	var turn := facing()
	var up := turn.y
	var ahead := -turn.z
	for more in FURTHER:
		for way: Vector3 in [ahead, (ahead + up).normalized(), turn.x, -turn.x, up, -up, -ahead]:
			var at := Transform3D(turn, me + way * (gap + more) - turn * ship.center_of_mass)
			at = game.above_ground(ship, at)
			if _free(at * ship.center_of_mass, ship.radius()):
				return at
	return null


func _free(middle: Vector3, radius: float) -> bool:
	if game.flight.astronaut.global_position.distance_to(middle) < radius:
		return false
	for other: Ship in game.flight.ships():
		if other == game.rock:
			continue # above_ground() took care of it
		var gap := other.gap_to(other.to_local(middle)) if other is Fixed else other.world_center().distance_to(middle) - other.radius()
		if gap < radius:
			return false
	return true
