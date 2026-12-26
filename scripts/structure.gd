class_name Structure
extends RefCounted
## Works out how hard every joint, beam and plate is working.
##
## 1. Balance: the outside forces (thrusters, gyros, impacts) accelerate the ship.
##    Each part needs a share of that force, and it can only get it through joints.
## 2. Joints: parts are treated as stiff bodies linked by elastic joints. Solving
##    for equilibrium gives the force and moment that each joint carries.
##    Thin sheets give way under a push on one spot, so whatever stands on a plate
##    is held far more weakly than what is held by a beam. See grip().
## 3. Sections: each beam and plate is "cut" along its length. The force and moment
##    crossing the cut, over the material that is left there, give the stress:
##    compression or tension, bending, shear, and in beams also twist.
##
## A result of 1.0 means at the limit. Everything here is plain data, so it can
## run on a worker thread.

const UNIT_STRENGTH := 2000.0 # force that Weld.UNIT metres of weld can carry
const UNIT_RADIUS := 0.07 # lets a short weld resist a little twisting
const SHEETS := ["plate", "triangle", "armor", "glass", "grate"]
const BEAMS := ["beam", "corner", "angled"]
const SHEET_GRIP := 0.04 # of the weld. Holds a reactor in place, but not a thruster at work.
const SHEET_LIMIT := 6.0 # more weld than this does not help there: the sheet itself tears
const FORCES := ["Compression", "Tension", "Bending", "Shear", "Twist"] # the order in part_split and part_most
const MAX_ITERATIONS := 600 # small ships need far fewer
const TOLERANCE := 0.0005

## Turned on by the main thread when nobody wants the result any more.
class Switch:
	var now := false

var only_worst := false # leave out parts that can't be the most loaded thing: far quicker, but their loads stay 0
var off: Switch

# One entry per part.
var centers: Array[Vector3] = []
var masses: Array[float] = []
var spins: Array[Vector3] = [] # own moment of inertia, axis-aligned estimate
var forces: Array[Vector3] = []
var torques: Array[Vector3] = []
var frames: Array[Transform3D] = []
var solids: Array = []
var sizes: Array[Vector3] = []
var strengths: Array[float] = [] # 0 for devices, which do not bend
var slender: Array[bool] = [] # beams, which can be twisted. Sheets are held all along their edges.
# One entry per joint.
var joint_a: Array[int] = []
var joint_b: Array[int] = []
var joint_welds: Array = [] # [from, to, amount] each
var joint_pos: Array[Vector3] = []
var joint_count: Array[float] = []
var joint_twist: Array[float] = []

# Results.
var joint_force: Array[Vector3] = []
var joint_moment: Array[Vector3] = []
var joint_load: Array[float] = []
var part_load: Array[float] = []
var part_cut: Array = [] # worst cut of each part: [axis, position]
var part_split: Array[PackedFloat32Array] = [] # what the load at that cut is made of, see FORCES
var part_most: Array[PackedFloat32Array] = [] # the most of each at any cut of the part
var part_accel: Array[Vector3] = []
var part_spin_torque: Array[Vector3] = []
var _shifts: Array[Vector3] = [] # what the last solve() found for each part. The next one starts from there
var _turns: Array[Vector3] = []
var _split := PackedFloat32Array([0, 0, 0, 0, 0]) # of the last _section(), as stress


static func from_parts(parts: Array[Part], welds: Array[Dictionary]) -> Structure:
	var index := {}
	for i in parts.size():
		index[parts[i]] = i
	return from_copies(parts, weld_list(index, welds))


static func weld_list(index: Dictionary, welds: Array[Dictionary]) -> Array:
	var out := []
	for w in welds:
		if w.a != w.b:
			out.append([index[w.a], index[w.b], w.from, w.to, Weld.amount(w)])
	return out


