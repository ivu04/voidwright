class_name Sound
extends Node3D
## Everything you hear. Sound needs something to travel through, so what happens
## to the ship you touch comes clearly through its hull, and what happens out in
## space is only a faint, dull version of it.

const VOICES := 64
const REPEAT := 0.045 # seconds before the same sound may start again
const SPACE_LOSS := -7.0 # dB
const VARIANTS := {"gun": 3, "pistol": 3, "hit": 1, "step": 3, "hammer": 2, "snap": 1, "creak": 2, "cool": 4, "joint": 2}
const LOOPS := ["ambience", "cabin", "engine_low", "engine_mid", "engine_high", "laser", "sizzle", "weld", "grind", "grind_idle", "jet", "servo", "arc", "print", "strain"]
static var settings := "user://sound.cfg"
## About how loud each sound is in the game, in dB. Only for previews.
const START := {"creak": 0.0} # sliders that do not begin at 100%
const USUAL := {
	"ambience": -6.0, "cabin": -20.0, "jet": -13.1, "step": -7.0,
	"engine_low": -12.0, "engine_mid": -6.0, "engine_high": -3.0, "ignite": -5.0,
	"gun": -2.0, "railgun": 0.0, "pistol": -3.0, "laser": -8.0, "sizzle": -10.0, "weld": -9.0, "grind": -6.0, "grind_idle": -8.0, "hammer": -6.0,
	"hit": 0.0, "rock": 0.0, "glass": -4.0, "snap": 1.0, "creak": -6.0, "strain": -8.0, "blast": -2.0, "blast_big": 3.0,
	"place": -9.0, "remove": -9.0, "tick": -8.0,
	"servo": -10.0, "joint": -6.0, "arc": -4.0, "print": -12.0, "cool": -8.0, "charge": -2.0, "release": 0.0, "cash": -6.0, "hose": -2.0, "spray": -6.0, "radio": -14.0,
}
const STRAIN_FROM := 0.9 # share of what the structure can carry at which it begins to hum
const STRAIN_QUIET := -20.0 # dB, how loud it is there
const STRAIN_LOUD := -3.0 # dB, just before something breaks
const ENGINE_LEVEL := -3.0 # dB
const STRIDE := 0.87 # metres walked for each step; matches the swing of the legs

var volume := 1.0:
	set(value):
		volume = clampf(value, 0.0, 1.0)
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))
		AudioServer.set_bus_mute(0, muted or volume <= 0.0)
var muted := false:
	set(value):
		muted = value
		volume = volume

## How loud each sound is, as the player set it: name -> 0..2, 1 when missing.
var levels := START.duplicate()

var ship_beam := false # a laser or drill of the ship you are in
var ship_grinds := 0 # its grinder: 1 runs free, 2 has something between its teeth
var _touched: Ship # the ship sound reaches us through, or null
var _voices := 0
var most_voices := 0 # the busiest it has been
var _last := {} # name and bus -> when it last started, in seconds
var _loops := {} # name -> AudioStreamPlayer
var _faded := {} # name -> volume of a loop before the player's own level, 0..1
var _motor := AudioStreamPlayer.new() # of the arm screen
var _motor_db := 0.0
var _motor_left := 0.0
var _preview := AudioStreamPlayer.new()
var _preview_db := 0.0
var _preview_left := 0.0
var _sizzle := AudioStreamPlayer3D.new()
var _engines := {} # Ship -> {"node", "loops", "ignite", "burn", "count"}
var _tension := 0.0
var _strain := 0.0 # the load on the structure, without the jolts
var _creak_wait := 0.0
var _walked := 0.0
var _jet_fade := 0.0
var _jet_more := 1.0 # louder when more jets fire
var _was_grounded := false

static var _streams := {}
static var _early := {} # path of a sound that is being loaded ahead -> true


func _init() -> void:
	_make_buses()
	process_mode = Node.PROCESS_MODE_ALWAYS # for the Esc menu. What belongs to the world waits


func _ready() -> void:
	_load_early()
	for sound: String in ["ambience", "cabin", "laser", "weld", "grind", "grind_idle", "jet", "strain"]:
		var p := AudioStreamPlayer.new()
		p.stream = stream(sound)
		p.volume_db = -80.0
		add_child(p)
		_loops[sound] = p
		if sound != "ambience":
			p.process_mode = Node.PROCESS_MODE_PAUSABLE
	_loops.ambience.play()
	add_child(_preview)
	add_child(_motor)
	_sizzle.stream = stream("sizzle")
	_shape(_sizzle)
	_sizzle.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_sizzle)


