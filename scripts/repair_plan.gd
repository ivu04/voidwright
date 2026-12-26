class_name RepairPlan
extends RefCounted
## The blueprint that a ship carries, to put back what it lost: anywhere with the welder, see
## FieldBuilder.show_repairs(), or by the robots in a hangar, see Printer.mend().
## Every part remembers in Part.slot which entry of the blueprint it is, and so do all pieces it
## breaks into. Lines have the same in "slot". What was added since and is not in here has -1.

const SAME := 0.04 # metres that a part may be from its place and still count as in it
const WELDED := 0.9 # share of its welds that a part may be left with before that counts as damage

var data: Array = [] # as Ship.to_blueprint() makes it, without what lies in the crates and who sits where
var _entries: Array[Dictionary] = [] # those of the parts
var _lines: Array[Dictionary] = []
var _models: Array[Part] = [] # each part as it should be, or null
var _welds := {} # number of a part -> the welds on it: [a, b, from, to, r]. `a` is the beam
var _mounts: Variant = null # number of a part -> [those that hold it without welds], see _held_by()


func _init(blueprint: Array = []) -> void:
	for d: Variant in blueprint:
		_add(d)


## What a ship is like now, as its blueprint. A part that broke up counts as one whole part.
static func of(ship: Ship) -> RepairPlan:
	var out := RepairPlan.new()
	var known := {} # of pieces: what they were -> number
	var all := ship.to_blueprint()
	for i in ship.parts.size():
		var part := ship.parts[i]
		var was := [part.type, part.xform, part.size]
		if not part.whole and known.has(was):
			part.slot = known[was]
			continue
		part.slot = out._entries.size()
		if not part.whole:
			known[was] = part.slot
		out._add(all[i])
	for i in ship.lines.size():
		ship.lines[i]["slot"] = i
	for d: Dictionary in all.slice(ship.parts.size()):
		if d.has("weld"):
			d.weld = d.weld.map(func(i: int) -> int: return ship.parts[i].slot)
		elif d.has("line"):
			for e: int in [0, 2]:
				if d.line[e] >= 0:
					d.line[e] = ship.parts[d.line[e]].slot
		out._add(d)
	return out


func _add(d: Variant) -> void:
	if not d is Dictionary:
		return
	d = d.duplicate()
	data.append(d)
	if Ship._numbers(d.get("weld"), 2) and Ship._numbers(d.get("p"), 6):
		var a := int(d.weld[0])
		var b := int(d.weld[1])
		if model(a) == null or model(b) == null:
			return
		if not Weld.is_beam(model(a)):
			var swap := a
			a = b
			b = swap
		var weld := [a, b, Vector3(d.p[0], d.p[1], d.p[2]), Vector3(d.p[3], d.p[4], d.p[5]), clampf(float(d.get("r", Weld.RADIUS)), Weld.THINNEST, Weld.THICKEST)]
		for i: int in [a] if a == b else [a, b]:
			_welds.get_or_add(i, []).append(weld)
	elif Ship._numbers(d.get("line"), 4):
		_lines.append(d)
	elif d.get("t") is String:
		d.erase("c")
		d.erase("o")
		_entries.append(d)
		_models.append(_make(d))
		_mounts = null


static func _make(d: Dictionary) -> Part:
	var type: String = "core" if d.t == "cockpit" else d.t
	if not Parts.DEFS.has(type) or not (Ship._numbers(d.get("p"), 3) and Ship._numbers(d.get("q"), 4) and Ship._numbers(d.get("s"), 3)):
		return null
	var q := Quaternion(d.q[0], d.q[1], d.q[2], d.q[3])
	if q.length_squared() < 0.01:
		return null
	return Part.create(type, Transform3D(Basis(q.normalized()), Vector3(d.p[0], d.p[1], d.p[2])), Vector3(d.s[0], d.s[1], d.s[2]))


## A part as the blueprint has it, or null. Not for changing.
func model(i: int) -> Part:
	return _models[i] if i >= 0 and i < _models.size() else null


## A new part for a place in the blueprint.
func fresh(i: int, at: Transform3D) -> Part:
	var part := Part.create(model(i).type, at, model(i).size)
	part.setup = Parts.settings(part.type, _entries[i].get("u"))
	part.coat = Coat.from_data(_entries[i].get("k"))
	part.plating = Coat.plating_from(part.type, _entries[i].get("mat"))
	part.foot = Feet.clean(_entries[i].get("foot"))
	part.slot = i
	return part


# --- Changes that are meant to stay ----------------------------------------------------------------

