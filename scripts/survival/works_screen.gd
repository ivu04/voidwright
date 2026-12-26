class_name WorksScreen
extends SurvivalScreen
## The screen of the refinery and of the crafting table: what to make, what is being made, and the
## tray where it comes out. The two are joined, so either screen shows both.

const TITLES := {"refinery": "Refinery", "crafter": "Crafting"}
const WIDTHS := {"name": 150.0, "have": 70.0, "takes": 330.0, "time": 60.0, "slider": 150.0, "many": 50.0}
const MOST := {"refinery": 200, "crafter": 20} # of one thing at once
const SIDE := 330.0

var kind := "refinery"
var amounts := {} # id -> how many are chosen
var _tabs := {}
var _where := UiLook.label("", 17, UiLook.DIM)
var _rows := VBoxContainer.new()
var _uses := UiLook.label("", 17)
var _go: Button
var _refine: Button
var _lines := {} # id -> its label with how many
var _orders := VBoxContainer.new()
var _tray := VBoxContainer.new()
var _bar := ProgressBar.new()
var _now := UiLook.label("", 17)
var _all: Button
var _seen := "" # what the right side shows now
var _stock := "" # and what there was when the left side was drawn


func _build() -> void:
	var top := row(8)
	for k: String in TITLES:
		var tab := button(TITLES[k], show_kind.bind(k))
		tab.toggle_mode = true
		tab.custom_minimum_size = Vector2(130, 42)
		_tabs[k] = tab
		top.add_child(tab)
	top.add_child(space())
	top.add_child(button("Close  (F)", close))
	_body.add_child(top)
	_body.add_child(_where)
	var both := row(26)
	_body.add_child(both)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	both.add_child(left)
	var heads := row()
	var gap := Control.new()
	gap.custom_minimum_size.x = 60
	heads.add_child(gap)
	for h: Array in [["Item", "name"], ["You have", "have"], ["Takes, for one", "takes"], ["Time", "time"], ["", "slider"], ["Make", "many"]]:
		heads.add_child(cell(h[0], WIDTHS[h[1]], UiLook.DIM, not h[1] in ["name", "takes"], 16))
	left.add_child(heads)
	left.add_child(line())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(976, 440)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	scroll.add_child(_rows)
	left.add_child(scroll)
	left.add_child(line())
	var foot := row()
	_uses.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_uses.custom_minimum_size = Vector2(480, 48)
	_uses.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_uses.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_uses)
	_refine = button("Refine what is missing", _refine_missing)
	_refine.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_refine)
	_go = button("", _make)
	UiLook.make_main(_go)
	_go.custom_minimum_size = Vector2(220, 46)
	_go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(_go)
	left.add_child(foot)

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = SIDE
	right.add_theme_constant_override("separation", 8)
	both.add_child(right)
	right.add_child(UiLook.label("At work", 19, UiLook.ACCENT, true))
	right.add_child(_now)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size.y = 8
	_bar.add_theme_stylebox_override("background", UiLook.box(UiLook.SLOT, UiLook.LINE, 1))
	_bar.add_theme_stylebox_override("fill", UiLook.box(UiLook.ACCENT, Color.TRANSPARENT, 0))
	right.add_child(_bar)
	right.add_child(_list(_orders, 150))
	right.add_child(line())
	right.add_child(UiLook.label("Ready, in the tray", 19, UiLook.ACCENT, true))
	right.add_child(_list(_tray, 220))
	_all = button("Take everything", func() -> void: _collect(""))
	right.add_child(_all)


static func _list(box: VBoxContainer, height: float) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(SIDE, height)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 3)
	scroll.add_child(box)
	return scroll


func show_kind(what: String) -> void:
	kind = what
	amounts.clear()
	if visible:
		refresh()
	else:
		open()


func refresh() -> void:
	var works := game.works()
	if works == null:
		return
	for k: String in _tabs:
		_tabs[k].set_pressed_no_signal(k == kind)
	_where.text = "%s Takes from your suit%s and the tray." % [
		"Turns raw ore into components." if kind == "refinery" else "Turns components into ship pieces and tools.",
		", the ship on the tether" if game.stores().size() > 1 else ""]
	clear(_rows)
	_lines.clear()
	for id: String in Works.makes(kind):
		_rows.add_child(_row(id))
	_stock = _stock_now()
	_seen = ""
	_count()
	_show_side()


func _row(id: String) -> Control:
	var r := row()
	var needs := Market.needs(id)
	var most: int = MOST[kind]
	for k: String in needs:
		most = mini(most, game.have(k) / needs[k])
	r.add_child(picture(id, 40.0))
	r.add_child(cell(Items.title(id), WIDTHS.name, UiLook.TEXT, false))
	r.add_child(cell(str(game.have(id)), WIDTHS.have))
	var takes := HFlowContainer.new()
	takes.custom_minimum_size.x = WIDTHS.takes
	takes.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	takes.add_theme_constant_override("h_separation", 10)
	takes.add_theme_constant_override("v_separation", 0)
	for k: String in needs:
		takes.add_child(UiLook.label(_some(k, needs[k]), 15, UiLook.TEXT if game.have(k) >= needs[k] else UiLook.WARN))
	r.add_child(takes)
	r.add_child(cell(clock(Market.seconds(id) / _speed()), WIDTHS.time, UiLook.DIM))
	# The crafting table also lets you choose what you can't make yet, to refine what is missing.
	var reach := most if kind == "refinery" else MOST[kind] as int
	amounts[id] = mini(amounts.get(id, 0), reach)
	var many := cell(str(amounts[id]), WIDTHS.many)
	var slider := HSlider.new()
	slider.custom_minimum_size = Vector2(WIDTHS.slider, 30)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.max_value = maxi(reach, 1)
	slider.step = 1
	slider.editable = reach > 0
	slider.value = amounts[id]
	slider.value_changed.connect(func(v: float) -> void:
		amounts[id] = int(v)
		_count())
	r.add_child(slider)
	r.add_child(many)
	_lines[id] = many
	if most == 0:
		r.get_child(0).modulate.a = 0.45
	return r


