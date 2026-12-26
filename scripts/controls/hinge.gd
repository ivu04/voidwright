class_name Hinge
extends RefCounted
## A hinge on a ship: two halves, each a part of its own, held together by a pin.
## Everything welded to one half turns around the pin, and the ship stays one body.
## The halves themselves say how far the hinge is open: no angle is stored anywhere.
##
## Its settings are in the fixed half, see DEFAULTS. Angles are in degrees.

const HALVES := {"barrel": "barrel_b", "ram": "ram_b"} # fixed half -> turning half
## Where the pin is on each half. It runs along X, and the turning half rises towards +Y.
const PIN := {"barrel": Vector3(0, 0.1, -0.1475), "barrel_b": Vector3(0, 0.1, 0.1475),
	"ram": Vector3(0, 0, -0.345), "ram_b": Vector3(0, 0, 0.345)}
const DEFAULTS := {"closed": 0.0, "open": 90.0, "torque": 0.6, "speed": 0.35, "hold": true}
const RAM_FROM := Vector3(0, 0.275, 0.60) # where the ram is held, seen from the pin
const RAM_TO := Vector3(0, 0.245, -0.20)
const RAMP := 8.0 # how quickly it slows down before it arrives, 1/s
const PLAY := 0.02 # metres that two parts may sink into each other before the hinge stops
const LOOK := 2.0 # degrees looked ahead for things in the way

var ship: Ship
var a: Part # the fixed half, which has the settings
var b: Part
var buttons: Array[Part] = [] # wired to it
var leader: Hinge # hinges in line that hold the same door turn as one, and this one speaks for them
var mates: Array[Hinge] = [] # the others of them
var angle := 0.0
var speed := 0.0 # degrees per second, more is opening
var test := -1.0 # an angle asked for from the arm screen, until a button is pressed
var locked := false # both halves are joined some other way as well
var blocked: Part # what is in the way
var weak := false # it pushes as hard as it may and does not get there
var side: Array[Part] = [] # what moves
var sense := 1.0 # -1 if it is the fixed half that moves

var _revision := -1 # of the ship, when `side` was found
var _inertia := 1.0
var _mass := 0.0
var _middle := Vector3.ZERO # of what moves, in ship space
var _others: Array[Part] = [] # near enough to be hit
var _areas: Array[AABB] = []
var _pass := {} # pairs that are allowed to overlap
var _clear := [0.0, 0.0] # free from here to here
var _rest := 0 # steps until it tries again whether the way is free


# --- The two halves ----------------------------------------------------------------------

static func is_half(type: String) -> bool:
	return PIN.has(type)


## Where the turning half goes for a fixed half at `at`.
static func other_side(type: String, at: Transform3D, degrees := 0.0) -> Transform3D:
	return at * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(degrees)), PIN[type]) * Transform3D(Basis(), -PIN[HALVES[type]])


static func fits(first: Part, second: Part) -> bool:
	return HALVES.get(first.type, "") == second.type and (first.xform * PIN[first.type]).distance_to(second.xform * PIN[second.type]) < 0.03 \
		and first.xform.basis.x.dot(second.xform.basis.x) > 0.999


static func angle_of(first: Part, second: Part) -> float:
	var y := first.xform.basis.inverse() * second.xform.basis.y
	var angle := rad_to_deg(atan2(y.z, y.y))
	return angle if angle > -90.0 else angle + 360.0


## Settings that are safe to use, whatever a file says.
static func clean(type: String, data: Variant) -> Dictionary:
	var out := DEFAULTS.duplicate()
	if data is Dictionary:
		for key: String in ["closed", "open", "torque", "speed"]:
			var most: float = Parts.stat(type, "most") if key in ["closed", "open"] else 1.0
			if (data.get(key) is float or data.get(key) is int) and is_finite(data[key]):
				out[key] = clampf(data[key], 0.0 if most > 1.0 else 0.05, most)
		if data.get("hold") is bool:
			out.hold = data.hold
	return out


## Degrees per second that it is set to.
static func pace(half: Part) -> float:
	return half.setup.speed * Parts.stat(half.type, "fastest")


