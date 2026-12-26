class_name Markers
extends CanvasLayer
## Places marked on the screen with their name and distance: the ones that you make yourself on
## the GPS page of the arm screen, and stations and your ships, which are always known.
## Other people's ships never get one.

const COLORS := [Color("ffc238"), Color("5fd0ff"), Color("78e699"), Color("ff855c"), Color("d59bff"), Color("ffffff")]
const SHIP := Color("78e699")
const POST := Color("5fd0ff")
const DANGER := Color("ff6b57")
const MOST := 100 # of your own
const LONGEST := 32 # letters in a name
const LIMIT := 1e6 # metres, for what is typed in
const MARGIN := Vector2(80, 60) # to the edge of the screen
const BELOW := 100.0 # and this much more at the bottom, where the tools are
const OWN_FROM := 4.0 # metres; closer than this your own are not drawn

var own: Array[Dictionary] = [] # {"name", "at" from home(), "color", "shown"}
var switched := {} # name of a known place -> whether it is shown, once somebody chose that
var zero := Vector3.ZERO # where the test range started; there is no station there to measure from
var keep_clear := Rect2() # of the screen, for the box with your money

var _flight: Flight
var _sheet := Control.new()


func _init(flight: Flight) -> void:
	_flight = flight
	layer = 0 # under everything else


func _ready() -> void:
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.draw.connect(_draw_all)
	add_child(_sheet)


func _process(_delta: float) -> void:
	visible = _flight.active and not _flight.busy and not _flight.listing
	if visible:
		_sheet.queue_redraw()


## What coordinates are measured from: the home station, or where the test range started.
func home() -> Transform3D:
	if _flight.survival and is_instance_valid(_flight.survival.station):
		return _flight.survival.station.global_transform
	return Transform3D(Basis(), zero)


## Every place, the known ones first: {"name", "kind", "at" in the world, "color", "shown", "from", "held"}.
## Yours also have "mine", the entry of `own`. Closer than `from` it is not drawn; what is held
## stays at the edge of the screen when you look away.
func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var game := _flight.survival
	if game and is_instance_valid(game.station):
		_know(out, "Station", "Home station", _over(game.station), POST, 90.0, true)
		for post in game.outposts:
			_know(out, post.get_meta("name"), "Station", _over(post), POST, 90.0, false)
		for i in game.rock.deep.shafts.size():
			_know(out, "Cave %d" % (i + 1), "Way into the caves of Ceres", game.rock.to_global(game.rock.deep.shafts[i] * 1.005), POST, 40.0, false)
		if is_instance_valid(_flight.belt):
			for place: Array in _flight.belt.hotspots():
				_know(out, place[0], "Rich and dangerous", place[1], DANGER, Belt.HIVE_SIZE, true)
	var ships := _my_ships()
	for i in ships.size():
		var ship: Ship = ships[i]
		var last := i == ships.size() - 1
		_know(out, "Your ship" if last else _ship_name(ships, i), "Your ship", ship.world_center(), SHIP, 40.0, true, last)
		out[-1]["aboard"] = _flight.astronaut.seat_ship == ship
	var to := home()
	for m in own:
		out.append({"name": m.name, "kind": "Your marker", "at": to * m.at, "color": m.color, "shown": m.shown, "from": OWN_FROM, "held": true, "mine": m})
	return out


func _know(out: Array[Dictionary], what: String, kind: String, at: Vector3, color: Color, from: float, held: bool, shown := true) -> void:
	out.append({"name": what, "kind": kind, "at": at, "color": color, "shown": switched.get(what, shown), "from": from, "held": held})


func _over(station: Station) -> Vector3:
	return station.to_global(station.shift("pad") * Station.PAD + Vector3(0, 6, 0))


func _my_ships() -> Array:
	if _flight.survival:
		return _flight.survival.my_ships()
	return [_flight.player] if is_instance_valid(_flight.player) and not _flight.player.parts.is_empty() else []


## Two ships of the same design still need two names here.
func _ship_name(ships: Array, index: int) -> String:
	var name_of := func(s: Ship) -> String: return s.get_meta("name", "Ship")
	var name: String = name_of.call(ships[index])
	var same := ships.slice(0, index).filter(func(s: Ship) -> bool: return name_of.call(s) == name).size()
	return name if same == 0 else "%s %d" % [name, same + 1]


