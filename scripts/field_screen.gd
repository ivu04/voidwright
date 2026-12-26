class_name FieldScreen
extends CanvasLayer
## What building by hand adds to the screen: the list of parts and its bars, the same as in
## the shipyard, what the part in hand costs, and the clock of the welder.

signal clicked

var menu: PartsMenu
var bar := PartBar.new()

var _flight: Flight
var _root := Control.new()
var _bottom := VBoxContainer.new()
var _text := UiLook.label("", 17)
var _clock := Clock.new()


## A ring around the crosshair that fills up like a clock.
class Clock:
	extends Control
	const RADIUS := 34.0
	var share := -1.0

	func _draw() -> void:
		if share < 0.0:
			return
		draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, 64, Color(0.02, 0.03, 0.04, 0.6), 9.0, true)
		draw_arc(Vector2.ZERO, RADIUS, -PI / 2.0, -PI / 2.0 + TAU * share, maxi(int(64 * share), 3), UiLook.ACCENT, 5.0, true)


func _init(flight: Flight, pictures: Dictionary) -> void:
	_flight = flight
	bar.field = true
	bar.file = "user://field_bars.json"
	bar.pictures = pictures
	menu = PartsMenu.new(bar)


func _ready() -> void:
	_root.theme = UiLook.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.add_child(menu)
	_root.add_child(_clock)
	_clock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom.add_theme_constant_override("separation", 6)
	var line := UiLook.panel(_text)
	line.add_theme_stylebox_override("panel", UiLook.box(UiLook.PANEL, Color.TRANSPARENT, 0, 5.0))
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bottom.add_child(line)
	_bottom.add_child(bar)
	Hud._put(_root, _bottom, Control.PRESET_CENTER_BOTTOM)
	menu.clicked.connect(clicked.emit)
	bar.clicked.connect(clicked.emit)
	for from: Signal in [menu.chosen, bar.chosen]:
		from.connect(_flight.take_part)
	menu.closed.connect(func() -> void:
		if _flight.active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	bar.asked_menu.connect(toggle)
	bar.asked_tools.connect(func(hand: bool) -> void:
		_flight.choose(Inventory.QUICK if hand else mini(_flight.slot, Inventory.QUICK - 1)))
	_flight.asked_bar.connect(func(index: int) -> void:
		if index > 0:
			bar.show_bar(index)
			_flight.field.on = true
			_flight._hold())


func toggle() -> void:
	if menu.visible:
		menu.close()
		return
	bar.refresh()
	menu.open()
	_flight.astronaut.tools.rest()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	menu.close()


func _process(_delta: float) -> void:
	var out := _flight.active and not _flight.astronaut.seated()
	if not out and menu.visible:
		menu.close()
	_flight.listing = menu.visible
	_clock.position = _root.size / 2.0
	_bottom.visible = out and (menu.visible or (_flight.field.on and not _flight.busy))
	bar.keys_on = menu.visible or (_flight.field.on and not _flight.busy and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED)
	bar.menu_open = menu.visible
	var share := _flight.astronaut.tools.clock if out and not _flight.busy else -1.0
	if share != _clock.share:
		_clock.share = share
		_clock.queue_redraw()
	if not _bottom.visible:
		return
	bar.hold(_flight.field.in_hand)
	var text := describe()
	if text != _text.text:
		_text.text = text
		_text.get_parent().modulate.a = 1.0 if text else 0.0 # and the bar stays where it is


## The part in hand, its size and what it takes.
func describe() -> String:
	var field := _flight.field
	if not field.placing():
		return ""
	var out: String = Parts.DEFS[field.in_hand].name
	if Parts.DEFS[field.in_hand].has("resize"):
		out += "  %.1f × %.1f × %.1f m" % [field.size.x, field.size.y, field.size.z]
	var game := _flight.survival
	if game and not game.creative:
		var mass := Part.create(field.in_hand, Transform3D(), field.size).mass()
		var bill := game.bill_for(field.in_hand, mass, _flight.astronaut.global_position)
		if bill.part:
			out += "      takes the one in your suit"
		elif bill.cash:
			out += "      " + Market.cash(bill.cash)
		else:
			for id: String in bill.ore:
				out += "      %d kg %s (you have %d)" % [bill.ore[id], Items.title(id).to_lower(), _flight.bag.count(id)]
			for id: String in bill.parts:
				out += "      %d %s" % [bill.parts[id], Items.title(id).to_lower()]
	return out + "      Click  place      Right click  remove, or put away"
