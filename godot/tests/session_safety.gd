extends SceneTree

## Starts the shipped scene, not a mock session. No input must mean no combat.
var failures: Array[String] = []
var checks := 0

func _init() -> void:
    call_deferred("_run")

func _check(value: bool, message: String) -> void:
    checks += 1
    if not value:
        failures.append(message)
        push_error("SESSION_SAFETY: " + message)

func _frames(count: int) -> void:
    for _i in count:
        await physics_frame
    await process_frame

func _run() -> void:
    var game: Node3D = load("res://scenes/main.tscn").instantiate()
    root.add_child(game)
    await _frames(3)
    var red: CharacterBody3D = game.robots[0]
    var blue: CharacterBody3D = game.robots[1]
    var red_origin: Vector3 = red.global_position
    var blue_origin: Vector3 = blue.global_position
    _check(game.get_match_phase() == &"ready", "fresh entry has explicit ready state")
    _check(not game.running and not game.match_started, "fresh entry is not silently active")
    await _frames(600)
    _check(game.elapsed == 0.0, "ten seconds without input never consumes match time")
    _check(red.hp == 100 and blue.hp == 100 and not game.match_finished, "no-input launch cannot damage or defeat either actor")
    _check(red.global_position == red_origin and blue.global_position == blue_origin, "ready actors stay at their spawn points")
    _check(game.projectiles.is_empty(), "ready mode never emits autonomous projectiles")
    game.set_running(true)
    game.set_virtual_fire(true)
    game.spawn_projectile(blue, red.global_position)
    await _frames(2)
    _check(game.get_match_phase() == &"ready" and game.projectiles.is_empty(), "resume and stale fire cannot bypass explicit start")
    _check(game.practice_mode, "fresh entry defaults to approachable Practice pace")
    _check(game.set_practice_mode(false), "ready scene permits explicit Standard selection")
    game.start_match()
    _check(not game.set_practice_mode(true) and not game.practice_mode, "active round cannot silently change its selected pace")
    _check(game.running and game.match_started and game.get_match_phase() == &"active", "explicit Start begins the round")
    await _frames(60)
    game.set_running(false)
    var paused_elapsed: float = game.elapsed
    await _frames(60)
    _check(game.elapsed == paused_elapsed and game.get_match_phase() == &"paused", "pause preserves match time and the reaction window")
    game.set_running(true)
    while game.elapsed < 2.9:
        await _frames(1)
    _check(red.hp == 100 and game.projectiles.is_empty(), "opening reaction window gives time to move before any opponent attack")
    var first_damage_time := -1.0
    while not game.match_finished and game.elapsed < 12.0:
        await _frames(1)
        if first_damage_time < 0.0 and red.hp < 100:
            first_damage_time = game.elapsed
    _check(first_damage_time >= 3.0, "first damage cannot occur before the advertised opening delay")
    _check(game.match_finished and game.winner_team == 1, "active no-input round still resolves through ordinary native gameplay")
    _check(game.elapsed >= 6.5, "opponent cadence cannot repeat the two-second defeat")
    _check(game.get_match_phase() == &"finished", "round end exposes the finished phase")
    print("SESSION_PACING first_damage=%.2f finish=%.2f" % [first_damage_time, game.elapsed])
    game.start_match()
    game.set_running(true)
    _check(not game.running, "finished round cannot be restarted by Resume or Start")
    var old_red := red
    game.reset_match()
    _check(not is_instance_valid(old_red), "restart frees old actors")
    _check(game.get_match_phase() == &"ready" and not game.match_started, "restart returns to a fresh briefing instead of surprise combat")
    await _frames(120)
    _check(game.elapsed == 0.0 and game.robots[0].hp == 100 and game.projectiles.is_empty(), "restarted ready round remains safe without input")
    game.start_match()
    await _frames(60)
    _check(game.elapsed > 0.0 and game.robots[0].hp == 100, "new explicit start resets the reaction window")
    game.free()
    await process_frame
    if failures.is_empty():
        print("GODOT_SESSION_SAFETY_OK checks=%d" % checks)
        quit(0)
    else:
        print("GODOT_SESSION_SAFETY_FAIL checks=%d failures=%d" % [checks, failures.size()])
        quit(1)
