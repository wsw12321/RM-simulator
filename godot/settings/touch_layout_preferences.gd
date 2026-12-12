extends RefCounted
## Isolated local preference for the live match; no change to other controls.
const FILE_PATH := "user://pitwall_touch_layout.cfg"
const SECTION := "match_touch"
const KEY := "left_handed"

static func defaults() -> Dictionary:
	return {KEY: false}

static func read(path: String = FILE_PATH) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) == OK:
		var value: Variant = config.get_value(SECTION, KEY, false)
		if typeof(value) == TYPE_BOOL:
			return {KEY: value}
	return defaults()

static func save(snapshot: Dictionary, path: String = FILE_PATH) -> Error:
	if snapshot.size() != 1 or not snapshot.has(KEY) or typeof(snapshot[KEY]) != TYPE_BOOL:
		return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	var loaded := config.load(path)
	# Refuse to replace a malformed or unreadable existing profile.
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
		return loaded
	if loaded == OK and config.has_section_key(SECTION, KEY):
		var value: Variant = config.get_value(SECTION, KEY)
		if typeof(value) == TYPE_BOOL and value == snapshot[KEY]:
			return OK
	config.set_value(SECTION, KEY, snapshot[KEY])
	var target := ProjectSettings.globalize_path(path)
	var staged := "%s.%d.%d.tmp" % [target, OS.get_process_id(), Time.get_ticks_usec()]
	var error := config.save(staged)
	if error == OK:
		error = DirAccess.rename_absolute(staged, target)
	if error != OK and FileAccess.file_exists(staged):
		DirAccess.remove_absolute(staged)
	return error
