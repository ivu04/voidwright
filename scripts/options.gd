class_name Options
extends RefCounted
## What is set in the Esc menu, apart from the sounds. Kept between games.

const LEAST := 0.2
const MOST := 3.0

static var file := "user://options.cfg"
static var mouse := 1.0 # how far the view and the stick go with the mouse
static var grit := true # the small stones that stream past in the belt, see Specks
static var haze := true # and the soft clouds there
static var mouse_aim := true # the nose of a ship follows where you look; otherwise the mouse moves a stick
static var full_screen := OS.has_feature("template") # the finished game starts that way, see also project.godot
static var v_sync := true


## The number of this version, which release.sh fills in.
static func version() -> String:
	return ProjectSettings.get_setting("application/config/version", "")


static func load_all() -> void:
	var saved := ConfigFile.new()
	if saved.load(file) != OK:
		return
	var speed: Variant = saved.get_value("mouse", "speed", 1.0)
	mouse = clampf(speed, LEAST, MOST) if speed is float or speed is int else 1.0
	mouse_aim = saved.get_value("mouse", "aim", true) == true
	grit = saved.get_value("belt", "grit", true) == true
	haze = saved.get_value("belt", "haze", true) == true
	full_screen = saved.get_value("screen", "full", full_screen) == true
	v_sync = saved.get_value("screen", "v_sync", true) == true
	var parts: Variant = saved.get_value("screen", "parts", Detail.START)
	Detail.parts = clampi(int(parts), Detail.FEWEST, Detail.MOST) if parts is float or parts is int else Detail.START
	show()


static func save() -> void:
	var out := ConfigFile.new()
	out.set_value("mouse", "speed", mouse)
	out.set_value("mouse", "aim", mouse_aim)
	out.set_value("belt", "grit", grit)
	out.set_value("belt", "haze", haze)
	out.set_value("screen", "full", full_screen)
	out.set_value("screen", "v_sync", v_sync)
	out.set_value("screen", "parts", Detail.parts)
	out.save(file)


## Puts the window as it is set.
static func show() -> void:
	var is_full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if is_full != full_screen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full_screen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v_sync else DisplayServer.VSYNC_DISABLED)