## The ship is about to lose this part: its paint and its settings are to come back too.
func remember(part: Part) -> void:
	if model(part.slot) == null:
		return
	var d := _entries[part.slot]
	d.erase("k")
	if not part.coat.is_empty():
		d["k"] = Coat.to_data(part.coat)
	d.erase("mat")
	if part.plating > 0:
		d["mat"] = part.plating
	if part.foot > 0.0:
		d["foot"] = part.foot
	if not part.setup.is_empty():
		d["u"] = part.setup.duplicate()


## Takes in everything on the ship that was built on and is whole, with its welds and lines.
func take_in(ship: Ship) -> void:
	var added := {}
	for part in ship.parts:
		if part.slot >= 0 or not part.whole:
			continue
		part.slot = _entries.size()
		added[part] = true
		var at := _home(ship, part)
		var q := at.basis.get_rotation_quaternion()
		_add({"t": part.type, "p": [at.origin.x, at.origin.y, at.origin.z], "q": [q.x, q.y, q.z, q.w], "s": [part.size.x, part.size.y, part.size.z]})
		remember(part)
	for w in ship.welds if not added.is_empty() else []:
		if not (added.has(w.a) or added.has(w.b)) or w.a.slot < 0 or w.b.slot < 0:
			continue
		var to: Transform3D = model(w.a.slot).xform * w.a.xform.affine_inverse()
		var from: Vector3 = to * w.from
		var end: Vector3 = to * w.to
		_add({"weld": [w.a.slot, w.b.slot], "p": [from.x, from.y, from.z, end.x, end.y, end.z], "r": w.r})
	for l in ship.lines:
		if l.get("slot", -1) >= 0 or (l.i >= 0 and l.a.slot < 0) or (l.k >= 0 and l.b.slot < 0) \
				or (l.has("from") and l.from.get("slot", -1) < 0) or (l.has("on") and l.on.get("slot", -1) < 0):
			continue
		var path := []
		for p: Vector3 in l.path.slice(1, -1):
			path.append_array([p.x, p.y, p.z])
		var d := {"line": [l.a.slot if l.a else -1, l.i, l.b.slot if l.b else -1, l.k], "kind": l.kind, "path": path}
		if l.has("from"):
			d["from"] = l.from.slot
		if l.has("on"):
			d["on"] = l.on.slot
		if l.i < 0:
			d["at"] = [l.path[0].x, l.path[0].y, l.path[0].z]
		if l.k < 0:
			d["to"] = [l.path[-1].x, l.path[-1].y, l.path[-1].z]
		l["slot"] = _lines.size()
		_add(d)


## Where a new part belongs in the blueprint: what it is welded to may hang on a hinge that is open.
func _home(ship: Ship, part: Part) -> Transform3D:
	for w in ship.welds:
		var other: Part = w.b if w.a == part else w.a if w.b == part else null
		if other and other != part and model(other.slot):
			return model(other.slot).xform * other.xform.affine_inverse() * part.xform
	return part.xform


## Which missing part of the blueprint a piece is that was put onto the ship, or -1.
func place_for(ship: Ship, part: Part) -> int:
	var here := on(ship)
	for i in _models.size():
		var m := _models[i]
		if m and not here.has(i) and m.type == part.type and m.size.is_equal_approx(part.size):
			var at := place(i, here)
			if at.origin.distance_to(part.xform.origin) < SAME * 1.5 and at.basis.get_rotation_quaternion().angle_to(part.xform.basis.get_rotation_quaternion()) < 0.05:
				return i
	return -1


# --- What is wrong --------------------------------------------------------------------------------------

## What there is of the blueprint: number -> [parts], several where one broke up.
func on(ship: Ship) -> Dictionary:
	var out := {}
	for part in ship.parts:
		if model(part.slot):
			if not out.has(part.slot):
				out[part.slot] = [] as Array[Part]
			out[part.slot].append(part)
	return out