## Loads all sounds in the background, because the first shot is a bad moment for it.
static func _load_early() -> void:
	if not _streams.is_empty() or not _early.is_empty():
		return
	for file in ResourceLoader.list_directory("res://sounds"):
		var path := "res://sounds/" + file
		if file.ends_with(".wav") and ResourceLoader.load_threaded_request(path) == OK:
			_early[path] = true


static func _make_buses() -> void:
	if AudioServer.get_bus_index("Space") >= 0:
		return
	AudioServer.add_bus()
	AudioServer.set_bus_name(1, "Space")
	AudioServer.set_bus_volume_db(1, SPACE_LOSS)
	var dull := AudioEffectLowPassFilter.new()
	dull.cutoff_hz = 650.0
	dull.db = AudioEffectFilter.FILTER_12DB
	AudioServer.add_bus_effect(1, dull)
	AudioServer.add_bus()
	AudioServer.set_bus_name(2, "Hull")
	# Many things can blow up at once: hold the total below clipping.
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limit)


func level(sound: String) -> float:
	return volume if sound == "master" else levels.get(sound, 1.0)


func set_level(sound: String, to: float) -> void:
	if sound == "master":
		muted = false
		volume = to
		return
	levels[sound] = clampf(to, 0.0, 2.0)
	if sound == "outside":
		AudioServer.set_bus_volume_db(1, SPACE_LOSS + _trim("outside"))


func _trim(sound: String) -> float:
	return linear_to_db(maxf(levels.get(sound, 1.0), 0.0001))


func save_levels() -> void:
	var file := ConfigFile.new()
	file.set_value("sound", "master", volume)
	file.set_value("about", "quiet_creak", true)
	for sound: String in levels:
		file.set_value("sound", sound, levels[sound])
	file.save(settings)


func load_levels() -> void:
	var file := ConfigFile.new()
	if file.load(settings) != OK or not file.has_section("sound"):
		return
	for sound in file.get_section_keys("sound"):
		# Until version 10 the groaning was on, so an older file says nothing about it.
		if sound == "creak" and not file.has_section_key("about", "quiet_creak"):
			continue
		var value: Variant = file.get_value("sound", sound)
		if value is float or value is int:
			set_level(sound, value)


## Lets you hear a sound about as loud as in the game. Loops play for a moment.
func preview(sound: String) -> void:
	_preview.stop()
	if not USUAL.has(sound) or (_loops.has(sound) and _loops[sound].volume_db > -45.0 and _loops[sound].playing):
		return # nothing to play, or it can be heard already
	_preview.stream = stream(_pick(sound))
	_preview.volume_db = USUAL[sound] + _trim(sound)
	_preview.play()
	_preview_left = 2.5 if sound in LOOPS else 10.0
	_preview_db = _preview.volume_db
	if sound in LOOPS:
		_preview.volume_db = -80.0 # loops swell up, see _process()


static func stream(sound: String) -> AudioStream:
	if not _streams.has(sound):
		var path := "res://sounds/%s.wav" % sound
		var wav: AudioStreamWAV = ResourceLoader.load_threaded_get(path) if _early.erase(path) else load(path)
		if sound in LOOPS:
			wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
			wav.loop_begin = 0
			wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
		_streams[sound] = wav
	return _streams[sound]


## A sound that ends by itself, which a loop does not.
static func _once(sound: String) -> AudioStream:
	if not sound in LOOPS:
		return stream(_pick(sound))
	if not _streams.has(sound + " once"):
		var copy: AudioStreamWAV = stream(sound).duplicate()
		copy.loop_mode = AudioStreamWAV.LOOP_DISABLED
		_streams[sound + " once"] = copy
	return _streams[sound + " once"]


## The motor of the arm screen, for so many seconds. There is only one: it starts again
## instead of adding another.
func run_motor(seconds: float, db: float, pitch: float) -> void:
	_motor.stream = stream("servo")
	_motor_db = db + _trim("servo")
	_motor_left = seconds
	_motor.volume_db = _motor_db
	_motor.pitch_scale = pitch
	_motor.play()


## A loop at a place, for what goes on for a while. It starts silent; set how loud with tune().
func loop_at(sound: String, host: Node3D) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream(sound)
	_shape(p)
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.set_meta("sound", sound)
	host.add_child(p)
	return p


