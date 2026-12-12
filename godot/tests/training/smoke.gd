extends SceneTree
## godot --headless --path godot --fixed-fps 60 --script res://tests/training/smoke.gd
const State := preload("res://training/trial_state.gd")
const Records := preload("res://training/trial_records.gd")
const TrialScene := preload("res://scenes/driving_trials.tscn")
var failures: Array[String] = []
var checks := 0
var test_path := "user://trial-test-%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		push_error("TRIAL_TEST: " + message)

func _run() -> void:
	_test_state()
	_test_records()
	_test_record_replacement()
	await _test_actual_scene()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	if failures.is_empty():
		print("DRIVING_TRIALS_OK checks=%d courses=4 native_physics=true" % checks)
		quit(0)
	else:
		print("DRIVING_TRIALS_FAILED failures=%d checks=%d" % [failures.size(), checks])
		quit(1)

func _test_state() -> void:
	var state := State.new()
	state.reset(2)
	check(not state.accept_gate(0), "gates cannot start a ready run")
	state.start()
	state.tick(1.0)
	state.toggle_pause()
	state.tick(100.0)
	check(state.countdown == 2.0 and state.elapsed == 0.0, "countdown pause freezes time")
	state.toggle_pause()
	state.tick(2.0)
	check(state.phase == State.Phase.RUNNING, "countdown enters running")
	check(not state.accept_gate(1), "out-of-order gate rejected")
	state.tick(5.0)
	state.add_contact()
	check(state.recover(), "running recovery accepted")
	check(state.total() == 9.0 and state.contacts == 1 and state.recoveries == 1, "penalties included in score")
	check(state.accept_gate(0) and not state.accept_gate(0), "duplicate gate rejected")
	state.toggle_pause()
	state.tick(100.0)
	check(state.elapsed == 5.0 and not state.accept_gate(1), "paused run cannot advance")
	state.toggle_pause()
	check(state.accept_gate(1), "ordered final gate accepted")
	state.tick(100.0)
	check(state.phase == State.Phase.FINISHED and state.total() == 9.0, "finished timer freezes")
	check(not state.recover(), "finished recovery cannot alter score")
	check(state.splits.size() == 2, "splits recorded")
	check(State.format_time(59.999) == "01:00.00", "time rounds consistently at minute")
	state.reset(3)
	check(state.phase == State.Phase.READY and state.total() == 0.0 and state.splits.is_empty(), "reset clears score and splits")

func _test_records() -> void:
	var records := Records.new(test_path)
	check(records.best("flow-v1") == 0.0, "missing record is empty")
	check(records.consider("flow-v1", 17.5).saved, "first best saves")
	check(not records.consider("flow-v1", 18.0).improved, "slower time cannot replace best")
	check(records.consider("flow-v1", 16.25).saved, "faster time replaces best")
	check(not records.consider("flow-v1", NAN).saved, "NaN rejected")
	check(not records.consider("flow-v1", -5.0).saved, "negative time rejected")
	var loaded := Records.new(test_path)
	check(loaded.best("flow-v1") == 16.25 and loaded.best("switchback-v1") == 0.0, "records round-trip by course version")
	var invalid := ConfigFile.new()
	invalid.set_value("broken", "best_seconds", "bogus")
	invalid.save(test_path)
	loaded.load_records()
	check(loaded.best("broken") == 0.0, "malformed value ignored")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