## The parts that hold one without welds: hard points, crates, control panels, the other half of a hinge.
func _held_by(i: int) -> Array:
	if _mounts == null:
		_mounts = {}
		var some := range(_models.size()).filter(func(n: int) -> bool:
			var m := _models[n]
			return m != null and (Parts.MOUNTS.has(m.type) or Parts.MOUNT_FACE.has(m.type) or m.type == "crate" or Hinge.is_half(m.type)))
		for n in some.size():
			for k in range(n + 1, some.size()):
				var a := _models[some[n]]
				var b := _models[some[k]]
				if a.xform.origin.distance_squared_to(b.xform.origin) > 25.0:
					continue
				if Parts.is_mounted(a, b) or Parts.is_mounted(b, a) or Parts.crates_meet(a, b) or _hinged(a, b) or _hinged(b, a):
					_mounts.get_or_add(some[n], []).append(some[k])
					_mounts.get_or_add(some[k], []).append(some[n])
		for n in _models.size(): # control panels lock onto seats, beams and each other
			for k in _models.size() if _models[n] and Panels.TYPES.has(_models[n].type) else 0:
				var other := _models[k]
				if k != n and other and not _mounts.get(n, []).has(k) and Panels.hold(_models[n], other):
					_mounts.get_or_add(n, []).append(k)
					_mounts.get_or_add(k, []).append(n)
	return _mounts.get(i, [])


## Whether these are the two halves of one hinge. Their pin is one, however far it is open.
static func _hinged(a: Part, b: Part) -> bool:
	return Hinge.HALVES.has(a.type) and Hinge.fits(a, b)


func _beside(i: int) -> Array:
	var out := []
	for w: Array in _welds.get(i, []):
		var other: int = w[1] if w[0] == i else w[0]
		if other != i and not out.has(other):
			out.append(other)
	return out + _held_by(i)


## Whether anything that holds a part is there, so that it can be put back.
func can_hold(i: int, here: Dictionary) -> bool:
	return here.has(i) or here.is_empty() or _beside(i).any(func(n: int) -> bool: return here.has(n))


## Where a part goes in ship space. If what it hangs on was moved by a hinge, it goes along.
func place(i: int, here: Dictionary) -> Transform3D:
	if here.has(i):
		return here[i][0].xform
	var seen := {i: true}
	var next := [i]
	while not next.is_empty():
		var n: int = next.pop_front()
		for other: int in _beside(n):
			if here.has(other):
				var at: Transform3D = (here[other][0].xform * _models[other].xform.affine_inverse() * _models[i].xform).orthonormalized()
				return _models[i].xform if at.is_equal_approx(_models[i].xform) else at # exactly, so that rounding does not add up
			if not seen.has(other):
				seen[other] = true
				next.append(other)
	return _models[i].xform


## All that is to be repaired: [{"slot", "share"}] with how much of the part is gone, 0..1, and
## [{"line"}] for cables and pipes whose ends are there.
func needs(ship: Ship) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var here := on(ship)
	var left := {} # [a, b] -> metres of weld
	for w in ship.welds:
		var pair := [w.a.slot, w.b.slot]
		left[pair] = left.get(pair, 0.0) + Weld.length(w)
	for i in _models.size():
		var m := _models[i]
		if m == null:
			continue
		var share := 0.0
		var broken := true
		if not here.has(i):
			share = 1.0
		elif Parts.is_structure(m.type):
			broken = here[i].size() > 1 or not here[i][0].whole
			if broken:
				var mass := 0.0
				for piece: Part in here[i]:
					mass += piece.mass()
				share = clampf(1.0 - mass / m.mass(), 0.0, 1.0)
		else:
			var full := Parts.stat(m.type, "hp")
			broken = here[i][0].hp < full * 0.995
			share = clampf(1.0 - here[i][0].hp / full, 0.0, 1.0) if broken else 0.0
		if not broken:
			broken = _lost_welds(i, here, left)
		if broken:
			out.append({"slot": i, "share": share})
	for k in _broken_lines(ship, here):
		out.append({"line": k})
	return out


## Whether a part has lost welds to a beam that is still there.
func _lost_welds(i: int, here: Dictionary, left: Dictionary) -> bool:
	var want := {}
	for w: Array in _welds.get(i, []):
		if w[1] == i and w[0] != i and here.has(w[0]) and _aligned(w[0], i, here):
			want[w[0]] = want.get(w[0], 0.0) + w[2].distance_to(w[3])
	return want.keys().any(func(a: int) -> bool:
		return left.get([a, i], 0.0) + left.get([i, a], 0.0) < want[a] * WELDED - 0.01)


## Whether two parts are to each other as the blueprint has it.
func _aligned(a: int, b: int, here: Dictionary) -> bool:
	return (here[a][0].xform * _models[a].xform.affine_inverse() * _models[b].xform).origin.distance_to(here[b][0].xform.origin) < SAME


# --- Putting it back -----------------------------------------------------------------------------------------

