extends SceneTree
## Actual trial scene and viewport button/keyboard/touch input, never the mock UI alone.
const Scene := preload("res://scenes/driving_trials.tscn")
const State := preload("res://training/trial_state.gd")
const Lesson := preload("res://training/trial_lesson.gd")
const Language := preload("res://ui/interface_language.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
var checks := 0
var debrief_notifications := 0
var failures := 0
var path := "user://trial-tutorial-test-%d.cfg" % OS.get_process_id()
var settings := "user://trial-tutorial-language-%d.cfg" % OS.get_process_id()
var capture_dir := OS.get_environment("RM_TUTORIAL_CAPTURE_DIR")

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("TUTORIAL_TEST: " + message)

func _run() -> void:
	Language.prefs_path = settings
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var cfg := ConfigFile.new()
	cfg.set_value("precision-v1", "best_seconds", 16.75)
	cfg.set_value("settings", "ghost_enabled", true)
	check(cfg.save(path) == OK, "ordinary trial record fixture saved")
	var before := RecordFixture.snapshot(path)
	var game: Node3D = Scene.instantiate()
	game.record_file = path
	root.add_child(game)
	current_scene = game
	game.finish_report_changed.connect(func(): debrief_notifications += 1)
	await process_frame
	game.select_course(2)
	await process_frame
	check(game.course.id == "precision-v1" and game.hud.timer_label.visible, "starts in ordinary timed trials")
	await _tap_native(game.hud.tutorial_button)
	check(game.tutorial and game.hud.title.text == "Driving basics", "discoverable trial-to-tutorial entry")
	check(game.state.phase == State.Phase.READY and not game.driver.enabled, "lesson waits for explicit start")
	check(not game.hud.timer_label.visible and not game.hud.best_label.visible and not game.hud.ghost_button.visible, "no timer, best, or ghost in lesson")
	await _capture("tutorial-en-ready")
	await _click(game.hud.start_button)
	check(game.state.phase == State.Phase.RUNNING and game.lesson.step == Lesson.Step.MOVE, "start opens movement step")
	await _click(_button(game, "Orbit >"))
	check(game.lesson.step == Lesson.Step.MOVE, "orbit cannot skip initial driving step")
	Input.action_press("move_forward")
	for frame in 60:
		await physics_frame
		if game.lesson.step != Lesson.Step.MOVE:
			break
	Input.action_release("move_forward")
	check(game.lesson.step == Lesson.Step.ORBIT and game.hud.status_label.text.begins_with("Movement complete"), "native movement advances and guides orbit")
	await _click(_button(game, "Orbit >"))
	for frame in 3:
		await physics_frame
	check(game.lesson.step == Lesson.Step.BRAKE and game.hud.status_label.text.begins_with("View turned"), "real camera orbit advances to braking step")

	game.hud.touch_row.visible = true
	for frame in 20:
		await physics_frame
	await _touch(game.hud.brake_button, 9, true)
	for frame in 10:
		await physics_frame
	check(game.lesson.step == Lesson.Step.BRAKE, "stationary brake cannot complete the step")
	await _touch(game.hud.brake_button, 9, false)
	await _click(game.hud.language_button)
	check(game.hud.title.text == "驾驶入门" and game.hud.status_label.text.begins_with("视角已转动"), "Chinese redraws active lesson and touch-specific hint")
	await _capture("tutorial-cn-brake")
	await _touch(game.hud.touch_pad, 2, true, Vector2(0, 49))
	for frame in 30:
		await physics_frame
		if Vector2(game.driver.velocity.x, game.driver.velocity.z).length() > 4.0:
			break
	check(Vector2(game.driver.velocity.x, game.driver.velocity.z).length() > 4.0, "touch pad builds actual native speed")
	await _touch(game.hud.brake_button, 9, true)
	for frame in 30:
		await physics_frame
		if game.lesson.step != Lesson.Step.BRAKE:
			break
	check(game.lesson.step == Lesson.Step.GATES, "second finger slows moving actor and unlocks the checks")
	await _touch(game.hud.touch_pad, 2, false)
	await _touch(game.hud.brake_button, 9, false)
	await _click(game.hud.pause_button)
	check(game.state.phase == State.Phase.PAUSED and game.lesson.step == Lesson.Step.GATES, "pausing preserves the lesson step")
	await _click(game.hud.pause_button)
	check(game.state.phase == State.Phase.RUNNING, "resume keeps the same lesson active")

	game.driver.teleport(game.course.gates[1])
	for frame in 6:
		await physics_frame
	check(game.state.next_gate == 0, "out-of-order native gate ignored")
	game.recover_driver()
	check(game.state.penalty == 0.0, "lesson recovery has no penalty")
	game.test_input_enabled = true
	for index in game.course.gates.size():
		for frame in 500:
			var dist: Vector3 = game.course.gates[index] - game.driver.global_position
			dist.y = 0.0
			game.test_movement = (dist * 1.5).limit_length(1.0)
			await physics_frame
			if game.state.next_gate > index:
				break
		check(game.state.next_gate > index, "native movement completes lesson checkpoint %d" % index)
	await process_frame
	check(game.lesson.step == Lesson.Step.DONE and game.state.phase == State.Phase.FINISHED, "lesson reaches a cooperative completion state")
	check(game.state.total() == 0.0 and game.capture.samples.is_empty(), "lesson never runs timer or ghost capture")
	check(game.finish_report.is_empty() and debrief_notifications == 0, "lesson completion never creates or publishes a debrief")
	check(RecordFixture.snapshot(path) == before, "completing lesson leaves personal scores and settings byte-identical")
	await _capture("tutorial-cn-complete")
	await _tap_native(game.hud.tutorial_button)
	check(not game.tutorial and game.course.id == "precision-v1" and game.state.phase == State.Phase.READY, "return restores selected timed trial, ready but not started")
	check(game.hud.timer_label.visible and game.hud.ghost_button.visible and game.records.best("precision-v1") == 16.75, "real trial stats and toggle restored")
	game.queue_free()
	await process_frame
	RecordFixture.remove(path)
	DirAccess.remove_absolute(settings)
	print("DRIVING_TUTORIAL_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _button(game: Node, text: String) -> Button:
	for candidate in game.hud.find_children("*", "Button", true, false):
		if candidate.text == text:
			return candidate
	return null

func _click(button: Control) -> void:
	if not is_instance_valid(button):
		check(false, "button missing")
		return
	await process_frame
	var pos := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = pos
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click, true)
		await process_frame

func _tap_native(control: Control) -> void:
	await process_frame
	var point := control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.index = 0
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame

func _touch(control: Control, index: int, down: bool, offset: Vector2 = Vector2.ZERO) -> void:
	await process_frame
	var touch := InputEventScreenTouch.new()
	touch.position = control.get_global_rect().get_center() + offset
	touch.index = index
	touch.pressed = down
	root.push_input(touch, true)
	await process_frame

func _capture(name: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png(capture_dir.path_join(name + ".png")) == OK, "saved real GL capture " + name)
