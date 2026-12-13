extends RefCounted
## Local trial records installed independently by course and millisecond rank.
const GhostPath := preload("res://training/trial_ghost_path.gd")
const Courses := preload("res://training/trial_courses.gd")
const Score := preload("res://training/trial_score.gd")
const FILE_PATH := "user://driving_trial_records.cfg"
const UPDATES_SUFFIX := ".d"
const RESULT_FILE := "record.cfg"
const PREFERENCES_FILE := "preferences.cfg"
const SETTINGS := "settings"
const MAX_FILE_BYTES := 512 * 1024
const MAX_RECORD_SECONDS := 86400.0
var path: String
var records: Dictionary = {}
var ghost_enabled := false
var gate_counts: Dictionary = {}

func _init(file_path: String = FILE_PATH) -> void:
	path = file_path
	for course in Courses.all():
		gate_counts[course.id] = course.gates.size()
	load_records()

func load_records() -> void:
	var legacy := _read_config(path)
	records.clear()
	ghost_enabled = false
	if legacy != null:
		_read_ghost_preference(legacy)
		for course_id in gate_counts:
			var record := _read_record(legacy, course_id)
			if not record.is_empty():
				records[course_id] = record
	var updates := DirAccess.open(_updates_path())
	if updates == null:
		return
	var directory := updates.get_current_dir()
	var preferences := _read_config(directory.path_join(PREFERENCES_FILE))
	if preferences != null:
		_read_ghost_preference(preferences)
	if _read_updates(updates):
		_read_updates(updates)

func _read_updates(updates: DirAccess) -> bool:
	var directory := updates.get_current_dir()
	var missing := false
	# Directory names sort by score within a course. Skip all ranks that
	# cannot beat a verified record, including ties with the legacy file.
	for entry in updates.get_directories():
		var course_id := entry.get_slice(".", 0)
		if not gate_counts.has(course_id):
			continue
		var rank := _entry_rank(entry, course_id)
		var current := Score.milliseconds(best(course_id))
		if rank <= 0 or (current > 0 and rank >= current) or updates.is_link(entry):
			continue
		var result_path := directory.path_join(entry).path_join(RESULT_FILE)
		var cfg := _read_config(result_path)
		if cfg == null:
			missing = missing or not FileAccess.file_exists(result_path)
			continue
		var record := _read_record(cfg, course_id)
		if not record.is_empty() and Score.milliseconds(record.seconds) == rank:
			records[course_id] = record
	# A faster concurrent writer may prune a path from this listing.
	return missing

