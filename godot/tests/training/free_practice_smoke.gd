extends SceneTree
## Real menu and native inputs; isolated disk records are checked byte-for-byte.
const Main := preload("res://scenes/main.tscn")
const State := preload("res://training/trial_state.gd")
const Records := preload("res://training/trial_records.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
const Language := preload("res://ui/interface_language.gd")
var checks := 0
var failures := 0
var path := "user://free-practice-%d.cfg" % OS.get_process_id()
var lang_path := "user://free-practice-language-%d.cfg" % OS.get_process_id()
var keys: Dictionary = {}
var capture_dir := OS.get_environment("RM_PRACTICE_CAPTURES")
var before: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Language.prefs_path = lang_path
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var state := State.new()
	state.reset(2, false)
	state.start()
	state.tick(100.0)
	state.add_contact()
	state.recover()
	_check(state.phase == State.Phase.RUNNING and state.elapsed == 0.0 and state.penalty == 0.0, "untimed rules do not accumulate time or penalty")
	_check(not state.accept_gate(1) and state.accept_gate(0), "untimed native gate rule preserves order")
	state.toggle_pause()
	_check(not state.accept_gate(1), "paused practice cannot pass gates")
	state.toggle_pause()
	_check(state.accept_gate(1) and state.splits.is_empty(), "practice completes without timed splits")
	state.reset(2, true, 1)
	state.start()
	_check(state.timed and state.phase == State.Phase.COUNTDOWN and state.next_gate == 0, "timed countdown cannot skip to a practice checkpoint")
	state.reset(2, false, 1)
	_check(state.phase == State.Phase.READY and state.next_gate == 1 and state.splits.is_empty(), "a late practice start does not produce split history")
	state.start()
	_check(not state.accept_gate(0) and state.accept_gate(1) and state.phase == State.Phase.FINISHED, "untimed section must reach its remaining gate")
	var fixture := ConfigFile.new()
	for id in ["flow-v1", "switchback-v1", "precision-v1", "crossover-v1"]:
		fixture.set_value(id, "best_seconds", 28.0)
	_check(fixture.save(path) == OK, "isolated personal best fixture saved")
	before = RecordFixture.snapshot(path)
	var menu: Node3D = Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames()
	_set_keys(Vector3.FORWARD)
	_physical_key(KEY_SPACE, true)
	await _click(menu.hud.trials)
	await _frames(5)
	var game: Node3D = current_scene
	if game.scene_file_path != "res://scenes/driving_trials.tscn":
		_check(false, "real menu enters trials")
		_done()
		return
	game.records = Records.new(path)
	game.record_file = path
	await _exercise_held_input(game)
	game.practice_controls.button.grab_focus()
	await _key(KEY_ENTER)
	_check(game.free_practice and game.state.phase == State.Phase.READY, "keyboard mode activation selects practice without auto-start")
	_check(not game.hud.timer_label.visible and not game.hud.ghost_button.visible and not game.hud.best_label.visible and not game.hud.split_label.visible, "practice hides all clock/PB/ghost/comparison controls")
	await _click(game.hud.course_picker.previous)
	_check(game.course.id == "crossover-v1" and game.free_practice and not game.state.timed, "course change preserves chosen untimed mode")
	game.hud.start_button.grab_focus()
	await _key(KEY_ENTER)
	_check(game.state.phase == State.Phase.RUNNING and game.practice_controls.button.disabled, "explicit keyboard start runs immediately and locks mode")
	await _drive_to(game, game.course.gates[-1], 100)
	_check(game.state.next_gate == 0, "actual out-of-order gate cannot finish practice")
	await _key(KEY_R)
	_check(game.state.recoveries == 1 and game.state.penalty == 0 and game.driver.position.distance_to(game.course.spawn) < 0.2, "native recovery returns to unearned spawn with no penalty")
	_set_keys(Vector3.LEFT)
	for frame in 100:
		await physics_frame
		if game.state.contacts > 0: break
	_set_keys(Vector3.ZERO)
	_check(game.state.contacts > 0 and game.state.penalty == 0 and game.driver.position.x > -11.6, "actual wall contacts tracked with collision and without penalty")
	game.hud.start_button.release_focus()
	await _key(KEY_ENTER)
	_check(game.free_practice and game.state.phase == State.Phase.RUNNING and game.state.contacts == 0 and game.state.next_gate == 0, "restart preserves free mode and clears attempt")
	await _drive_to(game, game.course.gates[0], 180)
	_check(game.state.next_gate == 1, "native first gate earned before recovery")
	await _key(KEY_R)
	_check(game.driver.position.distance_to(game.course.gates[0]) < 0.2 and game.state.next_gate == 1 and game.state.penalty == 0, "recovery uses earned checkpoint without re-awarding it")
	await _drive_keyboard(game)
	_check_practice_finished(game, "keyboard")
	await _capture("keyboard-finish")
	await _click(game.practice_controls.button)
	_check(not game.free_practice and game.state.phase == State.Phase.READY and game.hud.timer_label.visible and game.hud.ghost_button.visible, "return to timed is ready, not auto-started, with clock restored")
	await _click(game.hud.tutorial_button)
	_check(game.tutorial and not game.practice_controls.button.visible, "existing four-step lesson is a separate mode")
	await _click(game.hud.tutorial_button)
	_check(not game.tutorial and not game.free_practice and game.course.id == "crossover-v1", "leaving tutorial returns to selected timed course")
	game.hud.touch_row.visible = true
	await _frames()
	await _tap(game.practice_controls.button)
	await _tap(game.hud.language_button)
	_check(game.free_practice and game.hud.title.text == "自由练习" and game.hud.start_button.text == "开始练习", "raw touch enters Chinese free practice")
	await _capture("zh-ready")
	await _tap(game.hud.start_button)
	await _tap(game.hud.pause_button)
	var position: Vector3 = game.driver.position
	for frame in 12: await physics_frame
	_check(game.state.phase == State.Phase.PAUSED and game.driver.position.distance_to(position) < 0.01 and game.state.elapsed == 0.0, "raw touch pause freezes driving without clock")
	await _tap(game.hud.pause_button)
	await _drive_touch(game)
	_check_practice_finished(game, "touch")
	await _capture("zh-finish")
	game._set_ghost_enabled(true)
	_check(RecordFixture.snapshot(path) == before, "even attempted ghost setting cannot persist in practice")
	for expected in ["flow-v1", "switchback-v1", "precision-v1"]:
		await _tap(game.hud.course_picker.next)
		_check(game.course.id == expected and game.state.phase == State.Phase.READY and game.free_practice, "native course choice keeps untimed: " + expected)
		await _tap(game.hud.start_button)
		await _drive_keyboard(game)
		_check_practice_finished(game, expected)
	await _practice_from_atlas(game)
	await _tap(game.hud.back)
	await _frames(5)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.running, "practice exits to stopped match briefing")
	_done()

