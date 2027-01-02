class_name Store
extends RefCounted
## Keeps the save files: one JSON file per thing, in one folder.
## What cannot be read is put aside, never trusted and never thrown away.

var folder: String

## `where` is the folder the files live in. The game uses "user://".
func _init(where: String = "user://") -> void:
	folder = where if where.ends_with("/") else where + "/"
	DirAccess.make_dir_recursive_absolute(folder)

func path(name: String) -> String:
	return "%sundercroft-%s.json" % [folder, name]

## The text of a file, or null if there is none.
func text(name: String) -> Variant:
	return FileAccess.get_file_as_string(path(name)) if FileAccess.file_exists(path(name)) else null

## { value, damaged }: what a file holds (a dictionary or a list), or null. A file that is not JSON is put aside.
func read(name: String) -> Dictionary:
	var found: Variant = text(name)
	if found == null:
		return {"value": null, "damaged": false}
	var value: Variant = Core.from_json(found)
	if typeof(value) in [TYPE_DICTIONARY, TYPE_ARRAY]:
		return {"value": value, "damaged": false}
	set_aside(name)
	return {"value": null, "damaged": true}

## Moves a file out of the way, keeping it as undercroft-<name>-unreadable.json.
func set_aside(name: String) -> void:
	if FileAccess.file_exists(path(name)):
		DirAccess.rename_absolute(path(name), path(name + "-unreadable"))

## Writes a file whole: to a spare file first, which then takes the place of the old one.
func save(value: Variant, name: String) -> bool:
	return write_text(Core.to_json(value), name)

func write_text(content: String, name: String) -> bool:
	var spare := path(name) + ".tmp"
	var file := FileAccess.open(spare, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(content)
	file.close()
	return DirAccess.rename_absolute(spare, path(name)) == OK

func remove(name: String) -> void:
	if FileAccess.file_exists(path(name)):
		DirAccess.remove_absolute(path(name))