## `welds` holds [part index, part index, from, to, amount] for each weld. How much
## a joint can carry is worked out here, once for every change to the ship.
## `loaded` counts every tank and storage part as full.
static func from_copies(parts: Array, welds: Array, loaded := false) -> Structure:
	var s := Structure.new()
	for p: Part in parts:
		s.centers.append(p.center())
		var mass := 0.0 if Panels.light(p.type) else p.mass() + (Parts.payload(p.type) if loaded else 0.0) # control panels only hang on
		s.masses.append(mass)
		var b := p.xform.basis
		var e := b.x.abs() * p.size.x + b.y.abs() * p.size.y + b.z.abs() * p.size.z
		s.spins.append(mass / 12.0 * Vector3(e.y * e.y + e.z * e.z, e.x * e.x + e.z * e.z, e.x * e.x + e.y * e.y))
		s.forces.append(Vector3.ZERO)
		s.torques.append(Vector3.ZERO)
		s.frames.append(p.xform)
		s.solids.append(p.pieces())
		s.sizes.append(p.size)
		s.strengths.append(Parts.stat(p.type, "strength"))
		s.slender.append(p.type in BEAMS)
	var joints := {}
	for w: Array in welds:
		if Panels.light(parts[w[0]].type) or Panels.light(parts[w[1]].type):
			continue
		joints.get_or_add(Vector2i(mini(w[0], w[1]), maxi(w[0], w[1])), []).append([w[2], w[3], w[4]])
	for pair: Vector2i in joints:
		var beads: Array = joints[pair]
		var mid := Vector3.ZERO
		var amount := 0.0
		for w: Array in beads:
			mid += (w[0] + w[1]) / 2.0 * w[2]
			amount += w[2]
		mid /= amount
		var twist := 0.0
		var ends := []
		for w: Array in beads:
			twist += w[2] * (((w[0] + w[1]) / 2.0).distance_squared_to(mid) + w[0].distance_squared_to(w[1]) / 12.0 + UNIT_RADIUS * UNIT_RADIUS)
			ends.append(w[0])
			ends.append(w[1])
		# A weak joint also gives more, so a beam next to it takes most of the load.
		# Scaling the amount of weld covers both.
		var hold := grip(parts[pair.x], parts[pair.y], ends)
		if hold < 1.0:
			hold *= SHEET_LIMIT / maxf(amount, SHEET_LIMIT)
		s.joint_a.append(pair.x)
		s.joint_b.append(pair.y)
		s.joint_welds.append(beads)
		s.joint_pos.append(mid)
		s.joint_count.append(amount * hold)
		s.joint_twist.append(twist * hold)
	return s


## The same ship without loads, to try something else on. They can be solved side by side.
func again() -> Structure:
	var s := Structure.new()
	for name: String in ["centers", "masses", "spins", "frames", "solids", "sizes", "strengths", "slender",
			"joint_a", "joint_b", "joint_welds", "joint_pos", "joint_count", "joint_twist"]:
		s.set(name, get(name))
	s.forces.resize(centers.size())
	s.torques.resize(centers.size())
	s.clear_loads()
	return s


## How well a joint holds: 1 normally, much less where a device or the end of a
## beam pushes on a sheet, which would punch through it.
static func grip(a: Part, b: Part, points: Array) -> float:
	if a.type in SHEETS:
		var swap := a
		a = b
		b = swap
	if a.type in SHEETS or not b.type in SHEETS or a.type == "rock":
		return 1.0
	if not a.type in BEAMS:
		return SHEET_GRIP
	if absf(a.xform.basis.z.dot(b.xform.basis.y)) < 0.7:
		return 1.0
	var inv := a.xform.affine_inverse()
	for p: Vector3 in points:
		if absf((inv * p).z) < a.size.z / 2.0 - 0.05:
			return 1.0
	return SHEET_GRIP


func clear_loads() -> void:
	forces.fill(Vector3.ZERO)
	torques.fill(Vector3.ZERO)


## The most loaded thing found: {"load", "joint" or "part"}.
func worst() -> Dictionary:
	var out := {"load": 0.0}
	for i in joint_load.size():
		if joint_load[i] > out.load:
			out = {"load": joint_load[i], "joint": i}
	for i in part_load.size():
		if part_load[i] > out.load:
			out = {"load": part_load[i], "part": i}
	return out


func solve(spin := Vector3.ZERO) -> void:
	_balance(spin)
	_solve_joints()
	if off and off.now:
		return
	_check_joints()
	_check_sections()


