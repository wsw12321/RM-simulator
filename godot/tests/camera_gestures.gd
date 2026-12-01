extends SceneTree

## Native viewport input, including two independent touchscreen pointers.
var failures: Array[String] = []
var checks := 0

func _init() -> void:
    call_deferred("_run")

func _check(value: bool, message: String) -> void:
    checks += 1
    if not value:
        failures.append(message)
        push_error("CAMERA_GESTURES: " + message)

func _frames(count: int = 2) -> void:
    for _i in count:
        await process_frame

func _touch(index: int, position: Vector2, pressed: bool) -> void:
    var event := InputEventScreenTouch.new()
    event.index = index
    event.position = position
    event.pressed = pressed
    Input.parse_input_event(event)

func _drag(index: int, position: Vector2, relative: Vector2) -> void:
    var event := InputEventScreenDrag.new()
    event.index = index
    event.position = position
    event.relative = relative
    Input.parse_input_event(event)

func _run() -> void:
    OS.set_environment("RM_FORCE_TOUCH", "1")
    root.size = Vector2i(1440, 900)
    var game: Node3D = load("res://scenes/main.tscn").instantiate()
    root.add_child(game)
    await _frames(4)
    var camera: Node3D = game.camera_rig
    var ui: Node = game.hud
    var center := Vector2(650, 390)
    var ui_point: Vector2 = ui.resume.get_global_rect().get_center()
    _touch(20, ui_point, true)
    await _frames()
    _check(camera.touch_points.is_empty(), "a touch starting on the ready button does not begin camera orbit")
    _touch(20, ui_point, false)
    await _frames()
    # In this isolated camera probe the engine contract is invoked explicitly;
    # desktop_input/pitwall_qa separately verify the real Start button action.
    game.start_match()
    game.set_physics_process(false)
    for actor in game.robots:
        actor.set_physics_process(false)
    await _frames()
    var yaw_before: float = camera.yaw
    var pitch_before: float = camera.pitch
    _touch(20, center, true)
    await _frames()
    _check(camera.touch_points.has(20), "arena touch captures its native pointer ID")
    _drag(20, center + Vector2(60, 20), Vector2(60, 20))
    await _frames()
    _check(camera.yaw < yaw_before and camera.pitch < pitch_before, "one arena finger orbits and tilts the native view")
    var first_point := center + Vector2(60, 20)
    var second_point := first_point + Vector2(100, 0)
    _touch(21, second_point, true)
    await _frames()
    var two_yaw: float = camera.yaw
    var two_pitch: float = camera.pitch
    var distance_before: float = camera.distance
    _drag(21, second_point + Vector2(120, 0), Vector2(120, 0))
    await _frames()
    _check(camera.touch_points.size() == 2, "two independent arena fingers are retained")
    _check(camera.distance < distance_before, "spreading fingers zooms in")
    _check(camera.yaw == two_yaw and camera.pitch == two_pitch, "pinching does not simultaneously rotate the view")
    _drag(21, first_point + Vector2(40, 0), Vector2(-180, 0))
    await _frames()
    _check(camera.distance > distance_before, "bringing fingers together zooms out")
    _touch(21, Vector2(1200, 80), false)
    await _frames()
    _check(camera.touch_points.size() == 1 and camera.touch_points.has(20), "release over HUD removes only that camera pointer")
    var continuation_yaw: float = camera.yaw
    _drag(20, first_point + Vector2(20, 0), Vector2(20, 0))
    await _frames()
    _check(absf(camera.yaw - continuation_yaw + 6.4) < 0.001, "remaining finger continues orbit without a pinch jump")
    game.set_running(false)
    await _frames()
    _check(camera.touch_points.is_empty() and camera.last_pinch == 0.0, "pause cancels all captured gesture state")
    _touch(20, first_point, false)
    game.set_running(true)
    await _frames()
    var controls: CanvasLayer = game.get_node("TouchControls")
    var stick_point: Vector2 = controls.move_stick.get_global_rect().get_center() + Vector2(60, 0)
    _touch(30, stick_point, true)
    _touch(31, center, true)
    await _frames()
    _check(controls.move_stick.pointer == 30 and camera.touch_points.size() == 1 and camera.touch_points.has(31), "movement stick and arena orbit keep separate owners")
    var mixed_yaw: float = camera.yaw
    _drag(31, center + Vector2(30, 0), Vector2(30, 0))
    await _frames()
    _check(camera.yaw != mixed_yaw and game._virtual_move.length() > 0.0, "camera can orbit while the other finger holds movement")
    game._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
    await _frames()
    _check(camera.touch_points.is_empty() and controls.move_stick.pointer == -1, "focus loss releases both camera and movement capture")
    _touch(30, stick_point, false)
    _touch(31, center, false)
    await _frames()
    game.free()
    await process_frame
    if failures.is_empty():
        print("GODOT_CAMERA_GESTURES_OK checks=%d" % checks)
        quit(0)
    else:
        print("GODOT_CAMERA_GESTURES_FAIL checks=%d failures=%d" % [checks, failures.size()])
        quit(1)
