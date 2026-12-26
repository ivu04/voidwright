class_name UiLook
extends RefCounted
## Colours, letters and boxes shared by every screen.

const TEXT := Color(0.90, 0.93, 0.96)
const DIM := Color(0.60, 0.68, 0.76)
const LINE := Color(0.58, 0.72, 0.85, 0.24)
const PANEL := Color(0.040, 0.055, 0.075, 0.80)
const SLOT := Color(0.13, 0.17, 0.215, 0.75)
const SLOT_HOVER := Color(0.20, 0.26, 0.32, 0.9)
const ACCENT := Color(1.0, 0.76, 0.22) # what is in hand or chosen
const WARN := Color(1.0, 0.52, 0.32)
const FONT := preload("res://fonts/BarlowSemiCondensed-Medium.ttf")
const BOLD := preload("res://fonts/BarlowSemiCondensed-SemiBold.ttf")

static var _theme: Theme


## A flat box with a thin line around it.
static func box(fill: Color, line := LINE, width := 1, margin := 0.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = line
	b.set_border_width_all(width)
	b.set_corner_radius_all(4)
	b.set_content_margin_all(margin)
	return b


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 17
	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("panel", "PanelContainer", box(PANEL, LINE, 1, 14.0))
	var plain := box(SLOT, LINE)
	var hover := box(SLOT_HOVER, Color(LINE, 0.5))
	var pressed := box(Color(ACCENT, 0.16), ACCENT, 2)
	var off := box(Color(SLOT, 0.35), Color(LINE, 0.1))
	for b: StyleBoxFlat in [plain, hover, pressed, off]:
		b.content_margin_left = 14
		b.content_margin_right = 14
		b.content_margin_top = 6
		b.content_margin_bottom = 6
	t.set_stylebox("normal", "Button", plain)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", off)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", ACCENT)
	t.set_color("font_hover_pressed_color", "Button", ACCENT)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.5))
	t.set_stylebox("normal", "LineEdit", box(Color(0, 0, 0, 0.45), LINE, 1, 9.0))
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, ACCENT, 1, 9.0))
	t.set_color("font_color", "LineEdit", Color.WHITE)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	_theme = t
	return t


static func label(text: String, size := 17, color := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", BOLD)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE # keys belong to the game
	b.pressed.connect(action)
	return b


## The one button on a screen you most likely want.
static func make_main(b: Button) -> void:
	for state: String in ["normal", "hover"]:
		var fill := box(ACCENT if state == "normal" else ACCENT.lightened(0.25), Color.TRANSPARENT, 0)
		fill.set_content_margin_all(8)
		fill.content_margin_left = 14 # as on every other button
		fill.content_margin_right = 14
		b.add_theme_stylebox_override(state, fill)
	b.add_theme_color_override("font_color", Color(0.09, 0.07, 0.02))
	b.add_theme_color_override("font_hover_color", Color(0.09, 0.07, 0.02))
	b.add_theme_font_override("font", BOLD)


static func panel(content: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(content)
	return p


## A row of tabs with one of them open. `action` gets the number of another one that is clicked.
## What is added to the row afterwards comes at its right end.
static func tabs(names: Array, current: int, action: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	for i in names.size():
		var b := button(names[i], func() -> void:
			row.get_child(i).set_pressed_no_signal(i == current)
			if i != current:
				action.call(i))
		b.toggle_mode = true
		b.set_pressed_no_signal(i == current)
		b.custom_minimum_size = Vector2(150, 36)
		b.add_theme_font_size_override("font_size", 19)
		row.add_child(b)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)
	return row


## Two columns: [[left, right], ...], with the second one bright.
static func table(rows: Array, size := 15, gap := 12) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	g.add_theme_constant_override("h_separation", gap)
	g.add_theme_constant_override("v_separation", 1)
	for row: Array in rows:
		g.add_child(label(row[0], size, DIM))
		g.add_child(label(row[1], size))
	return g