## A new marker of your own at a place in the world, or null if there are too many.
func add(at: Vector3) -> Variant:
	if own.size() >= MOST:
		return null
	var n := own.size() + 1
	while own.any(func(m: Dictionary) -> bool: return m.name == "Marker %d" % n):
		n += 1
	var m := {"name": "Marker %d" % n, "at": home().affine_inverse() * at, "color": COLORS[own.size() % COLORS.size()], "shown": true}
	own.append(m)
	return m


func show_place(place: Dictionary, on: bool) -> void:
	if place.has("mine"):
		place.mine.shown = on
	else:
		switched[place.name] = on


## Your own in the belt keep level with the rocks around them.
func step(delta: float) -> void:
	var to := home()
	for m in own:
		var way := Orbits.flow(to * m.at)
		if way != Vector3.ZERO:
			# So far out the numbers are coarser than one step, so what gets lost is kept for the next.
			var go: Vector3 = to.basis.inverse() * way * delta + m.get("rest", Vector3.ZERO)
			var was: Vector3 = m.at
			m.at += go
			m.rest = go - (m.at - was)


func shift(offset: Vector3) -> void:
	zero += offset


func clear() -> void:
	own.clear()
	switched.clear()
	zero = Vector3.ZERO


func to_data() -> Dictionary:
	return {"own": own.map(func(m: Dictionary) -> Dictionary:
		return {"name": m.name, "at": [m.at.x, m.at.y, m.at.z], "color": m.color.to_html(false), "shown": m.shown}), "switched": switched}


func from_data(data: Variant) -> void:
	clear()
	if not data is Dictionary:
		return
	var some: Variant = data.get("own")
	for m: Variant in some if some is Array else []:
		if m is Dictionary and m.get("name") is String and Ship._numbers(m.get("at"), 3) and own.size() < MOST:
			own.append({"name": m.name.left(LONGEST), "at": Vector3(m.at[0], m.at[1], m.at[2]).clampf(-LIMIT, LIMIT),
				"color": Color.from_string(str(m.get("color")), COLORS[0]), "shown": m.get("shown") != false})
	var chosen: Variant = data.get("switched")
	if chosen is Dictionary:
		for what: Variant in chosen:
			if what is String and chosen[what] is bool:
				switched[what] = chosen[what]


static func distance(metres: float) -> String:
	return "%d m" % roundi(metres) if metres < 1000.0 else "%.1f km" % (metres / 1000.0)


## Where on the screen a place belongs, or INF if it is not drawn now.
func spot(place: Dictionary) -> Vector2:
	var camera := _flight.get_viewport().get_camera_3d()
	if camera == null or not place.shown or place.get("aboard", false) or _flight.astronaut.global_position.distance_to(place.at) < place.from:
		return Vector2.INF
	var size := _sheet.size
	var at := camera.unproject_position(place.at) / Vector2(_flight.get_viewport().get_visible_rect().size) * size
	var behind := camera.is_position_behind(place.at)
	if behind:
		var way := (size / 2.0 - at).normalized()
		at = size / 2.0 + way * size.length()
	var free := Rect2(MARGIN, size - MARGIN * 2.0 - Vector2(0, BELOW))
	var box := keep_clear.grow(24.0) if keep_clear.has_area() else Rect2()
	if not place.held:
		return Vector2.INF if behind or not free.has_point(at) or box.has_point(at) else at
	at = at.clamp(free.position, free.end)
	if box.has_point(at):
		at.y = box.end.y
	return at


func _draw_all() -> void:
	for place in all():
		var at := spot(place)
		if not at.is_finite():
			continue
		var color: Color = place.color
		var diamond: PackedVector2Array = [at + Vector2(0, -6), at + Vector2(6, 0), at + Vector2(0, 6), at + Vector2(-6, 0), at + Vector2(0, -6)]
		_sheet.draw_polyline(diamond, Color(0, 0, 0, 0.7), 5.0, true)
		_sheet.draw_polyline(diamond, color, 2.0, true)
		_write(at + Vector2(0, 24), place.name, 16, color)
		_write(at + Vector2(0, 42), distance(_flight.astronaut.global_position.distance_to(place.at)), 15, UiLook.TEXT)


func _write(at: Vector2, what: String, font: int, color: Color) -> void:
	var from := at - Vector2(UiLook.FONT.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, font).x / 2.0, 0)
	_sheet.draw_string_outline(UiLook.FONT, from, what, HORIZONTAL_ALIGNMENT_LEFT, -1, font, 5, Color(0, 0, 0, 0.8))
	_sheet.draw_string(UiLook.FONT, from, what, HORIZONTAL_ALIGNMENT_LEFT, -1, font, color)
