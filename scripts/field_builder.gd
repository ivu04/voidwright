class_name FieldBuilder
extends Node3D
## Building outside the shipyard. A part from the parts menu (I, second tab) is placed as a hologram,
## and the welder makes holograms real, one at a time, from materials.
## Holograms hang on the ship they were placed on, or stand free until the first of
## them is built and becomes a ship of its own.

signal message(text: String)
signal built(part: Part)

const REACH := 8.0
const AWAY := 4.0 # metres in front of you, where there is nothing to put a part on
const TIME := 2.0 # seconds to weld one up
const QUICK := 0.8 # and to repair something that only lost its welds
const LOOK_AROUND := 25.0 # metres from you to a ship whose missing parts are shown
const LOOK_EVERY := 0.4 # seconds
const SWELL := 0.006
const GOLD := Color(1.0, 0.72, 0.25) # what is damaged; what is gone is blue
const MARK := 0.03 # how far beside a corner still snaps to it, for each metre of distance
const BLUE := Color(0.25, 0.7, 1.0)
const RED := Color(1.0, 0.25, 0.15)
const TOOLS := {"welder": "welder", "cable": "wiretool", "pipe": "pipetool", "paint": "paintgun"} # what the parts menu calls them


## Holograms that stand together, in the space of their ship.
class Site:
	extends Node3D
	var host: Ship
	var repairs := false # these are what the host is missing by its own blueprint, see show_repairs()
	var plans: Array[Dictionary] = [] # {"type", "size", "at", "parts", "nodes", "done"}


var on := false # the bar with parts is up instead of the one with tools
var in_hand := "" # a part or tool of the parts menu
var size := Vector3.ONE
var spin := Basis()
var quarter := 0
var snap := true
var sites: Array[Site] = []

var _flight: Flight
var _aim := {} # {"site" or "ship" or neither, "frame", "at", "blocked"}
var _ghosts: Array[MeshInstance3D] = []
var _spot := MeshInstance3D.new()
var _look := 0
var _repair_wait := 0.0
static var _paint: ShaderMaterial


func _init(flight: Flight) -> void:
	_flight = flight
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func _ready() -> void:
	for i in 2: # a hinge has two halves
		var ghost := _hologram(null)
		ghost.top_level = true
		ghost.visible = false
		_ghosts.append(ghost)
		add_child(ghost)
	var ball := SphereMesh.new()
	ball.radius = 0.02
	ball.height = 0.04
	ball.material = Parts.overlay(Color(0.3, 1.0, 0.5, 0.9))
	_spot.mesh = ball
	_spot.top_level = true
	_spot.visible = false
	add_child(_spot)


static func paint() -> ShaderMaterial:
	if _paint == null:
		var shader := Shader.new()
		shader.code = "shader_type spatial;
			render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
			// Blue light; what is welded up already glows orange from one end to the other.
			instance uniform vec4 tint = vec4(0.25, 0.7, 1.0, 0.3);
			instance uniform float done = 0.0;
			instance uniform vec3 low = vec3(-1.0);
			instance uniform vec3 high = vec3(1.0);
			instance uniform float swell = 0.0; // metres, so that it does not flicker on what it covers
			varying vec3 spot;
			void vertex() { spot = VERTEX; VERTEX += NORMAL * swell; }
			void fragment() {
				vec3 size = high - low;
				vec3 part = (spot - low) / max(size, vec3(0.001));
				float along = size.x >= size.y && size.x >= size.z ? part.x : size.y >= size.z ? part.y : part.z;
				float rim = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
				float lines = 0.85 + 0.15 * sin((spot.x + spot.y + spot.z) * 70.0 - TIME * 3.0);
				float made = step(along, done);
				float edge = done > 0.0 ? exp(-abs(along - done) * 25.0) : 0.0;
				vec3 metal = vec3(0.45, 0.42, 0.4) * (0.5 + 0.5 * abs(NORMAL.y));
				ALBEDO = mix(tint.rgb * lines * (0.8 + rim), metal, made) + vec3(1.0, 0.45, 0.1) * edge * 1.5;
				ALPHA = clamp(mix(tint.a * lines + rim * 0.35, 0.92, made) + edge, 0.0, 1.0);
			}"
		_paint = ShaderMaterial.new()
		_paint.shader = shader
	return _paint


