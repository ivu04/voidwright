class_name Works
extends Node3D
## The refinery and the crafting table of a station: modules side by side, joined by their couplings.
## All modules of a kind take turns from one list of orders, so a second one makes it go twice as fast.
## What comes out lies in a tray that they all share, and the crafting table takes from there too.
##
## To add a module: add(kind). The level of a module is how many times faster it is. More modules can be bought
## at the station desk, see PlannerScreen, and higher levels not yet. Both are saved.

signal made(id: String)

## model: in models/works.glb. spot: what you look at to use it, from the middle of its front on the floor.
const KINDS := {
	"refinery": {"name": "Refinery", "spot": Vector3(0.76, 1.32, -0.3), "lamp": Vector3(-1.05, 2.58, -0.12)},
	"crafter": {"name": "Crafting", "spot": Vector3(0.88, 1.36, -0.42), "lamp": Vector3(-1.05, 2.58, -0.12)},
}
const START := ["refinery", "crafter"] # what a station has
## The front of each place, in the space of the station: two in each back corner of the hangar, beside the opening.
const SLOTS: Array[Vector3] = [Vector3(56.28, 0, -31.05), Vector3(58.88, 0, -31.05), Vector3(94.15, 0, -31.05), Vector3(96.75, 0, -31.05)]
const TRAY := 60 # slots
const HEAD := Vector3(-0.25, 1.0, -0.72) # where the crafting table's head stands
const MOST := 99999 # of one thing in an order
const WORK := Color(1.0, 0.62, 0.25)

var modules: Array[Dictionary] = [] # {"kind", "level", "id": what it is making or "", "left": seconds, "full": bool, and what it looks like}
var orders := {"refinery": [], "crafter": []} # {"id", "count"} each, still to begin. One with "held", id -> how many, was
	# begun before all it takes was there: it has only that much set aside, and gets the rest out of the tray
var tray := Inventory.new(TRAY)
var sound: Sound

var _time := 0.0


## Adds a module at a place in the station, or else at the next free one of SLOTS.
func add(kind: String, level := 1, place: Variant = null) -> bool:
	if place == null and modules.size() >= SLOTS.size():
		return false
	var station: Station = get_parent()
	var m := {"kind": kind, "level": level, "id": "", "left": 0.0, "full": false, "light": modules.size() % 2 == 0} # one light for each pair
	m["at"] = place if place is Transform3D else station.shift("hangar") * Transform3D(Basis(), SLOTS[modules.size()])
	m["piece"] = StationPiece.new(kind, m.at)
	station.pieces.append(m.piece)
	modules.append(m)
	_build(m)
	station._changed()
	return true


## The module that a piece of the station is, or {}.
func module_of(piece: StationPiece) -> Dictionary:
	for m in modules:
		if m.piece == piece:
			return m
	return {}


## Puts a module somewhere else. It goes on with its work.
func move(piece: StationPiece, at: Transform3D) -> void:
	var m := module_of(piece)
	_clear(m)
	m.at = at
	_build(m)


func remove(piece: StationPiece) -> void:
	var m := module_of(piece)
	_clear(m)
	modules.erase(m)
	(get_parent() as Station).pieces.erase(piece)
	(get_parent() as Station)._changed()


func _clear(m: Dictionary) -> void:
	(get_parent() as Station)._take_down(m.piece)
	for key: String in ["lamp", "glow", "fire", "head", "item", "hum"]: # they were in the nodes of the piece
		m.erase(key)


func _build(m: Dictionary) -> void:
	var station: Station = get_parent()
	var kind: String = m.kind
	var at: Transform3D = m.at
	station._put_up(m.piece)
	var lamp := MeshInstance3D.new()
	lamp.mesh = Station.piece("status")
	lamp.transform = at * Transform3D(Basis(), KINDS[kind].lamp)
	add_child(lamp)
	m.piece.nodes.append(lamp)
	m["lamp"] = lamp
	var glow := OmniLight3D.new()
	glow.light_color = WORK
	glow.omni_range = 3.5
	glow.light_energy = 0.0
	glow.position = at * (Vector3(-0.38, 1.0, 0.25) if kind == "refinery" else HEAD + Vector3(0, 0.35, 0.1))
	add_child(glow)
	m.piece.nodes.append(glow)
	m["glow"] = glow
	if kind == "refinery":
		var fire := MeshInstance3D.new()
		fire.mesh = Station.piece("refinery_fire")
		fire.transform = at
		add_child(fire)
		m.piece.nodes.append(fire)
		m["fire"] = fire
	if kind == "crafter":
		var head := MeshInstance3D.new()
		head.mesh = Station.piece("craft_head")
		head.transform = at * Transform3D(Basis(), HEAD)
		add_child(head)
		m.piece.nodes.append(head)
		m["head"] = head
		var item := MeshInstance3D.new()
		item.position = at * (HEAD + Vector3(0, 0.07, 0))
		add_child(item)
		m.piece.nodes.append(item)
		m["item"] = item
	if m.light:
		var light := OmniLight3D.new()
		light.position = at * Vector3(1.3, 2.9, 1.7)
		light.light_color = Color(1.0, 0.9, 0.76)
		light.light_energy = 1.6
		light.omni_range = 7.0
		light.light_specular = 0.4
		light.distance_fade_enabled = true
		light.distance_fade_begin = 60.0
		light.distance_fade_length = 20.0
		add_child(light)
		m.piece.nodes.append(light)
	_dress(m)


