class_name SurvivalScreen
extends CanvasLayer
## What the screens at the station have in common: a dimmed view, a panel and the mouse.

const GOOD := Color(0.47, 0.90, 0.60)

var game: Survival
var _body := VBoxContainer.new()
var _panel := PanelContainer.new()


func _init(of_game: Survival) -> void:
	game = of_game
	layer = 8
	visible = false


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(0.01, 0.015, 0.025, 0.55)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_panel.theme = UiLook.theme()
	_panel.add_theme_stylebox_override("panel", UiLook.box(Color(UiLook.PANEL, 0.95), UiLook.LINE, 1, 24.0))
	add_child(_panel)
	_body.add_theme_constant_override("separation", 14)
	_panel.add_child(_body)
	_build()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


## Makes everything that stays.
func _build() -> void:
	pass


## Shows how things are now.
func refresh() -> void:
	pass


func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()
	fit()


func close() -> void:
	if not visible:
		return
	visible = false
	if game.flight.active:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func fit() -> void:
	_panel.reset_size.call_deferred() # boxes grow by themselves, but do not shrink


func click() -> void:
	game.flight.sound.play_close("tick", -8.0)


func button(text: String, action: Callable) -> Button:
	var b := UiLook.button(text, click)
	b.pressed.connect(action)
	return b


static func clear(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


## A label that takes the room it gets, for a column.
static func cell(text: String, width: float, color := UiLook.TEXT, right := true, size := 18) -> Label:
	var l := UiLook.label(text, size, color)
	l.custom_minimum_size.x = width
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return l


static func row(gap := 14) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", gap)
	return r


static func line() -> ColorRect:
	var l := ColorRect.new()
	l.color = UiLook.LINE
	l.custom_minimum_size.y = 1
	return l


static func space() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return s


static func picture(id: String, side := 44.0) -> TextureRect:
	var p := TextureRect.new()
	p.texture = Items.pictures.get(id)
	p.custom_minimum_size = Vector2(side * 1.5, side)
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return p
