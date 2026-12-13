extends SceneTree
## Use the actual input singleton dispatch, including Godot's touch-to-mouse emulation.
const Scene := preload("res://scenes/driving_trials.tscn")
const State := preload("res://training/trial_state.gd")
const Language := preload("res://ui/interface_language.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
var checks := 0
var failures := 0
var starts := 0
var brakes := 0
var path := "user://trial-native-touch-test-%d.cfg" % OS.get_process_id()
var locale_path := "user://trial-native-touch-locale-%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("TRIAL_NATIVE_TOUCH: " + reason)

func _run() -> void:
	Language.prefs_path = locale_path
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var before := Input.emulate_mouse_from_touch
	check(not before, "main project raw input default is off")
	var game: Node3D = Scene.instantiate()
	game.record_file = path
	root.add_child(game)
	current_scene = game
	await process_frame
	await process_frame
	check(Input.emulate_mouse_from_touch, "trial opts into native UI tap handling")
	game.hud.touch_row.visible = true
	game.hud.start_requested.connect(func(): starts += 1)
	game.hud.brake_button.held_changed.connect(func(value: bool):
		if value:
			brakes += 1
	)
	await process_frame
	var start_position: Vector2 = game.hud.start_button.get_global_rect().get_center()
	await _finger(0, start_position, true)
	await _drag(0, start_position - Vector2(0, 140), Vector2(0, -140))
	await _finger(0, start_position - Vector2(0, 140), false)
	check(starts == 0 and game.state.phase == State.Phase.READY, "drag out did not start")
	await _finger(0, start_position, true)
	await _finger(0, start_position, false, true)
	check(starts == 0, "canceled in-bounds touch did not start")
	await _tap(game.hud.start_button)
	check(starts == 1 and game.state.phase == State.Phase.COUNTDOWN, "native button tap starts exactly once")
	await _tap(game.hud.pause_button)
	check(game.state.phase == State.Phase.PAUSED, "native button tap pauses")
	await _tap(game.hud.pause_button)
	check(game.state.phase == State.Phase.COUNTDOWN, "native button tap resumes")

	var pad: Control = game.hud.touch_pad
	var brake: Button = game.hud.brake_button
	var p := pad.get_global_rect().get_center() + Vector2(45, 0)
	var b := brake.get_global_rect().get_center()
	await _finger(0, p, true)
	check(pad.finger == 0 and not pad.mouse_down and game.touch_movement.x > 0.8, "raw steering did not acquire synthetic mouse ownership")
	await _finger(1, b, true)
	check(brakes == 1 and game.hud.brake_held and game.touch_movement.x > 0.8, "second finger brakes once while steering")
	await _drag(0, p + Vector2(540, 0), Vector2(540, 0))
	check(game.touch_movement.x >= 0.99 and game.hud.brake_held, "drag outside stays captured and independent")
	await _finger(0, p + Vector2(540, 0), false)
	check(game.touch_movement == Vector2.ZERO and game.hud.brake_held, "steering release outside does not release brake")
	await _finger(1, b + Vector2(-410, 10), false)
	check(not game.hud.brake_held and brake.finger == -1, "brake released even outside its rectangle")
	await _finger(0, b, true)
	check(brakes == 2 and game.hud.brake_held, "primary finger brake has no duplicate synthetic press")
	await _finger(0, b, false)
	check(not game.hud.brake_held, "primary finger brake released")

	await _tap(game.hud.ghost_button)
	check(game.ghost_enabled and game.records.ghost_enabled, "native checkbox toggles exactly once")
	root.size = Vector2i(640, 360)
	await process_frame
	await process_frame
	var chooser: Control = game.hud.course_picker
	var prev_button: Button = chooser.previous
	var next_button: Button = chooser.next
	check(root.get_visible_rect().encloses(chooser.get_global_rect()) and prev_button.size.y >= 44 and next_button.size.y >= 44, "compact selector fits with touch-size targets")
	var point := prev_button.get_global_rect().get_center()
	await _finger(0, point, true)
	await _finger(0, point, false, true)
	check(game.course_index == 0, "canceled selector tap does not change course")
	await _finger(0, point, true)
	await _drag(0, point + Vector2(0, 100), Vector2(0, 100))
	await _finger(0, point + Vector2(0, 100), false)
	check(game.course_index == 0, "selector drag out does not change course")
	await _tap(prev_button)
	check(game.course_index == game.courses.size() - 1 and chooser.name_label.text.begins_with("04 /"), "previous wraps from first to last and labels the new course")
	await _tap(next_button)
	check(game.course_index == 0, "next wraps from last to first")
	root.size = Vector2i(1280, 800)
	await process_frame
	await process_frame
	await _tap(game.hud.language_button)
	check(game.hud.title.text == "驾驶试炼" and chooser.name_label.text == "01 / 流线" and chooser.next.text == "下一条", "native language tap redraws selector and keeps selected course")
	await _finger(0, p, true)
	check(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "primary touch latched an emulated mouse press")
	game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await process_frame
	check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and game.touch_movement == Vector2.ZERO and not game.hud.brake_held, "focus loss releases emulated and raw controls")
	await _finger(0, p, false)
	await _finger(0, p, true)
	check(game.touch_movement.x > 0.8, "new press works after cancellation")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	Input.flush_buffered_events()
	for frame in 3:
		await process_frame
	check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main.tscn", "Esc returns through actual scene transition with a finger held")
	check(Input.emulate_mouse_from_touch == before and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "round trip restores global raw touch without a stuck mouse press")
	await _finger(0, p, false)
	check(not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "late physical release has no stale effect on match")
	var match_hud: Node = current_scene.get_node("HUD")
	await _tap(match_hud.trials)
	for frame in 2:
		await process_frame
	check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/driving_trials.tscn" and Input.emulate_mouse_from_touch, "actual main entry re-enables scene-local handling")
	await _tap(current_scene.hud.back)
	for frame in 3:
		await process_frame
	check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main.tscn" and not Input.emulate_mouse_from_touch, "touch on back returns to main and disables emulation")
	check(not current_scene.match_started and not current_scene.running and current_scene.hud.shade.visible, "trial return must stop on the briefing")
	await _tap(current_scene.hud.resume)
	check(current_scene.match_started and current_scene.running and not current_scene._mouse_fire, "first raw touch after a complete trial round trip starts without leaked mouse fire")
	RecordFixture.remove(path)
	DirAccess.remove_absolute(locale_path)
	print("DRIVING_TOUCH_BUTTONS_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _tap(control: Control) -> void:
	var p := control.get_global_rect().get_center()
	await _finger(0, p, true)
	await _finger(0, p, false)

func _finger(index: int, position: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _drag(index: int, position: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	event.relative = relative
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
