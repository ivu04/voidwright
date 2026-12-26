extends CanvasLayer
## The first thing on screen: a ship that is sketched line by line while the game loads behind it.
## It stays until the sketch is done and the game is ready, whichever is later, and then fades.
## `icon.png` and `icon.ico` show the same ship: see `textures/make_icon.py`.

const GAME := "res://main.tscn"
const DRAW_TIME := 0.9
const FADE_TIME := 0.25
const BACK := Color(0.030, 0.045, 0.068) # also application/boot_splash/bg_color
const FONT := preload("res://fonts/BarlowSemiCondensed-SemiBold.ttf")
const INK := Color(0.90, 0.93, 0.96)
const FAINT := Color(0.58, 0.72, 0.85, 0.5)
const AMBER := Color(1.0, 0.76, 0.22)

## The right half of the ship from above, nose up. The left half is its mirror image.
const HULL: Array[Vector2] = [Vector2(0, -1), Vector2(0.13, -0.74), Vector2(0.2, -0.32), Vector2(0.2, -0.06),
	Vector2(0.74, 0.34), Vector2(0.74, 0.6), Vector2(0.22, 0.5), Vector2(0.27, 0.74), Vector2(0, 0.74)]
const GLASS: Array[Vector2] = [Vector2(0, -0.64), Vector2(0.075, -0.42), Vector2(0.075, -0.24), Vector2(0, -0.16)]
const GUN: Array[Vector2] = [Vector2(0.74, 0.34), Vector2(0.74, 0.02)]
const RIB: Array[Vector2] = [Vector2(0.2, -0.06), Vector2(0.22, 0.5)]
const FLAME: Array[Vector2] = [Vector2(0.15, 0.82), Vector2(0, 1.12)]

var _page := Control.new()
var _time := 0.0
var _done := false


func _ready() -> void:
	Options.load_all() # before anything is drawn, for who plays in a window
	get_window().title = "Voidwright " + Options.version()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.draw.connect(_sketch)
	add_child(_page)
	ResourceLoader.load_threaded_request(GAME)


func _process(delta: float) -> void:
	_time += minf(delta, 0.05)
	_page.queue_redraw()
	if _done or _time < DRAW_TIME:
		return
	if ResourceLoader.load_threaded_get_status(GAME) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	_done = true
	_open_game()


func _open_game() -> void:
	var game: Node = (ResourceLoader.load_threaded_get(GAME) as PackedScene).instantiate()
	var tree := get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	# The first frames of the game are slow, so they pass behind the sketch.
	for i in 3:
		await tree.process_frame
	var fade := create_tween()
	fade.tween_property(_page, "modulate:a", 0.0, FADE_TIME)
	fade.tween_callback(queue_free)


func _sketch() -> void:
	var size := _page.size
	_page.draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var middle := Vector2(size.x * 0.5, size.y * 0.43)
	var scale := size.y * 0.2
	var drawn := clampf(_time / DRAW_TIME, 0.0, 1.0)
	for side: float in [1.0, -1.0]:
		var place := Transform2D(0.0, Vector2(side, 1.0) * scale, 0.0, middle)
		_stroke(place, RIB, clampf(drawn * 2.5 - 1.2, 0.0, 1.0), FAINT, 2.0)
		_stroke(place, GUN, clampf(drawn * 2.5 - 1.2, 0.0, 1.0), INK, 3.0)
		_stroke(place, HULL, clampf(drawn * 1.6, 0.0, 1.0), INK, 3.0)
		_stroke(place, GLASS, clampf(drawn * 2.5 - 1.0, 0.0, 1.0), AMBER, 3.0)
		_stroke(place, FLAME, clampf(drawn * 5.0 - 4.0, 0.0, 1.0), AMBER, 3.0)
	var title := "VOIDWRIGHT"
	var letters := int(size.y * 0.05)
	var width := FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	_page.draw_string(FONT, Vector2(middle.x - width * 0.5, size.y * 0.78), title, HORIZONTAL_ALIGNMENT_LEFT, -1, letters,
		Color(INK, clampf(drawn * 2.0, 0.0, 1.0)))
	var line := Vector2(size.y * 0.13, 0.0)
	var left := Vector2(middle.x, size.y * 0.81) - line
	_page.draw_line(left, left + line * 2.0, Color(FAINT, 0.25), 2.0)
	_page.draw_line(left, left + line * 2.0 * drawn, AMBER, 2.0)


## The first `share` of a line through `points`.
func _stroke(place: Transform2D, points: Array[Vector2], share: float, color: Color, width: float) -> void:
	var total := 0.0
	for i in points.size() - 1:
		total += points[i].distance_to(points[i + 1])
	var left := total * share
	if left <= 0.0:
		return
	var path := PackedVector2Array([place * points[0]])
	for i in points.size() - 1:
		var length := points[i].distance_to(points[i + 1])
		path.append(place * points[i].lerp(points[i + 1], minf(left / length, 1.0)))
		left -= length
		if left <= 0.0:
			break
	_page.draw_polyline(path, color, width, true)
