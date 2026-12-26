class_name Hud
extends CanvasLayer
## What is on screen while you build and while you fly.

signal toggled_mode
signal clicked
signal opened_sound
signal opened_ships
signal saved_ship
signal chose_weld_all
signal chose_gun(index: int)
signal chose_slot(index: int)

const WELD_HELP := [
	["Hold left, move", "draw a weld"], ["Click two points", "weld a straight line"],
	["Right click", "cancel the point, remove a weld"], ["Ctrl + wheel", "weld thickness"],
	["Right drag, wheel", "look around, zoom"], ["WASD, Space, C", "move the view"],
	["X", "mirror"], ["Ctrl + Z", "undo"], ["E", "back to parts"],
	["Green, red ball", "on a beam, no beam here"], ["Yellow ball", "click the other end"],
	["Blue lines", "not welded to the beam yet"]]
const LINE_HELP := [
	["Click a port", "start there"], ["Click along the way", "make it go by there"], ["Click another port", "connect"], ["Click a cable or pipe", "branch off, or connect to it"],
	["Click twice", "leave a loose end there"], ["Orange, green, yellow", "not connected yet, free, loose end"],
	["Right click", "take back a corner, remove a section"], ["Cable", "seat, flight computer, reactors, hard points"],
	["Pipe", "fuel tanks, storage, seat, hard points"], ["Hard point", "passes on whatever comes in"], ["Small hard point", "from its button to a hinge"],
	["Right drag, wheel", "look around, zoom"], ["WASD, Space, C", "move the view"],
	["X", "mirror"], ["N", "snap"], ["Ctrl + Z", "undo"], ["-  =", "cable, pipe, or back to parts"]]
const BUILD_HELP := [
	["I", "all parts"], ["G", "the arm screen: the ship, or the hinge or button you point at"], ["1 to 0", "take from the bar"], ["Ctrl + 1 to 9", "another bar"],
	["Left, right click", "place, remove"], ["Right drag, wheel", "look around, zoom"],
	["WASD, Space, C", "move the view"], ["Ctrl + wheel", "length"], ["Shift + wheel", "width"],
	["on angled beams", "stretch one way or the other"],
	["Alt + wheel", "thickness of plates and triangles"], ["R  T  Y", "turn 90°, with Shift 15°"],
	["Backspace", "reset angle"], ["F", "copy part"], ["Q", "select, move, copy, mirror several parts"], ["X", "mirror"], ["N", "snap"],
	["Hold V, point, let go", "hold the part by a corner, edge or face"], ["Tap V", "hold it by the middle"],
	["Engines, guns, ports", "point at a hard point to lock on"], ["Control panels", "point at a seat, an edge of a panel, a beam or a plate"], ["Ctrl + Z", "undo"], ["B", "structure test"], ["M", "sound on, off"], ["Esc", "menu: options, quit"]]
const SELECT_HELP := [
	["Drag a box", "select what is inside"], ["Click a part", "select it"], ["Ctrl, or Shift", "add to it, or take one out"], ["Ctrl + A", "select everything"],
	["Drag what is selected", "move it"], ["Drag an arrow", "move it straight"], ["F", "hang it on the mouse"], ["R  T  Y", "turn 90°, with Shift 15°"],
	["X", "mirror it to the other side"], ["Ctrl + C, X, V", "copy, cut, paste"], ["Delete", "delete it"], ["Right click, Esc", "cancel, or select nothing"],
	["Right drag, wheel", "look around, zoom"], ["WASD, Space, C", "move the view"], ["N", "snap to every 10 cm"], ["Ctrl + Z", "undo"], ["Q", "back to parts"]]
const PAINT_HELP := [
	["Click, or hold and move", "paint plates and beams"], ["Right click, P", "colours and finishes"], ["Ctrl + click", "take a colour from the ship"],
	["Right drag, wheel", "look around, zoom"], ["WASD, Space, C", "move the view"],
	["X", "mirror"], ["Ctrl + Z", "undo"], ["1 to 0", "back to parts"]]
const TEST_HELP := [
	["Point at a beam", "its numbers"], ["Right drag, wheel", "look around, zoom"], ["WASD, Space, C", "move the view"], ["B, Esc", "back to building"]]
