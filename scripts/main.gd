extends Node3D
## Switches between the shipyard and the test range, and sets up the scene.

var builder := Builder.new()
var flight := Flight.new()
var hud := Hud.new()
var sound_menu := SoundMenu.new(flight.sound)
var ship_menu := ShipMenu.new(builder)
var inventory := InventoryScreen.new(flight.bag)
var survival := Survival.new(flight, ship_menu.library)
var arm := ArmScreen.new()
var paint := PaintMenu.new()
var start_menu := StartMenu.new()
var pause_menu := PauseMenu.new(flight.sound, sound_menu)
var menu_first := true # begin at the start screen. The tests go straight to the shipyard
var field: FieldScreen # building outside the shipyard
var suit_file := "user://suit.json" # what you carry, kept between games

var _blueprint: Array = []
var _for_spawn := false # the shipyard is open for a ship to spawn, not for the hangar


func _ready() -> void:
	_bind_keys()
	add_child(Space.new())
	add_child(builder)
	add_child(flight)
	add_child(hud)
	field = FieldScreen.new(flight, hud._part_bar.pictures)
	add_child(field)
	field.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	add_child(ship_menu)
	add_child(inventory)
	add_child(survival)
	add_child(sound_menu)
	add_child(paint)
	paint.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	paint.closed.connect(func() -> void:
		if builder.active:
			builder.pause(false)
		elif flight.active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	builder.asked_paint.connect(func() -> void:
		builder.pause(true)
		paint.open())
	builder.painted.connect(flight.sound.play_close.bind("spray", -6.0))
	flight.asked_paint.connect(func() -> void:
		flight.stick = Vector2.ZERO
		paint.open())
	add_child(arm)
	arm.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	arm.closed.connect(_arm_closed)
	arm.changed.connect(func(part: Part) -> void:
		if builder.active:
			builder.setup_changed(part))
	arm.game = survival
	arm.flight = flight
	arm.asked_storage.connect(func(from: Part) -> void:
		var stores := flight.stores_of(from, arm.ship)
		arm.put_away()
		inventory.open(from, stores))
	flight.asked_arm.connect(show_arm)
	flight.asked_storage.connect(_open_inventory)
	flight.asked_radio.connect(show_radio)
	PanelScreen.flight = flight
	inventory.asked_parts.connect(func() -> void:
		inventory.close()
		field.toggle())
	field.menu.asked_inventory.connect(func() -> void:
		field.close()
		_open_inventory())
	flight.sound.load_levels()
	flight.radio.heard.connect(func(entry: Dictionary) -> void:
		hud.radio.show_entry(entry)
		flight.sound.play_close("radio", -22.0 if entry.note else -14.0))
	hud.opened_sound.connect(sound_menu.open)
	sound_menu.closed.connect(func() -> void:
		if pause_menu.visible:
			pause_menu.refresh()
		elif flight.active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	builder.message.connect(hud.note)
	builder.placed.connect(flight.sound.play_close.bind("place", -9.0))
	builder.removed.connect(flight.sound.play_close.bind("remove", -9.0))
	flight.message.connect(hud.note)
	hud.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	hud.toggled_mode.connect(toggle_mode)
	survival.message.connect(hud.note)
	survival.edit_design.connect(_edit)
	survival.spawn.asked_edit.connect(_edit.bind(true))
	hud.chose_gun.connect(func(index: int) -> void:
		if flight.flown():
			flight.choose_gun(flight.flown(), index)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	flight.gained.connect(hud.gain)
	flight.opened_chest.connect(inventory.open)
	inventory.closed.connect(func() -> void:
		survival.shut_boxes()
		if flight.active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	inventory.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	inventory.thrown.connect(flight.throw_out)
	_load_suit()
	hud.chose_slot.connect(func(index: int) -> void:
		flight.choose(index)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	hud.opened_ships.connect(ship_menu.open)
	hud.saved_ship.connect(ship_menu.quick_save)
	ship_menu.message.connect(hud.note)
	ship_menu.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	hud.chose_weld_all.connect(builder.weld_all)
	builder.open(Starters.blueprint(0))
	hud.show_mode(true)
	add_child(start_menu)
	start_menu.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	start_menu.quit.connect(get_tree().quit)
	start_menu.chosen.connect(start_survival)
	add_child(pause_menu)
	pause_menu.clicked.connect(flight.sound.play_close.bind("tick", -8.0))
	pause_menu.toggled_keys.connect(hud.toggle_guide)
	pause_menu.resumed.connect(func() -> void:
		if flight.active:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	pause_menu.left.connect(_to_start)
	pause_menu.quit.connect(func() -> void:
		_save_all()
		get_tree().quit())
	Options.load_all()
	if menu_first:
		_show_start()


## The start screen, with only the sky behind it. The shipyard waits.
func _show_start() -> void:
	builder.pause(true)
	builder.visible = false
	hud.visible = false
	start_menu.open()


func start_survival(creative := false) -> void:
	if not builder.active or survival.running:
		return
	_blueprint = builder.ship.to_blueprint()
	_save_suit()
	if start_menu.visible:
		start_menu.close()
		hud.visible = true
		builder.pause(false)
	builder.close()
	survival.start(creative)
	hud.show_survival(true, creative)
	hud.show_mode(false)


## The shipyard, while the game waits. Tab goes back with the design: to the hangar, or to spawn it.
func _edit(blueprint: Array, id := "", for_spawn := false) -> void:
	_for_spawn = for_spawn
	hud.name_launch("Spawn it  (Tab)" if for_spawn else "Back to the hangar  (Tab)")
	survival.close_screens()
	flight.pause(true)
	survival.panel.visible = false
	builder.saved_as = id
	builder.open(blueprint)
	hud.show_mode(true)


func _back_from_yard() -> void:
	var design := {}
	if not builder.ship.parts.is_empty():
		design = {"name": ship_menu.library.find(builder.saved_as).get("name", "Your design"), "ship": builder.ship.to_blueprint()}
	builder.close()
	flight.pause(false)
	survival.panel.visible = true
	hud.show_mode(false)
	if _for_spawn:
		if design:
			survival.spawner.add(design.name, design.ship)
		return
	if design:
		survival.design = design
	survival.hangar.designs.clear() # so that the new design is the one on screen
	survival.hangar.open()


func _leave_survival() -> void:
	inventory.close()
	survival.stop()
	flight.finish()
	hud.show_survival(false)
	builder.open(_blueprint)
	hud.show_mode(true)
	if menu_first:
		_show_start()


## From the Esc menu back to the start screen, also out of the shipyard.
func _to_start() -> void:
	if survival.running:
		if builder.active:
			_back_from_yard()
		_leave_survival()
	elif flight.active:
		toggle_mode()
	if not start_menu.visible:
		_show_start()


func _open_pause() -> void:
	flight.stick = Vector2.ZERO
	pause_menu.open(not survival.creative, hud.guide_open)


## The screen on the arm: at the component you look at or sit in, otherwise at the page about you,
## or in the shipyard at the page about the ship.
func show_arm() -> void:
	if not builder.active:
		var near := flight.aimed_at_setup()
		if near:
			_open_arm(near, flight.astronaut.seat_ship if flight.astronaut.seated() else flight.astronaut.ship)
		else:
			_open_arm(null, null, "player")
		return
	var part := builder.aimed_at_setup()
	var all := ShipPages.components(builder.ship)
	if part:
		_open_arm(part, builder.ship)
	elif all.is_empty():
		hud.note("The arm screen has nothing to show before the ship has a component")
	else:
		_open_arm(all[0][0], builder.ship, "ship")


## The arm screen at the page of the radio.
func show_radio() -> void:
	var near := flight.aimed_at_setup()
	_open_arm(near, (flight.astronaut.seat_ship if flight.astronaut.seated() else flight.astronaut.ship) if near else null, "radio")


func _open_inventory() -> void:
	var seat := flight.astronaut.seat if flight.astronaut.seated() else null
	var stores: Array[Inventory] = []
	if seat:
		stores = flight.stores_of(seat, flight.astronaut.seat_ship)
	flight.stick = Vector2.ZERO
	inventory.allow_parts(seat == null)
	inventory.open(null if stores.is_empty() else seat, stores)


## The screen on the arm, for a component of a ship, or at another of its tabs.
func _open_arm(part: Part, ship: Ship, tab := "components") -> void:
	flight.sound.run_motor(ArmScreen.RAISE + ArmScreen.UNFOLD, -22.0, 1.5)
	if builder.active:
		builder.start_setup()
	else:
		flight.let_go()
		flight.stick = Vector2.ZERO # nobody steers meanwhile
		flight.busy = true
		flight.astronaut.tools.stowed = true
	arm.open(part, ship, not builder.active, tab)
	hud.visible = false # it would lie over the glass
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _arm_closed() -> void:
	hud.visible = true
	flight.sound.run_motor((ArmScreen.RAISE + ArmScreen.UNFOLD) / ArmScreen.QUICKER, -24.0, 1.9)
	if builder.active:
		builder.pause(false)
	elif flight.active:
		flight.astronaut.tools.stowed = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_mode() -> void:
	arm.put_away()
	paint.close()
	field.close()
	if survival.running:
		if builder.active:
			_back_from_yard()
		else:
			_leave_survival()
		return
	if builder.active:
		if builder.ship.parts.is_empty():
			hud.note("Place a part first")
			return
		_blueprint = builder.ship.to_blueprint()
		builder.close()
		flight.launch(_blueprint)
	else:
		inventory.close()
		flight.finish()
		_save_suit()
		builder.open(_blueprint)
	hud.show_mode(builder.active)


func _process(delta: float) -> void:
	if builder.active:
		flight.sound.weld_in_yard(builder.welder.burning(), delta)
		hud.update_build(builder, ship_menu.library.find(builder.saved_as).get("name", "New ship"))
	else:
		if inventory.chest and (not flight.can_reach(inventory.chest) or flight.stores_of(inventory.chest, flight.astronaut.ship) != inventory.stores):
			inventory.close()
		flight.busy = inventory.visible or survival.screen_open() or arm.opened or field.menu.visible or paint.visible
		hud.update_fly(flight)
		hud._fly.visible = not survival.planner.visible # it would lie under the view from above
	hud.show_guide(not (arm.opened or field.menu.visible or hud._parts_menu.visible or survival.screen_open() or paint.visible or ship_menu.visible or sound_menu.visible or start_menu.visible))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_all()


func _save_all() -> void:
	if survival.running:
		inventory.close()
		survival.save()
	elif flight.active:
		inventory.close()
		_save_suit()


func _save_suit() -> void:
	var file := FileAccess.open(suit_file, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(flight.bag.to_data()))


func _load_suit() -> void:
	if FileAccess.file_exists(suit_file):
		flight.bag.load_data(JSON.parse_string(FileAccess.get_file_as_string(suit_file)))


func _input(event: InputEvent) -> void:
	if arm.opened and not sound_menu.visible:
		if event is InputEventMouse or event is InputEventKey:
			arm.handle(event)
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed):
		return
	if start_menu.visible and not sound_menu.visible and not event.physical_keycode in [KEY_F1, KEY_M, KEY_PAGEUP, KEY_PAGEDOWN]:
		get_viewport().set_input_as_handled()
		return
	if ship_menu.visible and not sound_menu.visible:
		# The rest is typing: a ship's name may well have an M in it.
		if event.physical_keycode in [KEY_ESCAPE, KEY_F9] and not event.echo:
			ship_menu.close()
			get_viewport().set_input_as_handled()
		return
	if event.physical_keycode == KEY_G and not event.echo and not sound_menu.visible and (inventory.visible or field.menu.visible or hud._parts_menu.visible):
		inventory.close()
		field.close()
		hud._parts_menu.close()
		show_arm()
		get_viewport().set_input_as_handled()
		return
	if inventory.visible and not sound_menu.visible and event.physical_keycode in [KEY_ESCAPE, KEY_I, KEY_F]:
		if not event.echo:
			inventory.close()
			get_viewport().set_input_as_handled()
		return
	if survival.screen_open() and not sound_menu.visible and event.physical_keycode in [KEY_ESCAPE, KEY_I, KEY_F, KEY_TAB, KEY_F10]:
		if not event.echo:
			survival.close_screens()
			get_viewport().set_input_as_handled()
		return
	if paint.visible and not sound_menu.visible and event.physical_keycode in [KEY_ESCAPE, KEY_P, KEY_ENTER]:
		if not event.echo:
			paint.close()
			get_viewport().set_input_as_handled()
		return
	if field.menu.visible and not sound_menu.visible and event.physical_keycode in [KEY_ESCAPE, KEY_I, KEY_F, KEY_TAB]:
		if not event.echo:
			field.close()
			get_viewport().set_input_as_handled()
		return
	match event.physical_keycode:
		KEY_G:
			if not builder.active or event.echo or not builder.is_processing() or get_viewport().gui_get_focus_owner():
				return
			show_arm()
		KEY_J:
			if not flight.active or event.echo or flight.busy:
				return
			show_radio()
		KEY_I:
			if not flight.active or event.echo:
				return
			_open_inventory()
		KEY_F10:
			if event.echo or not flight.active or not survival.creative or not survival.running:
				return
			flight.stick = Vector2.ZERO
			survival.spawn.open()
		KEY_F1:
			if event.echo:
				return
			if sound_menu.visible:
				sound_menu.close()
			else:
				sound_menu.open()
		KEY_ESCAPE:
			if not sound_menu.visible:
				return
			sound_menu.close()
		KEY_TAB:
			if event.echo:
				return
			sound_menu.close()
			if menu_first and survival.running and flight.active:
				_open_pause() # not straight out of the game
			else:
				toggle_mode()
		KEY_M:
			if event.echo:
				return
			flight.sound.muted = not flight.sound.muted
			hud.note("Sound off" if flight.sound.muted else "Sound on")
		KEY_F5, KEY_F9:
			if event.echo:
				return
			if flight.active:
				hud.note("Press F10 for your ships" if survival.creative else "Edit a design at the desk in the hangar to save or load ships" if survival.running else "Go back to the shipyard (Tab) to save or load ships")
			elif event.physical_keycode == KEY_F5:
				ship_menu.quick_save()
			else:
				ship_menu.open()
		KEY_PAGEUP: _change_volume(0.1)
		KEY_PAGEDOWN: _change_volume(-0.1)
		_: return
	get_viewport().set_input_as_handled()


## Esc comes here if nothing on screen had a use for it.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE and not start_menu.visible:
		get_viewport().set_input_as_handled()
		_open_pause()


func _change_volume(by: float) -> void:
	flight.sound.muted = false
	flight.sound.volume = snappedf(flight.sound.volume + by, 0.1)
	flight.sound.save_levels()
	sound_menu.refresh()
	hud.note("Volume %d%%" % roundi(flight.sound.volume * 100.0))


func _bind_keys() -> void:
	var keys := {
		"forward": [KEY_W], "back": [KEY_S], "left": [KEY_A], "right": [KEY_D],
		"up": [KEY_SPACE], "down": [KEY_C], "roll_left": [KEY_Q], "roll_right": [KEY_E], "run": [KEY_SHIFT],
	}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = code
			InputMap.action_add_event(action, e)
