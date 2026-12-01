extends SceneTree

## Runs the shipped main scene with real Godot physics, not a parallel simulator.
## Usage: RM_HEADLESS_SMOKE=1 godot --headless --path godot --script res://tests/gameplay.gd
var failures: Array[String] = []
var checks := 0
var game: Node3D

func _init() -> void:
    call_deferred("_run")

func _check(condition: bool, message: String) -> void:
    checks += 1
    if not condition:
        failures.append(message)
        push_error("GAMEPLAY: " + message)

func _frames(count: int) -> void:
    for _index in count:
        await physics_frame
    # A physics_frame signal happens before the nodes' physics callbacks.
    await process_frame

func _run() -> void:
    OS.set_environment("RM_FORCE_TOUCH", "1")
    root.size = Vector2i(1440, 900)
    game = load("res://scenes/main.tscn").instantiate()
    root.add_child(game)
    await _frames(3)
    game.start_match()
    var arena: Node3D = game.get_node("Arena")
    var camera: Node3D = game.get_node("CameraRig")
    var red: CharacterBody3D = game.robots[0]
    var blue: CharacterBody3D = game.robots[1]
    _check(arena.get_node("Floor") is StaticBody3D, "main entry uses an engine floor")
    _check(game.robots.size() == 2, "two real actors spawn")
    _check(camera.get_node("Camera3D").current, "canonical camera is active")
    _check(game.get_node("TouchControls") != null, "main entry provides touch controls")

    game.set_physics_process(false)
    blue.set_physics_process(false)
    camera.yaw = 90.0
    camera._snap_view()
    var right: Vector2 = camera.movement_to_world(Vector2.RIGHT)
    var up: Vector2 = camera.movement_to_world(Vector2.UP)
    _check(right.distance_to(Vector2(0, -1)) < 0.001, "right follows a rotated view")
    _check(up.distance_to(Vector2(-1, 0)) < 0.001, "forward follows a rotated view")
    _check(is_equal_approx(camera.movement_to_world(Vector2.ONE).length(), 1.0), "diagonal movement is normalized")
    camera.zoom_step(-100.0)
    _check(camera.distance == camera.min_distance, "zoom clamps at near bound")
    camera.zoom_step(100.0)
    _check(camera.distance == camera.max_distance, "zoom clamps at far bound")
    var left_press := InputEventMouseButton.new()
    left_press.button_index = MOUSE_BUTTON_LEFT
    left_press.pressed = true
    camera._unhandled_input(left_press)
    _check(not camera.dragging, "LMB never orbits while firing")
    var right_press := InputEventMouseButton.new()
    right_press.button_index = MOUSE_BUTTON_RIGHT
    right_press.pressed = true
    camera._unhandled_input(right_press)
    _check(camera.dragging, "RMB starts an orbit")
    right_press.pressed = false
    camera._input(right_press)
    _check(not camera.dragging, "release over UI clears camera drag")
    camera.reset_view()

    red.global_position = Vector3(-6.5, 0, -3.8)
    var start: Vector3 = red.global_position
    red.set_command(Vector2.RIGHT, Vector3.ZERO, false)
    var first_tick := Engine.get_physics_frames()
    await _frames(1)
    var first_step: float = red.global_position.distance_to(start)
    # Slow CI may batch several fixed ticks before the process_frame wake-up.
    var first_ticks := maxi(1, Engine.get_physics_frames() - first_tick)
    var travel_limit: float = red.speed * first_ticks / Engine.physics_ticks_per_second
    var accelerates := first_ticks > 1 or first_step < travel_limit * 0.5
    _check(first_step > 0.0 and first_step <= travel_limit + 0.001 and accelerates, "movement accelerates within its fixed-tick speed bound instead of teleporting")
    await _frames(30)
    _check(red.global_position.x > start.x + 1.0, "held movement advances the native CharacterBody3D")
    _check(red.velocity.length() <= red.speed + 0.001, "movement obeys speed cap")
    red.set_command(Vector2.ZERO, Vector3.ZERO, false)
    await _frames(24)
    _check(red.velocity.length() < 0.01, "movement decelerates to rest")

    red.global_position = Vector3(9.5, 0, -4)
    red.velocity = Vector3.ZERO
    red.set_command(Vector2.RIGHT, Vector3.ZERO, false)
    await _frames(45)
    _check(red.global_position.x < 10.5 and red.global_position.x > 10.0, "native boundary collision stops the actor, without old coordinate clamp")
    red.global_position = Vector3(-2, 0, 0)
    blue.global_position = Vector3(0, 0, 0)
    red.velocity = Vector3.ZERO
    red.set_command(Vector2.RIGHT, Vector3.ZERO, false)
    await _frames(45)
    _check(red.global_position.distance_to(blue.global_position) >= 0.99, "robots collide rather than overlap")

    red.set_command(Vector2.ZERO, Vector3.ZERO, false)
    red.global_position = Vector3(-5, 0, -4)
    blue.global_position = Vector3(5, 0, -4)
    game.spawn_projectile(red, blue.global_position)
    _check(game.projectiles.size() == 1, "live game spawns a native projectile")
    var shot: Area3D = game.projectiles[0]
    game.set_running(false)
    var paused_position: Vector3 = red.global_position
    var shot_position: Vector3 = shot.global_position
    var shot_life: float = shot.life
    var elapsed: float = game.elapsed
    red.set_command(Vector2.RIGHT, Vector3.ZERO, true)
    await _frames(12)
    _check(red.global_position == paused_position, "pause freezes robot physics even with a held command")
    _check(shot.global_position == shot_position and shot.life == shot_life, "pause freezes projectile travel and lifetime")
    _check(game.elapsed == elapsed, "pause freezes match clock")
    game.set_running(true)
    await _frames(3)
    _check(shot.global_position != shot_position, "resume continues existing projectile")

    game.reset_match()
    _check(game.robots.size() == 2 and game.projectiles.is_empty(), "reset replaces actors and removes projectiles")
    _check(not game.running and not game.match_started and not game.match_finished and game.elapsed == 0.0, "reset restores a ready round without unsolicited combat")
    game.start_match()
    _check(game.get_node("TouchControls").get_child_count() == 2, "reset does not duplicate touch controls")
    game.set_physics_process(false)
    red = game.robots[0]
    blue = game.robots[1]
    blue.set_physics_process(false)
    red.global_position = Vector3(-3.5, 0, -3.4)
    blue.global_position = Vector3(-3.5, 0, 0.2)
    await _frames(2)
    game.spawn_projectile(red, blue.global_position)
    shot = game.projectiles[0]
    # Cross an entire obstacle in one physics tick: engine sweep must still hit it.
    shot.velocity = shot.velocity.normalized() * 300.0
    await _frames(4)
    _check(blue.hp == 100, "cover blocks a fast projectile")
    _check(game.projectiles.is_empty(), "spent projectile is removed from live registry")

    red.global_position = Vector3(-5, 0, -4)
    blue.global_position = Vector3(5, 0, -4)
    await _frames(2)
    game.spawn_projectile(red, blue.global_position)
    shot = game.projectiles[0]
    shot.velocity = shot.velocity.normalized() * 900.0
    await _frames(3)
    _check(blue.hp == 72, "swept collision detects a fast actor hit exactly once")
    _check(game.projectiles.is_empty(), "actor hit releases projectile registry")

    red.global_position = Vector3(-8.5, 0, 0)
    red.set_command(Vector2.ZERO, Vector3.ZERO, false)
    await _frames(3)
    for _index in 60:
        game._update_objectives(1.0 / 60.0)
    _check(game.score[0] >= 9 and game.score[0] <= 10, "Area3D objective accrues fractional time rather than int truncating every frame")
    var score_at_60: int = game.score[0]
    game._score_progress[0] = 0.0
    game.score[0] = 0
    for _index in 120:
        game._update_objectives(1.0 / 120.0)
    _check(absi(game.score[0] - score_at_60) <= 1, "objective score is independent of physics rate")
    blue.take_damage(100, blue.global_position)
    _check(game.match_finished and not game.running and game.winner_team == 0, "disabled opponent ends the round")
    game.set_running(true)
    _check(not game.running, "finished rounds cannot accidentally resume")
    game.reset_match()
    _check(not game.running and game.winner_team == -1 and game.score == [0, 0], "restart clears winner and scores")
    game.start_match()
    await _test_touch_routing()
    game.free()
    await process_frame
    if failures.is_empty():
        print("GODOT_GAMEPLAY_OK checks=%d native_collision=true pause=true camera_relative=true" % checks)
        print("GODOT_SMOKE_OK")
        quit(0)
    else:
        print("GODOT_GAMEPLAY_FAIL count=%d checks=%d" % [failures.size(), checks])
        quit(1)

