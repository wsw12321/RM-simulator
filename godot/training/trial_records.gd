extends RefCounted
## Versioned, local-only; replace atomically so failed saves never destroy a record.
const GhostPath := preload("res://training/trial_ghost_path.gd")
const Courses := preload("res://training/trial_courses.gd")
const FILE_PATH := "user://driving_trial_records.cfg"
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
	records.clear()
	ghost_enabled = false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_FILE_BYTES:
		return
	file.close()
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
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
	if enabled == ghost_enabled:
		return true
	if not _write(records, enabled):
		return false
	ghost_enabled = enabled
	return true

func consider(course_id: String, seconds: float, raw_splits: Variant = null, raw_samples: Variant = null) -> Dictionary:
	if not gate_counts.has(course_id) or not qualifies(seconds):
		return {"improved": false, "saved": false}
	var previous := best(course_id)
	if previous > 0.0 and score_ms(seconds) >= score_ms(previous):
		return {"improved": false, "saved": true}
	var staged := records.duplicate(true)
	staged[course_id] = {
		"seconds": seconds,
		"splits": validated_splits(raw_splits, gate_counts[course_id], seconds),
		"samples": GhostPath.validated(raw_samples, seconds),
	}
	if not _write(staged, ghost_enabled):
		return {"improved": true, "saved": false}
	records = staged
	return {"improved": true, "saved": true}

static func qualifies(seconds: float) -> bool:
	return is_finite(seconds) and seconds > 0.0 and seconds <= MAX_RECORD_SECONDS

static func score_ms(seconds: float) -> int:
	# Fixed-step addition and config round trips can differ at sub-nanosecond
	# precision. Rank to the same resolution as the debrief; keep raw ghost times.
	return roundi(seconds * 1000.0)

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

func _write(values: Dictionary, enabled: bool) -> bool:
	var cfg := ConfigFile.new()
	cfg.set_value(SETTINGS, "ghost_enabled", enabled)
	for key in values:
		var record: Dictionary = values[key]
		cfg.set_value(key, "best_seconds", record.seconds)
		if not record.splits.is_empty():
			cfg.set_value(key, "split_seconds", record.splits)
		if not record.samples.is_empty():
			cfg.set_value(key, "sample_version", GhostPath.VERSION)
			cfg.set_value(key, "sample_rate_hz", GhostPath.SAMPLE_HZ)
			cfg.set_value(key, "pose_samples", record.samples)
	var temp_path := "%s.%d.tmp" % [path, OS.get_process_id()]
	if cfg.save(temp_path) != OK:
		return false
	var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(path))
	if error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))
		return false
	return true
