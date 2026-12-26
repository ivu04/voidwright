class_name SpawnScreen
extends SurvivalScreen
## Creative mode's menu (F10): every blueprint there is. A click on one spawns it.

signal asked_edit(blueprint: Array, id: String) # in the shipyard. The id is that of a saved ship, or ""

const COLUMNS := 4
const CARD := Vector2(252, 214)
const PICTURES := "res://textures/ships/%s.png" # made by tests/bake_pictures.gd

var library: ShipLibrary
var cards := {} # name of a blueprint, see _list() -> Button
var _all := VBoxContainer.new()
var _pictures := {} # id of a saved ship -> [when it was saved, Texture2D]


func _init(of_game: Survival, saved: ShipLibrary) -> void:
	super(of_game)
	library = saved


func _build() -> void:
	var top := row(12)
	top.add_child(UiLook.label("Spawn a ship", 30, Color.WHITE, true))
	var about := UiLook.label("Click one and it appears next to you", 17, UiLook.DIM)
	about.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(about)
	top.add_child(space())
	top.add_child(button("Build a new ship", _edit.bind([], "")))
	top.add_child(button("Close  (F10)", close))
	_body.add_child(top)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(COLUMNS * (CARD.x + 12) + 12, 640)
	_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_all.add_theme_constant_override("separation", 10)
	scroll.add_child(_all)
	_body.add_child(scroll)


func refresh() -> void:
	clear(_all)
	cards.clear()
	var grid: GridContainer
	if not library.ships.is_empty():
		grid = _section("Your ships")
		for s in library.ships:
			var blueprint := func() -> Array: return library.blueprint(s.id)
			grid.add_child(_card(s.id, s.name, "%d parts" % s.parts, _picture_of(s), func() -> void: game.spawner.add(s.name, blueprint.call()),
				func() -> void: _edit(blueprint.call(), s.id)))
	grid = _section("Ships to start with")
	for i in Starters.NAMES.size():
		var name: String = Starters.NAMES[i]
		grid.add_child(_card(name, name, "", load(PICTURES % name.to_lower()), func() -> void: game.spawner.add(name, Starters.blueprint(i)),
			func() -> void: _edit(Starters.blueprint(i), "")))
	grid = _section("Enemy ships", Factions.KINDS.size()) # a row for each side
	for side: String in Factions.SIDES:
		for kind: String in Factions.KINDS:
			var key := "%s-%s" % [side, kind]
			grid.add_child(_card(key, Factions.NAMES[side + " " + kind], "%s %s" % [side.capitalize(), kind], load(PICTURES % key), game.spawner.add_enemy.bind(side, kind)))


func _section(title: String, columns := COLUMNS) -> GridContainer:
	_all.add_child(UiLook.label(title, 19, UiLook.ACCENT, true))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	_all.add_child(grid)
	return grid


func _card(key: String, title: String, more: String, texture: Texture2D, spawn: Callable, edit := Callable()) -> Button:
	var card := button("", func() -> void:
		close()
		spawn.call())
	card.custom_minimum_size = CARD
	var back := Panel.new()
	back.add_theme_stylebox_override("panel", ShipMenu._backdrop())
	back.position = Vector2(8, 8)
	back.size = Vector2(CARD.x - 16, 150)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(back)
	var picture := TextureRect.new()
	picture.name = "picture"
	ShipMenu._show_in(picture, Vector2.ZERO)
	picture.position = back.position
	picture.size = back.size
	picture.texture = texture
	card.add_child(picture)
	var name_of := UiLook.label(title, 18, UiLook.TEXT, true)
	name_of.clip_text = true
	name_of.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_of.position = Vector2(12, 162)
	name_of.size = Vector2(CARD.x - (90 if edit else 24), 24)
	card.add_child(name_of)
	var line_below := UiLook.label(more, 15, UiLook.DIM)
	line_below.position = Vector2(12, 187)
	card.add_child(line_below)
	if edit:
		var change := button("Edit", edit)
		change.name = "edit"
		change.position = Vector2(CARD.x - 68, 170)
		card.add_child(change)
	cards[key] = card
	return card


func _edit(blueprint: Array, id: String) -> void:
	close()
	asked_edit.emit(blueprint, id)


## The picture that was taken when the ship was saved.
func _picture_of(ship: Dictionary) -> Texture2D:
	var known: Array = _pictures.get(ship.id, [])
	if known.is_empty() or known[0] != ship.saved or known[1] == null:
		known = [ship.saved, library.picture(ship.id)]
		_pictures[ship.id] = known
	return known[1]