## What a kind of module can make.
static func makes(kind: String) -> Array:
	if kind == "refinery":
		return Market.COMPONENTS.keys().map(Market.component)
	return Parts.PALETTE.filter(func(type: String) -> bool: return Market.DEVICES.get(type, {}).has("make")).map(Market.item) + Market.TOOLS.keys()


static func kind_for(id: String) -> String:
	return "refinery" if id.begins_with("comp_") else "crafter"


## What is needed for all that is in a list, id -> how many.
static func needs(list: Dictionary) -> Dictionary:
	var out := {}
	for id: String in list:
		var each := Market.needs(id)
		for k: String in each:
			if list[id] > 0:
				out[k] = out.get(k, 0) + each[k] * list[id]
	return out


func order(id: String, count: int) -> void:
	var list: Array = orders[kind_for(id)]
	if not list.is_empty() and list[-1].id == id and not list[-1].has("held"):
		list[-1].count += count
	else:
		list.append({"id": id, "count": count})


## An order that waits in the tray's queue until the refinery has made what `held` lacks.
func order_ahead(id: String, count: int, held: Dictionary) -> void:
	orders[kind_for(id)].append({"id": id, "count": count, "held": held})


## What was set aside for an order: id -> how many.
static func set_aside(o: Dictionary) -> Dictionary:
	return o.held if o.has("held") else needs({o.id: o.count})


## What the orders that wait will still take out of the tray.
func awaited() -> Dictionary:
	var out := {}
	for kind: String in orders:
		for o: Dictionary in orders[kind]:
			if o.has("held"):
				var want := needs({o.id: o.count})
				for id: String in want:
					out[id] = out.get(id, 0) + maxi(want[id] - int(o.held.get(id, 0)), 0)
	return out


## How many of something are ordered or being made.
func coming(id: String) -> int:
	var sum := 0
	for m in modules:
		sum += 1 if m.id == id else 0
	for o: Dictionary in orders[kind_for(id)]:
		sum += o.count if o.id == id else 0
	return sum


## Whether a kind of module has orders, but nothing to make them of yet.
func short(kind: String) -> bool:
	return not orders[kind].is_empty() and modules.all(func(m: Dictionary) -> bool: return m.kind != kind or m.id == "")


## Takes an order off the list, and returns what was set aside for it.
func cancel(kind: String, index: int) -> Dictionary:
	return set_aside(orders[kind].pop_at(index))


func busy(kind := "") -> bool:
	return modules.any(func(m: Dictionary) -> bool: return (kind == "" or m.kind == kind) and (m.id != "" or not orders[m.kind].is_empty()))


## Whether something is ready that does not fit in the tray.
func full(kind: String) -> bool:
	return modules.any(func(m: Dictionary) -> bool: return m.kind == kind and m.full)


## How fast all modules of a kind are together, next to one of the first level.
func speed(kind: String) -> int:
	return modules.reduce(func(sum: int, m: Dictionary) -> int: return sum + (m.level if m.kind == kind else 0), 0)


## Seconds until a kind of module has done all that is asked of it.
func waiting(kind: String) -> float:
	var sum := 0.0
	for m in modules:
		if m.kind == kind and m.id:
			sum += m.left
	for o: Dictionary in orders[kind]:
		sum += Market.seconds(o.id) * o.count
	return sum / maxi(speed(kind), 1)


## `m.left` counts the seconds a module of the first level would need.
func step_kind(kind: String, delta: float) -> void:
	for m in modules:
		if m.kind != kind:
			continue
		var time: float = delta * m.level
		while time > 0.0:
			if m.id == "" and not _next(m):
				break
			var some := minf(time, m.left)
			m.left -= some
			time -= some
			if m.left > 0.0:
				break
			m.full = tray.room(m.id) == 0
			if m.full:
				break
			tray.add(m.id, 1)
			made.emit(m.id)
			m.id = ""