func _exercise_held_input(game: Node3D) -> void:
	var hud: CanvasLayer = game.hud
	_physical_key(KEY_UP, true)
	await _tap(hud.start_button)
	await _running(game)
	for frame in 24: await physics_frame
	_check(game.state.phase == State.Phase.RUNNING and game.driver.position.distance_to(game.course.spawn) < 0.1 and not game.driver.braking, "steering and brake held while leaving the match do not cross timed Start")
	var origin: Vector3 = game.driver.position
	_set_keys(Vector3(1, 0, -1))
	for frame in 24: await physics_frame
	var displacement: Vector3 = game.driver.position - origin
	_check(displacement.x > 0.5 and absf(displacement.z) < 0.03, "a fresh sideways key works while the old direction stays held")
	_set_keys(Vector3.ZERO)
	for frame in 4: await physics_frame
	_check(is_zero_approx(game.driver.movement.z), "a direction bound to both W and Up stays blocked until both keys are released")
	_physical_key(KEY_UP, false)
	_physical_key(KEY_SPACE, false)
	_set_keys(Vector3.FORWARD)
	_physical_key(KEY_SPACE, true)
	for frame in 20: await physics_frame
	_check(game.driver.movement.z < -0.5 and game.driver.braking, "release and fresh press re-arm steering and brake without waiting a frame")
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(game.state.phase == State.Phase.PAUSED and game.driver.velocity.is_zero_approx(), "focus loss immediately pauses and stops the driver")
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _key(KEY_P)
	var paused_at: Vector3 = game.driver.position
	for frame in 24: await physics_frame
	_check(game.state.phase == State.Phase.RUNNING and game.driver.position.distance_to(paused_at) < 0.05 and not game.driver.braking, "held driving and brake remain neutral after focus return and resume")
	await _key(KEY_P)
	_set_keys(Vector3.LEFT)
	await _tap(hud.pause_button)
	for frame in 24: await physics_frame
	_check(game.state.phase == State.Phase.RUNNING and game.driver.position.distance_to(paused_at) < 0.05, "a direction pressed while paused cannot move on Resume")
	await _tap(hud.restart_button)
	await _running(game)
	for frame in 24: await physics_frame
	_check(game.driver.position.distance_to(game.course.spawn) < 0.1 and not game.driver.braking, "restart keeps carried steering and brake out of the new countdown")
	_set_keys(Vector3.ZERO)
	_physical_key(KEY_SPACE, false)
	await _tap(hud.course_picker.next)
	await _tap(hud.course_picker.previous)
	_check(game.state.phase == State.Phase.READY and game.course_index == 0, "native route picker restores the starting setup")

