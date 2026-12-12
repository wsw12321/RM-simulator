extends RefCounted
## Reversible camera preferences only. Reading never creates or repairs a file.
## All fields have explicit Variant types: no float/int/bool coercion.
const FILE_PATH := "user://pitwall_camera.cfg"
const SECTION := "camera"
const SENSITIVITY_CHOICES := [50, 75, 100, 125, 150, 175, 200]

static func defaults() -> Dictionary:
	return {
		"invert_x": false,
		"invert_y": false,
		"sensitivity_percent": 100,
		"reduced_motion": false,
	}

static func normalize(snapshot: Dictionary) -> Dictionary:
	var clean := defaults()
	for key in clean:
		if snapshot.has(key) and _valid_value(key, snapshot[key]):
			clean[key] = snapshot[key]
	return clean

static func read(path: String = FILE_PATH) -> Dictionary:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return defaults()
	var snapshot: Dictionary = {}
	for key in defaults():
		if config.has_section_key(SECTION, key):
			snapshot[key] = config.get_value(SECTION, key)
	return normalize(snapshot)

static func save(snapshot: Dictionary, path: String = FILE_PATH) -> Error:
	# Save is an explicit complete Apply operation. Reject missing/unknown fields
	# rather than quietly writing defaults for a misspelled or incomplete draft.
	var expected := defaults()
	if snapshot.size() != expected.size():
		return ERR_INVALID_PARAMETER
	for key in expected:
		if not snapshot.has(key) or not _valid_value(key, snapshot[key]):
			return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	var read_error := config.load(path)
	# Refuse to overwrite an unreadable or malformed existing user profile.
	if read_error != OK and read_error != ERR_FILE_NOT_FOUND:
		return read_error
	var unchanged := read_error == OK
	for key in expected:
		if not config.has_section_key(SECTION, key):
			unchanged = false
		else:
			var old: Variant = config.get_value(SECTION, key)
			unchanged = unchanged and typeof(old) == typeof(snapshot[key]) and old == snapshot[key]
		config.set_value(SECTION, key, snapshot[key])
	if unchanged:
		return OK
	var temp_path := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var staged := ProjectSettings.globalize_path(temp_path)
	var target := ProjectSettings.globalize_path(path)
	var error := config.save(temp_path)
	if error == OK:
		error = DirAccess.rename_absolute(staged, target)
	if error != OK and FileAccess.file_exists(staged):
		DirAccess.remove_absolute(staged)
	return error

static func _valid_value(key: String, value: Variant) -> bool:
	if key == "sensitivity_percent":
		return typeof(value) == TYPE_INT and SENSITIVITY_CHOICES.has(value)
	return typeof(value) == TYPE_BOOL
