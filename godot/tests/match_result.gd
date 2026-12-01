extends SceneTree
## Integration probe of the shipped match, its native objective Areas and swept
## projectile collisions. It does not call a second simulation or infer a win.
const Main := preload("res://scenes/main.tscn")
var failures: Array[String] = []
var checks := 0
var changes := 0
var game: Node3D

func _init() -> void:
    call_deferred("_run")

func _check(ok: bool, message: String) -> void:
    checks += 1
    if not ok:
        failures.append(message)
        push_error("MATCH_RESULT: " + message)

func _frames(count: int) -> void:
    for _i in count:
        await physics_frame
    await process_frame

func _result_changed() -> void:
    changes += 1
    var result: Dictionary = game.match_result
    _check(result.is_read_only(), "published dictionaries, including empty reset, are immutable")
    _check(not game.running, "notification sees a stopped session")
    _check(game._virtual_move == Vector2.ZERO and not game._virtual_fire, "notification sees released virtual controls")
    if result.is_empty():
        _check(game.get_match_phase() == &"ready" and game.elapsed == 0.0, "clear notification sees the complete ready reset")
        _check(game.score == [0, 0] and game.robots.size() == 2 and game.robots[0].hp == 100 and game.robots[1].hp == 100, "clear notification sees only fresh actors and score")
    else:
        _check(game.get_match_phase() == &"finished" and game.winner_team == result.winner_team, "finish notification sees the real terminal winner")
        _check(result.elapsed_ms == roundi(game.elapsed * 1000.0), "reported time is the elapsed active match clock")
        _check(result.score_red == game.score[0] and result.score_blue == game.score[1], "report captures exact terminal objective scores")
        _check(result.hp_red == game.robots[0].hp and result.hp_blue == game.robots[1].hp, "report captures actual terminal actor HP")

func _park_actors() -> void:
    # Stop actor AI/movement only; ordinary match clock, Area overlaps and native
    # projectiles stay enabled. This isolates end-rule attribution from tactics.
    for actor in game.robots:
        actor.set_physics_process(false)
        actor.velocity = Vector3.ZERO
    game.robots[0].global_position = Vector3(-5, 0, -5.85)
    game.robots[1].global_position = Vector3(5, 0, -5.85)