const FLY_HELP := [
	["Mouse", "point: the ship turns there"], ["Right click", "point along the nose again"], ["W  S", "forward, brake"], ["A  D", "sideways"],
	["Space  C", "up, down"], ["Q  E", "roll"], ["Wheel", "steady throttle, stays on"], ["Left click", "fire, drill or grind"], ["1 to 5", "choose the gun"],
	["F", "get up"], ["Z", "dampers"], ["Ctrl + Z", "match the speed of what you look at, Z ends it"], ["L", "magnetic landing feet"], ["Shift + L", "stress colours"], ["V", "camera, inside or outside"], ["Hold Alt", "look around freely, wheel zooms"], ["Alt + click", "press a button on the panel in front of you"], ["P", "connect to a ship, or let it go"], ["K", "launch drones, or call them back"], ["H", "call a hostile drone"], ["Shift + H", "bring other ships near"],
	["I", "what you and the ship carry"], ["G", "the arm screen: the ship, you, GPS markers"], ["J", "radio: talk to other ships"], ["F1, M", "sound menu, on or off"], ["Esc", "menu: options, quit"]]
const WALK_HELP := [
	["Mouse", "look"], ["G", "the arm screen: you, GPS markers, the component you look at"], ["J", "radio: talk to other ships"], ["Left click", "use tool"], ["Wheel, 1 to 8", "next item"], ["Ctrl + 1 to 9", "tools, or a bar of parts"],
	["0", "your hand: moves loose pieces"], ["Welder, hold left", "weld on a piece, build a hologram"], ["Welder, right click", "cut a piece free"], ["Grinder, hold left", "take a piece apart for its material"], ["Paint gun, right click", "colours and finishes"], ["Ctrl + wheel", "distance, length, weld thickness"], ["R  T  Y", "turn a piece, with Shift 15°"],
	["F", "sit down, open, pick up, press"], ["P at a connector", "connect, or let go"], ["I", "what you carry, and parts to build with"], ["U", "drop it"], ["X", "jetpack on, off"], ["WASD", "walk, or fly with the jetpack"], ["Shift", "run"], ["Space  C", "jump or jet up, down"], ["Q  E", "roll while floating"],
	["Z", "dampers of the suit"], ["Ctrl + Z", "match the speed of what you look at, Z ends it"], ["B", "magnetic boots"], ["K", "the lamp on your helmet"], ["Shift + L", "stress colours"], ["V", "camera, inside or outside"], ["Hold Alt", "look around freely, wheel zooms"], ["H", "call a hostile drone"], ["Shift + H", "bring other ships near"],
	["F1, M", "sound menu, on or off"], ["Esc", "menu: options, quit"]]
const ORE_IN_SLOT := 50 # kg
const FLY_STATS := ["Throttle", "Forward, braking", "Mass", "Power", "Load on structure", "G-force", "Gravity", "Dampers"]
const HAMMER_TILT := -0.9 # in its picture
const SHORT := {"beam": Vector3(0, 0, 1.2), "corner": Vector3(0, 0.8, 0.8)} # beams in their pictures, so that there is more to see than a thin line

var guide_open := false # the table of keys, see _show_guide()

var _guide := CanvasLayer.new() # above the inventory, so that it can be opened there too
var _keys: Button
var _build := Control.new()
var _fly := Control.new()
var _part_bar := PartBar.new()
var _parts_menu := PartsMenu.new(_part_bar)
var _builder: Builder
var _tool_bar := ItemBar.new() # what is on the number keys
var _gun_bar := ItemBar.new() # what a pilot has: the ship's guns
var _build_help := UiLook.panel(UiLook.table(BUILD_HELP))
var _weld_help := UiLook.panel(UiLook.table(WELD_HELP))
var _line_help := UiLook.panel(UiLook.table(LINE_HELP))
var _paint_help := UiLook.panel(UiLook.table(PAINT_HELP))
var _select_help := UiLook.panel(UiLook.table(SELECT_HELP))
var _actions := SelectBar.new() # what can be done with the selection
var _walk_help := UiLook.panel(UiLook.table(WALK_HELP))
var _fly_help := UiLook.panel(UiLook.table(FLY_HELP))
var _ship_name := UiLook.label("", 21, Color.WHITE, true)
var _panel: Control
var _stats := {} # name -> Label
var _loads := LoadPanel.new()
var _test_help := UiLook.panel(UiLook.table(TEST_HELP))
var _bottom := VBoxContainer.new()
var _launch: Button
var _test: Button
var _warn := UiLook.label("", 16, UiLook.WARN)
var _tool := UiLook.label("", 17)
var _speed := UiLook.label("", 34, Color.WHITE, true)
var _state := UiLook.label("", 17)
var _flying := VBoxContainer.new() # bottom left: speed, the ship's numbers and what is in it
var _fly_box := UiLook.panel(_flying)
var _fly_name := UiLook.label("", 17, UiLook.DIM)
var _fly_table: GridContainer
var _fly_stats := {} # name -> Label
var _propellant := Gauge.new("Propellant", Color("5bb8ff"))
var _cargo := Gauge.new("Cargo", UiLook.ACCENT)
var _prompt := UiLook.label("", 20)
var _note := UiLook.label("", 20)
var _note_box := UiLook.panel(_note)
var _stick := ColorRect.new()
var _seen := [] # what the box at the bottom left has in it
var _guns_shown := -1
var _gun_pictures := {}
var _gun_mark := GunMark.new() # where the swivel guns aim
var _vector := FlightVector.new()
var _aim := AimMarks.new()
var _against := UiLook.label("", 17, UiLook.DIM) # what the speed is measured against
var _cross: Array[ColorRect] = []
var _note_time := 0.0
var radio := RadioLines.new() # what others say
var _gain := UiLook.label("", 20, UiLook.ACCENT, true)
var _gains := {} # id -> collected just now
var _gain_time := 0.0


