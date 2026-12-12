extends SceneTree

## Actual raw touch through viewport GUI routing, without global emulation.
const Language := preload("res://ui/interface_language.gd")
var failures: Array[String] = []
var checks := 0

func _init() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error("TOUCH_UI: " + message)

func _frames(count := 2) -> void:
	for _i in count:
		await process_frame

func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

func _touch(index: int, point: Vector2, down: bool, canceled := false, device := 0) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = down
	event.canceled = canceled
	event.device = device
	Input.parse_input_event(event)

func _drag(index: int, point: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = point
	event.relative = relative
	Input.parse_input_event(event)

func _tap(control: Control, index := 7) -> void:
	var point := _center(control)
	_touch(index, point, true)
	await _frames()
	_touch(index, point, false)
	await _frames()

func _mouse(control: Control) -> void:
	var point := _center(control)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		Input.parse_input_event(event)
		await _frames()

func _run() -> void:
	OS.set_environment("RM_FORCE_TOUCH", "1")
	Language.prefs_path = "user://touch-ui-qa-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(4)
	var hud: CanvasLayer = game.hud
	var camera: Node3D = game.camera_rig
	var start := _center(hud.resume)
	var starts := [0]
	hud.resume.pressed.connect(func(): starts[0] += 1)
	_check(not Input.emulate_mouse_from_touch, "main scene does not enable global mouse emulation")
	_touch(3, start, true)
	await _frames()
	_check(starts[0] == 0 and not game.match_started and camera.touch_points.is_empty(), "start touch waits for release and never captures camera")
	_touch(4, start, true)
	_touch(4, start, false)
	await _frames()
	_check(starts[0] == 0 and not game.match_started, "foreign finger cannot release the held Start")
	_touch(3, start, false, true)
	await _frames()
	_check(starts[0] == 0 and not game.match_started, "canceled touch cannot activate Start")
	_touch(3, start, true)
	await _frames()
	_touch(3, start + Vector2(-200, 0), false)
	await _frames()
	_check(starts[0] == 0, "release outside original control does not activate")
	_touch(3, start, true)
	await _frames()
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_touch(3, start, false)
	await _frames()
	_check(starts[0] == 0, "focus loss cancels captured UI pointer")
	_touch(3, start, true, false, InputEvent.DEVICE_ID_EMULATION)
	_touch(3, start, false, false, InputEvent.DEVICE_ID_EMULATION)
	await _frames()
	_check(starts[0] == 0, "mouse-generated touch fallback cannot double-activate native Button")
	await _tap(hud.standard, 5)
	_check(not game.practice_mode and not game.match_started and hud.standard.button_pressed, "ordinary raw toggle selects Standard without starting")
	await _tap(hud.practice, 5)
	_check(game.practice_mode and hud.practice.button_pressed, "raw toggle restores Practice")
	await _tap(hud.resume, 3)
	_check(game.running and starts[0] == 1 and not hud.shade.visible and not game._mouse_fire, "raw tap starts exactly once, with no gameplay mouse fire")
	await _frames()
	var sticks := game.get_node("TouchControls")
	var stick_point := _center(sticks.move_stick) + Vector2(60, 0)
	var menu_point := _center(hud.controls)
	_touch(9, stick_point, true)
	_touch(8, menu_point, true)
	await _frames()
	_check(sticks.move_stick.pointer == 9 and game._virtual_move.length() > 0.0 and camera.touch_points.is_empty(), "separate UI and movement finger IDs coexist")
	_touch(8, menu_point, false)
	await _frames()
	_check(hud.shade.visible and not game.running and sticks.move_stick.pointer == -1, "tap pauses and clears only then the active gameplay gestures")
	_touch(9, stick_point, false)
	await _tap(hud.resume, 8)
	_check(game.running and not hud.shade.visible and starts[0] == 2, "same released index can activate Resume exactly once")
	await _tap(hud.controls, 8)
	var original: Node = game.robots[0]
	await _tap(hud.restart, 8)
	_check(hud.restarting and game.robots[0] == original, "raw restart opens confirmation without resetting")
	await _tap(hud.restart, 8)
	_check(not hud.restarting and game.robots[0] == original, "raw confirmation cancel keeps current actor")
	await _tap(hud.restart, 8)
	await _tap(hud.resume, 8)
	_check(not is_instance_valid(original) and not game.match_started and hud.shade.visible, "raw confirm resets to safe briefing, not an automatically running match")
	await _mouse(hud.resume)
	_check(game.running and starts[0] == 4 and not game._mouse_fire, "native mouse remains equivalent and exactly-once")
	await _tap(hud.controls, 8)
	var before_emulation := int(starts[0])
	Input.emulate_mouse_from_touch = true
	await _tap(hud.resume, 0)
	Input.emulate_mouse_from_touch = false
	_check(game.running and starts[0] == before_emulation + 1, "if emulation is enabled, only the native mouse path activates")

	root.size = Vector2i(640, 360)
	await _frames(4)
	await _tap(hud.controls, 8)
	_check(hud.shade.visible and hud.scroll.get_v_scroll_bar().visible, "compact pause shows real scroll viewport")
	var english_before: bool = hud.english
	var swipe_start := _center(hud.resume)
	var scroll_before: int = hud.scroll.scroll_vertical
	_touch(12, swipe_start, true)
	await _frames()
	_drag(12, swipe_start + Vector2(0, -210), Vector2(0, -210))
	await _frames(4)
	_check(hud.scroll.scroll_vertical > scroll_before, "raw swipe beginning on a Button scrolls compact pause")
	_touch(12, swipe_start + Vector2(0, -210), false)
	await _frames()
	_check(not game.running and hud.shade.visible and not hud.restarting and hud.english == english_before and not game._mouse_fire, "compact swipe never activates origin or destination buttons")
	var lang_point := _center(hud.language)
	var scroll_view: Rect2 = hud.scroll.get_global_rect()
	_check(scroll_view.has_point(lang_point), "bottom language action is reachable after raw swipe")
	await _tap(hud.language, 12)
	_check(hud.english != english_before and not game.running, "new tap after swipe activates bottom control without resuming")

	root.size = Vector2i(1440, 900)
	await _frames(4)
	hud.scroll.scroll_vertical = 0
	await _frames()
	await _tap(hud.trials, 12)
	await _frames(4)
	_check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/driving_trials.tscn", "raw mode button enters packaged driving-trials scene")
	# A single uninterrupted native touch route across both input policies.
	# Trials temporarily enables first-finger mouse emulation for its native buttons.
	_check(Input.emulate_mouse_from_touch, "trials enables its own button input only while active")
	await _tap(current_scene.hud.back, 0)
	await _frames(5)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and current_scene.hud.shade.visible and not current_scene.match_started, "returning to arena presents a fresh actionable briefing")
	await _tap(current_scene.hud.resume, 12)
	_check(current_scene.running and not current_scene.hud.shade.visible, "raw Start works after scene route round-trip")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Language.prefs_path))
	if failures.is_empty():
		print("GODOT_TOUCH_UI_OK checks=%d" % checks)
		quit(0)
	else:
		print("GODOT_TOUCH_UI_FAIL checks=%d failures=%d" % [checks, failures.size()])
		quit(1)