## `loud` is 0..1, on top of the usual loudness of this sound.
func tune(p: AudioStreamPlayer3D, loud: float, pitch: float, source: Ship) -> void:
	var sound: String = p.get_meta("sound")
	if loud < 0.003:
		if p.playing:
			p.stop()
		return
	p.volume_db = USUAL[sound] + linear_to_db(loud) + _trim(sound)
	p.max_db = p.volume_db
	p.pitch_scale = pitch
	p.bus = _bus(source)
	if not p.playing:
		p.play(randf() * p.stream.get_length() * 0.9)


static func _shape(player: AudioStreamPlayer3D) -> void:
	player.unit_size = 22.0
	player.attenuation_filter_db = 0.0 # the Space bus does this
	player.panning_strength = 0.8


## A sound at a place. `source` is the ship it happens to, if any.
func play(sound: String, at: Vector3, source: Ship = null, db := 0.0, pitch := 1.0) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var bus := _bus(source)
	var key := sound + bus
	if _voices >= VOICES or now - _last.get(key, -1.0) < REPEAT:
		return
	_last[key] = now
	var p := AudioStreamPlayer3D.new()
	p.stream = _once(sound)
	_shape(p)
	p.volume_db = db + _trim(sound)
	p.max_db = p.volume_db
	p.pitch_scale = pitch * randf_range(0.94, 1.06)
	p.bus = bus
	add_child(p)
	p.global_position = at
	_start(p)


## A sound right at the ears, for the shipyard, the suit and the tools in hand.
func play_close(sound: String, db := 0.0, pitch := 1.0) -> void:
	if _voices >= VOICES:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _once(sound)
	p.volume_db = db + _trim(sound)
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	add_child(p)
	_start(p)


func _start(player: Node) -> void:
	_voices += 1
	most_voices = maxi(most_voices, _voices)
	player.finished.connect(func() -> void:
		_voices -= 1
		player.queue_free())
	player.play()


static func _pick(sound: String) -> String:
	return sound + str(randi_range(1, VARIANTS[sound])) if VARIANTS.has(sound) else sound


func _bus(source: Ship) -> StringName:
	return &"Hull" if source != null and source == _touched else &"Space"


## [how hard the thrusters burn, 0..1, how many are really firing]. The average is
## weighted by the throttles themselves, so many small corrections stay small.
static func burn(throttles: Array[float]) -> Array:
	var sum := 0.0
	var squares := 0.0
	for t in throttles:
		sum += t
		squares += t * t
	return [squares / sum, sum * sum / squares] if sum > 0.0 else [0.0, 0.0]


## Volumes of the low, middle and high engine loops for a burn of `t` by `count` thrusters.
static func engine_mix(t: float, count: float) -> Array[float]:
	var loud := pow(clampf((t - 0.05) / 0.95, 0.0, 1.0), 1.6) * pow(count / 6.0, 0.15)
	var a := clampf((t - 0.15) / 0.35, 0.0, 1.0) * PI / 2.0
	var b := clampf((t - 0.5) / 0.5, 0.0, 1.0) * PI / 2.0
	return [loud * cos(a), loud * sin(a) * cos(b), loud * sin(b)]


## Called every physics step in the test range.
func follow(delta: float, ships: Array, astronaut: Astronaut) -> void:
	var holding := is_instance_valid(astronaut.ship) and (astronaut.seated() or astronaut.grounded)
	_touched = astronaut.ship if holding else null
	_follow_engines(delta, ships)
	_follow_hinges(ships)
	_follow_strain(delta)
	_follow_stress(delta)
	_follow_suit(delta, astronaut)
	var tools := astronaut.tools
	_blend("laser", -8.0 if tools.burning() or ship_beam else -80.0, delta, 30.0)
	_blend("weld", -9.0 if tools.welding() else -80.0, delta, 30.0)
	var grinds := maxi(ship_grinds, 0 if not tools.grinding() else 2 if tools.touching() else 1)
	_blend("grind", -6.0 if grinds == 2 else -80.0, delta, 18.0)
	_blend("grind_idle", -8.0 if grinds == 1 else -80.0, delta, 9.0)
	var melting := tools.burning() and tools.touching()
	if melting:
		_sizzle.global_position = tools.spot()
		_sizzle.volume_db = 6.0 + _trim("sizzle")
		_sizzle.max_db = _sizzle.volume_db
		_sizzle.bus = _bus(tools.burned_ship())
	if melting != _sizzle.playing:
		_sizzle.playing = melting


## Everything but the ambience goes quiet, for the shipyard.
func rest() -> void:
	_touched = null
	_jet_fade = 0.0
	_strain = 0.0
	_sizzle.stop()
	_engines.clear() # the players go with their ships
	for sound: String in ["cabin", "laser", "weld", "grind", "grind_idle", "jet", "strain"]:
		_loops[sound].stop()
		_faded[sound] = 0.0


