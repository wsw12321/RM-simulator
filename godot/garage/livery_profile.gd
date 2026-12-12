extends RefCounted
## Cosmetic preference only. Reading never creates or rewrites a profile.
const IDS := ["factory", "ivory", "graphite"]
const DEFAULT_ID := "factory"
const FILE_PATH := "user://pitwall_livery.cfg"
const SECTION := "livery"
const KEY := "id"

static func load_id(path: String = FILE_PATH) -> String:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return DEFAULT_ID
	var value: Variant = config.get_value(SECTION, KEY, DEFAULT_ID)
	return value if value is String and IDS.has(value) else DEFAULT_ID

static func save_id(id: String, path: String = FILE_PATH) -> Error:
	if not IDS.has(id):
		return ERR_INVALID_PARAMETER
	var config := ConfigFile.new()
	var read_error := config.load(path)
	# Never replace an existing file that cannot be read or parsed.
	if read_error != OK and read_error != ERR_FILE_NOT_FOUND:
		return read_error
	if read_error == OK:
		var existing: Variant = config.get_value(SECTION, KEY, "")
		if existing is String and existing == id:
			return OK
	config.set_value(SECTION, KEY, id)
	var temp_path := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var target := ProjectSettings.globalize_path(path)
	var staged := ProjectSettings.globalize_path(temp_path)
	var error := config.save(temp_path)
	if error == OK:
		error = DirAccess.rename_absolute(staged, target)
	if error != OK and FileAccess.file_exists(staged):
		DirAccess.remove_absolute(staged)
	return error
