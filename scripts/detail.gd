class_name Detail
extends RefCounted
## How many ship parts this PC can draw one by one, see FarShip. The time that the graphics card
## and the renderer take for a frame decides: too long and there are fewer, time to spare and
## there are more. It is kept between games, see Options.

const FEWEST := 600
const MOST := 12000
const START := 3000 # until this PC is known
const SLOW := 14.5 # milliseconds for a frame; 16.7 make 60 frames a second
const FAST := 9.5
const EVERY := 2.0 # seconds between changes
const SAVE_EVERY := 30.0

static var parts := START
static var fixed := false # for tests
static var _times: Array[float] = []
static var _changed := 0 # milliseconds
static var _saved := 0


## Called a few times each second with the parts that there are close by, and with whether some ships had to be drawn simply.
static func watch(view: Viewport, wanted: int, short: bool) -> void:
	if fixed:
		return
	var id := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(id, true)
	var card := RenderingServer.viewport_get_measured_render_time_gpu(id)
	if card <= 0.0:
		return # nothing measured yet, or nothing is drawn at all
	_times.append(maxf(card, RenderingServer.viewport_get_measured_render_time_cpu(id) + RenderingServer.get_frame_setup_time_cpu()))
	var now := Time.get_ticks_msec()
	if now - _changed < EVERY * 1000.0 or _times.size() < 4:
		return
	_changed = now
	_times.sort()
	var usual := _times[_times.size() / 2] # one hitch says nothing
	_times.clear()
	var next := after(parts, usual, wanted, short)
	if next == parts:
		return
	parts = next
	if now - _saved > SAVE_EVERY * 1000.0:
		_saved = now
		Options.save()


## The next number of parts, from the time that a frame takes.
static func after(now: int, frame: float, wanted: int, short: bool) -> int:
	if frame > SLOW and wanted > FEWEST:
		return clampi(int(mini(now, wanted) * clampf(SLOW / frame, 0.6, 0.9)), FEWEST, MOST)
	if frame < FAST and short:
		return clampi(int(now * 1.1), FEWEST, MOST)
	return now