## The moving pieces of a ram, for a fixed half: name -> place on it.
static func ram_pose(degrees: float) -> Dictionary:
	var to := Basis(Vector3.RIGHT, deg_to_rad(degrees)) * RAM_TO
	var line := to - RAM_FROM
	var aim := Basis.looking_at(line.normalized(), Vector3.UP)
	var pin := Transform3D(Basis(), PIN.ram)
	return {"ram_barrel": pin * Transform3D(aim, RAM_FROM), "ram_rod": pin * Transform3D(aim, to),
		"ram_mid": pin * Transform3D(aim, RAM_FROM + line.normalized() * (0.315 + (line.length() - 0.367) * 0.5))}


## Whether both turn around the same line.
func in_line(other: Hinge) -> bool:
	var way := axis()
	var off := other.pin() - pin()
	return absf(way.dot(other.axis())) > 0.9995 and (off - way * off.dot(way)).length() < 0.02


## This one and all that turn with it.
func together() -> Array[Hinge]:
	var out: Array[Hinge] = [self]
	out.append_array(mates)
	return out


## Puts the ram of a hinge that has one where it belongs.
func dress() -> void:
	if a.type != "ram" or a.node == null:
		return
	var pose := ram_pose(angle)
	for name: String in pose:
		var piece: MeshInstance3D = a.node.get_node_or_null(name)
		if piece == null:
			piece = MeshInstance3D.new()
			piece.name = name
			piece.mesh = Looks.mesh("controls", name)
			a.node.add_child(piece)
		piece.transform = pose[name]


# --- Moving --------------------------------------------------------------------------------

## The angle it is told to go to, or -1 when nothing tells it.
func goal() -> float:
	if test >= 0.0 and (ship.hinges.source or ship.freeze):
		return test
	if ship.freeze or not powered(): # in the shipyard buttons do nothing
		return -1.0
	return a.setup.open if buttons.any(PushButton.is_on) else a.setup.closed


func powered() -> bool:
	return not buttons.is_empty() and ship.hinges.source


func title() -> String:
	return Parts.DEFS[a.type].name


## Whether it still has somewhere to go.
func wants() -> bool:
	var to := goal()
	if to < 0.0:
		return not a.setup.hold and not ship.freeze
	return absf(to - angle) > 0.02 or speed != 0.0


## One physics step. Returns by how many degrees it turned.
func step(delta: float, pull: Vector3) -> float:
	var to := goal()
	weak = false
	if not wants():
		speed = 0.0
		return 0.0
	if _revision != ship._revision:
		_look_around()
	if locked:
		speed = 0.0
		return 0.0
	# What the ship's own motion does to the moving side, around the pin.
	var load := axis().dot((_middle - pin()).cross(pull * _mass)) * sense
	var force := 0.0
	for h in together():
		force += Parts.stat(h.a.type, "torque") * a.setup.torque
	var now := deg_to_rad(speed)
	if to < 0.0: # nothing holds it but a little friction
		now += (load / _inertia - now * 1.2) * delta
		if absf(now) < 0.004 and absf(load / _inertia) < 0.01:
			now = 0.0
	else:
		var left := to - angle
		var want := deg_to_rad(signf(left) * minf(pace(a), absf(left) * RAMP + 0.6))
		var need := _inertia * (want - now) / delta - load
		var given := clampf(need, -force, force)
		now += (given + load) / _inertia * delta
		weak = absf(need) > force * 1.001 and signf(left) * now < deg_to_rad(0.5)
	speed = rad_to_deg(now)
	var next := angle + speed * delta
	if to >= 0.0 and absf(to - angle) <= absf(speed) * delta * 1.0001 and signf(to - angle) == signf(speed):
		next = to
		speed = 0.0
	var most := Parts.stat(a.type, "most")
	if next < 0.0 or next > most:
		next = clampf(next, 0.0, most)
		speed = 0.0
	var free := _reach(next)
	if absf(free - next) > 0.001:
		next = free
		speed = 0.0
	else:
		blocked = null
	return next - angle


func pin() -> Vector3:
	return a.xform * PIN[a.type]


func axis() -> Vector3:
	return a.xform.basis.x