## Makes one part whole again, with its welds. Returns the part that is there now, or null if there
## is nothing to hold it.
func restore(ship: Ship, i: int, more_to_come := false) -> Part:
	ship._finish_job()
	var here := on(ship)
	if model(i) == null or not can_hold(i, here):
		return null
	var part: Part
	var others: Array[Part] = [] # that were built on and are not in the blueprint
	if here.has(i) and here[i].size() == 1 and (here[i][0].whole or not Parts.is_structure(here[i][0].type)):
		part = here[i][0]
		ship.mend_device(part)
	else:
		var at := place(i, here)
		for old: Part in here.get(i, []):
			for w in ship.welds:
				var other: Part = w.b if w.a == old else w.a if w.b == old else null
				if other and other.slot < 0 and not others.has(other):
					others.append(other)
			ship.remove_part(old)
		part = fresh(i, at)
		ship.add_part(part, false)
		here[i] = [part] as Array[Part]
	for pair: Array in ship._torn.keys(): # it locks on again
		if part in pair:
			ship._torn.erase(pair)
	var redo := {}
	for w: Array in _welds.get(i, []):
		var other: int = w[1] if w[0] == i else w[0]
		if here.has(other) and (other == i or _aligned(other, i, here)):
			redo[other] = true
	ship.welds = ship.welds.filter(func(w: Dictionary) -> bool:
		return not (w.a.slot == i and redo.has(w.b.slot)) and not (w.b.slot == i and redo.has(w.a.slot)))
	var shift := Transform3D() if part.xform.is_equal_approx(_models[i].xform) else part.xform * _models[i].xform.affine_inverse()
	for w: Array in _welds.get(i, []):
		var other: int = w[1] if w[0] == i else w[0]
		if not redo.has(other):
			continue
		var stand_in: Part = part if other == i else here[other][0]
		var bead := Weld.make(part if w[0] == i else stand_in, part if w[1] == i else stand_in, shift * w[2], shift * w[3], w[4], Part.clock)
		if stand_in == part or stand_in.whole:
			ship.welds.append(bead)
		else: # it holds on to what is left there
			ship.welds.append_array(Weld.hand_over(bead, stand_in, here[other]))
	for run: Array in ship.open_runs(part) if not others.is_empty() else []:
		if run[2] in others or run[3] in others:
			ship.welds.append(Weld.make(run[2], run[3], run[0], run[1], Weld.RADIUS, Part.clock))
	if not more_to_come:
		ship.refresh()
	return part


## Puts back everything. Returns the parts that were made anew.
func restore_all(ship: Ship) -> Array[Part]:
	var had := {}
	for part in ship.parts:
		had[part] = true
	var left := needs(ship).filter(func(n: Dictionary) -> bool: return n.has("slot")).map(func(n: Dictionary) -> int: return n.slot)
	var before := -1
	while left.size() != before: # what holds others comes first
		before = left.size()
		left = left.filter(func(i: int) -> bool: return restore(ship, i, true) == null)
	ship.refresh()
	restore_lines(ship)
	return ship.parts.filter(func(p: Part) -> bool: return not had.has(p))


# --- Cables and pipes -------------------------------------------------------------------------------------------

func line_kind(k: int) -> String:
	return _lines[k].kind


## The parts at the ends of a line, as [number, port] for each end that is in a port.
static func _ports(d: Dictionary) -> Array:
	var out := []
	for e: int in [0, 2]:
		if d.line[e + 1] >= 0:
			out.append([int(d.line[e]), int(d.line[e + 1])])
	return out


