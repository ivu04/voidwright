class_name Loot
extends Node3D
## Things that float free: ore broken out of asteroids, and what is dropped or spilled.
## Ore near the astronaut is drawn in and collected. Tools are picked up by hand.

signal collected(id: String, count: int)

const MOST := 120
const PULL := 3.0 # metres
const FAR_PULL := 9.0 # with an ore magnet in the suit
const PULL_SPEED := 5.0
const GRAB := 0.7
const SUCK_SPEED := 16.0 # into a drill
const SWALLOW := 0.8
const REACH := 3.0
const TESTS := 4 # looks for a wall in each step, for all pieces together

var pieces: Array[Dictionary] = [] # {"id", "count", "node", "v", "spin", "due", "mine"}
var suit_full := false # ore lies within reach, but the suit has no room for it
var _rest := {} # id -> the fraction of a kilogram still owed


## Ore that came loose at a place, as a few pieces.
func spill(id: String, kg: float, at: Vector3, v: Vector3, away: Vector3) -> void:
	kg += _rest.get(id, 0.0)
	var whole := floori(kg)
	_rest[id] = kg - whole
	if whole < 1:
		return
	# Pieces of the same ore close by grow, so that there are never very many.
	for p in pieces:
		if p.id == id and p.count + whole <= 15 and not p.mine and p.node.global_position.distance_to(at) < 0.8:
			p.count += whole
			_scale(p)
			return
	var count := clampi(ceili(whole / 12.0), 1, 4)
	for i in count:
		var share := whole / count + (1 if i < whole % count else 0)
		if share > 0:
			var side := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.35
			drop(id, share, at + side * 0.3, v + away * randf_range(0.5, 1.3) + side)


## `mine` means it was put there on purpose: it stays until it is picked up by hand.
func drop(id: String, count: int, at: Vector3, v: Vector3, mine := false) -> void:
	while pieces.size() >= MOST:
		pieces.pop_front().node.queue_free()
	var node := Node3D.new()
	for mesh: Mesh in Items.meshes(id):
		var m := MeshInstance3D.new()
		m.mesh = mesh
		node.add_child(m)
	add_child(node)
	node.global_transform = Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), at)
	node.reset_physics_interpolation()
	pieces.append({"id": id, "count": count, "node": node, "v": v, "spin": Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 0.7, "due": 0.0, "mine": mine})
	_scale(pieces[-1])


static func _scale(p: Dictionary) -> void:
	var size := 0.13 + 0.22 * pow(p.count / 50.0, 1.0 / 3.0) if Items.is_ore(p.id) else 1.0
	for m: Node3D in p.node.get_children():
		m.scale = Vector3.ONE * size


func clear() -> void:
	for p in pieces:
		p.node.queue_free()
	pieces.clear()


func step(delta: float, ships: Array, astronaut: Astronaut, bag: Inventory, intakes: Array[Dictionary] = []) -> void:
	var tests := TESTS
	var kept: Array[Dictionary] = []
	suit_full = false
	var pull := FAR_PULL if bag.count("mod_magnet") > 0 else PULL
	for p in pieces:
		var node: Node3D = p.node
		var at := node.global_position
		var to := astronaut.global_position - at
		var gap := to.length()
		var mouth := _mouth(p, at, intakes)
		if not mouth.is_empty():
			var in_to: Vector3 = mouth.at - at
			var far := in_to.length()
			p.v = p.v.move_toward(mouth.v + in_to / maxf(far, 0.01) * mouth.get("speed", SUCK_SPEED), 60.0 * delta)
			if far < SWALLOW and _swallow(p, mouth.stores, mouth.get("quiet", false)):
				continue
		elif _comes_by_itself(p) and gap < pull and not astronaut.seated() and bag.room(p.id) > 0:
			p.v = p.v.move_toward(astronaut.velocity + to / maxf(gap, 0.01) * PULL_SPEED, 30.0 * delta)
			if gap < GRAB and _collect(p, bag):
				continue
		else:
			if not p.get("lies", false):
				p.v += (Gravity.at(at) + Orbits.at(at)[1]) * delta
			suit_full = suit_full or (_comes_by_itself(p) and gap < pull and not astronaut.seated())
			p.due -= delta
			if p.due <= 0.0 and tests > 0:
				tests -= 1
				p.lies = false
				_bounce(p, at, ships)
		node.global_transform = Transform3D(Basis.from_euler(p.spin * delta) * node.global_basis.orthonormalized(), at + p.v * delta)
		kept.append(p)
	pieces = kept


