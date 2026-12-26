class_name PanelScreen
extends Node3D
## The picture on a screen of a control panel: the ship's chat, or how the ship is doing. It is
## drawn only when something on it changed and somebody is near. F or a click on it opens the
## arm screen where one can answer, or that tells more.

const SHOWS := {
	"chat": ["Chat", "Messages from ships in reach of the antenna"],
	"ship": ["Ship", "Speed, throttle, fuel, power and dampers"],
}
const DEFAULTS := {"show": "chat"}
const SIZE := Vector2i(512, 500)
const GLASS := Vector2(0.34, 0.332) # the same as in models/source/panels.py
const AT := Vector3(0, 0.008, -0.0222)
const EVERY := 0.25 # seconds
const NEAR := 14.0 # metres
const WORKS := 0.5 # with less than this share of its hit points it goes dark
const LINES := 12 # of the chat that are looked at

static var flight: Flight # whose radio and eyes, set by Main

var part: Part
var ship: Ship
var _view := SubViewport.new()
var _body := Control.new()
var _title: Label
var _side: Label
var _chat := RichTextLabel.new()
var _facts := {} # name -> [value, bar]
var _shown: Variant = null
var _wait := 0.0


static func clean(data: Variant) -> Dictionary:
	var out := DEFAULTS.duplicate()
	if data is Dictionary and SHOWS.has(data.get("show")):
		out.show = data.show
	return out


## Puts the picture on a screen, or brings it up to date with its settings.
static func dress(of: Part, on: Ship) -> void:
	if of.node == null:
		return
	var screen: PanelScreen = of.node.get_node_or_null("picture")
	if screen == null:
		screen = PanelScreen.new()
		screen.name = "picture"
		of.node.add_child(screen)
	screen.part = of
	screen.ship = on
	screen._wait = 0.0


## What F does with a screen, for the line under the crosshair.
static func use(of: Part) -> String:
	return "write a message" if of.setup.show == "chat" else "open the ship screen"


static func radio() -> Radio:
	return flight.radio if is_instance_valid(flight) else null


## Somebody used the screen.
static func touch(of: Part, by: Flight) -> void:
	by.at_hand = null
	if of.setup.show == "chat":
		by.asked_radio.emit()
	else:
		by.asked_arm.emit()


func _ready() -> void:
	transform = Transform3D(Basis(Vector3.UP, PI), AT) # pictures face +Z, screens -Z
	_view.size = SIZE
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_body.theme = UiLook.theme()
	_body.size = SIZE
	_view.add_child(_body)
	var back := ColorRect.new()
	back.color = Color("070c12")
	back.size = SIZE
	_body.add_child(back)
	var top := ColorRect.new()
	top.color = Color("16202c")
	top.size = Vector2(SIZE.x, 62)
	_body.add_child(top)
	_title = _text(18, 8, 36, Color.WHITE)
	_side = _text(200, 15, 26, UiLook.DIM)
	_side.size = Vector2(SIZE.x - 218, 34)
	_side.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_side.clip_text = true
	_chat.bbcode_enabled = true
	_chat.scroll_active = false
	_chat.position = Vector2(16, 70)
	_chat.size = Vector2(SIZE.x - 32, SIZE.y - 80)
	_chat.scroll_following = true
	_chat.add_theme_font_size_override("normal_font_size", 29)
	_chat.add_theme_font_size_override("bold_font_size", 29)
	_chat.add_theme_font_override("bold_font", UiLook.BOLD)
	_chat.add_theme_constant_override("line_separation", 2)
	_body.add_child(_chat)
	var y := 78.0
	for name: String in ["Speed", "Throttle", "Fuel", "Power", "Dampers", "Gun"]:
		var label := _text(20, y + 8, 30, UiLook.DIM)
		label.text = name
		var value := _text(180, y, 40, UiLook.TEXT)
		value.size.x = SIZE.x - 200
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var bar: ColorRect = null
		var under: ColorRect = null
		if name in ["Throttle", "Fuel", "Power"]:
			for color: Color in [Color("2c3846"), UiLook.ACCENT]:
				under = bar
				bar = ColorRect.new()
				bar.color = color
				bar.position = Vector2(20, y + 54)
				bar.size = Vector2(SIZE.x - 40, 7)
				_body.add_child(bar)
		_facts[name] = [value, bar, label, under]
		y += 72.0 if bar else 62.0
	var quad := QuadMesh.new()
	quad.size = GLASS
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_texture = _view.get_texture()
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var glass := MeshInstance3D.new()
	glass.mesh = quad
	glass.material_override = paint
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)


func _text(x: float, y: float, font: int, color: Color) -> Label:
	var l := UiLook.label("", font, color, true)
	l.position = Vector2(x, y)
	_body.add_child(l)
	return l


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or part == null or not is_instance_valid(ship):
		return
	_wait = EVERY
	visible = part.hp > Parts.stat(part.type, "hp") * WORKS
	if not visible:
		return
	var eye := get_viewport().get_camera_3d()
	if eye == null or eye.global_position.distance_to(global_position) > NEAR:
		return
	var now := _look()
	if now == _shown:
		return
	_shown = now
	_draw_all(now)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _on() -> bool:
	return ship.freeze or (ship.linked(part) and ship.has_type("core"))


## All that is on the screen now, as plain data.
func _look() -> Array:
	var show: String = part.setup.show
	if not _on():
		return [show, false]
	if show == "chat":
		var r := radio()
		return [show, true, r != null and not ship.freeze, r.count if r else 0, r.on_air if r else false, r.contacts.size() if r else 0]
	var fuel := ship.fuel_left()
	return [show, true, roundi((ship.linear_velocity - ship.still()).length()), roundi(ship.cruise * 100.0), roundi(fuel * 100.0), roundi(ship.power_ratio * 100.0), ship.dampers,
		Parts.DEFS[ship.weapon].name if Parts.DEFS.has(ship.weapon) else "None"]


func _draw_all(now: Array) -> void:
	var chat: bool = now[0] == "chat"
	_title.text = SHOWS[now[0]][0].to_upper()
	_chat.visible = chat or not now[1]
	for name: String in _facts:
		for node: Control in _facts[name]:
			if node:
				node.visible = not chat and now[1]
	if not now[1]:
		_side.text = "NO SIGNAL"
		_chat.text = "[color=#99adc2]No way to the flight computer[/color]"
		return
	if chat:
		_side.text = "" if not now[2] else "%d in reach" % now[5] if now[4] else "no antenna"
		_chat.text = _messages() if now[2] else "[color=#99adc2]Messages from other ships come in here.[/color]"
		return
	_side.text = ship.get_meta("name", "")
	_fact("Speed", "%d m/s" % now[2])
	_fact("Throttle", "%d%%" % now[3], now[3] / 100.0)
	_fact("Fuel", "not needed" if now[4] < 0 else "%d%%" % now[4], maxf(now[4] / 100.0, 0.0))
	_fact("Power", "%d%%" % now[5], now[5] / 100.0)
	_fact("Dampers", "on" if now[6] else "off")
	_fact("Gun", now[7])


func _fact(name: String, value: String, share := 0.0) -> void:
	_facts[name][0].text = value
	if _facts[name][1]:
		_facts[name][1].size.x = (SIZE.x - 40) * clampf(share, 0.0, 1.0)


func _messages() -> String:
	var r := radio()
	if r.log.is_empty():
		return "[color=#99adc2]Nothing yet[/color]"
	return "\n".join(r.log.slice(-LINES).map(func(entry: Dictionary) -> String: return r.styled(entry)))