## Where a line runs in ship space, or [] if something at its ends is missing or not in its place.
func line_path(k: int, here: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var d := _lines[k]
	for port: Array in _ports(d):
		if not here.has(port[0]) or not here[port[0]][0].xform.is_equal_approx(_models[port[0]].xform) \
				and here[port[0]][0].xform.origin.distance_to(_models[port[0]].xform.origin) > SAME:
			return out
	for e: int in [0, 2]:
		if e == 2:
			for i in d.path.size() / 3:
				out.append(Vector3(d.path[i * 3], d.path[i * 3 + 1], d.path[i * 3 + 2]))
		var spot: Variant = d.get("to" if e else "at")
		if d.line[e + 1] >= 0:
			out.append(Lines.port(_models[int(d.line[e])], int(d.line[e + 1]))[0])
		elif Ship._numbers(spot, 3):
			out.append(Vector3(spot[0], spot[1], spot[2]))
	return out


func _broken_lines(ship: Ship, here: Dictionary) -> Array[int]:
	var there := {} # number -> how many metres, in how many pieces
	var taken := {} # [number of a part, port] in use
	for l in ship.lines:
		var k: int = l.get("slot", -1)
		if k >= 0:
			var sum: Array = there.get_or_add(k, [0.0, 0, 0])
			sum[0] += Lines.length(l)
			sum[1] += 1
			sum[2] += (1 if l.i == Lines.LOOSE else 0) + (1 if l.k == Lines.LOOSE else 0)
		else:
			for end: Array in [[l.a, l.i], [l.b, l.k]]:
				if end[1] >= 0:
					taken[[end[0].slot, end[1]]] = true
	var out: Array[int] = []
	for k in _lines.size():
		var d := _lines[k]
		var path := line_path(k, here)
		if path.size() < 2 or not Lines.RADIUS.has(d.get("kind")):
			continue
		var loose := (1 if d.line[1] == Lines.LOOSE else 0) + (1 if d.line[3] == Lines.LOOSE else 0)
		var long := 0.0
		for n in path.size() - 1:
			long += path[n].distance_to(path[n + 1])
		if there.has(k) and there[k][1] == 1 and there[k][2] <= loose and there[k][0] > long * 0.98 - 0.05:
			continue
		if _ports(d).any(func(p: Array) -> bool: return taken.has(p)):
			continue # somebody laid another one there
		var hosts := ["from", "on"].filter(func(key: String) -> bool: return d.has(key)).map(func(key: String) -> int: return int(d[key]))
		if hosts.all(func(h: int) -> bool: return h in out or there.has(h)):
			out.append(k)
	return out


## Lays all broken lines again whose ends are there, or only `one` and what goes with it.
func restore_lines(ship: Ship, one := -1) -> void:
	var here := on(ship)
	var broken := _broken_lines(ship, here)
	if broken.is_empty():
		return
	var again := {}
	if one < 0:
		for k in broken:
			again[k] = true
	else:
		again[one] = true
	for k in _lines.size(): # hosts come before what is joined to them
		var d := _lines[k]
		for key: String in ["from", "on"]:
			if not d.has(key):
				continue
			if again.has(k) and int(d[key]) in broken:
				again[int(d[key])] = true
			if again.has(int(d[key])) and line_path(k, here).size() >= 2:
				again[k] = true
	for l: Dictionary in ship.lines.duplicate():
		if again.has(l.get("slot", -1)):
			ship.remove_line(l)
	for l: Dictionary in ship.lines.duplicate(): # and what cutting off the end of a line left of it
		if again.has(l.get("slot", -1)):
			ship.remove_line(l)
	var made: Array[Part] = []
	for i in _models.size():
		made.append(here[i][0] if here.has(i) else null)
	var laid: Array[Dictionary] = []
	for k in _lines.size():
		laid.append({})
	for l in ship.lines:
		if l.get("slot", -1) >= 0:
			laid[l.slot] = l
	for k in _lines.size():
		if again.has(k):
			laid[k] = ship._load_line(_lines[k], made, laid)
			if not laid[k].is_empty():
				laid[k]["slot"] = k
	ship.refresh()


# --- The robots -------------------------------------------------------------------------------------------------------

## All that a repair takes, as the rows of Market.bill().
func shopping(ship: Ship) -> Array[Dictionary]:
	var rows := {}
	var out: Array[Dictionary] = []
	var lines := 0
	for need in needs(ship):
		if need.has("line"):
			lines += 1
			continue
		var m := model(need.slot)
		var row := cost(m, need.share)
		if row.type in Hinge.HALVES.values() or need.share <= 0.0:
			continue
		var key: String = row.type
		if not rows.has(key):
			rows[key] = row
			out.append(row)
			continue
		var sum: Dictionary = rows[key]
		sum.needs += 1
		sum.cash += row.cash
		for of_what: String in ["make", "plain"]:
			for name: String in row[of_what]:
				sum[of_what][name] = sum[of_what].get(name, 0.0) + row[of_what][name]
	if lines > 0:
		var row := {"type": "lines", "name": "Cables, pipes", "needs": lines, "cash": 0.0, "make": {}, "plain": {}}
		Market._add(row, Market.LINES, lines)
		row.cash = ceili(row.cash)
		out.append(row)
	return out


## What it takes to repair a part of which this share is gone, as a row of a bill.
static func cost(whole: Part, share: float) -> Dictionary:
	var row := Market.cost(whole.type, whole.mass())
	row["name"] = Parts.DEFS[whole.type].name
	if share < 1.0:
		if not Parts.is_structure(whole.type):
			row.type = "mend " + whole.type # not a new one, so one from storage is of no use
			row.name += ", repair"
		row.cash = ceili(row.cash * share)
		for of_what: String in ["make", "plain"]:
			for name: String in row[of_what]:
				row[of_what][name] *= share
	return row
