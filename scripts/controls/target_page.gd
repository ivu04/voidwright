class_name TargetPage
extends ArmPages.Page
## What the PDCs of a ship shoot at. All its targeting computers share these settings, and the
## page of a PDC shows them as well. See Gunnery.

const EVERY := 0.25 # seconds between looks at the ship

var flight: Flight # null in the shipyard
var _all: Array = [] # targeting computers on the ship
var _kinds := {} # kind -> Button
var _any: Button
var _who := {}
var _fire := {}
var _table := GridContainer.new()
var _note: Label
var _wait := 0.0


func _init(of: Part, on: Ship, live: bool) -> void:
	super(of, on, live)
	head(Parts.DEFS[part.type].name)
	_all = ship.parts.filter(func(p: Part) -> bool: return p.type == "targeter")
	_all.sort_custom(func(a: Part, b: Part) -> bool: return ship.linked(a) and not ship.linked(b))
	if part.type == "targeter" and not ship.linked(part):
		_all.erase(part)
		_all.push_front(part)
	for area: Rect2 in [Rect2(10, 90, 436, 326), Rect2(456, 90, 434, 326)]:
		var frame := Panel.new()
		frame.add_theme_stylebox_override("panel", UiLook.box(ArmPages.SLOT, UiLook.LINE))
		put(frame, area.position.x, area.position.y, area.size.x, area.size.y)
	text("Shoot at", 26, 98, 19, UiLook.TEXT, true)
	_any = _toggle("Anything", 26, 130, 404, 50, func() -> void:
		_put("kinds", [] if _picked().size() == Gunnery.KINDS.size() else Gunnery.KINDS.keys()))
	var i := 0
	for kind: String in Gunnery.KINDS:
		_kinds[kind] = _toggle(Gunnery.KINDS[kind][0], 26 + (i % 2) * 206, 188 + (i >> 1) * 58, 198, 50, func() -> void:
			var now := _picked()
			_put("kinds", Gunnery.KINDS.keys().filter(func(k: String) -> bool: return (k in now) != (k == kind))))
		i += 1
	text("PDCs only shoot at what they can see.", 26, 372, 16, UiLook.DIM)
	text("PDCs", 472, 98, 19, UiLook.TEXT, true)
	_fire[true] = _toggle("Free to fire", 472, 130, 197, 50, func() -> void: _put("on", true))
	_fire[false] = _toggle("Hold fire", 677, 130, 197, 50, func() -> void: _put("on", false))
	i = 0
	for who: String in Gunnery.WHO:
		_who[who] = _toggle(Gunnery.WHO[who], 472, 188 + i * 46, 402, 40, func() -> void: _put("who", who))
		i += 1
	_table.columns = 2
	_table.add_theme_constant_override("h_separation", 18)
	_table.add_theme_constant_override("v_separation", 3)
	put(_table, 472, 288, 402, 120)
	_note = text("", 14, 430, 17, UiLook.WARN)
	show_values()


func _toggle(what: String, x: float, y: float, w: float, h: float, action: Callable) -> Button:
	var b := choice(what, x, y, w, h, action)
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	return b


func _picked() -> Array:
	return _all[0].setup.kinds if not _all.is_empty() else []


func _put(key: String, value: Variant) -> void:
	if _all.is_empty():
		return
	var now: Dictionary = _all[0].setup
	now[key] = value
	for computer: Part in _all:
		computer.setup = now
	edited()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = EVERY
		show_values()


static func _mark(b: Button, on: bool) -> void:
	b.set_pressed_no_signal(on)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, ArmPages.YELLOW if on else UiLook.TEXT)


func show_values() -> void:
	if not is_instance_valid(ship) or ship.parts.is_empty():
		return
	var s: Dictionary = _all[0].setup if not _all.is_empty() else {"on": false, "who": "", "kinds": []}
	for b: Button in [_any] + _kinds.values() + _fire.values() + _who.values():
		b.disabled = _all.is_empty()
	_mark(_any, s.kinds.size() == Gunnery.KINDS.size())
	for kind: String in _kinds:
		_mark(_kinds[kind], kind in s.kinds)
	for on: bool in _fire:
		_mark(_fire[on], s.on == on and not _all.is_empty())
	for who: String in _who:
		_mark(_who[who], s.who == who)
	var guns := ship.parts.filter(func(p: Part) -> bool: return p.type in Pdc.TYPES)
	var ready := ship.pdcs.filter(func(p: Part) -> bool: return p.type in Pdc.TYPES).size()
	var most := ship.targeters.size() * Gunnery.TRACKS
	var rows := [["PDCs connected", "%d of %d" % [ready, guns.size()]],
		["Targeting computers", "%d of %d" % [ship.targeters.size(), _all.size()]],
		["Ships followed at once", "up to %d" % most]]
	if trying and flight:
		var busy := ship.pdcs.filter(func(p: Part) -> bool: return p.type in Pdc.TYPES and p.live.has("goal")).size()
		rows[2][1] = "%d of %d" % [mini(flight.gunnery.tracked(ship).size(), most), most]
		rows.append(["PDCs with a target in view", str(busy)])
	ShipPages.GeneralPage._show(_table, rows, 17)
	_note.text = _trouble(guns.size(), ready, s)


func _trouble(guns: int, ready: int, s: Dictionary) -> String:
	if _all.is_empty():
		return "PDCs need a targeting computer on the ship"
	if ship.targeters.is_empty():
		return "No cable runs from the targeting computer to a flight computer"
	if guns == 0:
		return "There are no PDCs on this ship"
	if ready < guns:
		return "%d without a cable to a flight computer" % (guns - ready)
	if s.kinds.is_empty():
		return "Nothing is chosen, so the PDCs do not shoot"
	return ""