static func _some(id: String, count: int) -> String:
	return "%s%s %s" % [Market.number(count), " kg" if Items.is_ore(id) else "×", Items.title(id).to_lower().trim_suffix(" ore")]


## Seconds as "0.5 s", "45 s" or "2:05".
static func clock(seconds: float) -> String:
	if seconds < 5.0 and seconds > 0.0 and absf(seconds - roundf(seconds)) > 0.05:
		return "%.1f s" % seconds
	var s := ceili(seconds)
	return "%d s" % s if s < 60 else "%d:%02d" % [s / 60, s % 60]


func _speed() -> int:
	return maxi(game.works().speed(kind), 1)


func _chosen() -> Dictionary:
	var list := {}
	for id: String in _lines:
		if amounts.get(id, 0) > 0:
			list[id] = amounts[id]
	return list


func _count() -> void:
	for id: String in _lines:
		_lines[id].text = str(amounts[id]) if amounts.get(id, 0) > 0 else "–"
	var list := _chosen()
	var needs := Works.needs(list)
	var short := game.lacking(list)
	if list.is_empty():
		_uses.text = "Choose how many to make"
	elif short.is_empty():
		_uses.text = "Takes " + ", ".join(needs.keys().map(func(k: String) -> String: return _some(k, needs[k])))
	else:
		_uses.text = "Missing " + ", ".join(short.keys().map(func(k: String) -> String: return _some(k, short[k])))
	_uses.add_theme_color_override("font_color", UiLook.DIM if list.is_empty() else UiLook.TEXT if short.is_empty() else UiLook.WARN)
	var time := 0.0
	for id: String in list:
		time += Market.seconds(id) * list[id]
	var word := "Refine" if kind == "refinery" else "Craft"
	_go.text = word if list.is_empty() else "%s, %s" % [word, clock(time / _speed())]
	_go.disabled = list.is_empty() or not short.is_empty()
	_refine.visible = kind == "crafter" and not short.is_empty()
	_refine.disabled = not game.lacking(short).is_empty()
	_refine.tooltip_text = "There is not enough ore for it" if _refine.disabled else ""


func _make() -> void:
	if game.make(_chosen()):
		amounts.clear()
	refresh()


## Orders the components that the chosen things still lack. The choice stays, for when they are ready.
func _refine_missing() -> void:
	game.make(game.lacking(_chosen()))
	refresh()


func _collect(id: String) -> void:
	game.collect(id)
	refresh()


func _stock_now() -> String:
	return str(game.works().tray.slots) + str(game.stores().map(func(s: Inventory) -> Array: return s.slots))


func _process(_delta: float) -> void:
	if not visible or game.works() == null:
		return
	# Not while a slider is being dragged: that would take it out of your hand.
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _stock != _stock_now():
		refresh()
	_show_side()


## What is at work and what is ready. The two kinds of module share this side.
func _show_side() -> void:
	var works := game.works()
	var first := {}
	var others := 0
	for m in works.modules:
		if m.kind == kind and m.id:
			if first.is_empty():
				first = m
			else:
				others += 1
	if works.full(kind):
		_now.text = "The tray is full"
	elif first.is_empty():
		_now.text = "Waiting for components" if works.short(kind) else "Nothing"
	else:
		_now.text = "%s%s      all done in %s" % [Items.title(first.id), " and %d more" % others if others else "", clock(ceilf(works.waiting(kind)))]
	_now.add_theme_color_override("font_color", UiLook.WARN if works.full(kind) else UiLook.DIM if first.is_empty() else UiLook.TEXT)
	_bar.value = 0.0 if first.is_empty() else 1.0 - first.left / Market.seconds(first.id)
	_bar.modulate.a = 0.0 if first.is_empty() else 1.0
	var now := kind + str(works.orders[kind]) + str(works.tray.slots)
	if now == _seen or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _seen != "":
		return
	_seen = now
	clear(_orders)
	for i in works.orders[kind].size():
		var o: Dictionary = works.orders[kind][i]
		var r := row(8)
		r.add_child(picture(o.id, 28.0))
		var name := cell("%d  %s" % [o.count, Items.title(o.id)], 0, UiLook.TEXT, false, 17)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(name)
		r.add_child(button("Cancel", func() -> void:
			game.unmake(kind, i)
			refresh()))
		_orders.add_child(r)
	clear(_tray)
	var ready := {}
	for s in works.tray.slots:
		if not s.is_empty():
			ready[s.id] = ready.get(s.id, 0) + s.count
	for id: String in ready:
		var r := row(8)
		r.add_child(picture(id, 28.0))
		var name := cell(_some(id, ready[id]) if Items.is_ore(id) else "%d  %s" % [ready[id], Items.title(id)], 0, UiLook.TEXT, false, 17)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(name)
		r.add_child(button("Take", _collect.bind(id)))
		_tray.add_child(r)
	_all.disabled = ready.is_empty()