func _test_record_replacement() -> void:
	var legacy := ConfigFile.new()
	legacy.set_value("flow-v0", "best_seconds", 14.0)
	legacy.set_value("flow-v1", "best_seconds", 12.0)
	legacy.set_value("flow-v1", "split_seconds", PackedFloat64Array([2.0, 4.0, 6.0, 8.0, 12.0]))
	legacy.set_value("flow-v1", "sample_version", 99)
	legacy.set_value("flow-v1", "sample_rate_hz", 10)
	legacy.set_value("flow-v1", "pose_samples", PackedFloat32Array([0.0, 0.0, 0.0, 0.0]))
	legacy.set_value("flow-v1", "unknown_course_metadata", "keep")
	legacy.set_value("settings", "unknown_setting", 13)
	check(legacy.save(test_path) == OK, "versioned record fixture writes")
	var writer := Records.new(test_path)
	var stale := Records.new(test_path)
	check(writer.best_splits("flow-v1").size() == 5 and writer.best("flow-v0") == 0.0, "current history reads selectively")
	check(writer.consider("flow-v1", 9.0).saved and writer.consider("precision-v1", 14.0).saved, "another writer updates two courses")
	var before := FileAccess.get_file_as_bytes(test_path)
	check(not stale.consider("flow-v1", 10.0).improved and stale.best("flow-v1") == 9.0, "stale client cannot replace a newer faster time")
	check(stale.best("precision-v1") == 14.0 and FileAccess.get_file_as_bytes(test_path) == before, "stale client learns other new records without touching the file")
	check(stale.set_ghost_enabled(true) and writer.consider("switchback-v1", 16.0).saved, "sequential record and preference writes merge")
	var saved := ConfigFile.new()
	check(saved.load(test_path) == OK and saved.get_value("settings", "ghost_enabled", false), "later record write keeps saved ghost preference")
	check(saved.get_value("flow-v0", "best_seconds", 0.0) == 14.0, "saving preserves records from other course versions")
	check(saved.get_value("flow-v1", "unknown_course_metadata", "") == "keep" and saved.get_value("settings", "unknown_setting", 0) == 13, "saving preserves unknown keys in known sections")
	check(Records.new(test_path).best("precision-v1") == 14.0, "saving a course preserves newer unrelated records")
	for key in Records.OPTIONAL_RECORD_KEYS:
		check(not saved.has_section_key("flow-v1", key), "a new PB without optional data does not inherit " + key)

	# A failed staging write or an over-limit replacement must preserve the
	# existing record byte for byte.
	before = FileAccess.get_file_as_bytes(test_path)
	var temp := ProjectSettings.globalize_path("%s.%d.tmp" % [test_path, OS.get_process_id()])
	check(DirAccess.make_dir_absolute(temp) == OK, "fixture blocks staging without touching the record file")
	var rejected := writer.consider("flow-v1", 8.0)
	check(rejected.improved and not rejected.saved and writer.best("flow-v1") == 9.0 and FileAccess.get_file_as_bytes(test_path) == before, "staging failure preserves memory and disk")
	DirAccess.remove_absolute(temp)
	saved.set_value("unknown", "pad", "x")
	var initial_size := saved.encode_to_text().to_utf8_buffer().size()
	saved.set_value("unknown", "pad", "x".repeat(Records.MAX_FILE_BYTES - initial_size))
	check(saved.save(test_path) == OK and FileAccess.get_file_as_bytes(test_path).size() == Records.MAX_FILE_BYTES - 1, "near-limit profile still fits")
	before = FileAccess.get_file_as_bytes(test_path)
	rejected = writer.consider("crossover-v1", 20.0)
	check(rejected.improved and not rejected.saved and FileAccess.get_file_as_bytes(test_path) == before, "replacement cannot exceed its own read limit")
	check(Records.new(test_path).best("flow-v1") == 9.0, "over-limit replacement leaves a readable record")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

