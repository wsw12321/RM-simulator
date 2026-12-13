extends SceneTree

## Real Input.parse_input_event -> viewport GUI -> unhandled gameplay routing.
## Unlike direct method probes, this catches full-screen UI swallowing the field.
var game: Node3D
var failures: Array[String] = []
var checks := 0

func _init() -> void:
    call_deferred("_run")

func _check(condition: bool, message: String) -> void:
    checks += 1
    if not condition:
        failures.append(message)
        push_error("INPUT: " + message)

func _wait(count := 2) -> void:
    for _index in count:
        await physics_frame
    await process_frame

func _key(code: Key, pressed: bool) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.physical_keycode = code
    event.pressed = pressed
    Input.parse_input_event(event)

func _motion(point: Vector2, relative := Vector2.ZERO) -> void:
    var event := InputEventMouseMotion.new()
    event.position = point
    event.global_position = point
    event.relative = relative
    Input.parse_input_event(event)

func _button(button: MouseButton, point: Vector2, pressed: bool) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = button
    event.position = point
    event.global_position = point
    event.pressed = pressed
    Input.parse_input_event(event)

func _click(control: Control) -> void:
    var point := control.get_global_rect().get_center()
    _motion(point)
    _button(MOUSE_BUTTON_LEFT, point, true)
    await process_frame
    _button(MOUSE_BUTTON_LEFT, point, false)
    await _wait()

