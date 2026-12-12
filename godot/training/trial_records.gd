extends RefCounted
## Versioned, local-only; replace atomically so failed saves never destroy a record.
const GhostPath := preload("res://training/trial_ghost_path.gd")
const Courses := preload("res://training/trial_courses.gd")
const Score := preload("res://training/trial_score.gd")
const FILE_PATH := "user://driving_trial_records.cfg"
const SETTINGS := "settings"
const MAX_FILE_BYTES := 512 * 1024
const MAX_RECORD_SECONDS := 86400.0
const OPTIONAL_RECORD_KEYS := ["split_seconds", "sample_version", "sample_rate_hz", "pose_samples"]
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
	var cfg := _read_config()
	if cfg != null:
		_adopt(cfg)

func _read_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return cfg if FileAccess.get_open_error() == ERR_FILE_NOT_FOUND else null
	var bytes := file.get_length()
	if bytes == 0:
		return cfg
	if bytes > MAX_FILE_BYTES:
		return null
	var contents := file.get_buffer(bytes)
	if contents.size() != bytes or cfg.parse(contents.get_string_from_utf8()) != OK:
		return null
	return cfg

func _adopt(cfg: ConfigFile) -> void:
	records.clear()
	var enabled: Variant = cfg.get_value(SETTINGS, "ghost_enabled", false)
	ghost_enabled = enabled is bool and enabled
	for section in cfg.get_sections():
		if not gate_counts.has(section):
			continue
		var value: Variant = cfg.get_value(section, "best_seconds", -1.0)
		if not (value is float or value is int) or not qualifies(float(value)):
			continue
		var seconds := float(value)
		var splits := validated_splits(cfg.get_value(section, "split_seconds", PackedFloat64Array()), gate_counts[section], seconds)
		var samples := PackedFloat32Array()
		var version: Variant = cfg.get_value(section, "sample_version", 0)
		var sample_rate: Variant = cfg.get_value(section, "sample_rate_hz", 0)
		if version is int and version == GhostPath.VERSION and sample_rate is int and sample_rate == GhostPath.SAMPLE_HZ:
			samples = GhostPath.validated(cfg.get_value(section, "pose_samples", PackedFloat32Array()), seconds)
		records[section] = {"seconds": seconds, "splits": splits, "samples": samples}

func best(course_id: String) -> float:
	return float(records.get(course_id, {}).get("seconds", 0.0))

func best_splits(course_id: String) -> PackedFloat64Array:
	return records.get(course_id, {}).get("splits", PackedFloat64Array())

func best_ghost(course_id: String) -> PackedFloat32Array:
	return records.get(course_id, {}).get("samples", PackedFloat32Array())

func set_ghost_enabled(enabled: bool) -> bool:
	var cfg := _read_config()
	if cfg == null:
		return false
	_adopt(cfg)
	if enabled == ghost_enabled:
		return true
	cfg.set_value(SETTINGS, "ghost_enabled", enabled)
	if not _write(cfg):
		return false
	ghost_enabled = enabled
	return true

func consider(course_id: String, seconds: float, raw_splits: Variant = null, raw_samples: Variant = null) -> Dictionary:
	if not gate_counts.has(course_id) or not qualifies(seconds):
		return {"improved": false, "saved": false}
	# Refresh at the write boundary so a profile already saved by another
	# window remains the reference. Touch only the selected record's keys.
	var cfg := _read_config()
	if cfg != null:
		_adopt(cfg)
	var previous := best(course_id)
	if previous > 0.0 and Score.milliseconds(seconds) >= Score.milliseconds(previous):
		return {"improved": false, "saved": cfg != null}
	if cfg == null:
		return {"improved": true, "saved": false}
	var staged := {
		"seconds": seconds,
		"splits": validated_splits(raw_splits, gate_counts[course_id], seconds),
		"samples": GhostPath.validated(raw_samples, seconds),
	}
	cfg.set_value(course_id, "best_seconds", seconds)
	for key in OPTIONAL_RECORD_KEYS:
		if cfg.has_section_key(course_id, key):
			cfg.erase_section_key(course_id, key)
	if not staged.splits.is_empty():
		cfg.set_value(course_id, "split_seconds", staged.splits)
	if not staged.samples.is_empty():
		cfg.set_value(course_id, "sample_version", GhostPath.VERSION)
		cfg.set_value(course_id, "sample_rate_hz", GhostPath.SAMPLE_HZ)
		cfg.set_value(course_id, "pose_samples", staged.samples)
	if not _write(cfg):
		return {"improved": true, "saved": false}
	records[course_id] = staged
	return {"improved": true, "saved": true}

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

func _write(cfg: ConfigFile) -> bool:
	var contents := cfg.encode_to_text().to_utf8_buffer()
	if contents.size() > MAX_FILE_BYTES:
		return false
	var temp_path := "%s.%d.tmp" % [path, OS.get_process_id()]
	var temp := FileAccess.open(temp_path, FileAccess.WRITE)
	if temp == null:
		return false
	temp.store_buffer(contents)
	temp.flush()
	temp.close()
	if FileAccess.get_file_as_bytes(temp_path) != contents:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
		return false
	var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(path))
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
		return false
	return true