func _test_actual_scene() -> void:
	var original_scale := root.content_scale_size
	var game: Node3D = TrialScene.instantiate()
	game.record_file = test_path
	root.add_child(game)
	current_scene = game
	await process_frame
	check(game.gates.size() == 5, "playable scene creates real Area3D gates")
	game.test_input_enabled = true
	for course_index in game.courses.size():
		game.select_course(course_index)
		await physics_frame
		# Exercise the same start signal used by the player-facing HUD.
		game.hud.start_button.pressed.emit()
		await _await_running(game)
		check(game.state.phase == State.Phase.RUNNING, "course %d countdown completed" % course_index)
		for gate_index in game.course.gates.size():
			var target: Vector3 = game.course.gates[gate_index]
			for frame in 600:
				var difference: Vector3 = target - game.driver.global_position
				difference.y = 0
				game.test_movement = (difference * 1.5).limit_length(1.0)
				await physics_frame
				if game.state.next_gate > gate_index:
					break
			check(game.state.next_gate > gate_index, "course %d gate %d reached by move_and_slide and Area3D" % [course_index, gate_index])
			if game.state.next_gate <= gate_index:
				break
		check(game.state.phase == State.Phase.FINISHED, "course %d is fully traversable" % course_index)
		check(game.records.best(game.course.id) > 0.0, "course %d result persisted" % course_index)
		game.test_movement = Vector3.ZERO
		var final: float = game.state.total()
		for frame in 10:
			await physics_frame
		check(game.state.total() == final, "course %d finish freezes scoring" % course_index)
		print("COURSE_TRAVERSED id=%s elapsed=%.2f contacts=%d" % [game.course.id, game.state.elapsed, game.state.contacts])

	# Native collision test: the chassis must stop at the obstacle rather than cross it.
	game.select_course(0)
	game.start_run()
	await _await_running(game)
	game.driver.teleport(Vector3(-8, 0, 3))
	game.test_movement = Vector3.RIGHT
	for frame in 120:
		await physics_frame
	check(game.driver.position.x < -4.9, "obstacle collision prevents penetration")
	check(game.state.contacts >= 1 and game.state.penalty >= 1.0, "native slide contact produces penalty")
	game.toggle_pause()
	var paused_position: Vector3 = game.driver.position
	var paused_time: float = game.state.elapsed
	for frame in 20:
		await physics_frame
	check(game.driver.position.is_equal_approx(paused_position) and game.state.elapsed == paused_time, "pause freezes actor and clock")
	game.toggle_pause()
	game.recover_driver()
	game.test_movement = Vector3.ZERO
	check(game.driver.position.is_equal_approx(game.course.spawn) and game.state.recoveries == 1, "recovery returns to spawn with penalty")
	game.driver.teleport(game.course.gates[-1])
	for frame in 5:
		await physics_frame
	check(game.state.next_gate == 0, "native later gate cannot skip the route")

	# Camera-relative controls still use the regular InputMap and CharacterBody3D.
	game.select_course(0)
	game.test_input_enabled = false
	game.camera_yaw = PI * 0.5
	game.start_run()
	await _await_running(game)
	var initial: Vector3 = game.driver.position
	Input.action_press("move_forward")
	for frame in 15:
		await physics_frame
	Input.action_release("move_forward")
	check(game.driver.position.x < initial.x - 0.2, "camera rotation also rotates drive direction")
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(game.state.phase == State.Phase.PAUSED, "focus loss pauses active run")
	game.restart_run()
	check(game.state.phase == State.Phase.COUNTDOWN and game.state.next_gate == 0, "restart uses fresh countdown")
	game.hud.touch_row.visible = true
	await process_frame
	for yaw in [0.0, PI * 0.25, PI * 0.5]:
		game.camera_yaw = yaw
		game.camera_zoom = 23.0
		game._update_camera()
		var safe_area: Rect2 = game.hud.play_area().grow(2.0)
		var all_inside := true
		for x in [-12.3, 12.3]:
			for y in [0.0, 2.6]:
				for z in [-8.3, 8.3]:
					if not safe_area.has_point(game.camera.unproject_position(Vector3(x, y, z))):
						all_inside = false
		check(all_inside, "orbit %.2f keeps course inside HUD-safe area" % yaw)
	var pad: Control = game.hud.touch_pad
	var touch := InputEventScreenTouch.new()
	touch.index = 2
	touch.pressed = true
	touch.position = pad.get_global_rect().get_center() + Vector2(48, 0)
	pad._input(touch)
	check(game.touch_movement.x > 0.8, "touch steering captures and normalizes movement")
	var brake := InputEventScreenTouch.new()
	brake.index = 7
	brake.pressed = true
	brake.position = game.hud.brake_button.get_global_rect().get_center()
	game.hud.brake_button._input(brake)
	check(game.hud.brake_held and game.touch_movement.x > 0.8, "separate fingers can steer and brake together")
	touch.pressed = false
	touch.position = Vector2(-200, -200)
	pad._input(touch)
	check(game.touch_movement == Vector2.ZERO and game.hud.brake_held, "steering release outside pad does not release other finger")
	game.hud.clear_controls()
	check(not game.hud.brake_held and game.hud.brake_button.finger == -1, "pause/restart clears every touch control")
	game.queue_free()
	await process_frame
	current_scene = null
	check(root.content_scale_size == original_scale, "leaving training restores main scene scaling")

func _await_running(game: Node3D) -> void:
	for frame in 240:
		if game.state.phase == State.Phase.RUNNING:
			return
		await physics_frame
