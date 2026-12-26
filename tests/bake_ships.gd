extends SceneTree
## Builds the ships of the factions and those a player begins with once, and puts them in ships/, so that the game can load
## them quickly. Run after a change to one of them, and then --import:
## godot --headless --path . -s tests/bake_ships.gd


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("res://ships")
	for awake: bool in [true, false]: # the ships have people in them, so these come first
		ResourceSaver.save(Crew.build(awake), Crew.baked(awake), ResourceSaver.FLAG_COMPRESS)
	for i in Starters.NAMES.size() + 1:
		var last := i == Starters.NAMES.size() # the drone of the Meridian
		var ship := CapitalShip.drone() if last else WhiteShips.build(i)
		var out := FileAccess.open(CapitalShip.DRONE if last else Starters.baked(i), FileAccess.WRITE)
		out.store_string(JSON.stringify(ship.to_blueprint()))
		out.close()
		print("%s: %d parts" % ["Drone" if last else Starters.NAMES[i], ship.parts.size()])
		ship.free()
	for side: String in Factions.SIDES:
		for kind: String in Factions.KINDS:
			var ship := Factions.build(side, kind)
			var file := Factions.baked(side, kind)
			var out := FileAccess.open(file + ".json", FileAccess.WRITE)
			out.store_string(JSON.stringify(ship.to_blueprint()))
			out.close()
			var lines := Lines.mesh(ship.lines)
			var looks := []
			for look: String in Lines.RADIUS.keys().filter(func(k: String) -> bool: return ship.lines.any(func(l: Dictionary) -> bool: return l.kind == k)).map(func(k: String) -> String: return Lines.LOOK[k]):
				looks += [look, "a_dark"]
			for i in lines.get_surface_count():
				lines.surface_set_material(i, null) # set again when it is loaded, by its name
				lines.surface_set_name(i, looks[i])
			var failed := ResourceSaver.save(lines, file + ".res", ResourceSaver.FLAG_COMPRESS)
			print("%s %s: %d parts%s" % [side, kind, ship.parts.size(), ", NOT SAVED" if failed else ""])
			ship.free()
	quit()