func _ready() -> void:
	for page: Control in [_build, _fly]:
		page.theme = UiLook.theme()
		page.set_anchors_preset(Control.PRESET_FULL_RECT)
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(page)
	_make_guide()
	_put(_build, _loads, Control.PRESET_TOP_LEFT)
	_loads.clicked.connect(clicked.emit)
	_put(_build, _test_help, Control.PRESET_CENTER_BOTTOM)
	_panel = _ship_panel()
	_warn.visible = false
	_put(_build, _panel, Control.PRESET_TOP_RIGHT)

	_fill_build_page()
	var bottom := _bottom
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", 6)
	var line := UiLook.panel(_tool)
	line.add_theme_stylebox_override("panel", UiLook.box(UiLook.PANEL, Color.TRANSPARENT, 0, 5.0))
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_tool.custom_minimum_size.x = 330
	_tool.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_actions.clicked.connect(clicked.emit)
	bottom.add_child(_actions)
	bottom.add_child(line)
	bottom.add_child(_part_bar)
	_put(_build, bottom, Control.PRESET_CENTER_BOTTOM)

	var tools := []
	for i in Inventory.QUICK:
		tools.append(["", str(i + 1)])
	tools.append(["Hand", "0"])
	_tool_bar.set_items(tools)
	_tool_bar.chosen.connect(chose_slot.emit)
	_fly.add_child(_gun_mark)
	_fly.add_child(_vector)
	_fly.add_child(_aim)
	_fly.add_child(radio)
	radio.position = Vector2(16, 64)
	_put(_fly, _tool_bar, Control.PRESET_CENTER_BOTTOM)
	_put(_fly, _gain, Control.PRESET_CENTER_BOTTOM, 130)
	_gain.add_theme_constant_override("outline_size", 5)
	_gain.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_gun_bar.set_items(Parts.GUNS.map(func(type: String) -> Array: return ["", str(Parts.GUNS.find(type) + 1)]))
	_gun_bar.chosen.connect(chose_gun.emit)
	_put(_fly, _gun_bar, Control.PRESET_CENTER_BOTTOM)

	_flying.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flying.custom_minimum_size.x = 270
	_fly_table = UiLook.table(FLY_STATS.map(func(name: String) -> Array: return [name, ""]), 16, 18)
	for i in FLY_STATS.size():
		_fly_stats[FLY_STATS[i]] = _fly_table.get_child(i * 2 + 1)
	for node: Control in [_speed, _against, _state, _fly_table, _fly_name, _propellant, _cargo]:
		_flying.add_child(node)
	_put(_fly, _fly_box, Control.PRESET_BOTTOM_LEFT)
	for s in [Vector2(18, 2), Vector2(2, 18)]:
		_cross.append(ColorRect.new())
		_dot(s, Color(1, 1, 1, 0.7), _cross[-1])
	_dot(Vector2(8, 8), Color(0.4, 0.9, 1.0), _stick)
	_put(_fly, _prompt, Control.PRESET_CENTER)
	_prompt.offset_top += 60
	_prompt.offset_bottom += 60
	_prompt.add_theme_constant_override("outline_size", 5)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))

	_note_box.theme = UiLook.theme()
	_note_box.add_theme_stylebox_override("panel", UiLook.box(UiLook.PANEL, UiLook.LINE, 1, 10.0))
	_put(self, _note_box, Control.PRESET_CENTER_TOP, 40)
	_draw_items()


## The keys are folded away behind a button. A click on it opens the table for what you are doing,
## and a click on the button or on the table closes it.
func _make_guide() -> void:
	_guide.layer = 9
	add_child(_guide)
	var page := Control.new()
	page.theme = UiLook.theme()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide.add_child(page)
	_keys = _button("Keys", toggle_guide)
	_keys.custom_minimum_size = Vector2(96, 34)
	_put(page, _keys, Control.PRESET_TOP_LEFT)
	for help: Control in _helps():
		_put(page, help, Control.PRESET_TOP_LEFT)
		help.position.y += 42
		help.visible = false
		help.mouse_filter = Control.MOUSE_FILTER_STOP
		help.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				clicked.emit()
				toggle_guide())


