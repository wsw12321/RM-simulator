extends SceneTree
## godot --headless --path godot --fixed-fps 60 --script res://tests/training/ghost_smoke.gd
const State := preload("res://training/trial_state.gd")
const TrialScene := preload("res://scenes/driving_trials.tscn")
const GhostPath := preload("res://training/trial_ghost_path.gd")
const Records := preload("res://training/trial_records.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
var checks := 0
var failures := 0
var path := "user://trial-ghost-test-%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("GHOST_TEST: " + message)

func _run() -> void:
	_test_validation()
	_remove_file()
	await _test_scene()
	_remove_file()
	if failures == 0:
		print("DRIVING_GHOST_OK checks=%d courses=4" % checks)
		quit(0)
	else:
		print("DRIVING_GHOST_FAILED failures=%d checks=%d" % [failures, checks])
		quit(1)

func _test_validation() -> void:
	var raw := PackedFloat32Array([0.0, 0.0, 0.0, 3.1, 0.1, 0.5, 0.2, -3.1])
	check(GhostPath.validated(raw, 0.1).size() == 8, "version payload length and timestamps validated")
	var middle := GhostPath.pose_at(raw, 0.05)
	check(absf(middle.x - 0.25) < 0.001 and absf(absf(middle.z) - PI) < 0.001, "pose interpolates position and wraps heading")
	check(GhostPath.pose_at(raw, -1.0).x == 0.0 and GhostPath.pose_at(raw, 10.0).x == 0.5, "replay clamps to endpoints")
	check(GhostPath.validated(raw, 0.25).is_empty(), "final pose duration must match clean best")
	for column in [4, 5, 6, 7]:
		var invalid := raw.duplicate()
		invalid[column] = NAN
		check(GhostPath.validated(invalid, 0.1).is_empty(), "non-finite sample rejected column %d" % column)
	var broken_time := PackedFloat32Array([0, 0, 0, 0, 0.1, 0, 0, 0, 0.05, 0, 0, 0])
	check(GhostPath.validated(broken_time, 0.05).is_empty(), "reversed sample times rejected")
	var out_of_bounds := raw.duplicate()
	out_of_bounds[5] = 20.0
	check(GhostPath.validated(out_of_bounds, 0.1).is_empty(), "out-of-bounds poses rejected")
	var jump := raw.duplicate()
	jump[5] = 2.0
	check(GhostPath.validated(jump, 0.1).is_empty(), "impossible pose jump ignored")
	var oversized := PackedFloat32Array()
	oversized.resize((GhostPath.MAX_SAMPLES + 1) * 4)
	check(GhostPath.validated(oversized, 0.1).is_empty(), "sample allocation is capped")
	var capture := GhostPath.new()
	capture.capture(0.0, Vector3.ZERO, 0.0)
	capture.capture(0.02, Vector3.ONE, 0.0)
	check(capture.samples.size() == 4, "capture cadence capped at 10 Hz")
	capture.capture(GhostPath.MAX_DURATION + 1.0, Vector3.ZERO, 0.0)
	check(capture.samples.is_empty() and not capture.valid_capture, "long run aborts optional capture without affecting score")

	var cfg := ConfigFile.new()
	cfg.set_value("flow-v1", "best_seconds", 3.4)
	cfg.set_value("flow-v1", "split_seconds", [0.5, 0.4, 1.0, 2.0, 3.4])
	cfg.set_value("flow-v1", "sample_version", 99)
	cfg.set_value("flow-v1", "sample_rate_hz", GhostPath.SAMPLE_HZ)
	cfg.set_value("flow-v1", "pose_samples", raw)
	cfg.set_value("switchback-v1", "best_seconds", 4.0)
	cfg.set_value("precision-v1", "best_seconds", 1.0e300)
	cfg.set_value("settings", "ghost_enabled", "yes")
	check(cfg.save(path) == OK, "malformed optional fixture saved")
	var records := Records.new(path)
	check(records.best("flow-v1") == 3.4 and records.best_ghost("flow-v1").is_empty() and records.best_splits("flow-v1").is_empty(), "bad optional data preserves valid best score")
	check(records.best("switchback-v1") == 4.0 and records.best_ghost("switchback-v1").is_empty(), "legacy best-only record migrated")
	check(not records.ghost_enabled, "invalid settings cannot opt user into motion")
	check(records.best("precision-v1") == 0.0, "too-large best cannot overflow clock formatting")
	check(records.set_ghost_enabled(true) and Records.new(path).ghost_enabled, "explicit ghost setting persists")
	check(Records.new(path).best("switchback-v1") == 4.0, "toggle write preserves legacy score")
	var too_big := FileAccess.open(path, FileAccess.WRITE)
	var content := PackedByteArray()
	content.resize(Records.MAX_FILE_BYTES + 1)
	too_big.store_buffer(content)
	too_big.close()
	var too_large := Records.new(path)
	check(too_large.records.is_empty(), "oversized saved config rejected before parsing")
	var improvement := too_large.consider("flow-v1", 3.0)
	check(improvement.improved and improvement.saved and too_large.set_ghost_enabled(false), "independent updates still work when the legacy profile cannot be read")
	check(FileAccess.get_file_as_bytes(path) == content, "oversized source remains byte-identical")
	var updated := Records.new(path)
	check(updated.best("flow-v1") == 3.0 and not updated.ghost_enabled, "valid new data reloads alongside an unreadable legacy file")

func _test_scene() -> void:
	var game: Node3D = TrialScene.instantiate()
	game.record_file = path
	root.add_child(game)
	current_scene = game
	await process_frame
	check(not game.ghost_enabled and not game.ghost.visible, "animation starts disabled")
	game.test_input_enabled = true
	for index in range(game.courses.size()):
		game.select_course(index)
		game.start_run()
		await _await_running(game)
		await _drive_to_finish(game, 0.74)
		var id: String = game.course.id
		var elapsed: float = game.state.total()
		var reload := Records.new(path)
		var samples := reload.best_ghost(id)
		check(game.state.phase == State.Phase.FINISHED and game.state.contacts == 0 and game.state.recoveries == 0, "clean practice course %s completes" % id)
		check(samples.size() >= 40 and reload.best_splits(id).size() == game.course.gates.size(), "course %s has persisted timed poses and splits" % id)
		check(not game.ghost.visible, "ghost hidden at finish")
		game.restart_run()
		game.hud.ghost_button.button_pressed = true
		await _await_running(game)
		for frame in 20:
			await physics_frame
		await process_frame
		game._update_ghost()
		check(game.ghost.visible and game.ghost.position.distance_to(game.course.spawn) > 0.1, "%s ghost animates from prior run, independent of stationary player" % id)
		check(not game.ghost is CollisionObject3D and game.ghost.find_children("*", "CollisionObject3D", true, false).is_empty(), "ghost does not own or trigger collision geometry")
		check(game.state.next_gate == 0, "ghost has not advanced player's checkpoints")
		game.toggle_pause()
		var paused_position: Vector3 = game.ghost.position
		for frame in 20:
			await physics_frame
		game._update_ghost()
		check(game.ghost.position.is_equal_approx(paused_position), "pause freezes ghost motion")
		game.toggle_pause()
		game.hud.ghost_button.button_pressed = false
		check(not game.ghost.visible, "toggle instantly hides ghost")
		await _drive_to_finish(game, 1.0)
		check(game.has_split and game.last_split_delta_ms < 0, "course %s compares against pre-run best and marks ahead" % id)
		check(game.records.best(id) < elapsed, "faster run replaces stored best")
		print("GHOST_COURSE id=%s measured=%.2fs previous=%.2fs samples=%d" % [id, game.records.best(id), elapsed, samples.size() / 4])
	game.select_course(0)
	game.start_run()
	await _await_running(game)
	game.recover_driver()
	await _drive_to_finish(game, 1.0)
	check(game.state.phase == State.Phase.FINISHED and game.capture.samples.is_empty(), "penalized/recovered run does not store moving ghost")
	check(game.has_split and game.last_split_delta_ms > 0, "penalty is included in behind split")
	game.queue_free()
	await process_frame

func _await_running(game: Node3D) -> void:
	for frame in 240:
		if game.state.phase == State.Phase.RUNNING:
			return
		await physics_frame

func _drive_to_finish(game: Node3D, strength: float) -> void:
	for frame in 3600:
		if game.state.phase != State.Phase.RUNNING:
			break
		var next_point: Vector3 = game.course.gates[game.state.next_gate]
		var difference: Vector3 = next_point - game.driver.global_position
		difference.y = 0.0
		game.test_movement = (difference * 1.5).limit_length(strength)
		await physics_frame
	game.test_movement = Vector3.ZERO

func _remove_file() -> void:
	RecordFixture.remove(path)