## Adds the inertia of every part, so that all forces and torques sum to zero.
func _balance(w: Vector3) -> void:
	var n := centers.size()
	var total := 0.0
	var com := Vector3.ZERO
	for i in n:
		total += masses[i]
		com += centers[i] * masses[i]
	com /= total
	part_accel.resize(n)
	part_spin_torque.resize(n)
	var force := Vector3.ZERO
	var torque := Vector3.ZERO
	var ix := Vector3.ZERO
	var iy := Vector3.ZERO
	var iz := Vector3.ZERO
	for i in n:
		var r := centers[i] - com
		part_accel[i] = w.cross(w.cross(r)) # turning in a circle takes force too
		var f := forces[i] - part_accel[i] * masses[i]
		force += f
		torque += torques[i] + r.cross(f)
		var m := masses[i]
		var q := r.length_squared()
		ix += m * (Vector3(q, 0, 0) - r.x * r) + Vector3(spins[i].x, 0, 0)
		iy += m * (Vector3(0, q, 0) - r.y * r) + Vector3(0, spins[i].y, 0)
		iz += m * (Vector3(0, 0, q) - r.z * r) + Vector3(0, 0, spins[i].z)
	var a := force / total
	var alpha := Basis(ix, iy, iz).inverse() * torque
	for i in n:
		part_accel[i] += a + alpha.cross(centers[i] - com)
		part_spin_torque[i] = -spins[i] * alpha


func _solve_joints() -> void:
	var n := centers.size()
	# x = how far each part shifts (u) and turns (t); r = unbalanced force and torque.
	var xu: Array[Vector3] = []
	var xt: Array[Vector3] = []
	var ru: Array[Vector3] = []
	var rt: Array[Vector3] = []
	var su: Array[float] = []
	var st: Array[float] = []
	for i in n:
		xu.append(Vector3.ZERO)
		xt.append(Vector3.ZERO)
		ru.append(forces[i] - part_accel[i] * masses[i])
		rt.append(torques[i] + part_spin_torque[i])
		su.append(1e-6)
		st.append(1e-6)
	var arm_a: Array[Vector3] = []
	var arm_b: Array[Vector3] = []
	for j in joint_a.size():
		var a := joint_a[j]
		var b := joint_b[j]
		arm_a.append(joint_pos[j] - centers[a])
		arm_b.append(joint_pos[j] - centers[b])
		su[a] += joint_count[j]
		su[b] += joint_count[j]
		st[a] += joint_twist[j] + joint_count[j] * arm_a[j].length_squared() * 0.67
		st[b] += joint_twist[j] + joint_count[j] * arm_b[j].length_squared() * 0.67
	var pu: Array[Vector3] = []
	var pt: Array[Vector3] = []
	var rz := 0.0
	var scale := 1e-9
	for i in n:
		pu.append(ru[i] / su[i])
		pt.append(rt[i] / st[i])
		rz += ru[i].dot(pu[i]) + rt[i].dot(pt[i])
	scale += rz
	if _shifts.size() == n and rz > 0.0: # the loads are mostly much like the last ones
		var lu: Array[Vector3] = []
		var lt: Array[Vector3] = []
		lu.assign(ru)
		lt.assign(rt)
		for j in joint_a.size():
			var a := joint_a[j]
			var b := joint_b[j]
			var f := (_shifts[b] + _turns[b].cross(arm_b[j]) - _shifts[a] - _turns[a].cross(arm_a[j])) * joint_count[j]
			var m := (_turns[b] - _turns[a]) * joint_twist[j]
			lu[a] += f
			lt[a] += arm_a[j].cross(f) + m
			lu[b] -= f
			lt[b] -= arm_b[j].cross(f) + m
		var less := 0.0
		for i in n:
			less += lu[i].length_squared() / su[i] + lt[i].length_squared() / st[i]
		if less < rz:
			rz = less
			ru = lu
			rt = lt
			xu = _shifts
			xt = _turns
			for i in n:
				pu[i] = ru[i] / su[i]
				pt[i] = rt[i] / st[i]
	var qu: Array[Vector3] = []
	var qt: Array[Vector3] = []
	qu.resize(n)
	qt.resize(n)
	for step in MAX_ITERATIONS:
		if rz <= scale * TOLERANCE * TOLERANCE or (off and off.now):
			break
		qu.fill(Vector3.ZERO)
		qt.fill(Vector3.ZERO)
		for j in joint_a.size():
			var a := joint_a[j]
			var b := joint_b[j]
			var f := (pu[b] + pt[b].cross(arm_b[j]) - pu[a] - pt[a].cross(arm_a[j])) * joint_count[j]
			var m := (pt[b] - pt[a]) * joint_twist[j]
			qu[a] -= f
			qt[a] -= arm_a[j].cross(f) + m
			qu[b] += f
			qt[b] += arm_b[j].cross(f) + m
		var pq := 0.0
		for i in n:
			pq += pu[i].dot(qu[i]) + pt[i].dot(qt[i])
		if pq <= 0.0:
			break
		var alpha := rz / pq
		var next := 0.0
		for i in n:
			xu[i] += pu[i] * alpha
			xt[i] += pt[i] * alpha
			ru[i] -= qu[i] * alpha
			rt[i] -= qt[i] * alpha
			next += ru[i].length_squared() / su[i] + rt[i].length_squared() / st[i]
		var beta := next / rz
		rz = next
		for i in n:
			pu[i] = ru[i] / su[i] + pu[i] * beta
			pt[i] = rt[i] / st[i] + pt[i] * beta
	_shifts = xu
	_turns = xt
	joint_force.clear()
	joint_moment.clear()
	for j in joint_a.size():
		var a := joint_a[j]
		var b := joint_b[j]
		# Force and moment that part b puts on part a.
		joint_force.append((xu[b] + xt[b].cross(arm_b[j]) - xu[a] - xt[a].cross(arm_a[j])) * joint_count[j])
		joint_moment.append((xt[b] - xt[a]) * joint_twist[j])


