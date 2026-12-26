extends SceneTree
## Pictures of a storage room. Run with: godot --fixed-fps 60 --path . -s tests/play_storage.gd -- <output folder> [npc_1]

var main: Node
var folder := ""
var a: Astronaut
var room: StorageRoom


func shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_jpg(folder.path_join(name + ".jpg"), 0.9)
	RenderingServer.render_loop_enabled = false


func steps(n: int) -> void:
	for i in n:
		await physics_frame


## Stands at a place in the room and looks at another.
func look(from: Vector3, at: Vector3) -> void:
	a.enter_world(room.to_global(from), room.to_global(at), room.global_basis.y)
	await steps(3)


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	var id: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else "npc_1"
	main = load("res://main.tscn").instantiate()
	main.menu_first = false
	main.suit_file = folder.path_join("suit.json")
	main.survival.file = folder.path_join("survival-pictures.json")
	root.add_child(main)
	a = main.flight.astronaut
	for i in 20:
		await process_frame
	RenderingServer.render_loop_enabled = false
	main.start_survival()
	var s: Survival = main.survival
	for r in s.rooms:
		if r.id == id:
			room = r
	if room == null: # there are no other stations yet: at the home one
		room = StorageRoom.new(id)
		s.add_room(room, s.station.global_transform * Transform3D(Basis(Vector3.UP, PI), StorageRoom.PLACE))
		room.from_data(null)
	await steps(10)
	a.boots = false
	a._airtime = 1e9
	main.hud.visible = false
	await look(Vector3(14, 3.5, 11), Vector3(7.5, 1.5, 0))
	await shot(id + "-outside")
	await look(Vector3(7.8, 1.0, 3.5), Vector3(7.0, 1.4, -4))
	await shot(id + "-door")
	await look(Vector3(9.4, 1.2, -1.3), Vector3(3.0, 0.9, -5.0))
	await shot(id + "-room")
	await look(Vector3(5.2, 1.1, -3.6), Vector3(10.8, 1.5, -3.9))
	await shot(id + "-vault-door")
	await look(Vector3(4.2, 1.2, -5.2), Vector3(3.8, 0.5, -6.8))
	room.show_open(room.boxes[0])
	await steps(40)
	await shot(id + "-case")
	await look(Vector3(2.6, 1.0, -2.7), Vector3(0.9, 1.1, -2.7))
	room.show_open(room.boxes[4])
	await steps(40)
	await shot(id + "-locker")
	room.show_open(null)
	room.unlock()
	await steps(150)
	await look(Vector3(8.6, 1.1, -3.4), Vector3(12.8, 1.1, -4.0))
	await shot(id + "-vault-open")
	await look(Vector3(12.6, 1.2, -4.4), Vector3(14.8, 0.6, -5.1))
	room.show_open(room.boxes[6])
	await steps(40)
	await shot(id + "-vault")
	main.flight.opened_chest.emit(room.boxes[6], [room.boxes[6].store] as Array[Inventory])
	for i in 6:
		await process_frame
	await shot(id + "-screen")
	quit()
