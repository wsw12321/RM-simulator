extends SceneTree
## Each round pauses two real Godot processes after they have read the same profile.
const Records := preload("res://training/trial_records.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
const Score := preload("res://training/trial_score.gd")
const SCRIPT := "res://tests/training/concurrent_records.gd"
const TIMEOUT_MS := 10000
var failures := 0
var checks := 0

class Writer extends Records:
	var ready_path: String
	var release_path: String

	func _commit_record(staged: String, target: String) -> bool:
		var ready := FileAccess.open(ready_path, FileAccess.WRITE)
		if ready == null:
			return false
		ready.close()
		var deadline := Time.get_ticks_msec() + TIMEOUT_MS
		while not FileAccess.file_exists(release_path):
			if Time.get_ticks_msec() >= deadline:
				return false
			OS.delay_msec(2)
		return super._commit_record(staged, target)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0] == "record-writer":
		_run_writer(args)
		return
	var directory := "user://concurrent-trials-%d" % OS.get_process_id()
	_check(DirAccess.make_dir_absolute(directory) == OK, "create isolated profile directory")
	await _round(directory.path_join("same.cfg"), "flow-v1", 12.0, 9.0)
	await _round(directory.path_join("different.cfg"), "switchback-v1", 12.0, 9.0)
	await _round(directory.path_join("tie.cfg"), "flow-v1", 9.0002, 9.0001)
	RecordFixture.remove_tree(directory)
	if failures == 0:
		print("DRIVING_CONCURRENT_RECORDS_OK checks=%d failures=0" % checks)
	quit(int(failures > 0))

func _round(profile: String, later_course: String, later_time: float, first_time: float) -> void:
	var legacy := ConfigFile.new()
	legacy.set_value("flow-v0", "best_seconds", 22.0)
	legacy.set_value("precision-v1", "best_seconds", 20.0)
	legacy.set_value("settings", "ghost_enabled", false)
	_check(legacy.save(profile) == OK, "seed old profile")
	var legacy_bytes := FileAccess.get_file_as_bytes(profile)
	var workers: Array[int] = [
		_start_writer(profile, "later", later_course, later_time),
		_start_writer(profile, "first", "flow-v1", first_time),
	]
	var ready: bool = workers[0] > 0 and workers[1] > 0
	if ready:
		ready = await _wait_for_files([profile + ".later.ready", profile + ".first.ready"], workers)
	_check(ready, "both writers reach the same save boundary")
	if ready:
		_check(Records.new(profile).set_ghost_enabled(true), "change the setting while both scores are staged")
		_touch(profile + ".first.release")
		_check(await _wait_for_files([profile + ".first.done"], [workers[1]]), "first writer commits")
		_touch(profile + ".later.release")
		_check(await _wait_for_files([profile + ".later.done"], [workers[0]]), "later writer completes")
	for index in workers.size():
		var pid := workers[index]
		if pid <= 0:
			continue
		var deadline := Time.get_ticks_msec() + 2000
		while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
			await process_frame
		if OS.is_process_running(pid):
			OS.kill(pid)
		var exit_code := OS.get_process_exit_code(pid)
		var writer_name := "later" if index == 0 else "first"
		var log := FileAccess.get_file_as_string(_log_path(profile, writer_name))
		var clean := not log.is_empty() and not log.contains("ERROR:") and not log.contains("instances leaked")
		_check(exit_code == 0 and clean, "%s writer exit code is %d and engine log is clean: %s" % [writer_name, exit_code, clean])
		if exit_code != 0 or not clean:
			print(log)
	var records := Records.new(profile)
	_check(Score.milliseconds(records.best("flow-v1")) == Score.milliseconds(first_time), "later save keeps the first faster or tied result")
	var winning_splits := records.best_splits("flow-v1")
	_check(winning_splits.size() == 5 and absf(winning_splits[-1] - first_time) < 0.00001, "winning result keeps its own splits")
	_check(not records.best_ghost("flow-v1").is_empty(), "winning result keeps its own ghost")
	_check(records.best("precision-v1") == 20.0, "preexisting course remains readable")
	_check(records.ghost_enabled, "record writes do not undo the concurrent setting")
	_check(FileAccess.get_file_as_bytes(profile) == legacy_bytes, "old profile remains byte-identical")
	if later_course != "flow-v1":
		_check(records.best(later_course) == later_time, "both course results survive")
	var expected_entries := 2 if later_course != "flow-v1" else 1
	_check(DirAccess.get_directories_at(profile + Records.UPDATES_SUFFIX).size() == expected_entries, "slower and staged results do not accumulate")

func _run_writer(args: PackedStringArray) -> void:
	if args.size() != 5:
		quit(1)
		return
	var writer := Writer.new(args[1])
	var prefix := args[1] + "." + args[2]
	writer.ready_path = prefix + ".ready"
	writer.release_path = prefix + ".release"
	var seconds := float(args[4])
	var splits := PackedFloat64Array()
	var gate_count: int = writer.gate_counts[args[3]]
	for index in range(1, gate_count + 1):
		splits.append(seconds * index / gate_count)
	var ghost := PackedFloat32Array()
	if args[2] == "first":
		var samples := ceili(seconds * 10.0)
		for index in range(samples + 1):
			ghost.append_array(PackedFloat32Array([seconds * index / samples, 0.0, 0.0, 0.0]))
	var outcome := writer.consider(args[3], seconds, splits, ghost)
	var improved := args[2] == "first" or args[3] != "flow-v1"
	if outcome.improved != improved or not outcome.saved or not _touch(prefix + ".done"):
		quit(1)
		return
	quit(0)

func _start_writer(profile: String, writer_name: String, course: String, seconds: float) -> int:
	var arguments := PackedStringArray(["--headless", "--audio-driver", "Dummy", "--log-file", _log_path(profile, writer_name)])
	if OS.has_feature("editor"):
		arguments.append_array(["--path", ProjectSettings.globalize_path("res://")])
	arguments.append_array([
		"--script", SCRIPT, "--", "record-writer", profile, writer_name, course, str(seconds),
	])
	return OS.create_process(OS.get_executable_path(), arguments)

func _wait_for_files(paths: Array[String], workers: Array[int]) -> bool:
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while true:
		if paths.all(func(path: String) -> bool: return FileAccess.file_exists(path)):
			return true
		if Time.get_ticks_msec() >= deadline or workers.any(func(pid: int) -> bool: return not OS.is_process_running(pid)):
			return paths.all(func(path: String) -> bool: return FileAccess.file_exists(path))
		await process_frame
	return false

static func _log_path(profile: String, writer_name: String) -> String:
	return ProjectSettings.globalize_path(profile + "." + writer_name + ".log")

static func _touch(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.close()
	return true

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("CONCURRENT_TRIAL_RECORDS: " + message)