func _touch(index: int, position: Vector2, pressed: bool) -> void:
    var event := InputEventScreenTouch.new()
    event.index = index
    event.position = position
    event.pressed = pressed
    Input.parse_input_event(event)

func _touch_drag(index: int, position: Vector2, relative: Vector2) -> void:
    var event := InputEventScreenDrag.new()
    event.index = index
    event.position = position
    event.relative = relative
    Input.parse_input_event(event)

func _test_touch_routing() -> void:
    var controls: CanvasLayer = game.get_node("TouchControls")
    var camera: Node = game.get_node("CameraRig")
    await process_frame
    var move: Control = controls.move_stick
    var aim: Control = controls.aim_stick
    var move_point: Vector2 = move.global_position + move.size * 0.5 + Vector2(60, 0)
    var aim_point: Vector2 = aim.global_position + aim.size * 0.5 + Vector2(-60, 0)
    _check(controls.visible, "touch controls appear when touch mode is enabled")
    _touch(0, move_point, true)
    await process_frame
    _check(move.pointer == 0 and game._virtual_move.x > 0.1, "screen touch routes through movement joystick GUI")
    _touch(1, aim_point, true)
    await process_frame
    _check(aim.pointer == 1 and game._virtual_fire, "second finger can aim/fire while moving")
    _check(camera.touch_points.is_empty(), "joystick touches do not leak into orbit gestures")
    _touch_drag(0, Vector2(700, 300), Vector2(100, -100))
    await process_frame
    _check(move.pointer == 0 and game._virtual_move.length() <= 1.0, "joystick keeps pointer ownership outside its original rectangle")
    _touch(0, Vector2(700, 300), false)
    await process_frame
    _check(move.pointer == -1 and game._virtual_move == Vector2.ZERO, "off-control touch release stops movement")
    _touch(1, Vector2(700, 300), false)
    await process_frame
    _check(not game._virtual_fire, "off-control touch release stops firing")
    _touch(0, move_point, true)
    _touch(1, aim_point, true)
    await process_frame
    game.set_running(false)
    await process_frame
    _check(not controls.visible and move.pointer == -1 and aim.pointer == -1, "pause releases both touch pointers and hides sticks")
    game.set_running(true)
    await process_frame
    _check(game._virtual_move == Vector2.ZERO and not game._virtual_fire, "resume never restores stale touch commands")
    game.reset_match()
    await process_frame
    _check(move.pointer == -1 and aim.pointer == -1, "restart clears touch ownership")