static func _read_config(file_path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return null
	var bytes := file.get_length()
	if bytes == 0 or bytes > MAX_FILE_BYTES:
		return null
	var contents := file.get_buffer(bytes)
	if contents.size() != bytes or cfg.parse(contents.get_string_from_utf8()) != OK:
		return null
	return cfg

func _read_ghost_preference(cfg: ConfigFile) -> void:
	if cfg.has_section_key(SETTINGS, "ghost_enabled"):
		var enabled: Variant = cfg.get_value(SETTINGS, "ghost_enabled")
		if enabled is bool:
			ghost_enabled = enabled

func _read_record(cfg: ConfigFile, course_id: String) -> Dictionary:
	if not cfg.has_section_key(course_id, "best_seconds"):
		return {}
	var value: Variant = cfg.get_value(course_id, "best_seconds")
	if not (value is float or value is int) or not qualifies(float(value)):
		return {}
	var seconds := float(value)
	var splits := validated_splits(cfg.get_value(course_id, "split_seconds", PackedFloat64Array()), gate_counts[course_id], seconds)
	var samples := PackedFloat32Array()
	var version: Variant = cfg.get_value(course_id, "sample_version", 0)
	var sample_rate: Variant = cfg.get_value(course_id, "sample_rate_hz", 0)
	if version is int and version == GhostPath.VERSION and sample_rate is int and sample_rate == GhostPath.SAMPLE_HZ:
		samples = GhostPath.validated(cfg.get_value(course_id, "pose_samples", PackedFloat32Array()), seconds)
	return {"seconds": seconds, "splits": splits, "samples": samples}

func best(course_id: String) -> float:
	return float(records.get(course_id, {}).get("seconds", 0.0))

func best_splits(course_id: String) -> PackedFloat64Array:
	return records.get(course_id, {}).get("splits", PackedFloat64Array())

func best_ghost(course_id: String) -> PackedFloat32Array:
	return records.get(course_id, {}).get("samples", PackedFloat32Array())

func set_ghost_enabled(enabled: bool) -> bool:
	load_records()
	if enabled == ghost_enabled:
		return true
	var directory := _ensure_updates_dir()
	if directory.is_empty():
		return false
	var cfg := ConfigFile.new()
	cfg.set_value(SETTINGS, "ghost_enabled", enabled)
	var staged := directory.path_join(_stage_name())
	var target := directory.path_join(PREFERENCES_FILE)
	if not _write_staged(cfg, staged) or DirAccess.rename_absolute(staged, target) != OK:
		DirAccess.remove_absolute(staged)
		return false
	ghost_enabled = enabled
	return true

func consider(course_id: String, seconds: float, raw_splits: Variant = null, raw_samples: Variant = null) -> Dictionary:
	if not gate_counts.has(course_id) or not qualifies(seconds):
		return {"improved": false, "saved": false}
	load_records()
	var rank := Score.milliseconds(seconds)
	var previous := Score.milliseconds(best(course_id))
	if previous > 0 and rank >= previous:
		return {"improved": false, "saved": true}
	var directory := _ensure_updates_dir()
	if directory.is_empty():
		return {"improved": true, "saved": false}
	var cfg := ConfigFile.new()
	var ranked_seconds := rank / 1000.0
	cfg.set_value(course_id, "best_seconds", ranked_seconds)
	var splits := validated_splits(raw_splits, gate_counts[course_id], ranked_seconds)
	var samples := GhostPath.validated(raw_samples, ranked_seconds)
	if not splits.is_empty():
		cfg.set_value(course_id, "split_seconds", splits)
	if not samples.is_empty():
		cfg.set_value(course_id, "sample_version", GhostPath.VERSION)
		cfg.set_value(course_id, "sample_rate_hz", GhostPath.SAMPLE_HZ)
		cfg.set_value(course_id, "pose_samples", samples)
	var staged := directory.path_join(_stage_name())
	if DirAccess.make_dir_absolute(staged) != OK:
		return {"improved": true, "saved": false}
	var target := directory.path_join("%s.%08d" % [course_id, rank])
	var published := _write_staged(cfg, staged.path_join(RESULT_FILE)) and _commit_record(staged, target)
	if not published:
		_remove_entry(staged)
	load_records()
	var winner := Score.milliseconds(best(course_id))
	if winner > 0 and winner <= rank:
		if published:
			_prune_slower(directory, course_id, winner)
		return {"improved": published and winner == rank, "saved": true}
	return {"improved": true, "saved": false}

func _updates_path() -> String:
	return ProjectSettings.globalize_path(path + UPDATES_SUFFIX)

func _ensure_updates_dir() -> String:
	var directory := _updates_path()
	if DirAccess.make_dir_absolute(directory) == OK or DirAccess.dir_exists_absolute(directory):
		return directory
	return ""

static func _stage_name() -> String:
	return "pending-%d-%s" % [OS.get_process_id(), Crypto.new().generate_random_bytes(12).hex_encode()]

func _commit_record(staged: String, target: String) -> bool:
	# A nonempty directory cannot replace another nonempty directory.
	# Scores at the same millisecond rank keep the first committed payload.
	return DirAccess.rename_absolute(staged, target) == OK

static func _entry_rank(entry: String, course_id: String) -> int:
	var prefix := course_id + "."
	if not entry.begins_with(prefix):
		return -1
	var suffix := entry.trim_prefix(prefix)
	if suffix.length() != 8 or not suffix.is_valid_int():
		return -1
	var rank := suffix.to_int()
	return rank if rank > 0 and "%08d" % rank == suffix else -1

static func _prune_slower(directory: String, course_id: String, winner: int) -> void:
	var updates := DirAccess.open(directory)
	if updates == null:
		return
	for entry in updates.get_directories():
		if _entry_rank(entry, course_id) > winner and not updates.is_link(entry):
			_remove_entry(directory.path_join(entry))

static func _remove_entry(directory: String) -> void:
	DirAccess.remove_absolute(directory.path_join(RESULT_FILE))
	DirAccess.remove_absolute(directory)

static func qualifies(seconds: float) -> bool:
	return is_finite(seconds) and seconds > 0.0 and seconds <= MAX_RECORD_SECONDS and Score.milliseconds(seconds) > 0

static func validated_splits(raw: Variant, gate_count: int, seconds: float) -> PackedFloat64Array:
	if not raw is PackedFloat64Array and not raw is Array:
		return PackedFloat64Array()
	if raw.size() != gate_count:
		return PackedFloat64Array()
	var result := PackedFloat64Array()
	var previous := 0.0
	for value in raw:
		if not (value is int or value is float) or not is_finite(float(value)) or value <= previous:
			return PackedFloat64Array()
		previous = float(value)
		result.append(previous)
	return result if absf(previous - seconds) <= 0.001 else PackedFloat64Array()

static func _write_staged(cfg: ConfigFile, temp_path: String) -> bool:
	var contents := cfg.encode_to_text().to_utf8_buffer()
	if contents.size() > MAX_FILE_BYTES:
		return false
	var temp := FileAccess.open(temp_path, FileAccess.WRITE)
	if temp == null:
		return false
	temp.store_buffer(contents)
	temp.flush()
	temp.close()
	return FileAccess.get_file_as_bytes(temp_path) == contents
