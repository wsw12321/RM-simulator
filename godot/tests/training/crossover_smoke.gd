extends SceneTree
## Full user entry and native inputs. No test_movement, direct gate calls, or teleport.
const Main := preload("res://scenes/main.tscn")
const State := preload("res://training/trial_state.gd")
const Records := preload("res://training/trial_records.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
const Courses := preload("res://training/trial_courses.gd")
const Language := preload("res://ui/interface_language.gd")
var checks := 0
var failures := 0
var path := "user://trial-crossover-test-%d.cfg" % OS.get_process_id()
var lang_path := "user://trial-crossover-language-%d.cfg" % OS.get_process_id()
var keys: Dictionary = {}
var capture_dir := OS.get_environment("RM_CROSSOVER_CAPTURES")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Language.prefs_path = lang_path
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var legacy := ConfigFile.new()
	for id in ["flow-v1", "switchback-v1", "precision-v1"]:
		legacy.set_value(id, "best_seconds", 28.0)
	_check(legacy.save(path) == OK, "legacy record fixture is isolated")
	_check(Courses.all().size() == 4 and Courses.all()[3].id == "crossover-v1", "fourth route is appended without replacing a legacy ID")
	var menu: Node3D = Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames()
	_check(not menu.match_started and not menu.running and menu.hud.trials.visible, "fresh app offers trials from the stopped briefing")
	await _click(menu.hud.trials)
	await _frames(5)
	var game: Node3D = current_scene
	if not _is_trial(game):
		_done()
		return
	_bind_records(game)
	await _click(game.hud.course_picker.previous)
	_check(game.course.id == "crossover-v1" and game.state.phase == State.Phase.READY and game.gates.size() == 10, "mouse selector wraps into real fourth course")
	_check(game.hud.course_picker.name_label.text == "04 / CROSSOVER", "selected route label is visible")
	await _capture("desktop-ready")
	game.hud.start_button.grab_focus()
	await _key(KEY_ENTER)
	_check(game.state.phase == State.Phase.COUNTDOWN, "focused keyboard Start enters countdown")
	await _running(game)
	# Actually drive into the nearby final gate before the first checkpoint.
	await _drive_to(game, game.course.gates[-1], 100)
	_check(game.gates[-1].overlaps_body(game.driver) and game.state.next_gate == 0 and game.records.best("crossover-v1") == 0.0, "native out-of-order final gate cannot finish or save a score")
	await _key(KEY_R)
	_check(game.state.recoveries == 1 and game.driver.position.distance_to(game.course.spawn) < 0.1, "keyboard recovery returns to unearned start with a penalty")
	_set_keys(Vector3.LEFT)
	for frame in 100:
		await physics_frame
		if game.state.contacts > 0:
			break
	_set_keys(Vector3.ZERO)
	_check(game.state.contacts > 0 and game.driver.position.x > -11.6, "native wall collision stops the driver and adds contact penalty")
	game.hud.start_button.release_focus()
	await _key(KEY_ENTER)
	_check(game.state.phase == State.Phase.COUNTDOWN and game.state.penalty == 0.0 and game.state.next_gate == 0, "keyboard restart clears the failed attempt without saving it")
	await _running(game)
	await _drive_keyboard(game)
	_check_finished(game, "keyboard")
	await _capture("desktop-finish")
	var best: float = game.records.best("crossover-v1")
	_check(best > 0 and game.records.best_splits("crossover-v1").size() == 10, "completed crossover saves its own measured splits")
	await _key(KEY_ESCAPE)
	await _click(game.hud.back)
	await _frames(5)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not Input.emulate_mouse_from_touch, "back restores main scene and raw touch")
	# Repeat entry and a complete drive through real ScreenTouch/ScreenDrag events.
	await _tap(current_scene.hud.trials)
	await _frames(5)
	game = current_scene
	if not _is_trial(game):
		_done()
		return
	_bind_records(game)
	game.hud.touch_row.visible = true
	await _frames()
	await _tap(game.hud.course_picker.previous)
	_check(game.course.id == "crossover-v1" and not game.test_input_enabled, "raw touch selector enters fourth course without test steering")
	await _tap(game.hud.language_button)
	_check(game.hud.course_picker.name_label.text == "04 / 交叉回环" and game.hud.status_label.text.contains("两次穿过中央交叉区"), "fourth route and driving hint localize without changing selection")
	await _tap(game.hud.ghost_button)
	await _tap(game.hud.start_button)
	await _running(game)
	await _tap(game.hud.pause_button)
	var elapsed: float = game.state.elapsed
	for frame in 20:
		await physics_frame
	_check(game.state.phase == State.Phase.PAUSED and game.state.elapsed == elapsed, "touch pause freezes actual route clock")
	await _tap(game.hud.pause_button)
	await _drive_touch(game)
	_check_finished(game, "touch")
	_check(game.has_split, "touch run compares against the earlier keyboard result")
	var records := Records.new(path)
	for id in ["flow-v1", "switchback-v1", "precision-v1"]:
		_check(records.best(id) == 28.0, "new route preserves legacy record " + id)
	_check(records.best("crossover-v1") > 0.0 and records.best_ghost("crossover-v1").size() > 40, "fourth-route ghost round-trips with its own course ID")
	await _tap(game.hud.debrief.retry_button)
	_check(game.state.phase == State.Phase.COUNTDOWN and game.finish_report.is_empty() and game.state.next_gate == 0, "touch result Retry begins clean fresh run")
	await _tap(game.hud.back)
	await _frames(5)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.running, "retry can safely exit to stopped briefing")
	_done()

func _is_trial(game: Node3D) -> bool:
	var good := game != null and game.scene_file_path == "res://scenes/driving_trials.tscn"
	_check(good, "main entry changed to the actual training scene")
	return good

func _bind_records(game: Node3D) -> void:
	# Native scene entry already ran _ready. Isolate subsequent fixture writes.
	game.record_file = path
	game.records = Records.new(path)
	game.ghost_enabled = game.records.ghost_enabled

func _check_finished(game: Node3D, input_name: String) -> void:
	_check(game.state.phase == State.Phase.FINISHED and game.state.next_gate == 10, "%s inputs drove through all ten native Areas" % input_name)
	_check(game.state.contacts == 0 and game.state.recoveries == 0, "%s replayable route can be completed cleanly" % input_name)
	_check(not game.finish_report.is_empty() and game.hud.debrief_open(), "%s real finish opens measured debrief" % input_name)
	_check(game.state.elapsed > 1.0 and game.finish_report.get("total_ms", -1) == roundi(game.state.total() * 1000.0), "%s debrief uses measured clock, not a fixture score" % input_name)
	print("CROSSOVER_DRIVEN input=%s elapsed=%.3f contacts=%d gates=%d" % [input_name, game.state.elapsed, game.state.contacts, game.state.next_gate])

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
	root.get_texture().get_image().save_png(capture_dir.path_join("crossover-" + suffix + ".png"))

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("CROSSOVER_TEST: " + message)

func _done() -> void:
	_set_keys(Vector3.ZERO)
	RecordFixture.remove(path)
	DirAccess.remove_absolute(lang_path)
	print("DRIVING_CROSSOVER_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
