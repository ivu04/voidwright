extends SceneTree
## Pictures of the guns that swivel, from outside, from the seat, and in the parts list.
## Run with: godot --fixed-fps 60 --path . -s tests/play_swivels.gd -- <output folder>

const Yard := preload("res://tests/swivel_yard.gd")

var main: Node
var folder := ""


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	RenderingServer.render_loop_enabled = false
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.9)


func steps(n: int) -> void:
	for i in n:
		await physics_frame


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	root.add_child(main)
	Options.mouse_aim = false # these move the stick
	for i in 3:
		await process_frame
	if "yard" in OS.get_cmdline_user_args():
		await shot("shipyard")
	RenderingServer.render_loop_enabled = false
	main.toggle_mode()
	var f: Flight = main.flight
	var a := f.astronaut
	f.encounters.on = false
	await steps(5)
	var s: Ship = Yard.make(Swivel.TYPES + ["cannon"])
	f.take_in(s, Transform3D(Basis(), Vector3(0, 300, 0)))
	a.stand()
	a.enter_world(s.to_global(Vector3(3.4, 1.7, -8.4)), s.to_global(Vector3(0, 0, -5.2)), Vector3.UP)
	for i in 60:
		s.trigger = false
		s.mouse_point = s.global_position + Vector3(-50, 25, -100)
		await physics_frame
	await shot("turned")
	a.enter_world(s.to_global(Vector3(2.6, 0.9, -4.3)), s.to_global(Vector3(-0.5, 0, -5.0)), Vector3.UP)
	for i in 60:
		s.mouse_point = s.global_position + Vector3(50, 25, -100)
		await physics_frame
	await shot("joints")
	a.sit(s, s.parts.filter(func(p: Part) -> bool: return p.type == "seat")[0])
	s.weapon = "cannon_swivel"
	var foe := Factions.make("red", "fighter")
	f.take_in(foe, Transform3D(Basis(Vector3.UP, 1.2), s.global_position + Vector3(17, 9, -48)))
	for i in 40:
		s.angular_velocity = Vector3.ZERO
		f.stick = Vector2(0.52, -0.22)
		await physics_frame
	await shot("seat")
	s.weapon = "laser_swivel"
	for i in 12:
		s.angular_velocity = Vector3.ZERO
		await physics_frame
		s.trigger = true
		s.mouse_point = Swivel.pointed(f, s)
		s._shoot(1.0 / 60.0)
	await shot("laser")
	OS.kill(OS.get_process_id())