func _helps() -> Array[Control]:
	return [_build_help, _weld_help, _line_help, _paint_help, _select_help, _walk_help, _fly_help]


func toggle_guide() -> void:
	guide_open = not guide_open


## `free` if no other screen lies there.
func show_guide(free: bool) -> void:
	_guide.visible = visible and free


func _show_help(which: Control) -> void:
	for help in _helps():
		help.visible = guide_open and help == which
	# The mouse steers while you play, so say how to get it.
	var steering := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	_keys.text = "Hide keys in the Esc menu" if guide_open and steering else "Hide keys" if guide_open else "Keys"
	_keys.modulate.a = 0.6 if steering else 1.0


## The parts menu lies under the bars, so that parts can be dragged from one to the other.
func _fill_build_page() -> void:
	_build.add_child(_parts_menu)
	_parts_menu.clicked.connect(clicked.emit)
	_part_bar.clicked.connect(clicked.emit)
	for from: Signal in [_part_bar.chosen, _parts_menu.chosen]:
		from.connect(func(id: String) -> void: _builder.take(id))
	_part_bar.asked_menu.connect(func() -> void:
		if _parts_menu.visible:
			_parts_menu.close()
		else:
			_builder.pause(true)
			_parts_menu.open())
	_parts_menu.closed.connect(func() -> void: _builder.pause(false))


## The ship's name and numbers, and the shipyard's buttons.
func _ship_panel() -> Control:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.custom_minimum_size.x = 290
	column.add_theme_constant_override("separation", 5)
	_ship_name.clip_text = true
	_ship_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_ship_name)
	var rows := []
	for name: String in ["Highest load, full", "Mass", "Parts", "Welds", "Power", "Fuel, storage", "Forward, braking", "Sideways", "Up, down", "Pitch, yaw, roll"]:
		rows.append([name, ""])
	var table := UiLook.table(rows, 16, 18)
	for i in rows.size():
		_stats[rows[i][0]] = table.get_child(i * 2 + 1)
	column.add_child(table)
	_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_warn)
	_test = _button("Structure test  (B)", func() -> void: _builder.set_testing(not _builder.testing and not _builder.ship.parts.is_empty()))
	column.add_child(_test)
	var launch := _button("Launch  (Tab)", toggled_mode.emit)
	UiLook.make_main(launch)
	column.add_child(launch)
	_launch = launch
	column.add_child(_pair(_button("Save  (F5)", saved_ship.emit), _button("Ships  (F9)", opened_ships.emit)))
	column.add_child(_pair(_button("Select  (Q)", func() -> void: _builder.set_selecting(not _builder.selecting)), _button("Weld all", chose_weld_all.emit)))
	column.add_child(_button("Sound volumes  (F1)", opened_sound.emit))
	return UiLook.panel(column)


static func _pair(a: Button, b: Button) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	for button: Button in [a, b]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	return row


func _button(text: String, action: Callable) -> Button:
	var b := UiLook.button(text, clicked.emit)
	b.pressed.connect(action)
	return b


func _dot(size: Vector2, color: Color, dot: ColorRect) -> void:
	dot.color = color
	dot.custom_minimum_size = size
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_put(_fly, dot, Control.PRESET_CENTER)


## Puts something at an edge of the screen, from where it grows inwards.
static func _put(page: Node, node: Control, preset: Control.LayoutPreset, margin := 16) -> void:
	page.add_child(node)
	node.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	node.grow_horizontal = Control.GROW_DIRECTION_END if node.anchor_left == 0.0 else Control.GROW_DIRECTION_BEGIN if node.anchor_left == 1.0 else Control.GROW_DIRECTION_BOTH
	node.grow_vertical = Control.GROW_DIRECTION_END if node.anchor_top == 0.0 else Control.GROW_DIRECTION_BEGIN if node.anchor_top == 1.0 else Control.GROW_DIRECTION_BOTH