## The nearest drill that sucks a piece in, or an empty dictionary. One whose crates are
## full, or that has no pipe to any, leaves ore floating.
static func _mouth(p: Dictionary, at: Vector3, intakes: Array[Dictionary]) -> Dictionary:
	var best := {}
	var nearest := Beams.SUCK
	if intakes.is_empty() or not _bulk(p):
		return best
	for m in intakes:
		var to: Vector3 = at - m.at
		var far := to.length()
		if far < nearest and (far < SWALLOW * 1.5 or to.dot(m.dir) > far * Beams.SIDEWAYS) and m.stores.any(func(s: Inventory) -> bool: return s.room(p.id) > 0):
			nearest = far
			best = m
	return best


## Puts a piece into storage. Returns true when all of it is in.
func _swallow(p: Dictionary, stores: Array[Inventory], quiet := false) -> bool:
	var before: int = p.count
	for s in stores:
		if p.count > 0:
			p.count = s.add(p.id, p.count)
	if p.count < before and not quiet:
		collected.emit(p.id, before - p.count)
	if p.count > 0:
		_scale(p)
		return false
	p.node.queue_free()
	return true


## Looks ahead for a wall and turns back from it. Slow pieces come to rest.
static func _bounce(p: Dictionary, at: Vector3, ships: Array) -> void:
	const SIZE := 0.12
	p.due = 0.4
	for s: Ship in ships:
		if s.world_center().distance_to(at) > s.radius() + 2.0:
			continue
		var carried := Astronaut._velocity_at(s, at)
		var way: Vector3 = p.v - carried
		var speed := way.length()
		if speed < 0.02:
			continue
		var hit := s.pick(at, way / speed)
		if hit.is_empty() or hit.t > speed * p.due + SIZE:
			continue
		if hit.t <= SIZE + speed * 0.034 and speed < 0.3 and Gravity.at(at) != Vector3.ZERO: # comes to lie there; looked at again later
			p.v = carried
			p.lies = true
			p.spin = Vector3.ZERO
			p.due = 3.0
		elif hit.t <= SIZE + speed * 0.034:
			p.v = carried + way.bounce((s.global_basis * hit.normal).normalized()) * 0.35
			p.spin *= 0.5
			p.due = 0.05
		else:
			p.due = (hit.t - SIZE) / speed


func _collect(p: Dictionary, bag: Inventory) -> bool:
	var left := bag.add(p.id, p.count)
	if left == p.count:
		return false
	collected.emit(p.id, p.count - left)
	p.count = left
	if left > 0:
		_scale(p)
		return false
	p.node.queue_free()
	return true


## Ore that was mined and what was ground down is drawn in and collected. What was dropped on purpose is not.
static func _comes_by_itself(p: Dictionary) -> bool:
	return _bulk(p) and not p.mine


## Ore, and what a grinder left over.
static func _bulk(p: Dictionary) -> bool:
	return Items.is_ore(p.id) or p.get("scrap", false)


## The piece in reach that is nearest to the line of sight, or an empty dictionary. Only
## what has to be picked up by hand.
func aimed(eye: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var nearest := 0.35
	for p in pieces:
		if _comes_by_itself(p):
			continue
		var to: Vector3 = p.node.global_position - eye
		var along := to.dot(dir)
		if along < 0.0 or along > REACH:
			continue
		var off := (to - dir * along).length()
		if off < nearest:
			nearest = off
			best = p
	return best


func pick_up(p: Dictionary, bag: Inventory) -> bool:
	if not _collect(p, bag):
		return false
	pieces.erase(p)
	return true
