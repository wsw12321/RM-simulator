extends SceneTree

var failures: Array[String] = []
var checks := 0

func _init() -> void:
    call_deferred("_run")

func _check(value: bool, message: String) -> void:
    checks += 1
    if not value:
        failures.append(message)
        push_error("PRACTICE_PACE: " + message)

func _frames(count: int) -> void:
    for _i in count:
        await physics_frame
    await process_frame

func _key(pressed: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_W
    event.keycode = KEY_W
    event.pressed = pressed
    Input.parse_input_event(event)

func _run() -> void:
    var game: Node3D = load("res://scenes/main.tscn").instantiate()
    root.add_child(game)
    await _frames(4)
    _check(game.practice_mode, "Practice is the first-run default")
    game.start_match()
    var first_hit := -1.0
    var warned_before_hit := false
    while not game.match_finished and game.elapsed < 30.0:
        await _frames(1)
        if game.opponent_winding_up and game.opponent_shot_in > 0.3:
            warned_before_hit = true
        if first_hit < 0.0 and game.robots[0].hp < 100:
            first_hit = game.elapsed
            _check(game.robots[0].hp == 92, "Practice opponent inflicts eight damage, not the Standard burst")
    _check(warned_before_hit, "opponent exposes a perceptible pre-shot warning")
    _check(first_hit >= 4.0, "Practice grants its advertised opening window")
    _check(game.match_finished and game.elapsed >= 20.0, "stationary novice gets at least twenty seconds rather than a two-second defeat")
    print("PRACTICE_PACING first_damage=%.2f finish=%.2f" % [first_hit, game.elapsed])
    game.reset_match()
    game.start_match()
    var red: CharacterBody3D = game.robots[0]
    var origin: Vector3 = red.global_position
    while not game.opponent_winding_up and game.elapsed < 6.0:
        await _frames(1)
    _check(game.opponent_winding_up, "live opponent enters a wind-up before first shot")
    var locked_aim: Vector3 = game._opponent_locked_aim
    _key(true)
    await _frames(75)
    _key(false)
    await _frames(4)
    _check(red.global_position.distance_to(origin) > 2.5, "physical W input through the viewport lets a new player move out of danger")
    _check(red.hp == 100, "reacting to the warning evades the first real projectile")
    _check(red.global_position.distance_to(locked_aim) > 2.5, "opponent does not retarget during its telegraphed shot")
    _check(red.velocity.length() < red.speed, "releasing the key brakes the player")
    game.set_running(false)
    game.free()
    await process_frame
    if failures.is_empty():
        print("GODOT_PRACTICE_PACE_OK checks=%d" % checks)
        quit(0)
    else:
        print("GODOT_PRACTICE_PACE_FAIL checks=%d failures=%d" % [checks, failures.size()])
        quit(1)