## The pictures in the slots are the real models.
func _draw_items() -> void:
	var items: Array[Array] = []
	var turns: Array[Basis] = []
	for type: String in Parts.PALETTE:
		items.append([Part.create(type, Transform3D(), SHORT.get(type, Vector3.ZERO)).mesh() if Parts.is_structure(type) else LightModels.body(type, Vector3(0.2, 0.2, 1.1)) if type == "antenna" else Parts.model(type)])
		turns.append(Basis(Vector3.UP, PI) if type in ["access", "point", "nozzle_point", "dock", "button", "panel", "panel_bend", "screen", "light_bar", "light_round", "light_square", "beacon"] else Basis(Vector3.RIGHT, -PI / 2.0) if type == "antenna" else Basis())
	var facing := Basis.from_euler(Pictures.ICON_LOOK).z
	for id: String in Items.DEFS:
		items.append(Items.meshes(id))
		turns.append(Basis(facing, HAMMER_TILT if id == "hammer" else 0.1) * Basis(Vector3.UP, -0.75)) # seen from the side, pointing right
	items.append([Looks.mesh("astronaut", "hand_r")])
	turns.append(Basis(facing, 2.6))
	for kind: String in ["cable", "pipe"]:
		items.append([_sample(kind)])
		turns.append(Basis())
	var icons := await Pictures.icons(self, items, turns)
	var count := Parts.PALETTE.size()
	for i in Items.DEFS.size():
		Items.pictures[Items.DEFS.keys()[i]] = icons[count + i]
	for i in count:
		_part_bar.pictures[Parts.PALETTE[i]] = icons[i]
	_part_bar.pictures.merge({"welder": Items.pictures.welder, "paint": Items.pictures.paintgun, "cable": icons[-2], "pipe": icons[-1], "select": preload("res://textures/select.svg")})
	_part_bar.refresh()
	_part_bar.pictures["hand"] = icons[-3]
	for type: String in Parts.GUNS:
		_gun_pictures[type] = icons[Parts.PALETTE.find(type)]


## A bent piece of cable or pipe, for its picture.
static func _sample(kind: String) -> Mesh:
	var a := Part.create("hardpoint", Transform3D(Basis(), Vector3(0, 0, -0.55)))
	return Lines.mesh([{"kind": kind, "a": a, "i": 0, "path": [Vector3(-0.135, 0.135, -0.366), Vector3(-0.135, 0.135, 0), Vector3(0.25, 0.135, 0.05), Vector3(0.25, -0.2, 0.3)]}] as Array[Dictionary], 2.0 if kind == "cable" else 1.6)


## Adds to the line that says what was just collected.
func gain(id: String, count: int) -> void:
	if _gain_time <= 0.0:
		_gains.clear()
	_gains[id] = _gains.get(id, 0) + count
	_gain_time = 2.5
	_gain.text = "      ".join(_gains.keys().map(func(k: String) -> String: return ("+ %s  %s" % [Items.amount(k, _gains[k]), Items.title(k)]).replace("+   ", "+ ")))


func note(text: String) -> void:
	_note.text = text
	_note_box.reset_size()
	_note_time = 3.5


## In survival mode some keys do something else, and the shipyard is only for a design.
func show_survival(on: bool, creative := false) -> void:
	if not on:
		name_launch("Launch  (Tab)")
	for pair: Array in [[_walk_help, WALK_HELP], [_fly_help, FLY_HELP]]:
		var rows: Array = pair[1].filter(func(r: Array) -> bool: return not on or not r[0] in (["Tab"] if creative else ["H", "Shift + H", "Tab"]))
		if on and pair[0] == _walk_help:
			rows.append(["R", "unplug the station's tether, or let it go"])
		if on:
			if creative:
				rows.append(["F10", "spawn a ship"])
				rows.append(["Ctrl + C, X, V", "copy, cut, paste the ship you look at"])
		var table := UiLook.table(rows)
		var old: Node = pair[0].get_child(0)
		pair[0].remove_child(old)
		old.queue_free()
		pair[0].add_child(table)
		pair[0].reset_size.call_deferred()


## What the button that leaves the shipyard says.
func name_launch(text: String) -> void:
	_launch.text = text


func show_mode(building: bool) -> void:
	_parts_menu.close()
	_build.visible = building
	_fly.visible = not building