## The welder in the shipyard, where follow() does not run.
func weld_in_yard(on: bool, delta: float) -> void:
	_blend("weld", -9.0 if on else -80.0, delta, 30.0)


func _process(delta: float) -> void:
	_blend("ambience", -6.0, delta, 1.0)
	if _motor.playing:
		_motor_left -= delta
		_motor.volume_db = _motor_db + linear_to_db(clampf(_motor_left / 0.2, 0.0001, 1.0))
		if _motor_left <= 0.0:
			_motor.stop()
	_preview_left -= delta
	if _preview.playing and _preview.volume_db < _preview_db:
		var swell := sin(clampf((2.5 - _preview_left) / 0.3, 0.0, 1.0) * PI / 2.0) ** 2
		_preview.volume_db = maxf(_preview_db + linear_to_db(swell), -80.0)
	if _preview.playing and _preview_left <= 0.0:
		_preview.stop()


func _blend(sound: String, db: float, delta: float, speed: float) -> void:
	_loud(sound, lerpf(_faded.get(sound, 0.0), db_to_linear(db), 1.0 - exp(-speed * delta)))


func _loud(sound: String, now: float) -> void:
	var p: AudioStreamPlayer = _loops[sound]
	_faded[sound] = now
	p.volume_db = maxf(linear_to_db(now * levels.get(sound, 1.0)), -80.0)
	if (p.volume_db > -60.0) != p.playing:
		p.playing = not p.playing


func _follow_engines(delta: float, ships: Array) -> void:
	for ship: Variant in _engines.keys():
		if not is_instance_valid(ship):
			_engines.erase(ship)
	for ship: Ship in ships:
		var now := burn(_flames(ship))
		_follow_gas(ship)
		var target: float = now[0]
		if not _engines.has(ship):
			if target <= 0.0:
				continue
			_engines[ship] = _make_engine(ship)
		var e: Dictionary = _engines[ship]
		var before: float = e.burn
		if target > 0.0:
			e.count = now[1] if before < 0.01 else lerpf(e.count, now[1], 1.0 - exp(-10.0 * delta))
			var spot := ship.burn_center()
			e.node.position = e.node.position.lerp(spot, 0.2) if before > 0.01 else spot
		e.burn = lerpf(before, target, 1.0 - exp(-delta * (16.0 if target <= 0.0 else (14.0 if target > before else 8.0))))
		var bus := _bus(ship)
		var ignite: AudioStreamPlayer3D = e.ignite
		ignite.bus = bus
		if before < 0.05 and target > 0.3 and not ignite.playing:
			var mix := engine_mix(target, now[1])
			ignite.volume_db = linear_to_db(0.8 * Vector3(mix[0], mix[1], mix[2]).length()) + ENGINE_LEVEL + _trim("ignite")
			ignite.max_db = ignite.volume_db
			ignite.play()
		elif target <= 0.0 and ignite.playing:
			ignite.volume_db -= 400.0 * delta # gone in a tenth of a second
			if ignite.volume_db < -45.0:
				ignite.stop()
		var volumes := engine_mix(e.burn, maxf(e.count, 0.5))
		var pitch: float = (0.88 + 0.12 * e.burn) * pow(6.0 / maxf(e.count, 0.5), 0.09)
		var silent: bool = volumes.max() < 0.002
		for i in 3:
			var loop: AudioStreamPlayer3D = e.loops[i]
			loop.volume_db = linear_to_db(maxf(volumes[i], 0.0001)) + ENGINE_LEVEL + _trim(["engine_low", "engine_mid", "engine_high"][i])
			loop.max_db = loop.volume_db
			loop.pitch_scale = pitch
			loop.bus = bus
			if loop.playing == silent:
				if silent:
					loop.stop()
				else:
					loop.play(randf() * 9.0)


## How hard the engines with a flame burn.
static func _flames(ship: Ship) -> Array[float]:
	var all := ship.throttles()
	var out: Array[float] = []
	for i in mini(all.size(), ship._thrusters.size()):
		if not ship._thrusters[i].type in Parts.PIPE_ONLY:
			out.append(all[i])
	return out


