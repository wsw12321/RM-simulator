extends RefCounted
## Local match cues only, not device audio or a global mixer preference.
## Reading never creates or repairs a file; only explicit Apply writes it.
const FILE_PATH := "user://pitwall_audio.cfg"
const SECTION := "match_audio"

static func defaults() -> Dictionary:
	return {"muted": false, "volume_percent": 25}

static func read(path: String = FILE_PATH) -> Dictionary:
	var clean := defaults()
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return clean
	for key in clean:
		var value: Variant = config.get_value(SECTION, key, clean[key])
		if _valid(key, value):
			clean[key] = value
	return clean

static func save(snapshot: Dictionary, path: String = FILE_PATH) -> Error:
	var fields := defaults()
	if snapshot.size() != fields.size():
		return ERR_INVALID_PARAMETER
	for key in fields:
		if not snapshot.has(key) or not _valid(key, snapshot[key]):
			return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	var loaded := config.load(path)
	if loaded != OK and loaded != ERR_FILE_NOT_FOUND:
		return loaded
	var unchanged := loaded == OK
	for key in fields:
		var old: Variant = config.get_value(SECTION, key, null) if config.has_section_key(SECTION, key) else null
		unchanged = unchanged and _valid(key, old) and old == snapshot[key]
		config.set_value(SECTION, key, snapshot[key])
	if unchanged:
		return OK
	var target := ProjectSettings.globalize_path(path)
	var temporary := "%s.%d.%d.tmp" % [target, OS.get_process_id(), Time.get_ticks_usec()]
	var error := config.save(temporary)
	if error == OK:
		error = DirAccess.rename_absolute(temporary, target)
	if error != OK and FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)
	return error

static func _valid(key: String, value: Variant) -> bool:
	if key == "muted":
		return typeof(value) == TYPE_BOOL
	return typeof(value) == TYPE_INT and value >= 0 and value <= 100