func update_build(b: Builder, ship_name: String) -> void:
	var s := b.ship
	var listing := _parts_menu.visible # it lies over the other panels
	_panel.visible = not listing
	_loads.visible = b.testing and not listing
	_test_help.visible = _loads.visible
	_bottom.visible = not b.testing or listing
	_test.text = "Back to building  (B)" if b.testing else "Structure test  (B)"
	if b.testing:
		_loads.update(b)
	_keys.visible = not b.testing # the loads are there then
	_show_help(null if b.testing else _select_help if b.selecting else _paint_help if b.painting else _line_help if b.laying else _weld_help if b.welding else _build_help)
	_ship_name.text = ship_name
	var empty := s.parts.is_empty()
	var load: float = b.strength.get("load", 0.0)
	var show := {
		"Highest load, full": "not all welded" if s.groups().size() > 1 else "testing" if b.strength.is_empty() else "%d%%  %s" % [int(load * 100.0), b.strength.case],
		"Mass": "%.0f" % s.mass,
		"Parts": str(s.parts.size()),
		"Welds": "%.0f m" % s.weld_length(),
		"Power": "%d%%" % int(s.power_ratio * 100.0),
		"Fuel, storage": ("%d L" % int(_count(s, "tank") * Parts.stat("tank", "fuel")) if s.wired else "not needed") + ", %d crates" % _count(s, "crate"),
		"Forward, braking": "%.1f, %.1f m/s²" % [s.thrust_along(Vector3.FORWARD) / s.mass, s.thrust_along(Vector3.BACK) / s.mass],
		"Sideways": "%.1f m/s²" % (minf(s.thrust_along(Vector3.LEFT), s.thrust_along(Vector3.RIGHT)) / s.mass),
		"Up, down": "%.1f, %.1f m/s²" % [s.thrust_along(Vector3.UP) / s.mass, s.thrust_along(Vector3.DOWN) / s.mass],
		"Pitch, yaw, roll": "%.1f, %.1f, %.1f" % [s.turn_along(Vector3.RIGHT), s.turn_along(Vector3.UP), s.turn_along(Vector3.BACK)],
	}
	for name: String in show:
		_stats[name].text = "" if empty else show[name]
	var warning := "Place a part to begin" if empty else "\n".join(b.warnings())
	if warning != _warn.text:
		_warn.text = warning
		_warn.visible = not warning.is_empty()
		_panel.reset_size.call_deferred() # boxes grow by themselves, but do not shrink
	elif _panel.size.y > _panel.get_combined_minimum_size().y + 1.0:
		_panel.reset_size() # the warning was measured before it was wrapped
	_builder = b
	if _parts_menu.visible and b.is_processing():
		_parts_menu.close() # another menu took over
	_part_bar.keys_on = _parts_menu.visible or (b.is_processing_unhandled_input() and not b.testing)
	_part_bar.hold(b.in_hand())
	_actions.update(b, listing)
	if _bottom.size.y > _bottom.get_combined_minimum_size().y + 1.0:
		_bottom.offset_top = _bottom.offset_bottom # and it goes down again when the buttons are gone
	if b.selecting:
		_tool.text = b.selector.status()
		return
	if b.laying:
		_tool.text = "%s      %s      Mirror %s      Snap %s" % ["Cable" if b.plumber.kind == "cable" else "Pipe", "click a port to begin" if b.plumber.start.is_empty() else ("click the next port, or a spot to go by" if b.snap else "click corners, then a port"), "on" if b.mirror else "off", "on" if b.snap else "off"]
		return
	if b.painting:
		_tool.text = "%s  %s      %s      Mirror %s" % ["Paint" if Coat.material < 0 else "Material", Coat.title(), "the whole ship at once" if Coat.whole_ship else "one side of a piece" if Coat.material < 0 else "one piece", "on" if b.mirror else "off"]
		return
	_tool.text = "Weld  %d mm thick      Mirror %s" % [roundi(b.welder.radius * 2000.0), "on" if b.mirror else "off"] if b.welding else "%s   %.1f × %.1f × %.1f m      Held by %s      Mirror %s      Snap %s" % [
		Parts.DEFS[b.type].name, b.size.x, b.size.y, b.size.z, b.grip_name(), "on" if b.mirror else "off", "on" if b.snap else "off"]


static func _count(s: Ship, type: String) -> int:
	return s.of_type(type).size()