static func _hologram(mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# --- What is in hand -----------------------------------------------------------------

func placing() -> bool:
	return on and Parts.DEFS.has(in_hand)


## Which of the astronaut's tools goes with it.
func tool() -> int:
	return Items.tool(TOOLS[in_hand]) if TOOLS.has(in_hand) else Tools.HAND


## Takes something out of the parts menu in hand.
func take(id: String) -> void:
	if TOOLS.has(id) and _flight.bag.count(TOOLS[id]) == 0:
		message.emit("You don't carry a %s" % Items.title(TOOLS[id]).to_lower())
		return
	on = true
	if id != in_hand:
		in_hand = id
		if placing():
			size = Parts.DEFS[id].size
			quarter = 0
	_show_ghost()


func put_away() -> void:
	on = false
	in_hand = ""
	_aim = {}
	_show_ghost()


func resize(axis: int, amount: float) -> void:
	var axes: Array = Parts.DEFS[in_hand].get("resize", [])
	if axes.is_empty():
		message.emit("%s has a fixed size" % Parts.DEFS[in_hand].name)
		return
	size[axes[mini(axis, axes.size() - 1)]] += amount
	size = Parts.legal_size(in_hand, size)
	_show_ghost()


func rotate_part(axis: Vector3, fine: bool) -> void:
	if _aim.get("locks", false):
		quarter = (quarter + 1) % 4
		return
	spin = (Basis(axis, deg_to_rad(15.0 if fine else 90.0)) * spin).orthonormalized()


## The parts of a plan: one, or the two halves of a hinge.
static func make(type: String, part_size: Vector3, at: Transform3D) -> Array[Part]:
	var out: Array[Part] = [Part.create(type, at, part_size)]
	if Hinge.HALVES.has(type):
		out.append(Part.create(Hinge.HALVES[type], Hinge.other_side(type, at)))
	return out


static func _mesh_of(part: Part) -> Mesh:
	if Parts.is_structure(part.type) or part.type in Hinge.HALVES.values() or Hinge.HALVES.has(part.type):
		return part.mesh()
	return Parts.model(part.type)


static func _measure(node: MeshInstance3D) -> void:
	var box := node.mesh.get_aabb()
	node.set_instance_shader_parameter("low", box.position)
	node.set_instance_shader_parameter("high", box.end)


func _show_ghost() -> void:
	if _ghosts.is_empty():
		return
	var parts: Array[Part] = []
	if placing():
		parts = make(in_hand, size, Transform3D())
	for i in _ghosts.size():
		_ghosts[i].visible = false
		_ghosts[i].mesh = _mesh_of(parts[i]) if i < parts.size() else null
		if _ghosts[i].mesh:
			_measure(_ghosts[i])


## Holograms that belong to no ship keep level with the belt around them.
func drift(delta: float) -> void:
	for site in sites:
		if is_instance_valid(site) and site.host == null:
			site.global_position += Orbits.flow(site.global_position) * delta


# --- Aiming ----------------------------------------------------------------------------

func step(eye: Vector3, dir: Vector3, view: Basis) -> void:
	sites = sites.filter(func(s: Variant) -> bool: return is_instance_valid(s) and not s.is_queued_for_deletion())
	if not placing():
		_aim = {}
		return
	var before := _aim
	_aim = _find(eye, dir, view)
	_look += 1
	if _look % 6 == 0 or not before.has("blocked"):
		_aim["blocked"] = _in_the_way(_placed(make(in_hand, size, _aim.at), _aim.frame), true)
	else:
		_aim["blocked"] = before.blocked


## The hologram a ray meets first: {"site", "plan", "part", "t", "point", "normal"}, or nothing. Those of
## cables and pipes have no part.
func aimed_plan(eye: Vector3, dir: Vector3, length: float, but_repairs := false) -> Dictionary:
	var best := {}
	for site in sites:
		if not is_instance_valid(site) or site.is_queued_for_deletion():
			continue
		if but_repairs and site.repairs:
			continue
		var inv := site.global_transform.affine_inverse()
		for plan in site.plans:
			var along := _along_line(plan, inv * eye, inv.basis * dir, minf(length, best.get("t", INF)))
			if along < INF:
				best = {"t": along, "plan": plan, "site": site}
			for part: Part in plan.parts:
				var h := part.raycast(inv * eye, inv.basis * dir)
				if not h.is_empty() and h.t < minf(length, best.get("t", INF)):
					best = h
					best["part"] = part
					best["plan"] = plan
					best["site"] = site
	return best


func _find(eye: Vector3, dir: Vector3, view: Basis) -> Dictionary:
	var hit := _flight.first_hit(eye, dir, REACH)
	var plan := aimed_plan(eye, dir, REACH, true)
	if not plan.is_empty() and (hit.is_empty() or plan.t < hit.t + 0.02):
		var site: Site = plan.site
		return _on_part(plan, {"site": site, "ship": site.host, "frame": site.global_transform}, eye, dir)
	if hit.is_empty():
		var near := _flight.reference(null)
		var frame := Transform3D(near.global_basis.orthonormalized() if near else Basis(), eye + dir * AWAY)
		return {"frame": frame, "at": Transform3D(spin, Vector3.ZERO)}
	var ship: Ship = hit.ship
	var there := ship.pick(eye, dir, [], in_hand)
	if there.is_empty():
		return {"frame": Transform3D(Basis(), eye + dir * AWAY), "at": Transform3D(spin, Vector3.ZERO)}
	if not ship is Fixed and not ship.has_type("rock"):
		return _on_part(there, {"ship": ship, "frame": ship.global_transform}, eye, dir)
	# On the ground or on the station it only rests: nothing can be welded to those.
	var up := (ship.global_basis * (there.normal as Vector3)).normalized()
	var ahead := view.z
	if ship is Station: # in line with the walls
		ahead = ship.global_basis.z if absf(ship.global_basis.z.dot(up)) < 0.7 else ship.global_basis.x
	ahead = ahead - up * ahead.dot(up)
	if ahead.length() < 0.1:
		ahead = view.y - up * view.y.dot(up)
	ahead = ahead.normalized()
	var turn := spin
	if Builder.looks_out(in_hand): # on its back
		turn = Basis(Vector3.RIGHT, PI / 2.0)
	var foot := Builder.foot(in_hand, size, turn.inverse() * Vector3.UP)
	return {"frame": Transform3D(Basis(up.cross(ahead), up, ahead), eye + dir * (there.t as float)), "at": Transform3D(turn, Vector3.UP * 0.03 - turn * foot)}


func _on_part(hit: Dictionary, out: Dictionary, eye: Vector3, dir: Vector3) -> Dictionary:
	var part: Part = hit.part
	out["locks"] = Parts.locks_on(in_hand, part.type)
	if snap and not out.locks and not Builder.looks_out(in_hand) and not (in_hand == "crate" and part.type == "crate"):
		var frame: Transform3D = out.frame
		var normal: Vector3 = part.xform.basis.inverse() * hit.normal
		var best := MARK
		for p: Dictionary in Parts.snap_points(part.type, part.size):
			if p.hidden or not p.normals.any(func(n: Vector3) -> bool: return n.dot(normal) > 0.99):
				continue
			var to: Vector3 = frame * (part.xform * (p.at as Vector3)) - eye
			var off := (to - dir * to.dot(dir)).length() / to.length()
			if off < best:
				best = off
				hit["mark"] = p.at
				out["mark"] = part.xform * (p.at as Vector3)
	out["at"] = Builder.place_on(hit, in_hand, size, spin, snap, -1, quarter)
	return out


## What is in the way of parts at a place in the world, for a message, or "". They must not
## share space with any other part, nor with the holograms if `planned`.
func _in_the_way(parts: Array[Part], planned := false, own: Ship = null) -> String:
	for ship: Ship in _flight.ships():
		if ship is Fixed:
			continue
		var inv := ship.global_transform.affine_inverse()
		for part in parts:
			if part.xform.origin.distance_to(ship.world_center()) < ship.radius() + part.extent().length():
				var other := Overlap.first(part, inv * part.xform, ship) if ship != own else _built_there(part, inv * part.xform, ship)
				if other:
					return Overlap.names(other)
	if planned:
		for site in sites.filter(func(s: Site) -> bool: return not s.repairs):
			for plan in site.plans:
				for other: Part in plan.parts:
					for part in parts:
						if Overlap.share(part, part.xform, other, site.global_transform * other.xform):
							return "another hologram is in the way"
	return "something is in the way" if _in_the_ground(parts) else ""


## Whether parts at a place in the world reach into what never moves, like the station.
func _in_the_ground(parts: Array[Part]) -> bool:
	const LESS := 0.04 # metres that they may
	var loose: Array[RID] = []
	for ship: Ship in _flight.ships():
		if not ship is Fixed:
			loose.append(ship.get_rid())
	var space := _flight.get_world_3d().direct_space_state
	for part in parts:
		for solid in part.solids:
			var points := PackedVector3Array()
			for p in solid.corners():
				var out := p - solid.center
				points.append(solid.center + out.sign() * (out.abs() - Vector3.ONE * LESS).max(out.abs() * 0.5))
			var shape := ConvexPolygonShape3D.new()
			shape.points = points
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape
			query.transform = part.xform.orthonormalized()
			query.margin = 0.0
			query.exclude = loose
			if not space.intersect_shape(query, 1).is_empty():
				return true
	return false


# --- Holograms ---------------------------------------------------------------------------

## Puts the part in hand down as a hologram.
func place() -> void:
	if not placing() or _aim.is_empty():
		return
	_aim["blocked"] = _in_the_way(_placed(make(in_hand, size, _aim.at), _aim.frame), true)
	if _aim.blocked:
		message.emit("No room: " + _aim.blocked)
		return
	var site: Site = _aim.get("site")
	if site == null:
		site = site_for(_aim.get("ship"), _aim.frame)
	add_plan(site, in_hand, size, _aim.at)
	_flight.sound.play_close("place", -10.0, 1.3)


## The holograms of a ship, or new ones that stand free at a place in the world.
func site_for(ship: Ship, frame := Transform3D()) -> Site:
	if ship:
		for site in sites:
			if is_instance_valid(site) and site.host == ship and not site.repairs:
				return site
	var site := Site.new()
	site.host = ship
	if ship:
		ship.add_child(site)
	else:
		_flight.add_to_space(site)
		site.global_transform = frame
		site.reset_physics_interpolation()
	sites.append(site)
	return site


func add_plan(site: Site, type: String, part_size: Vector3, at: Transform3D) -> Dictionary:
	var plan := {"type": type, "size": part_size, "at": at, "parts": make(type, part_size, at), "nodes": [], "done": 0.0}
	for part: Part in plan.parts:
		var node := _hologram(_mesh_of(part))
		site.add_child(node)
		node.transform = part.xform
		node.reset_physics_interpolation()
		_measure(node)
		plan.nodes.append(node)
	site.plans.append(plan)
	return plan


func remove_plan(site: Site, plan: Dictionary) -> void:
	for node: Node in plan.nodes:
		node.queue_free()
	site.plans = site.plans.filter(func(p: Dictionary) -> bool: return not is_same(p, plan))
	if site.plans.is_empty():
		sites.erase(site)
		site.queue_free()


## Takes away the hologram under the crosshair.
func cancel_aimed(eye: Vector3, dir: Vector3) -> bool:
	var found := aimed_plan(eye, dir, REACH, true)
	var hit := _flight.first_hit(eye, dir, REACH)
	if found.is_empty() or (not hit.is_empty() and hit.t < found.t - 0.05):
		return false
	remove_plan(found.site, found.plan)
	_flight.sound.play_close("remove", -10.0, 1.3)
	return true


## Why a hologram can't be built yet, or "".
func trouble(site: Site, plan: Dictionary) -> String:
	if site.repairs:
		return _repair_trouble(site, plan)
	if is_instance_valid(site.host) and not plan.parts.any(func(p: Part) -> bool: return site.host.would_hold(p)):
		if site.host.parts.any(func(p: Part) -> bool: return not Part.contact_points(plan.parts[0], p, 1).is_empty()):
			return "No beam, no weld: it has to touch a beam"
		return "Nothing to weld it to yet: build what it touches first"
	var other := _in_the_way(_placed(plan.parts, site.global_transform))
	if other:
		return "No room: " + other
	return _flight.survival.short_of(plan.type, plan.parts[0].mass(), site.global_transform * plan.at.origin) if _flight.survival else ""


## Copies of parts of a hologram where they would be in the world.
static func _placed(parts: Array, frame: Transform3D) -> Array[Part]:
	var out: Array[Part] = []
	for part: Part in parts:
		var copy := part.copy()
		copy.xform = frame * part.xform
		out.append(copy)
	return out


## Welds at a hologram for one step. Returns how far it is, 0..1.
func work(site: Site, plan: Dictionary, delta: float) -> float:
	if site.repairs and not is_instance_valid(site.host):
		return 0.0
	plan.done = minf(plan.done + delta / (TIME if plan.get("share", 1.0) > 0.0 else QUICK), 1.0)
	for node: MeshInstance3D in plan.nodes:
		node.set_instance_shader_parameter("done", plan.done)
	if plan.done >= 1.0 and site.repairs:
		_repair(site, plan)
	elif plan.done >= 1.0:
		var other := _in_the_way(_placed(plan.parts, site.global_transform))
		if other: # it got there in the meantime
			message.emit("No room: " + other)
			plan.done = 0.9
			return plan.done
		_finish(site, plan)
	return plan.done


## The hologram becomes a real part, with all its welds.
func _finish(site: Site, plan: Dictionary) -> void:
	if _flight.survival:
		_flight.survival.pay_for(plan.type, plan.parts[0].mass(), site.global_transform * plan.at.origin)
	var ship := site.host
	if is_instance_valid(ship) and ship.plan == null and not ship.has_meta("npc"):
		ship.plan = RepairPlan.new()
	if not is_instance_valid(ship):
		ship = Ship.new()
		ship.wired = true
		ship.plan = RepairPlan.new()
		ship.set_meta("built", true)
		ship.set_meta("name", "Your build")
	elif not ship.has_meta("name"): # work on a wreck makes it yours
		ship.set_meta("built", true)
		ship.set_meta("name", "Your build")
	for part: Part in plan.parts:
		ship.add_part(part, false)
	for part: Part in plan.parts:
		for run: Array in ship.open_runs(part):
			ship.welds.append(Weld.make(run[2], run[3], run[0], run[1], Weld.RADIUS, Part.clock))
	ship.refresh()
	if ship.plan:
		ship.plan.take_in(ship)
	if site.host == null:
		_flight.take_in(ship, site.global_transform)
		ship.reset_physics_interpolation()
		site.host = ship
		site.reparent(ship)
		site.transform = Transform3D()
		site.reset_physics_interpolation()
	remove_plan(site, plan)
	built.emit(plan.parts[0])


## A ship became part of another one, and its holograms go along.
func move_over(from: Ship, to: Ship) -> void:
	for site: Site in sites.duplicate():
		if not is_instance_valid(site) or site.host != from:
			continue
		if site.repairs:
			_drop_site(site)
			continue
		var shift := to.global_transform.affine_inverse() * from.global_transform
		var goal := site_for(to)
		for plan: Dictionary in site.plans.duplicate():
			add_plan(goal, plan.type, plan.size, shift * plan.at)
		sites.erase(site)
		site.queue_free()


func clear() -> void:
	for site in sites:
		if is_instance_valid(site):
			site.queue_free()
	sites.clear()
	put_away()


# --- Repairs ----------------------------------------------------------------------------------

## Shows what ships near you lack by the blueprint they carry, as long as the welder is in hand.
func show_repairs(delta: float, on_show: bool, eye: Vector3) -> void:
	_repair_wait -= delta
	if on_show and _repair_wait > 0.0:
		return
	_repair_wait = LOOK_EVERY if on_show else 0.0
	var shown := {}
	for site: Variant in sites.duplicate():
		if not is_instance_valid(site) or not site.repairs or site.is_queued_for_deletion():
			continue
		if on_show and _to_repair(site.host, eye):
			shown[site.host] = site
		else:
			_drop_site(site)
	if not on_show:
		return
	for ship: Ship in _flight.ships():
		if _to_repair(ship, eye):
			_compare(ship, shown.get(ship))


func _to_repair(ship: Variant, eye: Vector3) -> bool:
	return is_instance_valid(ship) and ship.plan != null and not ship.is_queued_for_deletion() and not ship.has_meta("mending") \
		and ship.world_center().distance_to(eye) < ship.radius() + LOOK_AROUND


func _drop_site(site: Site) -> void:
	sites.erase(site)
	site.queue_free()


## Brings the holograms of what a ship lacks up to date. Those that stay keep how far they are welded.
func _compare(ship: Ship, site: Site) -> void:
	if ship._working():
		return
	var here := ship.plan.on(ship)
	var old := {}
	for plan in site.plans if site else []:
		old[plan.key] = plan
	for need in ship.plan.needs(ship):
		var line: bool = need.has("line")
		var key := "line %d" % need.line if line else "part %d" % need.slot
		var at := Transform3D() if line else ship.plan.place(need.slot, here)
		if old.has(key):
			var plan: Dictionary = old[key]
			if plan.at.is_equal_approx(at) and (line or plan.gone == not here.has(need.slot)):
				plan.share = need.get("share", 0.0)
				old.erase(key)
				continue
		if site == null:
			site = Site.new()
			site.host = ship
			site.repairs = true
			ship.add_child(site)
			sites.append(site)
		var plan := {"key": key, "at": at, "parts": [], "nodes": [], "done": 0.0, "share": need.get("share", 0.0), "gone": line or not here.has(need.slot)}
		if line:
			plan["line"] = need.line
			plan["path"] = ship.plan.line_path(need.line, here)
			_add_node(site, plan, _line_mesh(plan.path, ship.plan.line_kind(need.line)), at)
		else:
			var part := ship.plan.fresh(need.slot, at)
			plan["slot"] = need.slot
			plan["type"] = part.type
			plan["size"] = part.size
			plan.parts.append(part)
			_add_node(site, plan, _mesh_of(part), at)
		site.plans.append(plan)
	if site and not old.is_empty():
		for key: String in old:
			for node: Node in old[key].nodes:
				node.queue_free()
		site.plans = site.plans.filter(func(p: Dictionary) -> bool: return not (old.has(p.key) and is_same(old[p.key], p)))
		if site.plans.is_empty():
			_drop_site(site)


func _add_node(site: Site, plan: Dictionary, mesh: Mesh, at: Transform3D) -> void:
	var node := _hologram(mesh)
	site.add_child(node)
	node.transform = at
	node.reset_physics_interpolation()
	node.set_instance_shader_parameter("swell", SWELL)
	node.set_instance_shader_parameter("tint", Color(BLUE if plan.gone else GOLD, 0.3 if plan.gone else 0.2))
	_measure(node)
	plan.nodes.append(node)


static func _line_mesh(path: Array[Vector3], kind: String) -> Mesh:
	var tubes := Lines.Tubes.new()
	Lines._tube(tubes, Lines._rounded(path, Lines.RADIUS[kind] * 2.5), Lines.RADIUS[kind])
	var out := ArrayMesh.new()
	tubes.add_to(out)
	return out


## How far a ray goes until it is at the hologram of a cable or a pipe, or INF.
static func _along_line(plan: Dictionary, eye: Vector3, dir: Vector3, length: float) -> float:
	const NEAR := 0.07 # metres
	var best := INF
	var path: Array = plan.get("path", [])
	for n in path.size() - 1:
		var two := Geometry3D.get_closest_points_between_segments(eye, eye + dir * length, path[n], path[n + 1])
		if two[0].distance_to(two[1]) < NEAR:
			best = minf(best, two[0].distance_to(eye))
	return best


## What was built on where a part of the blueprint belongs, or null. The rest of the ship fits around
## it by design, and what is left of the part itself makes way.
static func _built_there(part: Part, at: Transform3D, ship: Ship) -> Part:
	for other in ship.parts:
		if other.slot < 0 and Overlap.share(part, at, other, other.xform):
			return other
	return null


func _repair_trouble(site: Site, plan: Dictionary) -> String:
	if not is_instance_valid(site.host) or plan.has("line"):
		return ""
	var ship := site.host
	if not ship.plan.can_hold(plan.slot, ship.plan.on(ship)):
		return "Nothing to weld it to yet: build what it touches first"
	if plan.gone:
		var other := _in_the_way(_placed(plan.parts, site.global_transform), false, ship)
		if other:
			return "No room: " + other
	return _flight.survival.short_for(_repair_cost(ship, plan), site.global_transform * plan.at.origin) if _flight.survival else ""


static func _repair_cost(ship: Ship, plan: Dictionary) -> Dictionary:
	return RepairPlan.cost(ship.plan.model(plan.slot), plan.share)


## The hologram of a repair is welded up: what the blueprint has there is whole again.
func _repair(site: Site, plan: Dictionary) -> void:
	var ship := site.host
	if plan.has("line"):
		ship.plan.restore_lines(ship, plan.line)
	else:
		var why := _repair_trouble(site, plan)
		if why:
			message.emit(why)
			plan.done = 0.9
			return
		var row := _repair_cost(ship, plan)
		if ship.plan.restore(ship, plan.slot) == null:
			plan.done = 0.0
			return
		if _flight.survival:
			_flight.survival.pay_row(row, site.global_transform * plan.at.origin)
		ship.plan.restore_lines(ship)
		built.emit(ship.plan.on(ship)[plan.slot][0])
	remove_plan(site, plan)
	_repair_wait = 0.0
	if ship.plan.needs(ship).is_empty():
		message.emit("%s is whole again" % ship.get_meta("name", "The ship"))


# --- Saving -------------------------------------------------------------------------------

## `ships` are those that are saved, and `home` turns the world into the station's space.
func to_data(ships: Array, home: Transform3D) -> Array:
	var out := []
	for site in sites:
		if not is_instance_valid(site) or site.repairs or (site.host != null and not ships.has(site.host)):
			continue
		var plans := []
		for plan in site.plans:
			plans.append({"t": plan.type, "s": [plan.size.x, plan.size.y, plan.size.z], "at": Survival._numbers_of(plan.at)})
		out.append({"ship": ships.find(site.host), "at": Survival._numbers_of(home * site.global_transform), "plans": plans})
	return out


func from_data(data: Variant, ships: Array[Ship], home: Transform3D) -> void:
	for d: Variant in data if data is Array else []:
		if not (d is Dictionary and d.get("plans") is Array and Ship._numbers(d.get("at"), 12)):
			continue
		var index := int(d.get("ship", -1))
		if index >= ships.size():
			continue
		var site := site_for(ships[index] if index >= 0 else null, home * Survival._to_place(d.at))
		for p: Variant in d.plans:
			if p is Dictionary and p.get("t") in Parts.PALETTE and Ship._numbers(p.get("s"), 3) and Ship._numbers(p.get("at"), 12):
				add_plan(site, p.t, Vector3(p.s[0], p.s[1], p.s[2]), Survival._to_place(p.at))
		if site.plans.is_empty():
			sites.erase(site)
			site.queue_free()


# --- Looks ----------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	var shown := placing() and not _aim.is_empty() and not _flight.busy and not _flight.astronaut.seated()
	_spot.visible = shown and _aim.has("mark")
	if not shown:
		for ghost in _ghosts:
			ghost.visible = false
		return
	var frame: Transform3D = _aim.frame
	if is_instance_valid(_aim.get("ship")):
		frame = _aim.ship.get_global_transform_interpolated()
	var at: Transform3D = frame * _aim.at
	for i in _ghosts.size():
		_ghosts[i].visible = _ghosts[i].mesh != null
		_ghosts[i].global_transform = at if i == 0 else Hinge.other_side(in_hand, at) if _ghosts[i].mesh else at
		_ghosts[i].set_instance_shader_parameter("tint", Color(RED if _aim.get("blocked", "") else BLUE, 0.4))
	if _spot.visible:
		_spot.global_position = frame * (_aim.mark as Vector3)
