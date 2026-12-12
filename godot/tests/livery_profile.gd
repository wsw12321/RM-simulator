extends SceneTree

const Profile := preload("res://garage/livery_profile.gd")
var failures: Array[String] = []
var checks := 0

func _init() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error("LIVERY_PROFILE: " + message)

func _run() -> void:
	var folder := "user://livery-profile-qa-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var absolute := ProjectSettings.globalize_path(folder)
	if DirAccess.make_dir_absolute(absolute) != OK:
		push_error("LIVERY_PROFILE: cannot create isolated fixture directory")
		quit(1)
		return
	var path := folder.path_join("profile.cfg")
	_check(Profile.FILE_PATH == "user://pitwall_livery.cfg", "livery is stored apart from driving records and language settings")
	_check(Profile.IDS == ["factory", "ivory", "graphite"], "the set of supported IDs is explicit and stable")
	_check(Profile.load_id(path) == "factory", "missing file defaults to factory")
	_check(not FileAccess.file_exists(path), "loading a missing profile never writes a file")
	_check(Profile.save_id("invalid", path) == ERR_INVALID_PARAMETER, "unrecognized ID is rejected")
	_check(not FileAccess.file_exists(path), "rejected invalid ID never creates a file")
	_check(Profile.save_id("ivory", path) == OK and Profile.load_id(path) == "ivory", "first explicit save round-trips")
	var config := ConfigFile.new()
	_check(config.load(path) == OK, "saved profile is a native ConfigFile")
	config.set_value(Profile.SECTION, "extra", 42)
	config.set_value("unrelated", "marker", "keep")
	config.set_value(Profile.SECTION, Profile.KEY, "unknown")
	_check(config.save(path) == OK, "unknown-ID fixture saves")
	var before := FileAccess.get_file_as_bytes(path)
	_check(Profile.load_id(path) == "factory", "unsupported stored ID falls back safely")
	_check(FileAccess.get_file_as_bytes(path) == before, "fallback never silently rewrites stored data")
	_check(Profile.save_id("IVORY", path) == ERR_INVALID_PARAMETER, "IDs are case-sensitive")
	_check(FileAccess.get_file_as_bytes(path) == before, "rejected choice leaves exact file bytes untouched")
	_check(Profile.save_id("graphite", path) == OK and Profile.load_id(path) == "graphite", "native replace persists second choice")
	config = ConfigFile.new()
	_check(config.load(path) == OK and config.get_value(Profile.SECTION, "extra", -1) == 42, "changing livery preserves other keys in its section")
	_check(config.get_value("unrelated", "marker", "") == "keep", "changing livery preserves other sections")
	before = FileAccess.get_file_as_bytes(path)
	_check(Profile.save_id("graphite", path) == OK and FileAccess.get_file_as_bytes(path) == before, "duplicate Apply does not rewrite an unchanged profile")
	config.set_value(Profile.SECTION, Profile.KEY, ["ivory"])
	_check(config.save(path) == OK and Profile.load_id(path) == "factory", "wrong-type ID falls back without coercion")
	_check(Profile.save_id("factory", path) == OK and Profile.load_id(path) == "factory", "explicit factory is storable")
	config = ConfigFile.new()
	_check(config.load(path) == OK and config.get_value(Profile.SECTION, Profile.KEY, null) == "factory", "explicit factory replaces the invalid value in storage")
	_check(Profile.save_id("ivory", folder.path_join("missing/subfolder/profile.cfg")) != OK, "write failure is returned to Apply caller")
	_check(DirAccess.get_files_at(absolute) == PackedStringArray(["profile.cfg"]), "staging leaves no temp files")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_check(DirAccess.remove_absolute(absolute) == OK, "isolated fixture cleanup succeeds")
	if failures.is_empty():
		print("GODOT_LIVERY_PROFILE_OK checks=%d" % checks)
		quit(0)
	else:
		print("GODOT_LIVERY_PROFILE_FAIL checks=%d failures=%d" % [checks, failures.size()])
		quit(1)