func update_fly(f: Flight) -> void:
	var a := f.astronaut
	var ship := f.flown()
	_keys.visible = true
	_show_help(_fly_help if a.seated() else _walk_help)
	_stick.visible = ship != null and not a.roaming and not f.aiming()
	for line in _cross:
		line.visible = not f.aiming() or a.roaming
	_fly_box.visible = not (a.seated() and a.roaming and not a.third_person and a.seat_ship.has_type("panel")) # it would lie over the buttons
	_stick.position = _fly.size / 2.0 + f.stick * 120.0 - Vector2(4, 4)
	_prompt.text = "" if f.busy else f.survival.clip.status() if f.survival and f.survival.clip.ship else _on_panel(f, ship) if a.seated() else _under_crosshair(f)
	_tool_bar.visible = not a.seated() and not f.field.on and not f.listing
	for i in Inventory.QUICK:
		var id: String = f.bag.slots[i].get("id", "")
		var text := "" if id.is_empty() else Items.title(id) if not Items.is_ore(id) else "%s  %d" % [Items.title(id).trim_suffix(" ore"), f.bag.slots[i].count]
		_tool_bar.set_item(i, text, Items.pictures.get(id))
	_tool_bar.set_item(Inventory.QUICK, "Hand", _part_bar.pictures.get("hand"))
	_tool_bar.select(f.slot)
	var guns := Flight.guns_of(ship) if ship else []
	_gun_bar.visible = not guns.is_empty()
	for i in Parts.GUNS.size():
		_gun_bar.show_slot(i, i < guns.size())
		if i < guns.size():
			var many := _count(ship, guns[i])
			_gun_bar.set_item(i, Parts.DEFS[guns[i]].name.replace("Mining d", "D").replace("Swivel autoc", "Swivel c") + ("" if many == 1 else "  x%d" % many), _gun_pictures.get(guns[i]))
	if guns.size() != _guns_shown:
		_guns_shown = guns.size()
		_gun_bar.set_anchors_and_offsets_preset.call_deferred(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16) # it does not shrink by itself
	_gun_bar.select(guns.find(ship.weapon) if ship else -1)
	_vector.update(f)
	_aim.update(f)
	_show_against(f, ship)
	_gun_mark.update(f)
	var g := a.weight.length() / 9.81
	var pull := gravity_text((ship.gravity if ship else Gravity.at(a.global_position)).length())
	if ship:
		_speed.text = "%.0f m/s" % (ship.linear_velocity - ship.still()).length()
		_state.text = ""
		var ahead := -a.seat.xform.basis.z
		var show := {
			"Throttle": "%d%%" % roundi(ship.cruise * 100.0),
			"Forward, braking": "%.1f, %.1f m/s²" % [ship.thrust_along(ahead) / ship.moved_mass(), ship.thrust_along(-ahead) / ship.moved_mass()],
			"Mass": "%.0f" % ship.moved_mass(),
			"Power": "%d%%" % int(ship.power_ratio * 100.0),
			"Load on structure": "%d%%" % int(ship.stress * 100.0),
			"G-force": "%.1f g" % g,
			"Gravity": pull,
			"Dampers": "on" if ship.dampers else "off",
		}
		for name: String in show:
			_fly_stats[name].text = show[name]
		_fly_stats["Load on structure"].add_theme_color_override("font_color", UiLook.WARN if ship.stress > 0.8 else UiLook.TEXT)
	elif a.seated():
		_speed.text = "No control"
		_state.text = "No cable from this seat to a flight computer" if is_instance_valid(a.seat_ship) and a.seat_ship.has_type("core") else "No core connected to this seat"
	else:
		_speed.text = "%.1f m/s" % (a.relative_speed if a.grounded else (a.velocity - a.still()).length())
		_state.text = "%s   Gravity %s\nJetpack %s   Boots %s   Dampers %s" % ["Standing" if a.grounded else "Floating", pull, "on" if a.jetpack else "off", "on" if a.boots else "off", "on" if a.dampers else "off"]
	_state.visible = ship == null
	_fly_table.visible = ship != null
	_show_holds(_ship_in_use(f))


## Says what the speed above it is compared with.
func _show_against(f: Flight, ship: Ship) -> void:
	var a := f.astronaut
	var to := f.matched()
	_against.visible = ship != null or not a.seated()
	if a.grounded and not a.seated():
		to = null
	if to:
		_against.text = "matched to  %s" % to.title
	elif ship == null and is_instance_valid(a.ship):
		_against.text = "relative to  %s" % SpeedMatch.name_of(f, a.ship)
	else:
		_against.text = "relative to  %s" % SpeedMatch.usual(ship.world_center() if ship else a.global_position)
	_against.add_theme_color_override("font_color", AimMarks.MATCH if to else UiLook.DIM)


static func gravity_text(pull: float) -> String:
	return "%.2f m/s² (%.2f g)" % [pull, pull / 9.81] if pull > 0.005 else "none"


## The ship whose propellant and cargo are shown: the one you sit in, or your own when you
## stand or float at it. Null if there is none.
static func _ship_in_use(f: Flight) -> Ship:
	var a := f.astronaut
	if a.seated():
		return a.seat_ship if is_instance_valid(a.seat_ship) else null
	if not is_instance_valid(a.ship):
		return null
	return a.ship if a.ship == f.player or (f.survival and a.ship in f.survival.my_ships()) else null


func _show_holds(ship: Ship) -> void:
	var seen := [ship != null, _state.visible]
	for node: Control in [_fly_name, _propellant, _cargo]:
		node.visible = ship != null
	if ship:
		_fly_name.text = ship.get_meta("name", "Your ship")
		_fly_name.visible = _state.visible or ship.has_meta("name")
		var fuel := ship.propellant()
		var part := fuel[0] / fuel[1] if fuel[1] > 0.0 else 0.0
		if not ship.wired:
			_propellant.show_value(0.0, "not needed")
		elif fuel[1] <= 0.0:
			_propellant.show_value(0.0, "no tank", true)
		else:
			_propellant.show_value(part, "%s / %s L" % [Market.number(ceili(fuel[0])), Market.number(roundi(fuel[1]))], part < 0.1)
		var load := ship.cargo()
		if load[1] == 0:
			_cargo.show_value(0.0, "no storage")
		else:
			var full: float = load[0] / load[1]
			_cargo.show_value(full, "%s / %s kg" % [Market.number(load[2]), Market.number(load[1] * ORE_IN_SLOT)] if load[3] else "%d%% full" % roundi(full * 100.0), full > 0.99)
	if seen != _seen:
		_seen = seen
		_fly_box.reset_size.call_deferred() # boxes grow by themselves, but do not shrink