func _run() -> void:
    game = Main.instantiate()
    root.add_child(game)
    current_scene = game
    game.match_result_changed.connect(_result_changed)
    await _frames(4)
    _check(game.match_result.is_empty() and game.match_result.is_read_only(), "fresh entry has an empty immutable result")
    _check(changes == 0, "ready entry does not announce a fabricated result")
    game.reset_match()
    _check(changes == 0, "reset without a result does not announce a clear")
    await _frames(3)
    _check(game.set_arena(&"tide_lock") and game.set_practice_mode(false), "ready session can choose a real arena and pace")
    await _frames(4)
    _park_actors()
    game.start_match()
    await _frames(12)
    _check(game.match_result.is_empty() and changes == 0, "active round does not expose provisional results")
    game.set_running(false)
    var paused_elapsed: float = game.elapsed
    await _frames(40)
    _check(game.elapsed == paused_elapsed and game.match_result.is_empty() and changes == 0, "pause consumes no time and is not a terminal reason")
    game.set_running(true)
    await _frames(4)
    _check(game.elapsed > paused_elapsed, "resume advances the same active clock")

    # Blue leads by actual Area3D occupancy. Disabling Blue must still be Red's
    # win: the pre-existing disabled rule, not a score-based UI guess, decides.
    game.robots[1].global_position = game.arena.zones[1].global_position
    await _frames(45)
    _check(game.score[1] > game.score[0], "native objective makes Blue lead before the terminal collision")
    _park_actors()
    await _frames(3)
    for _shot in 4:
        game.spawn_projectile(game.robots[0], game.robots[1].global_position)
        await _frames(40)
    _check(game.match_finished and not game.running and game.winner_team == 0, "ordinary swept projectile collisions can finish with a Red win")
    var red_win: Dictionary = game.match_result
    if red_win.is_empty():
        game.free()
        quit(1)
        return
    _check(red_win.reason == &"disabled" and red_win.disabled_team == 1, "actual disabled signal records its explicit reason and team")
    _check(red_win.winner_team == 0 and red_win.score_blue > red_win.score_red, "disabled endpoint retains its winner even when it trails in score")
    _check(red_win.hp_red == 100 and red_win.hp_blue == 0, "native damage endpoint snapshots both real HP values")
    _check(red_win.arena_id == &"tide_lock" and not red_win.practice_mode, "report records selected arena and pace")
    _check(red_win.keys().size() == 10, "report contains only the agreed observed facts")
    var ended_at: float = game.elapsed
    var finish_changes := changes
    game.start_match()
    game.set_running(true)
    game.set_virtual_fire(true)
    await _frames(30)
    _check(not game.running and game.elapsed == ended_at and game.match_result == red_win, "Start Resume and idle frames cannot reopen or change the result")
    game._finish_match(1, "Later competing endpoint", &"time_limit")
    _check(changes == finish_changes and game.match_result == red_win and game.winner_team == 0, "first terminal rule wins and publishes once")
    game.score[0] = 999
    game.robots[0].hp = 1
    game.elapsed = 123.0
    _check(game.match_result == red_win and red_win.score_red != 999 and red_win.hp_red == 100 and red_win.elapsed_ms != 123000, "snapshot is detached from later live-field mutations")
    game.reset_match()
    _check(changes == finish_changes + 1 and game.match_result.is_empty(), "explicit reset clears exactly once")
    _check(red_win.reason == &"disabled" and red_win.hp_red == 100 and red_win.hp_blue == 0, "held old immutable snapshot survives reset without being cleared in place")
    _check(game.arena_id == &"tide_lock" and not game.practice_mode, "reset keeps existing arena and pace selection")

    # The other disabled endpoint is also exercised through the real collision
    # path. Standard uses its existing 28 damage; no gameplay rule is modified.
    _park_actors()
    game.start_match()
    await _frames(3)
    for _shot in 4:
        game.spawn_projectile(game.robots[1], game.robots[0].global_position)
        await _frames(40)
    var blue_win: Dictionary = game.match_result
    if blue_win.is_empty():
        _check(false, "opposing collision endpoint must publish a result")
        game.free()
        quit(1)
        return
    _check(game.match_finished and blue_win.winner_team == 1 and blue_win.disabled_team == 0, "native opposing endpoint records Blue's win and Red disabled")
    _check(blue_win.reason == &"disabled" and blue_win.hp_red == 0 and blue_win.hp_blue == 100, "second disabled endpoint snapshots its own facts")
    _check(blue_win != red_win and red_win.winner_team == 0, "successive matches never share a mutable result")
    game.reset_match()

    await _timeout(0)
    await _timeout(1)
    await _timeout(-1)

    # Legacy two-argument tests/extensions remain supported. A human display
    # string is not evidence that the time-limit or disabled rule actually ran.
    game.start_match()
    game._finish_match(-1, "Time limit")
    _check(game.match_result.reason == &"completed" and game.match_result.disabled_team == -1, "legacy descriptive text is never parsed into a fabricated reason")
    _check(game.match_result.winner_team == -1, "legacy caller preserves an explicit draw")
    game.reset_match()
    var ready_changes := changes
    game.start_match()
    await _frames(5)
    game.reset_match()
    _check(game.match_result.is_empty() and changes == ready_changes, "abandoned active round never creates a completed result")
    game.free()
    await process_frame
    game = Main.instantiate()
    root.add_child(game)
    current_scene = game
    await _frames(3)
    _check(game.match_result.is_empty() and game.get_match_phase() == &"ready", "fresh scene cannot inherit a prior runtime result")
    game.free()
    await process_frame
    print("GODOT_MATCH_RESULT_%s checks=%d failures=%d" % ["OK" if failures.is_empty() else "FAIL", checks, failures.size()])
    quit(0 if failures.is_empty() else 1)

func _timeout(leading_team: int) -> void:
    _check(game.get_match_phase() == &"ready", "each timeout fixture starts in the ordinary ready phase")
    game.set_practice_mode(true)
    _park_actors()
    if leading_team >= 0:
        game.robots[leading_team].global_position = game.arena.zones[leading_team].global_position
    await _frames(3)
    game.start_match()
    await _frames(24)
    _check(game.score[leading_team] > game.score[1 - leading_team] if leading_team >= 0 else game.score == [0, 0], "timeout fixture score comes from the live objective Areas")
    # Advance only the clock fixture to its endpoint, then let the actual shipped
    # physics callback decide. There is no direct _finish_match call here.
    game.elapsed = game.MATCH_DURATION - 0.005
    game.set_running(false)
    var paused_at: float = game.elapsed
    var previous_changes := changes
    await _frames(25)
    _check(game.elapsed == paused_at and game.match_result.is_empty() and changes == previous_changes, "paused endpoint cannot expire or emit results")
    game.set_running(true)
    await _frames(2)
    var result: Dictionary = game.match_result
    _check(game.match_finished and result.reason == &"time_limit", "real physics clock expiry records time_limit")
    _check(result.winner_team == leading_team and game.winner_team == leading_team, "timeout preserves pre-existing score winner or exact draw")
    _check(result.elapsed_ms == 420000 and game.elapsed == game.MATCH_DURATION, "timeout snapshot uses the clamped seven-minute endpoint")
    _check(result.disabled_team == -1 and result.hp_red == 100 and result.hp_blue == 100, "expiry does not fabricate a disabled team or infer a winner from HP")
    _check(result.practice_mode and result.arena_id == &"tide_lock", "each result uses this match's actual selected settings")
    _check(changes == previous_changes + 1, "expiry emits exactly one completed result")
    if leading_team == -1:
        _check(result.score_red == result.score_blue, "tied scores explicitly remain a draw")
    game.reset_match()
    await _frames(3)