func _next(m: Dictionary) -> bool:
	var list: Array = orders[m.kind]
	for i in list.size():
		var o: Dictionary = list[i]
		if o.has("held") and not _supply(o):
			continue # the next one may have all it takes
		m.id = o.id
		m.left = Market.seconds(m.id)
		o.count -= 1
		if o.count <= 0:
			list.remove_at(i)
		return true
	return false


## Takes what one piece of an order needs, first of what is set aside and then out of the tray. All or nothing.
func _supply(o: Dictionary) -> bool:
	var each := Market.needs(o.id)
	for id: String in each:
		if int(o.held.get(id, 0)) + tray.count(id) < each[id]:
			return false
	for id: String in each:
		var some := mini(o.held.get(id, 0), each[id])
		if some > 0:
			o.held[id] -= some
		var rest: int = each[id] - some
		for i in tray.slots.size():
			if rest > 0 and tray.slots[i].get("id", "") == id:
				rest -= tray.take(i, rest).count
	return true


func _process(delta: float) -> void:
	_time += delta
	for m in modules:
		_dress(m)


## The lamp, the glow, the head and the sound of a module.
func _dress(m: Dictionary) -> void:
	var on: bool = m.id != "" and not m.full
	m.lamp.material_override = Station.paint("o_red" if m.full else "o_green" if on else "o_black")
	m.glow.visible = on
	if m.has("fire"):
		m.fire.visible = on
	m.glow.light_energy = (1.3 + 0.35 * sin(_time * 9.0) * sin(_time * 5.3)) if on else 0.0
	if m.has("head"):
		var at: Vector3 = m.at * HEAD
		if on:
			m.head.position = at + m.at.basis * Vector3(sin(_time * 1.7) * 0.3, 0.0, sin(_time * 3.1) * 0.16)
		var id: String = m.id
		m.item.visible = id != ""
		if id and m.item.get_meta("id", "") != id:
			m.item.set_meta("id", id)
			var mesh: Mesh = Items.meshes(id)[0]
			var box := mesh.get_aabb()
			var size := minf(0.5 / box.size[box.size.max_axis_index()], 1.0)
			m.item.mesh = mesh
			m.item.transform = Transform3D(Basis().scaled(Vector3.ONE * size), at + Vector3(0, 0.07, 0) - Vector3(box.get_center().x, box.position.y, box.get_center().z) * size)
	if sound == null or DisplayServer.get_name() == "headless":
		return
	if not m.has("hum"):
		m["hum"] = sound.loop_at("print" if m.kind == "refinery" else "servo", m.lamp)
	sound.tune(m.hum, (0.35 if m.kind == "refinery" else 0.12) if on else 0.0, 0.7 if m.kind == "refinery" else 1.0 + 0.2 * sin(_time * 1.7), get_parent() as Ship)


# --- Saving --------------------------------------------------------------------------------

func to_data() -> Dictionary:
	return {"modules": modules.map(func(m: Dictionary) -> Dictionary: return {"kind": m.kind, "level": m.level, "id": m.id, "left": snappedf(m.left, 0.1), "at": m.piece.to_data().slice(1, 5)}),
		"orders": orders.duplicate(true), "tray": tray.to_data()}


## Where a saved module stands. Older games don't say.
static func _place(at: Variant) -> Variant:
	return StationPiece.place(at[0], at[1], at[2], at[3]) if Ship._numbers(at, 4) else null


## Takes over what was saved, or begins with one module of each kind.
func from_data(data: Variant) -> void:
	var saved: Dictionary = data if data is Dictionary else {}
	for m: Variant in saved.get("modules", []) if saved.get("modules") is Array else []:
		if m is Dictionary and KINDS.has(m.get("kind")) and add(m.kind, clampi(int(m.get("level", 1)), 1, 100), _place(m.get("at"))) and _known(m.get("id"), m.kind):
			modules[-1].id = m.id
			modules[-1].left = clampf(float(m.get("left", 0.0)), 0.0, Market.seconds(m.id))
	for kind: String in START:
		if speed(kind) == 0:
			add(kind)
	if saved.get("orders") is Dictionary:
		for kind: String in orders:
			for o: Variant in saved.orders.get(kind, []) if saved.orders.get(kind) is Array else []:
				if o is Dictionary and _known(o.get("id"), kind) and int(o.get("count", 0)) > 0:
					orders[kind].append({"id": o.id, "count": mini(int(o.count), MOST)})
					if o.get("held") is Dictionary:
						var held := {}
						for id: String in needs({o.id: 1}):
							held[id] = clampi(int(o.held.get(id, 0)), 0, MOST)
						orders[kind][-1]["held"] = held
	tray.load_data(saved.get("tray"))


static func _known(id: Variant, kind: String) -> bool:
	return id is String and id != "" and Items.DEFS.has(id) and kind_for(id) == kind and not Market.needs(id).is_empty()