## What the F key would do, or what you are looking at.
func _under_crosshair(f: Flight) -> String:
	var a := f.astronaut
	var near := f.loot.aimed(a.eye(), -a.head_basis().z)
	if not near.is_empty():
		return "F  pick up %s %s" % [Items.title(near.id).to_lower(), Items.amount(near.id, near.count)]
	if f.survival and f.survival.prompt():
		return f.survival.prompt()
	if f.hint():
		var also := _f_key(f)
		return also + "      " + f.hint() if also else f.hint()
	if a.tools.current in [Tools.WIRE, Tools.PIPE]:
		var hint := a.tools.lines.hint()
		if not hint.is_empty():
			return hint
	var full := "The suit is full" if f.loot.suit_full else ""
	if full.is_empty() and a.tools.current in [Tools.WIRE, Tools.PIPE]:
		full = a.tools.lines.marks.legend()
	if a.target.is_empty() or not is_instance_valid(a.ship):
		return full
	var part: Part = a.target.part
	match part.type:
		"seat": return "%s      G  look into the ship" % _seat_key(part)
		"button": return button_line(part)
		"screen": return "F  %s      G  set up" % PanelScreen.use(part)
		"light_bar", "light_round", "light_square", "beacon":
			if not a.ship.hinges.source:
				return "G  set up light      No power: the ship has no core and no reactor"
			return "F  switch %s      G  set up light" % ("off" if a.ship.lights.wanted(part) else "on")
		"barrel", "barrel_b", "ram", "ram_b":
			var hinge := a.ship.hinges.of(part)
			if hinge:
				var trouble := a.ship.hinges.trouble(hinge)
				return "G  set up hinge" + ("      " + trouble if trouble else "")
		"chest" when part.has_meta("title"):
			return "F  open      %s%s" % [part.get_meta("title"), ", empty" if part.store.empty() else ""]
		"chest": return "F  open storage      G  look into the ship"
		"crate": return "F  open storage%s      G  look into the ship" % (", empty" if part.store.empty() else "")
		"dock": return f.docks.prompt_at(a.ship, part) + "      G  set up"
		"access": return "F  open the ship's storage      G  look into the ship"
		"rock":
			var kind := part.ore.at(part.xform.affine_inverse() * a.target.point) if part.ore else -1
			return full if full else Items.title(Ore.KINDS[kind]) if kind >= 0 else ""
	return full if full else "G  %s" % Parts.DEFS[part.type].name.to_lower() if Parts.is_component(part.type) else ""


## The line while seated: about the button you look at with Alt, or a ship to connect to.
func _on_panel(f: Flight, ship: Ship) -> String:
	if not f.at_hand:
		var held := f.feet.prompt(ship)
		return held if held else f.docks.prompt(ship)
	if f.at_hand.type == "screen":
		return "Click  %s      G  set up" % PanelScreen.use(f.at_hand)
	return "Click  %s      G  set up" % Commands.title(f.at_hand.setup) if f.at_hand.setup.does else button_line(f.at_hand).replace("F  press", "Click  press")


static func button_line(part: Part) -> String:
	return ("F  press %s      G  set up" % part.setup.text).replace("press       ", "press the button      ")


static func _seat_key(seat: Part) -> String:
	return "F  pull the pilot out" if seat.slain else "F  sit down"


## What F does with the part under the crosshair, for beside what the tool in hand would do.
static func _f_key(f: Flight) -> String:
	if f.astronaut.target.is_empty() or not is_instance_valid(f.astronaut.ship):
		return ""
	match f.astronaut.target.part.type:
		"seat": return _seat_key(f.astronaut.target.part)
		"button": return "F  press"
		"screen": return "F  %s" % PanelScreen.use(f.astronaut.target.part)
		"access", "crate", "chest": return "F  open"
	return ""


func _process(delta: float) -> void:
	_gain_time -= delta
	_gain.modulate.a = clampf(_gain_time, 0.0, 1.0)
	_note_time -= delta
	_note_box.modulate.a = clampf(_note_time, 0.0, 1.0)