func _check_joints() -> void:
	joint_load.clear()
	for j in joint_a.size():
		var worst_end := 0.0
		for w: Array in joint_welds[j]:
			for k in 2:
				var f := joint_force[j] / joint_count[j] + joint_moment[j].cross(w[k] - joint_pos[j]) / joint_twist[j]
				worst_end = maxf(worst_end, f.length())
		worst_end += joint_moment[j].length() * UNIT_RADIUS / joint_twist[j]
		joint_load.append(worst_end / UNIT_STRENGTH)


func _check_sections() -> void:
	var attached := []
	for i in centers.size():
		attached.append([])
	for j in joint_a.size():
		attached[joint_a[j]].append([joint_pos[j], joint_force[j], joint_moment[j]])
		attached[joint_b[j]].append([joint_pos[j], -joint_force[j], -joint_moment[j]])
	part_load.clear()
	part_cut.clear()
	part_split.clear()
	part_most.clear()
	var worst := 0.0 # the most loaded thing so far
	for load in joint_load if only_worst else []:
		worst = maxf(worst, load)
	for i in centers.size():
		if off and off.now:
			return
		part_load.append(0.0)
		part_cut.append([])
		part_split.append(PackedFloat32Array([0, 0, 0, 0, 0]))
		part_most.append(PackedFloat32Array([0, 0, 0, 0, 0]))
		if strengths[i] <= 0.0 or attached[i].is_empty():
			continue
		# Everything in the part's own axes.
		var inv := frames[i].basis.inverse()
		var loads := []
		for l in attached[i]:
			loads.append([frames[i].affine_inverse() * l[0], inv * l[1], inv * l[2]])
		var volume := 0.0
		for c: Convex in solids[i]:
			volume += c.volume
		var body := inv * (forces[i] - part_accel[i] * masses[i]) / volume
		var twist := inv * (torques[i] + part_spin_torque[i]) / volume
		if only_worst and _at_most(i, loads, body * volume, twist * volume) <= worst:
			continue
		for axis in 3:
			var count := roundi(sizes[i][axis] / Part.SECTION_STEP)
			if count < 3:
				continue
			for k in range(1, count - 1):
				var at := (k + 0.5) * sizes[i][axis] / count - sizes[i][axis] / 2.0
				var stress := _section(i, axis, at, loads, body, twist)
				if stress <= 0.0:
					continue
				for kind in FORCES.size():
					_split[kind] /= strengths[i]
					part_most[i][kind] = maxf(part_most[i][kind], _split[kind])
				if stress / strengths[i] > part_load[i]:
					part_load[i] = stress / strengths[i]
					part_cut[i] = [axis, at]
					part_split[i] = _split.duplicate()
		worst = maxf(worst, part_load[i])


