class_name SurvivalPanel
extends CanvasLayer
## What survival mode adds to the screen: your money, what the robots are doing,
## and what to do next for someone who is new here. The way back to the station is in Markers.

var game: Survival
var _money := UiLook.label("", 26, Color.WHITE, true)
var _work := UiLook.label("", 17, UiLook.ACCENT)
var _hint := UiLook.label("", 17, UiLook.TEXT)
var _box: PanelContainer
var _root := Control.new()


func _init(of_game: Survival) -> void:
	game = of_game
	layer = 2
	visible = false


func _ready() -> void:
	_root.theme = UiLook.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 300
	for l: Label in [_money, _work, _hint]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(l)
	_box = UiLook.panel(column)
	_root.add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN


func _next_step() -> String:
	if game.creative:
		return "F10  spawn a ship"
	if game.worksite():
		return ""
	if game.my_ships().is_empty():
		return "Have a ship built: walk to the hangar and press F at the desk by its small door. You can also mine by hand: there is ore on the ground below the ramps."
	if not game.steps.has("mined"):
		return "Sit in your ship (F) and fly out through the launch gate. The ore of Ceres is in its caves: Cave 1 begins right behind the station, and it is marked on your screen. Hold the left button to drill what grows on the walls. All that a ship needs is down there. The belt begins 6 km out and holds iron, copper and nickel close by, and titanium from %s on. Gold, uranium and platinum are rare even at its far end, 100 km out. The best place for them is %s, but you will not be alone there." % [Belt.REGIONS[1].name, Belt.HIVE_NAME]
	if not game.steps.has("sold"):
		if game.tethered():
			return "Your ship is on the tether. Sell the ore at a terminal in the shop, or turn it into components at the refinery, in a back corner of the hangar."
		return "Bring the ore back and stop over the landing pad. Take the yellow tether from its post, plug it into the access port of your ship, and sell the ore at a terminal in the shop."
	if not game.steps.has("refined") and game.works():
		return "Make things yourself: in a back corner of the hangar a refinery turns ore into components, and the crafting table turns those into ship pieces and tools."
	if not game.steps.has("crafted") and game.works() and game.works().tray.slots.any(func(s: Dictionary) -> bool: return s.get("id", "").begins_with("comp_")):
		return "There are components in the tray of the refinery. The crafting table beside it can use them from there."
	return ""


func _process(_delta: float) -> void:
	if not visible or not is_instance_valid(game.rock):
		return
	_root.visible = game.flight.active and not game.screen_open() and not game.flight.listing
	if not _root.visible:
		return
	_money.text = "Creative" if game.creative else Market.cash(game.money)
	var yard := game.worksite()
	var work := ""
	if yard:
		var printer := yard.printer
		var name: String = printer.ship.get_meta("name", "Ship")
		work = "%s: hologram" % name if printer.stage == "show" and not printer.mending else "%s: %s  %d%%" % [name, "repairing" if printer.mending else "printing", int(printer.progress() * 100.0)]
	var hint := _next_step()
	if work != _work.text or hint != _hint.text:
		_work.text = work
		_work.visible = work != ""
		_hint.text = hint
		_hint.visible = hint != ""
		_box.reset_size.call_deferred()
	game.flight.markers.keep_clear = _box.get_rect()
