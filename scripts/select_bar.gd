class_name SelectBar
extends PanelContainer
## The buttons over the shipyard's bar while the select tool is in hand: what can be done with
## what is selected. They are only there when they would do something.

signal clicked

const FLIPS := [["Left - right", Vector3.RIGHT], ["Up - down", Vector3.UP], ["Front - back", Vector3.BACK]]

var _builder: Builder
var _picked: Array[Control] = [] # shown while something is selected
var _carried: Array[Control] = [] # while something hangs on the mouse
var _either: Array[Control] = [] # and in both cases
var _paste: Button
var _all: Button
var _shown := []


func _init() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiLook.box(UiLook.PANEL, UiLook.LINE, 1, 7.0))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 5)
	add_child(row)
	var mirror := _button("Mirror to other side  (X)", func(s: Selector) -> void: s.mirror_over())
	UiLook.make_main(mirror)
	_picked = [
		_button("Move  (F)", func(s: Selector) -> void: s.carry()),
		_button("Copy  (Ctrl C)", func(s: Selector) -> void: s.copy()),
		_button("Cut  (Ctrl X)", func(s: Selector) -> void: s.cut()),
		_button("Delete  (Del)", func(s: Selector) -> void: s.delete()),
		mirror]
	_all = _button("Select all  (Ctrl A)", func(s: Selector) -> void: s.select_all())
	_paste = _button("Paste  (Ctrl V)", func(s: Selector) -> void: s.paste())
	_carried = [_button("Cancel  (Esc)", func(s: Selector) -> void: s.cancel())]
	_either = [UiLook.label("   Flip", 17, UiLook.DIM)]
	for flip: Array in FLIPS:
		_either.append(_button(flip[0], func(s: Selector) -> void: s.flip(flip[1])))
	_picked.insert(3, _paste)
	for node: Control in _picked + ([_all] as Array[Control]) + _carried + _either:
		row.add_child(node)


func _button(text: String, action: Callable) -> Button:
	var b := UiLook.button(text, clicked.emit)
	b.pressed.connect(func() -> void: action.call(_builder.selector))
	return b


## `listing`: the parts list is open, right over this bar.
func update(b: Builder, listing: bool) -> void:
	_builder = b
	var s := b.selector
	var some := not s.picked.is_empty() and s.carried == null
	var now := [b.selecting, some, s.carried != null, Selector.clip.is_empty(), b.ship.parts.is_empty(), listing]
	if now == _shown:
		return
	_shown = now
	for node in _picked:
		node.visible = some
	for node in _carried:
		node.visible = s.carried != null
	for node in _either:
		node.visible = some or s.carried != null
	_all.visible = not some and s.carried == null and not b.ship.parts.is_empty()
	_paste.visible = s.carried == null and not Selector.clip.is_empty()
	visible = b.selecting and not listing and get_child(0).get_children().any(func(n: Control) -> bool: return n.visible)
	reset_size.call_deferred()
