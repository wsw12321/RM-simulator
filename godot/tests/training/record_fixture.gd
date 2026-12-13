extends RefCounted
## Inspect or remove an isolated test profile and its saved updates.
const Records := preload("res://training/trial_records.gd")

static func snapshot(profile: String) -> Dictionary:
	var contents: Dictionary = {}
	_snapshot_path(profile, contents)
	_snapshot_path(profile + Records.UPDATES_SUFFIX, contents)
	return contents

static func _snapshot_path(path: String, contents: Dictionary) -> void:
	if FileAccess.file_exists(path):
		contents[path] = FileAccess.get_file_as_bytes(path)
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	contents[path] = true
	for entry in directory.get_files() + directory.get_directories():
		_snapshot_path(path.path_join(entry), contents)

static func remove(profile: String) -> void:
	DirAccess.remove_absolute(profile)
	remove_tree(profile + Records.UPDATES_SUFFIX)

static func remove_tree(path: String) -> void:
	var directory := DirAccess.open(path)
	if directory != null:
		for file in directory.get_files():
			DirAccess.remove_absolute(path.path_join(file))
		for entry in directory.get_directories():
			remove_tree(path.path_join(entry))
	DirAccess.remove_absolute(path)
