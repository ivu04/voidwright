class_name ShipLibrary
extends RefCounted
## Saved ships: a file and a picture for each, in user://ships.

const FOLDER := "user://ships"
const OLD_SAVE := "user://ship.json" # the only save before there was a library
const LONGEST_NAME := 40

## Newest first: {"id", "name", "saved" (unix time), "parts", "mass", "welds"}
var ships: Array[Dictionary] = []

var _folder: String


func _init(folder := FOLDER, old_save := OLD_SAVE) -> void:
	_folder = folder
	var first_time := not DirAccess.dir_exists_absolute(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	if first_time:
		_bring_in(old_save)
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".json"):
			var data := _read(file.get_basename())
			if not data.is_empty():
				ships.append(_card(file.get_basename(), data))
	_sort()


## The ship from before the library becomes its first one. Its own file stays where it is.
func _bring_in(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Array and not data.is_empty():
		_write("first", _describe("My first ship", data, FileAccess.get_modified_time(path)))


func find(id: String) -> Dictionary:
	for s in ships:
		if s.id == id:
			return s
	return {}


func blueprint(id: String) -> Array:
	return _read(id).get("ship", [])


## Saves a ship, over the one with this id if there is one. Returns its id, or "" if it failed.
func save(ship: Array, id := "") -> String:
	var known := find(id)
	if known.is_empty():
		id = "%d" % int(Time.get_unix_time_from_system() * 1000.0)
		while FileAccess.file_exists(_path(id)):
			id += "b"
	var data := _describe(known.get("name", free_name()), ship, int(Time.get_unix_time_from_system()))
	if not _write(id, data):
		return ""
	DirAccess.remove_absolute(picture_path(id)) # it shows the ship as it was
	ships.erase(known)
	ships.append(_card(id, data))
	_sort()
	return id


func rename(id: String, to: String) -> bool:
	to = to.strip_edges().left(LONGEST_NAME)
	var data := _read(id)
	if to.is_empty() or data.is_empty():
		return false
	data.name = to
	if not _write(id, data):
		return false
	find(id).name = to
	return true


## Moves a ship to the recycle bin, or deletes it where there is none.
func remove(id: String) -> void:
	for path: String in [_path(id), picture_path(id)]:
		if FileAccess.file_exists(path) and OS.move_to_trash(ProjectSettings.globalize_path(path)) != OK:
			DirAccess.remove_absolute(path)
	ships.erase(find(id))


func picture_path(id: String) -> String:
	return _folder.path_join(id + ".png")


func picture(id: String) -> Texture2D:
	var path := picture_path(id)
	var image := Image.load_from_file(path) if FileAccess.file_exists(path) else null
	if image == null or image.is_empty():
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## "Ship 1", or the first number that is not taken.
func free_name() -> String:
	var n := 1
	while ships.any(func(s: Dictionary) -> bool: return s.name == "Ship %d" % n):
		n += 1
	return "Ship %d" % n


static func _describe(name: String, ship: Array, when: int) -> Dictionary:
	var s := Ship.new()
	s.load_blueprint(ship)
	var out := {"name": name, "saved": when, "parts": s.parts.size(), "mass": s.mass, "welds": s.weld_length(), "ship": ship}
	s.free()
	return out


static func _card(id: String, data: Dictionary) -> Dictionary:
	return {"id": id, "name": str(data.get("name", "Ship")).left(LONGEST_NAME), "saved": int(data.get("saved", 0)), "parts": int(data.get("parts", 0)),
		"mass": float(data.get("mass", 0.0)), "welds": float(data.get("welds", 0.0))}


func _sort() -> void:
	ships.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.saved > b.saved if a.saved != b.saved else a.id > b.id)


func _path(id: String) -> String:
	return _folder.path_join(id + ".json")


func _read(id: String) -> Dictionary:
	var path := _path(id)
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return data if data is Dictionary and data.get("ship") is Array else {}


## Written beside the old file first, so a crash halfway never costs a ship.
func _write(id: String, data: Dictionary) -> bool:
	var fresh := _path(id) + ".new"
	var f := FileAccess.open(fresh, FileAccess.WRITE)
	if f == null:
		return false
	var done := f.store_string(JSON.stringify(data))
	f.close()
	return done and DirAccess.rename_absolute(fresh, _path(id)) == OK