## What a turn by some degrees does to everything on the moving side, in ship space.
func turn(degrees: float) -> Transform3D:
	var basis := Basis(axis().normalized(), deg_to_rad(degrees) * sense)
	var at := pin()
	return Transform3D(basis, at - basis * at)


## Finds what moves, how heavy it is, and what it could run into.
func _look_around() -> void:
	_revision = ship._revision
	var links := ship.links(together())
	side = Ship.reached(b, links)
	sense = 1.0
	locked = side.has(a)
	if locked:
		return
	var rest := Ship.reached(a, links)
	if _weight(side) > _weight(rest):
		var swap := side
		side = rest
		rest = swap
		sense = -1.0
	_mass = 0.0
	_middle = Vector3.ZERO
	for part in side:
		_mass += part.mass()
		_middle += part.center() * part.mass()
	_middle /= maxf(_mass, 0.001)
	_inertia = 0.05
	var at := pin()
	var way := axis()
	var far := 0.0
	for part in side:
		var out := part.center() - at
		var size := part.extent()
		_inertia += part.mass() * ((out - way * out.dot(way)).length_squared() + size.length_squared() / 12.0)
		far = maxf(far, out.length() + size.length() / 2.0)
	_others.clear()
	_areas.clear()
	for part in rest:
		var area := part.xform * part.bounds
		if at.clamp(area.position, area.end).distance_to(at) < far:
			_others.append(part)
			_areas.append(area)
	_pass.clear()
	_clear = [angle, angle]
	_rest = 0


static func _weight(parts: Array[Part]) -> float:
	var sum := 0.0
	for part in parts:
		sum += part.mass() + (1e6 if part.type == "core" else 0.0)
	return sum


## How far it can go towards an angle before something is in the way.
func _reach(to: float) -> float:
	var end := 1 if to > angle else 0
	var way := 1.0 if end == 1 else -1.0
	if blocked and _rest > 0 and (to - _clear[end]) * way > 0.0:
		_rest -= 1
		return _clear[end]
	while (to - _clear[end]) * way > 0.0:
		var next := clampf(_clear[end] + LOOK * way, 0.0, Parts.stat(a.type, "most"))
		var hit := _hit_at(next)
		if hit == null:
			_clear[end] = next
			continue
		var bad := next # find the last free spot
		for i in 5:
			var mid: float = (_clear[end] + bad) / 2.0
			var part := _hit_at(mid)
			if part:
				bad = mid
				hit = part
			else:
				_clear[end] = mid
		blocked = hit
		_rest = 30
		return _clear[end]
	return to


## What the moving side would be stuck in at an angle, or null.
func _hit_at(degrees: float) -> Part:
	var by := turn(degrees - angle)
	for part in side:
		var area := by * part.xform * part.bounds
		for i in _others.size():
			if not area.intersects(_areas[i]) or _pass.has([part, _others[i]]):
				continue
			if together().any(func(h: Hinge) -> bool: return (part == h.b and _others[i] == h.a) or (part == h.a and _others[i] == h.b)):
				continue
			if not _overlap(part, _others[i], by * part.xform):
				continue
			if _overlap(part, _others[i], part.xform): # was so before it moved
				_pass[[part, _others[i]]] = true
				continue
			return _others[i]
	return null


## Whether two parts share space, more than PLAY deep, with the first one at `at`.
static func _overlap(first: Part, second: Part, at: Transform3D) -> bool:
	var to_second := second.xform.affine_inverse() * at
	var to_first := to_second.affine_inverse()
	for s in first.solids:
		var box := to_second * s.bounds
		for t in second.solids:
			if box.intersects(t.bounds) and not _apart(s, t, to_first) and not _apart(t, s, to_second):
				return true
	return false


## Whether one face of `s` has all of `t` in front of it, but for PLAY.
static func _apart(s: Convex, t: Convex, to_s: Transform3D) -> bool:
	for plane in s.planes:
		var low := INF
		for face in t.faces:
			for p in face:
				low = minf(low, plane.distance_to(to_s * p))
			if low <= -PLAY:
				break
		if low > -PLAY:
			return true
	return false
