extends RefCounted
## Local-only, no network and no match/replay data. Failed saves never destroy a record.
const FILE_PATH := "user://driving_trial_records.cfg"
var path: String
var records: Dictionary = {}

func _init(file_path: String = FILE_PATH) -> void:
	path = file_path
	load_records()

func load_records() -> void:
	records.clear()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for section in cfg.get_sections():
		var value: Variant = cfg.get_value(section, "best_seconds", -1.0)
		if (value is float or value is int) and is_finite(float(value)) and float(value) > 0.0:
			records[section] = float(value)

func best(course_id: String) -> float:
	return float(records.get(course_id, 0.0))

func consider(course_id: String, seconds: float) -> Dictionary:
	if course_id.is_empty() or not is_finite(seconds) or seconds <= 0.0:
		return {"improved": false, "saved": false}
	var previous := best(course_id)
	if previous > 0.0 and seconds >= previous:
		return {"improved": false, "saved": true}
	var cfg := ConfigFile.new()
	for key in records:
		cfg.set_value(key, "best_seconds", records[key])
	cfg.set_value(course_id, "best_seconds", seconds)
	var temp_path := path + ".tmp"
	if cfg.save(temp_path) != OK:
		return {"improved": true, "saved": false}
	var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(path))
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
		return {"improved": true, "saved": false}
	records[course_id] = seconds
	return {"improved": true, "saved": true}
