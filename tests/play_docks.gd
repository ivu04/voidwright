extends SceneTree
## A small miner meets its mother ship, connects and hands over its ore. Saves screenshots.
## Run with: godot --fixed-fps 60 --path . -s tests/play_docks.gd -- <output folder>

const Ships := preload("res://tests/dock_ships.gd")
const AT := Vector3(0, 400, 0)

var main: Node
var folder := ""
var big: Ship
var small: Ship


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false # nobody looks until the next one
	root.get_texture().get_image().save_png(folder.path_join(name + ".png"))


func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


static func all(s: Ship, type: String) -> Array:
	return s.parts.filter(func(p: Part) -> bool: return p.type == type)


## Puts the eyes at a place on a body, looking at another.
func look(body: Node3D, eye: Vector3, at: Vector3) -> void:
	var up := body.global_basis.y
	var tilt := Basis.looking_at(body.global_basis * (at - eye), up)
	var feet := body.to_global(eye) - tilt.y * Astronaut.EYE
	main.flight.astronaut.enter_world(feet, feet - tilt.z, up)


## A picture from a camera of its own.
func from_aside(body: Node3D, eye: Vector3, at: Vector3, name: String) -> void:
	var before := root.get_camera_3d()
	var c := Camera3D.new()
	c.fov = 60.0
	c.near = 0.02
	c.far = before.far
	body.add_child(c)
	c.look_at_from_position(body.to_global(eye), body.to_global(at), body.global_basis.y)
	c.make_current()
	main.hud.visible = false
	await shot(name)
	main.hud.visible = true
	before.make_current()
	c.queue_free()


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	RenderingServer.render_loop_enabled = false
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival-%d.json" % OS.get_process_id())
	root.add_child(main)
	await frames(3)
	main.toggle_mode()
	var f: Flight = main.flight
	f.encounters.on = false
	await frames(3)
	big = Ships.mother()
	small = Ships.miner()
	f.take_in(big, Transform3D(Basis.from_euler(Vector3(0, 2.4, 0)), AT))
	var pa: Part = all(big, "dock")[0]
	var pb: Part = all(small, "dock")[0]
	var goal := big.global_transform * pa.xform * Docks.mate(0) * pb.xform.affine_inverse()
	f.take_in(small, Transform3D(goal.basis * Basis.from_euler(Vector3(0.1, 0.15, 0.1)), goal.origin + big.global_basis * Vector3(2.2, 0.3, 0.4)))
	all(small, "crate")[0].store.add("ore_iron", 330)
	all(small, "tank")[0].fuel = 700.0
	await frames(3)
	look(big, Vector3(9.5, 3.5, -7.5), Vector3(2.5, 0.0, 0.0))
	await frames(5)
	await shot("1-apart")
	f.astronaut.sit(small, all(small, "seat")[0])
	await frames(10)
	await shot("2-seat")
	f.astronaut.third_person = true
	await frames(10)
	await shot("3-outside")
	f.astronaut.third_person = false
	await key(KEY_P)
	await frames(200)
	await shot("4-connected")
	await key(KEY_G)
	await frames(80)
	main.arm.turn_to(pb)
	await frames(20)
	await shot("5-arm-screen")
	await key(KEY_G)
	await frames(60)
	f.astronaut.stand()
	look(big, Vector3(9.5, 3.5, -7.5), Vector3(2.5, 0.0, 0.0))
	await frames(5)
	await shot("6-both")
	await from_aside(big, Vector3(3.1, 1.0, -1.7), Vector3(3.0, 0.0, 0.0), "7-connector")
	f.astronaut.sit(big, all(big, "seat")[0])
	f.astronaut.third_person = true
	Input.action_press("forward")
	await frames(25)
	await from_aside(big, Vector3(9, 4, 15), Vector3(0, 0, 9), "8-engine")
	Input.action_release("forward")
	f.astronaut.third_person = false
	f.docks.release(f.docks.links[0])
	f.astronaut.stand()
	await frames(5)
	f.astronaut.sit(small, all(small, "seat")[0])
	f.astronaut.third_person = true
	Input.action_press("up")
	Input.action_press("right")
	await frames(20)
	await from_aside(small, Vector3(-2.6, 1.9, -3.6), Vector3(-0.6, 0.3, -1.2), "9-cold-gas")
	Input.action_release("up")
	Input.action_release("right")
	if FileAccess.file_exists(main.survival.file):
		DirAccess.remove_absolute(main.survival.file)
	quit()