## More than the load of a part can be, without looking at every section of it: as if everything
## that pulls at it did so in the worst way. INF for a part that is not one whole box.
func _at_most(i: int, loads: Array, pull: Vector3, twist: Vector3) -> float:
	if solids[i].size() != 1 or not solids[i][0].is_box:
		return INF
	var size: Vector3 = solids[i][0].bounds.size
	var center: Vector3 = solids[i][0].center
	var half := size.length() / 2.0
	var force := pull.length()
	var moment := twist.length() + force * half
	for l: Array in loads:
		var f: float = l[1].length()
		force += f
		moment += f * ((l[0] as Vector3).distance_to(center) + half) + l[2].length()
	var most := 0.0
	for axis in 3:
		var w := size[(axis + 1) % 3]
		var h := size[(axis + 2) % 3]
		var area := w * h
		var along := force / area + moment * 6.0 / area * (1.0 / w + 1.0 / h)
		var across := 1.7 * force / area + (1.7 * _twist_stress(moment, area, w, h) if slender[i] else 0.0)
		most = maxf(most, Vector2(along, across).length())
	return most / strengths[i]


## Stress where a plane crosses the part. Leaves what it is made of in _split.
func _section(i: int, axis: int, at: float, loads: Array, body: Vector3, twist: Vector3) -> float:
	var area := 0.0
	var mid := Vector3.ZERO
	var below := 0.0
	var below_mid := Vector3.ZERO
	var u := (axis + 1) % 3
	var v := (axis + 2) % 3
	var slices := []
	for c: Convex in solids[i]:
		var low: float = c.bounds.position[axis]
		var high: float = c.bounds.end[axis]
		if low >= at:
			continue
		var share := c.volume * clampf((at - low) / (high - low), 0.0, 1.0)
		var m := c.center
		if high > at:
			m[axis] = (low + at) / 2.0
			var slice := c.section(axis, at)
			if not slice.is_empty():
				slices.append(slice)
				area += slice[0]
				mid[u] += slice[1].x * slice[0]
				mid[v] += slice[1].y * slice[0]
		below += share
		below_mid += m * share
	if area <= 1e-6 or below <= 0.0:
		return 0.0
	mid /= area
	mid[axis] = at
	below_mid /= below
	var bend_u := 1e-9 # second moments of area
	var bend_v := 1e-9
	var reach_u := 0.0
	var reach_v := 0.0
	for slice in slices:
		var du := absf(slice[1].x - mid[u])
		var dv := absf(slice[1].y - mid[v])
		bend_u += slice[2] + slice[0] * du * du
		bend_v += slice[3] + slice[0] * dv * dv
		reach_u = maxf(reach_u, du + slice[4])
		reach_v = maxf(reach_v, dv + slice[5])
	var f := body * below
	var m := (below_mid - mid).cross(f) + twist * below
	for l in loads:
		if l[0][axis] < at:
			f += l[1]
			m += (l[0] - mid).cross(l[1]) + l[2]
	var push := f[axis] / area # of what is below the cut against what is above it
	var shear := 1.7 * Vector2(f[u], f[v]).length() / area
	var bending := absf(m[v]) * reach_u / bend_u + absf(m[u]) * reach_v / bend_v
	var turn := 1.7 * _twist_stress(absf(m[axis]), area, reach_u * 2.0, reach_v * 2.0) if slender[i] else 0.0
	_split[0] = maxf(push, 0.0)
	_split[1] = maxf(-push, 0.0)
	_split[2] = bending
	_split[3] = shear
	_split[4] = turn
	return Vector2(absf(push) + bending, shear + turn).length()


## The highest shear stress in a twisted bar, from the usual formula for a solid
## rectangle. Where material is missing, the rest has to do its share.
static func _twist_stress(moment: float, area: float, w: float, h: float) -> float:
	var long := maxf(w, h)
	var short := minf(w, h)
	if short < 1e-4:
		return 0.0
	return moment * (3.0 * long + 1.8 * short) / (long * short * maxf(area, 1e-6))
