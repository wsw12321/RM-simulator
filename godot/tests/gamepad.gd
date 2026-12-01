extends SceneTree
## Optional controller through actual joypad events, native menu focus and CharacterBody movement.
const Main := preload("res://scenes/main.tscn")
const PRIMARY := 5
const SECONDARY := 6
# Godot 4.3's untouched built-in directional events target device zero.
const NATIVE := 0
var checks := 0
var failures := 0
var focus_moves := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("GAMEPAD: " + reason)

func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	root.gui_focus_changed.connect(func(_control): focus_moves += 1)
	var game: Node3D = Main.instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(5)
	var pad := game.get_node("GamepadControls")
	var red: CharacterBody3D = game.robots[0]
	_check(not game.gamepad_enabled and game.get_match_phase() == &"ready", "new game is opted out and inactive")
	game.hud.practice.grab_focus()
	var built_in_moves := focus_moves
	await _tap(NATIVE, JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == game.hud.standard and focus_moves == built_in_moves + 1, "opt-out preserves Godot's native single D-pad focus move in Ready")
	_axis(NATIVE, JOY_AXIS_LEFT_X, -0.9)
	await _frames(3)
	_axis(NATIVE, JOY_AXIS_LEFT_X, 0)
	_check(root.gui_get_focus_owner() == game.hud.practice, "opt-out also preserves Godot's built-in Ready stick focus")
	await _tap(NATIVE, JOY_BUTTON_A)
	await _tap(NATIVE, JOY_BUTTON_START)
	_check(game.practice_mode and not game.match_started and game.elapsed == 0.0, "opt-out does not add A or Start actions")
	game.set_gamepad_enabled(true)
	_connection(PRIMARY, true)
	_connection(SECONDARY, true)
	_check(game.gamepad_enabled, "desktop explicitly opts into this scene's controls")
	var changes := focus_moves
	await _tap(PRIMARY, JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == game.hud.standard and focus_moves == changes + 1, "D-pad moves native focus exactly once")
	await _tap(PRIMARY, JOY_BUTTON_A)
	_check(not game.practice_mode and game.get_match_phase() == &"ready", "A activates the focused pace, not Start")
	await _tap(PRIMARY, JOY_BUTTON_START)
	_check(not game.match_started and game.elapsed == 0.0, "controller START does not consent to starting a new round")
	game.hud.practice.grab_focus()
	_button(PRIMARY, JOY_BUTTON_A, true)
	game.hud.resume.grab_focus()
	_button(PRIMARY, JOY_BUTTON_A, false)
	await _frames(3)
	_check(not game.practice_mode and not game.match_started, "held A cannot transfer to a different focus target")
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0.19)
	_axis(PRIMARY, JOY_AXIS_LEFT_Y, 0.19)
	_axis(PRIMARY, JOY_AXIS_RIGHT_X, 0.9)
	await _frames(8)
	_check(pad.movement().is_zero_approx() and game.elapsed == 0.0, "guide screen does not accept analog movement")
	var start_count := [0]
	game.hud.resume.pressed.connect(func(): start_count[0] += 1)
	await _tap(PRIMARY, JOY_BUTTON_A)
	_check(game.running and start_count[0] == 1 and game.get_match_phase() == &"active", "focused native A is explicit Start exactly once")
	var start := red.global_position
	var yaw: float = game.camera_rig.yaw
	await _frames(10)
	_check(red.global_position.is_equal_approx(start) and is_equal_approx(game.camera_rig.yaw, yaw), "held briefing axes do not move or orbit immediately on live entry")
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0)
	_axis(PRIMARY, JOY_AXIS_LEFT_Y, 0)
	_axis(PRIMARY, JOY_AXIS_RIGHT_X, 0)
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0.12)
	_axis(PRIMARY, JOY_AXIS_LEFT_Y, 0.09)
	await _frames(10)
	_check(red.global_position.distance_to(start) < 0.015 and pad.movement().is_zero_approx(), "minor stick drift is rejected by radial dead zone")
	_axis(PRIMARY, JOY_AXIS_LEFT_Y, 0)
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0.94)
	await _frames(24)
	_check(red.global_position.distance_to(start) > 1.0 and pad.movement().x > 0.8, "left-stick event moves engine actor through native gameplay")
	_axis(SECONDARY, JOY_AXIS_LEFT_X, -0.95)
	_check(pad.movement().x > 0.8, "a second paired pad cannot override the active player's stick")
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0)
	var pitch: float = game.camera_rig.pitch
	_axis(PRIMARY, JOY_AXIS_RIGHT_X, 0.8)
	_axis(PRIMARY, JOY_AXIS_RIGHT_Y, -0.65)
	await _frames(9)
	_check(not is_equal_approx(game.camera_rig.yaw, yaw) and not is_equal_approx(game.camera_rig.pitch, pitch), "right stick orbits the real camera horizontally and vertically")
	await _tap(PRIMARY, JOY_BUTTON_A)
	_check(game.running and game.projectiles.is_empty() and not game._keyboard_fire and not game._virtual_fire, "A has no live shooting or Start side effect")
	_button(PRIMARY, JOY_BUTTON_A, true)
	await _tap(PRIMARY, JOY_BUTTON_START)
	_check(game.get_match_phase() == &"paused" and game.hud.shade.visible, "Start opens native pause desk")
	_button(PRIMARY, JOY_BUTTON_A, false)
	await _frames(4)
	_check(game.get_match_phase() == &"paused", "A held across pause cannot activate the newly focused resume")
	var held_yaw: float = game.camera_rig.yaw
	_axis(PRIMARY, JOY_AXIS_LEFT_X, -0.9)
	_axis(PRIMARY, JOY_AXIS_RIGHT_X, -0.95)
	await _frames(5)
	_check(is_equal_approx(game.camera_rig.yaw, held_yaw) and pad.movement().is_zero_approx(), "pause freezes the view and movement despite menu stick input")
	await _tap(PRIMARY, JOY_BUTTON_B)
	_check(game.get_match_phase() == &"active" and not game.hud.shade.visible, "B closes paused desk through its native transition")
	await _frames(6)
	_check(pad.movement().is_zero_approx() and is_equal_approx(game.camera_rig.yaw, held_yaw), "resume requires neutral before adopting held axes")
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0)
	_axis(PRIMARY, JOY_AXIS_RIGHT_X, 0)
	_axis(PRIMARY, JOY_AXIS_RIGHT_Y, 0)
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0.9)
	await _frames(4)
	_check(pad.movement().x > 0.8, "released and re-deflected stick can move again")
	_connection(PRIMARY, false)
	_axis(SECONDARY, JOY_AXIS_LEFT_X, -0.90)
	_check(pad.movement().is_zero_approx(), "disconnect clears commands and previously held other pad cannot take over")
	_axis(SECONDARY, JOY_AXIS_LEFT_X, 0)
	_axis(SECONDARY, JOY_AXIS_LEFT_X, 0.17)
	_check(pad.movement().is_zero_approx(), "secondary sub-deadzone noise cannot claim ownership")
	_connection(PRIMARY, true)
	var before_reconnect_yaw: float = game.camera_rig.yaw
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0.95)
	_axis(PRIMARY, JOY_AXIS_RIGHT_X, 0.95)
	await _tap(PRIMARY, JOY_BUTTON_START)
	await _frames(5)
	_check(game.running and pad.movement().is_zero_approx() and is_equal_approx(game.camera_rig.yaw, before_reconnect_yaw), "reconnection cannot reuse a held button or non-neutral axes")
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0)
	_axis(PRIMARY, JOY_AXIS_RIGHT_X, 0)
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0.85)
	await _frames(4)
	_check(pad.movement().x > 0.7, "neutral then fresh input reclaims reconnected device")
	await _tap(SECONDARY, JOY_BUTTON_START)
	_check(game.running, "other device cannot pause owner session")
	await _tap(PRIMARY, JOY_BUTTON_START)
	_check(game.get_match_phase() == &"paused", "a real fresh Start works again after reconnect release")
	await _tap(PRIMARY, JOY_BUTTON_START)
	_check(game.running, "owner Start intentionally resumes the paused gameplay")
	game.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _tap(PRIMARY, JOY_BUTTON_START)
	_check(game.get_match_phase() == &"paused" and pad.movement().is_zero_approx(), "out-of-focus controller does not resume or steer")
	game.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	await _tap(PRIMARY, JOY_BUTTON_START)
	_check(game.running, "focused fresh controller input can explicitly resume")
	game.set_gamepad_enabled(false)
	_axis(PRIMARY, JOY_AXIS_LEFT_X, 0.99)
	# Test keyboard on a clear platform, not against the baffle reached by practice.
	red.global_position = Vector3(-7, 0, -4)
	red.velocity = Vector3.ZERO
	var keyboard_origin: Vector3 = red.global_position
	Input.action_press(&"move_forward")
	await _frames(12)
	Input.action_release(&"move_forward")
	_check(not game.gamepad_enabled and pad.movement().is_zero_approx() and red.global_position.distance_to(keyboard_origin) > 0.12, "opt-out leaves keyboard locomotion unchanged")
	await _frames(18) # let prior keyboard acceleration settle
	var stopped: Vector3 = red.global_position
	var opted_out_yaw: float = game.camera_rig.yaw
	_axis(NATIVE, JOY_AXIS_LEFT_X, 0.95)
	_axis(NATIVE, JOY_AXIS_RIGHT_X, 0.95)
	await _tap(NATIVE, JOY_BUTTON_START)
	await _frames(8)
	_check(game.running and is_equal_approx(game.camera_rig.yaw, opted_out_yaw) and red.global_position.distance_to(stopped) < 0.015, "opt-out does not add live controller movement, orbit, or pause")
	_axis(NATIVE, JOY_AXIS_RIGHT_X, 0)
	_axis(NATIVE, JOY_AXIS_LEFT_X, 0)
	game.hud.toggle_menu()
	await _frames(3)
	var paused_focus := root.gui_get_focus_owner()
	var paused_elapsed: float = game.elapsed
	await _tap(NATIVE, JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner() != paused_focus and game.get_match_phase() == &"paused", "opt-out preserves native D-pad focus in the pause desk")
	await _tap(NATIVE, JOY_BUTTON_A)
	await _tap(NATIVE, JOY_BUTTON_START)
	_check(not game.running and game.elapsed == paused_elapsed, "opt-out A and Start do not resume the paused game")
	game.hud.toggle_menu()
	await _frames(3)
	game.set_gamepad_enabled(true)
	# Simulate ID-disconnect/reconnect with centered controls and one real release.
	_connection(SECONDARY, true)
	await _tap(SECONDARY, JOY_BUTTON_START)
	_check(game.get_match_phase() == &"paused", "new unheld pad can navigate after a fresh opt-in")
	game.hud.trials.grab_focus()
	await _tap(SECONDARY, JOY_BUTTON_A)
	for i in 6:
		await process_frame
	var trial := current_scene
	_check(trial != game and trial.scene_file_path == "res://scenes/driving_trials.tscn", "controller can activate the actual matching menu item")
	_button(SECONDARY, JOY_BUTTON_A, false)
	_axis(SECONDARY, JOY_AXIS_LEFT_X, 0.99)
	await _frames(4)
	_check(trial.state.phase == 0 and trial.state.elapsed == 0.0, "scene exit cannot bleed held commands into training")
	var before_action := InputMap.action_get_events(&"move_forward").size()
	trial.exit_to_match()
	for i in 8:
		await process_frame
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.gamepad_enabled, "new match screen defaults to opt-out after returning")
	_check(InputMap.action_get_events(&"move_forward").size() == before_action and not Input.emulate_mouse_from_touch, "gamepad never changes project mappings or touch emulation")
	current_scene.queue_free()
	await process_frame
	print("GODOT_GAMEPAD_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _connection(device: int, connected: bool) -> void:
	# Headless has no physical controller; drive the same engine connection signal.
	Input.joy_connection_changed.emit(device, connected)

func _button(device: int, index: JoyButton, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = index
	ev.pressed = down
	ev.pressure = 1.0 if down else 0.0
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _axis(device: int, axis: JoyAxis, amount: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = device
	ev.axis = axis
	ev.axis_value = amount
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _tap(device: int, index: JoyButton) -> void:
	_button(device, index, true)
	await process_frame
	_button(device, index, false)
	await _frames(3)

func _frames(count: int) -> void:
	for i in count:
		await physics_frame
	await process_frame
