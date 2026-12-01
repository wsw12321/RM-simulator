extends SceneTree
## Isolated user:// fixtures; never reads or writes the player's actual profile.
const Prefs := preload("res://settings/camera_preferences.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CAMERA_PREFERENCES: " + message)

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--malformed-fixture":
		_malformed_fixture(args[1])
		return
	var folder := "user://camera-preferences-qa-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var absolute := ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_absolute(absolute) != OK:
		push_error("CAMERA_PREFERENCES: could not create isolated fixture")
		quit(1)
		return
	var path := folder.path_join("profile.cfg")
	var default := {"invert_x": false, "invert_y": false, "sensitivity_percent": 100, "reduced_motion": false}
	_check(Prefs.FILE_PATH == "user://pitwall_camera.cfg" and Prefs.SECTION == "camera", "dedicated local preference file and section")
	_check(Prefs.defaults() == default, "original camera behavior is the stable default")
	var changed := Prefs.defaults()
	changed.invert_x = true
	_check(Prefs.defaults() == default, "defaults returns an independent dictionary")
	_check(Prefs.normalize({}) == default, "empty draft normalizes to defaults")
	_check(Prefs.read(path) == default and not FileAccess.file_exists(path), "missing file defaults without writing")
	var draft := {"invert_x": true, "invert_y": true, "sensitivity_percent": 175, "reduced_motion": true}
	_check(Prefs.normalize(draft) == draft and draft.sensitivity_percent == 175, "valid normalization is lossless and read-only")
	_check(Prefs.save(draft, path) == OK and Prefs.read(path) == draft, "first explicit Apply persists all fields")
	var config := ConfigFile.new()
	_check(config.load(path) == OK, "saved profile is a native ConfigFile")
	config.set_value(Prefs.SECTION, "future_key", "leave")
	config.set_value("unrelated", "locale", "zh_CN")
	_check(config.save(path) == OK, "unrelated settings fixture")
	var before := FileAccess.get_file_as_bytes(path)
	_check(Prefs.save(draft, path) == OK and FileAccess.get_file_as_bytes(path) == before, "unchanged Apply does not rewrite exact bytes")
	var second := {"invert_x": false, "invert_y": true, "sensitivity_percent": 50, "reduced_motion": false}
	_check(Prefs.save(second, path) == OK and Prefs.read(path) == second, "atomic replace changes only requested preferences")
	config = ConfigFile.new()
	_check(config.load(path) == OK and config.get_value(Prefs.SECTION, "future_key", "") == "leave", "save preserves unknown keys in camera section")
	_check(config.get_value("unrelated", "locale", "") == "zh_CN", "save preserves other sections")
	for sensitivity in Prefs.SENSITIVITY_CHOICES:
		var selection := default.duplicate()
		selection.sensitivity_percent = sensitivity
		_check(Prefs.save(selection, path) == OK and Prefs.read(path).sensitivity_percent == sensitivity, "supported exact integer sensitivity %d" % sensitivity)
	for key in ["invert_x", "invert_y", "reduced_motion"]:
		for invalid in [0, 1, 0.0, 1.0, "true", null, [], {}]:
			var bad := draft.duplicate()
			bad[key] = invalid
			var normalized: Dictionary = Prefs.normalize(bad)
			_check(normalized[key] == false and normalized.sensitivity_percent == 175, "invalid %s type falls back individually" % key)
			before = FileAccess.get_file_as_bytes(path)
			_check(Prefs.save(bad, path) == ERR_INVALID_PARAMETER and FileAccess.get_file_as_bytes(path) == before, "invalid %s save cannot alter file" % key)
	for invalid in [true, false, 50.0, 100.0, 125.0, 0, 99, 201, -50, "100", null, [], {}]:
		var bad := draft.duplicate()
		bad.sensitivity_percent = invalid
		_check(Prefs.normalize(bad).sensitivity_percent == 100 and Prefs.normalize(bad).invert_x, "invalid sensitivity falls back without coercing or discarding good fields")
		before = FileAccess.get_file_as_bytes(path)
		_check(Prefs.save(bad, path) == ERR_INVALID_PARAMETER and FileAccess.get_file_as_bytes(path) == before, "invalid sensitivity cannot alter stored bytes")
	for key in default:
		var missing := draft.duplicate()
		missing.erase(key)
		before = FileAccess.get_file_as_bytes(path)
		_check(Prefs.save(missing, path) == ERR_INVALID_PARAMETER and FileAccess.get_file_as_bytes(path) == before, "save rejects missing " + key)
	var extra := draft.duplicate()
	extra["sensitivity"] = 200
	before = FileAccess.get_file_as_bytes(path)
	_check(Prefs.save(extra, path) == ERR_INVALID_PARAMETER and FileAccess.get_file_as_bytes(path) == before, "save rejects an unknown draft key")
	_check(Prefs.normalize(extra) == draft, "normalization ignores unrelated draft keys")
	config = ConfigFile.new()
	config.set_value(Prefs.SECTION, "invert_x", "wrong")
	config.set_value(Prefs.SECTION, "invert_y", true)
	config.set_value(Prefs.SECTION, "sensitivity_percent", 100.0)
	config.set_value(Prefs.SECTION, "reduced_motion", true)
	_check(config.save(path) == OK, "incorrect Variant fixture")
	before = FileAccess.get_file_as_bytes(path)
	_check(Prefs.read(path) == {"invert_x": false, "invert_y": true, "sensitivity_percent": 100, "reduced_motion": true}, "stored fields validated independently by exact type")
	_check(FileAccess.get_file_as_bytes(path) == before, "invalid stored values are never silently repaired")
	_check(Prefs.save(default, path) == OK and Prefs.read(path) == default, "explicit defaults replace invalid camera fields")
	config = ConfigFile.new()
	config.set_value(Prefs.SECTION, "invert_x", true)
	config.set_value(Prefs.SECTION, "sensitivity_percent", 125)
	config.set_value(Prefs.SECTION, "unrecognized", 999)
	_check(config.save(path) == OK, "partial future-compatible profile fixture")
	before = FileAccess.get_file_as_bytes(path)
	_check(Prefs.read(path) == {"invert_x": true, "invert_y": false, "sensitivity_percent": 125, "reduced_motion": false}, "missing and unknown stored keys do not override known valid values")
	_check(FileAccess.get_file_as_bytes(path) == before, "partial read leaves stored bytes unchanged")
	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("[camera\ninvert_x=true\n")
	broken.close()
	before = FileAccess.get_file_as_bytes(path)
	# Godot itself logs ConfigFile parse errors. Capture the deliberate malformed
	# fixture in a child engine, not by disabling global error reporting.
	var child_output: Array = []
	var args_for_child := PackedStringArray(["--headless"])
	# Editor runs use a project directory. A standalone template rediscovers
	# its embedded PCK automatically and has no external res:// directory.
	if OS.has_feature("editor"):
		args_for_child.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args_for_child.append_array(["--script", "res://tests/camera_preferences.gd", "--", "--malformed-fixture", ProjectSettings.globalize_path(path)])
	var child_exit := OS.execute(OS.get_executable_path(), args_for_child, child_output, true)
	var child_log := "\n".join(child_output)
	_check(child_exit == 0 and child_log.contains("CAMERA_PREFERENCES_MALFORMED_OK"), "malformed read/save checks pass in isolated engine")
	_check(child_log.count("ERROR: ConfigFile parse error") == 2 and not child_log.contains("SCRIPT ERROR:") and child_log.count("ERROR:") == 2, "only the two deliberate native parse diagnostics occur")
	_check(FileAccess.get_file_as_bytes(path) == before, "malformed read and explicit Apply leave file bytes unchanged")
	_check(Prefs.read(folder) == default, "unreadable path falls back without creation")
	_check(Prefs.save(default, folder) != OK, "unreadable existing destination returns failure")
	_check(Prefs.save(default, folder.path_join("missing/child/profile.cfg")) != OK, "write failure is returned to UI")
	_check(DirAccess.get_files_at(absolute) == PackedStringArray(["profile.cfg"]), "no stale atomic temporary files remain")
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK and DirAccess.remove_absolute(absolute) == OK, "isolated fixture cleanup")
	print("GODOT_CAMERA_PREFERENCES_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _malformed_fixture(path: String) -> void:
	var before := FileAccess.get_file_as_bytes(path)
	var fallback := Prefs.read(path)
	var read_safe := fallback == Prefs.defaults() and FileAccess.get_file_as_bytes(path) == before
	var refused := Prefs.save(Prefs.defaults(), path) == ERR_PARSE_ERROR and FileAccess.get_file_as_bytes(path) == before
	if read_safe and refused:
		print("CAMERA_PREFERENCES_MALFORMED_OK")
		quit(0)
	else:
		quit(1)