func _practice_from_atlas(game: Node3D) -> void:
	var hud: CanvasLayer = game.hud
	var atlas: Control = hud.atlas
	await _tap(hud.course_picker.next)
	await _tap(game.practice_controls.button)
	_check(game.course.id == "crossover-v1" and not game.free_practice and game.state.phase == State.Phase.READY, "section practice is reachable from the timed route map")
	await _click(hud.map_button)
	await _key(KEY_LEFT)
	await _key(KEY_LEFT)
	_check(atlas.visible and atlas.leg == 8 and atlas.practice_button.text == "练习此路段", "raw keyboard pages to the Chinese second crossing")
	await _key(KEY_TAB)
	_check(atlas.practice_button.has_focus(), "section action lives in the Atlas keyboard focus loop")
	await _key(KEY_ENTER)
	var origin: Vector3 = game.course.gates[7]
	_check(not atlas.visible and game.free_practice and game.state.phase == State.Phase.READY and game.state.next_gate == 8 and hud.start_button.has_focus(), "Enter stages the section and requires a separate Start")
	_check(game.driver.position.distance_to(origin) < 0.1 and hud.detail_label.text == "路段  00 / 02" and hud.status_label.text.contains("第 08 道门"), "ready UI and position identify the section with no false gate credit")

	await _tap(hud.map_button)
	_check(atlas.leg == 8, "reopening the Atlas points to the staged section")
	await _key(KEY_ESCAPE)
	_check(game.free_practice and game.state.phase == State.Phase.READY and game.state.next_gate == 8, "inspect and close leaves the staged section unchanged")
	await _tap(hud.start_button)
	_check(game.state.phase == State.Phase.RUNNING and game.gates[7].overlaps_body(game.driver) and game.state.next_gate == 8, "initial native overlap does not award the previous gate")
	_set_keys(Vector3.RIGHT)
	for frame in 12: await physics_frame
	_set_keys(Vector3.ZERO)
	_check(game.driver.position.distance_to(origin) > 0.1, "section starts normal native driving")
	await _key(KEY_R)
	_check(game.state.recoveries == 1 and game.state.penalty == 0 and game.driver.position.distance_to(origin) < 0.1 and game.state.next_gate == 8, "recovery before the next gate uses the section's starting checkpoint")
	await _tap(hud.restart_button)
	_check(game.state.phase == State.Phase.RUNNING and game.state.recoveries == 0 and game.state.next_gate == 8 and game.driver.position.distance_to(origin) < 0.1, "retry returns to the same section and clears its attempt")
	await _drive_keyboard(game)
	_check_practice_finished(game, "section practice")
	_check(hud.detail_label.text == "路段  02 / 02" and hud.status_label.text.begins_with("本路段已完成"), "completion reports only the two practiced gates")
	await _tap(game.practice_controls.button)
	_check(not game.free_practice and game.state.phase == State.Phase.READY and game.state.next_gate == 0 and game.driver.position.distance_to(game.course.spawn) < 0.1, "returning to timed restages the full route at spawn")
	await _tap(hud.map_button)
	_check(atlas.leg == 0, "timed route map returns to its first leg")
	await _key(KEY_LEFT)
	await _tap(atlas.practice_button)
	_check(game.free_practice and game.state.next_gate == 9, "raw touch stages the last leg")
	await _tap(hud.course_picker.next)
	_check(game.free_practice and game.course.id == "flow-v1" and game.state.next_gate == 0 and game.driver.position.distance_to(game.course.spawn) < 0.1, "changing course preserves untimed mode and clears the old anchor")