## Cold gas thrusters only hiss, one sound for all those of a ship.
func _follow_gas(ship: Ship) -> void:
	var all := ship.throttles()
	var sum := 0.0
	var at := Vector3.ZERO
	for i in mini(all.size(), ship._thrusters.size()):
		if ship._thrusters[i].type in Parts.PIPE_ONLY:
			sum += all[i]
			at += ship._thrusters[i].center() * all[i]
	if not ship.has_meta("gas"):
		if sum <= 0.0:
			return
		ship.set_meta("gas", loop_at("jet", ship))
	var hiss: AudioStreamPlayer3D = ship.get_meta("gas")
	if sum > 0.0:
		hiss.position = at / sum
	tune(hiss, minf(sqrt(sum) * 0.5, 1.0), 1.25, ship)


## One motor for each ship with a hinge that turns, where the fastest of them is.
func _follow_hinges(ships: Array) -> void:
	for ship: Ship in ships:
		var busy := ship.hinges.busiest()
		if not ship.has_meta("motor"):
			if busy[0] == 0.0:
				continue
			ship.set_meta("motor", loop_at("servo", ship))
		var motor: AudioStreamPlayer3D = ship.get_meta("motor")
		if busy[0] > 0.0:
			motor.position = busy[1]
		tune(motor, pow(busy[0], 0.6), 0.55 + 0.7 * busy[0], ship)


func _make_engine(ship: Ship) -> Dictionary:
	var node := Node3D.new()
	var players: Array[AudioStreamPlayer3D] = []
	for sound: String in ["engine_low", "engine_mid", "engine_high", "ignite"]:
		var p := AudioStreamPlayer3D.new()
		p.stream = stream(sound)
		_shape(p)
		node.add_child(p)
		players.append(p)
	ship.add_child(node)
	return {"node": node, "loops": players.slice(0, 3), "ignite": players[3], "burn": 0.0, "count": 0.0}


## How loud the structure hums at a load, where 1.0 breaks. Every percent above 90 adds as much.
static func strain_gain(load: float) -> float:
	if load < STRAIN_FROM:
		return 0.0
	return db_to_linear(lerpf(STRAIN_QUIET, STRAIN_LOUD, clampf(inverse_lerp(STRAIN_FROM, 1.0, load), 0.0, 1.0)))


## The structure of the ship you are on hums when it is close to breaking: a warning that it
## is overloaded, damaged or badly built. A single knock is too short to set it off.
func _follow_strain(delta: float) -> void:
	var load := minf(_touched.stress, 1.0) if _touched else 0.0
	_strain = lerpf(_strain, load, 1.0 - exp(-delta * (6.0 if load > _strain else 4.0)))
	_loops.strain.pitch_scale = lerpf(0.97, 1.03, clampf(inverse_lerp(STRAIN_FROM, 1.0, _strain), 0.0, 1.0))
	_loud("strain", lerpf(_faded.get("strain", 0.0), strain_gain(_strain), 1.0 - exp(-delta * 12.0)))


## Metal groans while the ship you are on carries a lot, more often as it gets worse.
func _follow_stress(delta: float) -> void:
	_tension = maxf(_touched.stress if _touched else 0.0, _tension - delta * 0.5)
	_creak_wait -= delta
	if level("creak") <= 0.0 or _touched == null or _tension < 0.3 or _creak_wait > 0.0:
		return
	var worry := clampf(inverse_lerp(0.3, 1.0, _tension), 0.0, 1.0)
	_creak_wait = lerpf(6.0, 1.1, worry) * randf_range(0.7, 1.3)
	var part: Part = _touched.parts.pick_random()
	if part:
		play("creak", _touched.to_global(part.center()), _touched, lerpf(-11.0, 1.0, worry), randf_range(0.8, 1.15))


func _follow_suit(delta: float, astronaut: Astronaut) -> void:
	_blend("cabin", -20.0 if _touched and _touched.has_type("core") else -80.0, delta, 5.0)
	# Cold gas: it swells up gently, without a bang, and stops almost at once.
	var on := astronaut.jetting > 0
	_jet_fade = move_toward(_jet_fade, 1.0 if on else 0.0, delta / (0.3 if on else 0.04))
	if on:
		_jet_more = lerpf(_jet_more, 1.0 + 0.2 * (mini(astronaut.jetting, 3) - 1), 1.0 - exp(-delta / 0.1))
	_loud("jet", sin(_jet_fade * PI / 2.0) ** 2 * db_to_linear(-13.1) * _jet_more)
	if astronaut.grounded and not astronaut.seated():
		_walked += astronaut.relative_speed * delta
		if not _was_grounded:
			play_close("step", -2.0, 0.85)
			_walked = 0.0
		elif _walked > STRIDE:
			_walked = fmod(_walked, STRIDE)
			play_close("step", -7.0)
	_was_grounded = astronaut.grounded or astronaut.seated()
