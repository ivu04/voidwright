class_name LightSet
extends RefCounted
## All lights of a ship: which button switches which light, blinking, and power. Works like
## HingeSet: the ship calls find() when it changes and step() every physics step.

const SHADOWS := 6 # this many lights, those closest to the camera, cast shadows
const SHADOW_REACH := 30.0 # metres
const LOOK_EVERY := 0.2 # seconds between looking which those are

var ship: Ship
var all: Array[Part] = []
var _buttons := {} # light -> the buttons with a cable to it
var _seen := {} # light -> [level, settings] as it is shown now

static var _lit := {} # OmniLight3D -> true, of all ships
static var _with_shadow: Array = []
static var _looked := 0


func _init(of: Ship) -> void:
	ship = of


func find() -> void:
	all.clear()
	for part in ship.parts:
		if ShipLight.is_light(part.type):
			all.append(part)
	_seen.clear()


## Called when it is known what is connected to what.
func wire() -> void:
	_buttons.clear()
	for light in all:
		var net: int = ship._nets.cable.get(light, 0)
		_buttons[light] = ship.hinges.buttons.filter(func(b: Part) -> bool: return b.setup.does == "" and ship._nets.cable.get(b, -1) == net)


func buttons_of(light: Part) -> Array:
	return _buttons.get(light, [])


func worked_by(button: Part) -> Array[Part]:
	return all.filter(func(l: Part) -> bool: return buttons_of(l).has(button))


## Whether a light is switched on, by its buttons or by itself.
func wanted(light: Part) -> bool:
	var by := buttons_of(light)
	return by.any(PushButton.is_on) if not by.is_empty() else light.setup.on


func is_lit(light: Part) -> bool:
	return ship.hinges.source and wanted(light)


## The switch on the light itself. With buttons it presses the first of them that is a switch.
func toggle(light: Part) -> void:
	var by := buttons_of(light)
	if by.is_empty():
		light.setup.on = not light.setup.on
		return
	for b: Part in by:
		if b.setup.mode == "switch":
			ship.hinges.press(b, true)
			ship.hinges.press(b, false)
			return


## Every light off, or all of them on if none is.
func toggle_all() -> void:
	var on := not all.any(wanted)
	for light in all:
		if wanted(light) != on:
			toggle(light)


## Several switches for one light work like those of a staircase.
func pressed(button: Part) -> void:
	if button.setup.mode != "switch":
		return
	for light in worked_by(button):
		for other: Part in buttons_of(light):
			if other != button and other.setup.mode == "switch" and other.setup.on != button.setup.on:
				other.setup.on = button.setup.on
				PushButton.dress(other)


func step() -> void:
	if all.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var changed := false
	for light in all:
		if light.node == null:
			continue # shot off, and the ship hasn't taken stock yet
		var on := is_lit(light)
		var level := ShipLight.beat(light.setup.mode, now) if on else 0.0
		var seen: Array = _seen.get(light, [])
		if seen.is_empty() or seen[0] != level or seen[1] != light.setup.color or seen[2] != light.setup.bright:
			ShipLight.dress(light, level)
			ShipLight.shine(light, level)
			for lamp: OmniLight3D in light.live.lamps:
				lamp.set_meta("ship", ship)
				lamp.set_meta("light", light)
				if level > 0.0:
					_lit[lamp] = true
				else:
					_lit.erase(lamp)
		if seen.is_empty() or seen[3] != on or seen[1] != light.setup.color or seen[2] != light.setup.bright or seen[4] != light.setup.mode:
			changed = true
		_seen[light] = [level, light.setup.color, light.setup.bright, on, light.setup.mode]
	if changed and ship.rooms:
		ship.rooms.lights_changed()
	_share_shadows()


## Shadows keep light in its room, but cost a lot. So only the lights around the camera cast them.
func _share_shadows() -> void:
	var now := Time.get_ticks_msec()
	if now - _looked < LOOK_EVERY * 1000.0 or not ship.is_inside_tree():
		return
	var camera := ship.get_viewport().get_camera_3d()
	if camera == null:
		return
	_looked = now
	var near := []
	for lamp: Variant in _lit.keys():
		if not is_instance_valid(lamp) or not lamp.is_inside_tree():
			_lit.erase(lamp)
			continue
		var gap: float = lamp.global_position.distance_to(camera.global_position)
		if _with_shadow.has(lamp):
			gap *= 0.8 # or two that are equally far would take turns
		if gap < SHADOW_REACH:
			near.append([gap, lamp])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var chosen := near.slice(0, SHADOWS).map(func(n: Array) -> OmniLight3D: return n[1])
	for lamp: Variant in _with_shadow:
		if is_instance_valid(lamp) and not chosen.has(lamp):
			lamp.shadow_enabled = false
	for lamp: OmniLight3D in chosen:
		lamp.shadow_enabled = true
	_with_shadow = chosen
	# In a room, a light without a shadow that is not in this room would shine through the wall.
	var rooms := {} # ship -> the room of the camera
	for lamp: OmniLight3D in _lit:
		var of: Ship = lamp.get_meta("ship")
		if of.rooms == null:
			continue
		if not rooms.has(of):
			rooms[of] = of.rooms.room_of(of.to_local(camera.global_position))
		var hidden: bool = rooms[of] > 0 and not lamp.shadow_enabled and of.rooms.room_with(lamp.get_meta("light")) != rooms[of]
		lamp.light_cull_mask = 0 if hidden else 0xFFFFFFFF
