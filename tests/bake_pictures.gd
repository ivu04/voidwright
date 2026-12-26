extends SceneTree
## Takes the pictures of the ships that come with the game, for the start screen and the F10 menu.
## Needs a screen. Run after a change to one of those ships, and then --import:
## godot --path . -s tests/bake_pictures.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://textures/ships")
	for i in Starters.NAMES.size():
		await _take(Starters.NAMES[i].to_lower(), Starters.blueprint(i))
	for side: String in Factions.SIDES:
		for kind: String in Factions.KINDS:
			await _take("%s-%s" % [side, kind], JSON.parse_string(FileAccess.get_file_as_string(Factions.baked(side, kind) + ".json")))
	OS.kill(OS.get_process_id()) # some drivers hang at the end


func _take(name: String, blueprint: Array) -> void:
	var image := await Pictures.ship(root, blueprint)
	image.save_png("res://textures/ships/%s.png" % name)
	print(name)