func _check_practice_finished(game: Node3D, source: String) -> void:
	_check(game.state.phase == State.Phase.FINISHED and game.state.next_gate == game.course.gates.size(), source + " drove all selected course checkpoint Areas")
	_check(game.state.elapsed == 0 and game.state.penalty == 0 and game.state.splits.is_empty(), source + " no time/penalty/splits recorded")
	_check(game.capture.samples.is_empty() and game.ghost_track.is_empty() and not game.ghost.visible, source + " no ghost sampling/playback")
	_check(game.finish_report.is_empty() and not game.hud.debrief_open() and not game.hud.review_button.visible, source + " no timed report or false medal")
	_check(RecordFixture.snapshot(path) == before, source + " personal-best storage stays byte-identical")

func _drive_to(game: Node3D, target: Vector3, frames: int) -> void:
	for frame in frames:
		var delta: Vector3 = target - game.driver.position
		delta.y = 0
		if delta.length() < 0.4:
			break
		_set_keys(delta)
		await physics_frame
	_set_keys(Vector3.ZERO)

func _drive_keyboard(game: Node3D) -> void:
	for frame in 2400:
		if game.state.phase != State.Phase.RUNNING:
			break
		var target: Vector3 = game.course.gates[game.state.next_gate]
		_set_keys(target - game.driver.position)
		await physics_frame
	_set_keys(Vector3.ZERO)

func _drive_touch(game: Node3D) -> void:
	var pad: Control = game.hud.touch_pad
	var center := pad.get_global_rect().get_center()
	await _finger(0, center, true)
	var previous := center
	for frame in 2400:
		if game.state.phase != State.Phase.RUNNING:
			break
		var target: Vector3 = game.course.gates[game.state.next_gate]
		var delta: Vector3 = target - game.driver.position
		var direction := Vector2(delta.x, delta.z).limit_length(1.0)
		var point: Vector2 = center + direction * 48.0
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = point
		drag.relative = point - previous
		Input.parse_input_event(drag)
		Input.flush_buffered_events()
		previous = point
		await physics_frame
	await _finger(0, previous, false)

func _set_keys(direction: Vector3) -> void:
	for keycode in [KEY_W, KEY_S, KEY_A, KEY_D]:
		var down := false
		match keycode:
			KEY_W: down = direction.z < -0.15
			KEY_S: down = direction.z > 0.15
			KEY_A: down = direction.x < -0.15
			KEY_D: down = direction.x > 0.15
		if keys.get(keycode, false) == down:
			continue
		keys[keycode] = down
		_physical_key(keycode, down)

func _physical_key(keycode: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _running(game: Node3D) -> void:
	for frame in 240:
		if game.state.phase == State.Phase.RUNNING:
			return
		await physics_frame
	_check(false, "countdown enters running within four seconds")

func _click(control: Control) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = control.get_global_rect().get_center()
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame

func _tap(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	await _finger(0, point, true)
	await _finger(0, point, false)

func _finger(index: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame

func _frames(count: int = 3) -> void:
	for frame in count:
		await process_frame

func _capture(suffix: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(capture_dir.path_join("practice-" + suffix + ".png")) == OK, "save actual rendered frame " + suffix)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FREE_PRACTICE_TEST: " + message)

func _done() -> void:
	_set_keys(Vector3.ZERO)
	RecordFixture.remove(path)
	DirAccess.remove_absolute(lang_path)
	print("DRIVING_FREE_PRACTICE_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