func _run() -> void:
    root.size = Vector2i(1440, 900)
    OS.set_environment("RM_FORCE_TOUCH", "0")
    game = load("res://scenes/main.tscn").instantiate()
    root.add_child(game)
    await _wait(3)
    game.robots[1].set_physics_process(false)
    var hud: CanvasLayer = game.get_node("HUD")
    _check(hud.shade.visible and not game.match_started and not game.running, "first launch opens the driver brief with no active simulation")
    _key(KEY_ESCAPE, true)
    _key(KEY_ESCAPE, false)
    await _wait()
    _check(hud.shade.visible and not game.match_started, "Escape cannot accidentally start the match from the brief")
    var red: CharacterBody3D = game.robots[0]
    var briefing_origin := red.global_position
    _key(KEY_W, true)
    await _wait(4)
    await _click(hud.resume)
    await _wait(8)
    _check(red.global_position.is_equal_approx(briefing_origin), "held briefing movement cannot cross Start")
    _check(game.running and game.match_started and not hud.shade.visible and not game._mouse_fire, "explicit start enters the arena without leaking its click")
    var camera: Node3D = game.get_node("CameraRig")
    var free_point := Vector2(720, 450)
    _motion(free_point)
    await process_frame
    _check(root.gui_get_hovered_control() == null, "arena center is not covered by a blocking HUD Control")
    var start: Vector3 = red.global_position
    _key(KEY_D, true)
    await _wait(16)
    _key(KEY_D, false)
    await _wait(24)
    _check(red.global_position.distance_to(start) > 0.5, "a fresh D event moves the player while the briefing W remains blocked")
    _check(red.velocity.length() < 0.01, "fresh key release brakes movement while the stale key stays blocked")
    start = red.global_position
    _key(KEY_W, false)
    _key(KEY_W, true)
    await _wait(15)
    _key(KEY_W, false)
    await _wait(20)
    _check(red.global_position.distance_to(start) > 0.5, "an actual release followed by a fresh W press re-arms movement")

    var yaw_before: float = camera.yaw
    var shot_count: int = game.projectiles.size()
    _button(MOUSE_BUTTON_LEFT, free_point, true)
    await _wait(2)
    _check(game.projectiles.size() > shot_count, "LMB on arena reaches gameplay and fires")
    _check(camera.yaw == yaw_before and not camera.dragging, "firing does not also orbit")
    _button(MOUSE_BUTTON_LEFT, free_point, false)
    await _wait()
    _check(not game._mouse_fire, "LMB release clears held fire")

    shot_count = game.projectiles.size()
    _button(MOUSE_BUTTON_RIGHT, free_point, true)
    _motion(free_point + Vector2(60, 0), Vector2(60, 0))
    await _wait()
    _check(camera.dragging and camera.yaw != yaw_before, "RMB drag reaches canonical camera through GUI")
    _check(game.projectiles.size() <= shot_count, "orbit does not fire a shot")
    var menu_point: Vector2 = hud.controls.get_global_rect().get_center()
    _button(MOUSE_BUTTON_RIGHT, menu_point, false)
    await _wait()
    _check(not camera.dragging, "RMB release over menu button terminates orbit")
    _motion(free_point)

    shot_count = game.projectiles.size()
    await _click(hud.controls)
    _check(hud.shade.visible and not game.running, "real menu click opens pause")
    _check(not game._mouse_fire and game.projectiles.size() == shot_count, "menu click cannot fire through UI")
    var paused: Vector3 = red.global_position
    _key(KEY_W, true)
    await _wait(12)
    _check(red.global_position == paused, "movement key cannot advance a paused game")
    await _click(hud.resume)
    await _wait(10)
    _check(red.global_position == paused, "held movement in Pause cannot cross Resume")
    _key(KEY_W, false)
    _check(game.running and not hud.shade.visible, "real resume click returns to play")
    _check(root.gui_get_focus_owner() == null, "resume clears button keyboard focus")

    _motion(free_point)
    await _wait(30)
    shot_count = game.projectiles.size()
    _key(KEY_SPACE, true)
    await _wait(2)
    _key(KEY_SPACE, false)
    await process_frame
    _check(game.projectiles.size() > shot_count, "Space fires after returning from menu")
    _check(not game._keyboard_fire, "Space release clears held fire")
    _key(KEY_ESCAPE, true)
    _key(KEY_ESCAPE, false)
    await _wait()
    _check(hud.shade.visible and not game.running, "Escape opens menu once, without double-toggle")
    _key(KEY_ESCAPE, true)
    _key(KEY_ESCAPE, false)
    await _wait()
    _check(not hud.shade.visible and game.running, "Escape closes menu once")
    _key(KEY_P, true)
    _key(KEY_P, false)
    await _wait()
    _check(hud.shade.visible and not game.running, "P opens the same pause desk")

    var original: Node = red
    var elapsed: float = game.elapsed
    await _click(hud.restart)
    _check(hud.restarting and is_instance_valid(original), "restart first presents confirmation and preserves round")
    _key(KEY_ESCAPE, true)
    _key(KEY_ESCAPE, false)
    await _wait()
    _check(not hud.restarting and hud.shade.visible and game.elapsed == elapsed, "Escape cancels restart without discarding the round")
    await _click(hud.restart)
    await _click(hud.resume)
    _check(not is_instance_valid(original) and not game.match_started and hud.shade.visible and game.robots.size() == 2, "confirmed restart creates exactly two fresh actors")
    _check(game._mouse_fire == false, "confirm restart does not leak its click into fire")
    await _click(hud.resume)
    _key(KEY_LEFT, true)
    await _wait(10)
    game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    await _wait()
    _check(not game.running and not game._mouse_fire and not camera.dragging, "focus loss clears held actions and pauses")
    var stopped := (game.robots[0] as CharacterBody3D).global_position
    game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
    await _click(hud.resume)
    await _wait(13)
    _check(game.running and (game.robots[0] as CharacterBody3D).global_position.is_equal_approx(stopped), "focus return and explicit resume still require releasing the held arrow")
    _key(KEY_LEFT, false)
    await _wait()
    game.free()
    await process_frame
    if failures.is_empty():
        print("GODOT_DESKTOP_INPUT_OK checks=%d" % checks)
        quit(0)
    else:
        print("GODOT_DESKTOP_INPUT_FAIL failures=%d checks=%d" % [failures.size(), checks])
        quit(1)
