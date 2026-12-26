class_name StartMenu
extends CanvasLayer
## The first screen: survival or creative.

signal chosen(creative: bool)
signal clicked
signal quit

const CARD := Vector2(430, 400)
const MODES := [
	[false, "Survival", "mole", "Start at the station on Ceres. Mine, trade and pay for your ships. Your game is saved."],
	[true, "Creative", "red-frigate", "The same Ceres, station and belt. Building is free, and F10 spawns any ship, enemy ships too. Starts fresh each time."]]

var buttons := {} # creative or not -> Button
var _wait := UiLook.label("", 20, UiLook.ACCENT)
var _going := false


func _init() -> void:
	layer = 9
	visible = false


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(0.01, 0.015, 0.025, 0.3)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var middle := CenterContainer.new()
	middle.theme = UiLook.theme()
	middle.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 26)
	middle.add_child(column)
	var title := UiLook.label("Voidwright", 64, Color.WHITE, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	column.add_child(row)
	for mode: Array in MODES:
		buttons[mode[0]] = _card(mode)
		row.add_child(buttons[mode[0]])
	_wait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wait.custom_minimum_size.y = 30
	column.add_child(_wait)
	var leave := UiLook.button("Quit", clicked.emit)
	leave.pressed.connect(quit.emit)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(leave)
	var version := UiLook.label("Version " + Options.version(), 16, UiLook.DIM)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(version)


func _card(mode: Array) -> Button:
	var card := UiLook.button("", clicked.emit)
	card.pressed.connect(_choose.bind(mode[0]))
	card.custom_minimum_size = CARD
	var inside := VBoxContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_theme_constant_override("separation", 10)
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 18)
	card.add_child(inside)
	var picture := TextureRect.new()
	ShipMenu._show_in(picture, Vector2(0, 230))
	picture.texture = load(SpawnScreen.PICTURES % mode[2])
	inside.add_child(picture)
	inside.add_child(UiLook.label(mode[1], 32, Color.WHITE, true))
	var about := UiLook.label(mode[3], 17, UiLook.DIM)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inside.add_child(about)
	return card


func open() -> void:
	_going = false
	_wait.text = ""
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false


## Making the world takes a moment, so it says so first.
func _choose(creative: bool) -> void:
	if _going:
		return
	_going = true
	_wait.text = "Loading..."
	for i in 2:
		await get_tree().process_frame
	chosen.emit(creative)
