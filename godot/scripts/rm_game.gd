extends Node3D
signal match_result_changed

const RobotActorScene := preload("res://scripts/robot_actor.gd")
const ProjectileScene := preload("res://scripts/projectile.gd")
const TouchControls := preload("res://scripts/touch_controls.gd")
const ArenaNavigation := preload("res://scripts/arena_navigation.gd")
const ArenaCatalog := preload("res://scripts/arena_catalog.gd")
const GamepadControls := preload("res://ui/gamepad_controls.gd")
const MatchAudio := preload("res://audio/match_audio.gd")
const MATCH_DURATION := 420.0
const OPPONENT_OPENING_DELAY := 3.0
const OPPONENT_FIRE_INTERVAL := 1.2
const PRACTICE_OPENING_DELAY := 4.0
const PRACTICE_FIRE_INTERVAL := 1.4
const PRACTICE_OPPONENT_DAMAGE := 8
const OPPONENT_WINDUP := 0.55
const MOVE_ACTIONS := [&"move_left", &"move_right", &"move_forward", &"move_back"]

@onready var arena: Node3D = $Arena
@onready var camera_rig: Node3D = $CameraRig
@onready var hud: CanvasLayer = $HUD

var robots: Array[Node] = []
var projectiles: Array[Node] = []
var elapsed: float = 0.0
var running := false
var match_started := false
var practice_mode := true
var opponent_winding_up := false
var opponent_shot_in := 0.0
var match_finished := false
var winner_team := -1
var _match_result: Dictionary = _empty_match_result()
## Frozen facts from the first terminal rule of this virtual match. Never a
## live scoreboard or persisted record; a new match gets a new empty snapshot.
var match_result: Dictionary:
    get:
        return _match_result
var score := [0, 0]
var events: Array[String] = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _score_progress := [0.0, 0.0]
var _opponent_next_fire := PRACTICE_OPENING_DELAY
var _opponent_fire_at := -1.0
var _opponent_locked_aim := Vector3.ZERO
var _mouse_fire := false
var _keyboard_fire := false
var _blocked_move_actions := 0
var _virtual_move := Vector2.ZERO
var _virtual_fire := false
var _virtual_aim := Vector2.ZERO
var _has_virtual_aim := false
var navigation: Node3D
var _gamepad: GamepadControls
var match_audio: MatchAudio
var gamepad_enabled: bool:
    get:
        return is_instance_valid(_gamepad) and _gamepad.enabled
var _arena_id: StringName = ArenaCatalog.DEFAULT_ID
var arena_id: StringName:
    get:
        return _arena_id

func _ready() -> void:
    rng.seed = 2027
    _rebuild_navigation()
    _spawn_match()
    camera_rig.call("focus", Vector3.ZERO)
    _gamepad = GamepadControls.new()
    _gamepad.name = "GamepadControls"
    _gamepad.game = self
    _gamepad.availability_changed.connect(hud.refresh_input_guide)
    add_child(_gamepad)
    match_audio = MatchAudio.new()
    match_audio.name = "MatchAudio"
    add_child(match_audio)
    match_audio.bind(self)
    var controls := TouchControls.new()
    controls.name = "TouchControls"
    add_child(controls)
    controls.bind_game(self)
    hud.call("bind_game", self)
    if OS.has_feature("android") and OS.is_debug_build():
        _report_android_briefing.call_deferred()

func _report_android_briefing() -> void:
    # Separate the real landscape briefing from the Android and Godot splash screens.
    await RenderingServer.frame_post_draw
    if get_match_phase() == &"ready" and hud.menu.is_visible_in_tree():
        print("RM_ANDROID_BRIEFING_READY")

func _rebuild_navigation() -> void:
    if is_instance_valid(navigation):
        navigation.free()
    navigation = ArenaNavigation.new()
    navigation.name = "ArenaNavigation"
    add_child(navigation)
    navigation.build(arena)

func arena_choices() -> Array[Dictionary]:
    return ArenaCatalog.all()

func set_arena(id: StringName) -> bool:
    if not is_node_ready() or get_match_phase() != &"ready":
        return false
    if id == _arena_id:
        return true
    var layout := ArenaCatalog.find(id)
    if layout.is_empty():
        return false
    _arena_id = id
    # The fixed Arena node owns the generated terrain and live actors.
    # Build the new physics geometry before baking routes or spawning its match.
    arena.apply_layout(layout)
    _rebuild_navigation()
    camera_rig.call("cancel_gesture")
    reset_match()
    return true

func _spawn_match() -> void:
    var spawn_points: Array = ArenaCatalog.find(_arena_id).spawns
    _spawn_robot(0, 0, "RED-01", spawn_points[0])
    _spawn_robot(1, 1, "BLUE-01", spawn_points[1])
    _log_event("Training match ready · WASD move · LMB fire · RMB orbit")

func _spawn_robot(id: int, team: int, label: String, spawn_position: Vector3) -> void:
    var robot: Node = RobotActorScene.new()
    robot.call("configure", id, team, label, self)
    robot.position = spawn_position
    arena.add_child(robot)
    robot.connect("hp_changed", Callable(self, "_on_robot_hp_changed"))
    robot.connect("disabled", Callable(self, "_on_robot_disabled"))
    robots.append(robot)

func _physics_process(delta: float) -> void:
    if running and not match_finished:
        elapsed = minf(elapsed + delta, MATCH_DURATION)
        if gamepad_enabled:
            if _mouse_fire or _virtual_fire:
                _gamepad.yield_aim()
            _gamepad.advance_view(delta)
        _update_commands()
        _update_objectives(delta)
        if elapsed >= MATCH_DURATION:
            _finish_match(-1 if score[0] == score[1] else (0 if score[0] > score[1] else 1), "Time limit", &"time_limit")
    hud.call("refresh")

func _input(event: InputEvent) -> void:
    # UI can consume releases, so clear held state before GUI routing.
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
        _mouse_fire = false
    elif event is InputEventKey and not event.pressed:
        if event.physical_keycode == KEY_SPACE:
            _keyboard_fire = false
        if _blocked_move_actions != 0:
            for i in MOVE_ACTIONS.size():
                var action: StringName = MOVE_ACTIONS[i]
                if event.is_action_released(action) and not Input.is_action_pressed(action):
                    _blocked_move_actions &= ~(1 << i)

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
        _mouse_fire = running and not match_finished
        _has_virtual_aim = false
        _yield_gamepad_aim()
        get_viewport().set_input_as_handled()
    elif event is InputEventMouseMotion and not event.relative.is_zero_approx():
        _has_virtual_aim = false
        _yield_gamepad_aim()
    elif event is InputEventKey and event.pressed and not event.echo:
        match event.physical_keycode:
            KEY_SPACE:
                _keyboard_fire = running and not match_finished
            KEY_ESCAPE, KEY_P:
                if hud.has_method("toggle_menu"):
                    hud.call("toggle_menu")
                else:
                    set_running(not running)
            KEY_R:
                if match_finished:
                    reset_match()
            _:
                return
        get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready():
        set_running(false)

func _keyboard_movement() -> Vector2:
    if _blocked_move_actions == 0:
        return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
    var axes := Vector4.ZERO
    for i in MOVE_ACTIONS.size():
        var action: StringName = MOVE_ACTIONS[i]
        var strength := Input.get_action_strength(action)
        if is_zero_approx(strength):
            _blocked_move_actions &= ~(1 << i)
        elif (_blocked_move_actions & (1 << i)) == 0:
            axes[i] = strength
    return Vector2(axes.y - axes.x, axes.w - axes.z).limit_length()

func _update_commands() -> void:
    if robots.size() < 2:
        return
    var red: Node = robots[0]
    var move := _keyboard_movement()
    if _virtual_move.length_squared() > move.length_squared():
        move = _virtual_move
    if gamepad_enabled:
        var pad_move := _gamepad.movement()
        if pad_move.length_squared() > move.length_squared():
            move = pad_move
    var world_move: Vector2 = camera_rig.call("movement_to_world", move)
    # Do not keep firing through a menu if a press began on the arena.
    var ui_hovered := get_viewport().gui_get_hovered_control() != null
    var mouse_firing := _mouse_fire and not ui_hovered
    var pad_direction := controller_aim_direction()
    var pad_aiming := not pad_direction.is_zero_approx()
    var pad_firing := pad_aiming and _gamepad.firing()
    red.call("set_command", world_move, Vector3.ZERO if pad_aiming else _aim_point(),
        mouse_firing or _keyboard_fire or _virtual_fire or pad_firing, pad_direction)
    var blue: Node = robots[1]
    var red_position: Vector3 = red.get("global_position")
    var blue_position: Vector3 = blue.get("global_position")
    var to_red: Vector3 = red_position - blue_position
    var ai_move: Vector2 = navigation.movement_toward(blue, red_position)
    # A visible, time-bounded wind-up also locks aim: moving after the warning
    # creates a real dodge opportunity instead of an unavoidable tracking shot.
    var in_range := to_red.length() < 10.0
    var ai_fire := false
    if not opponent_winding_up and in_range and elapsed >= _opponent_next_fire - OPPONENT_WINDUP:
        opponent_winding_up = true
        _opponent_fire_at = maxf(_opponent_next_fire, elapsed + OPPONENT_WINDUP)
        _opponent_locked_aim = red_position
    if opponent_winding_up:
        opponent_shot_in = maxf(0.0, _opponent_fire_at - elapsed)
        if elapsed >= _opponent_fire_at:
            ai_fire = in_range
            opponent_winding_up = false
            opponent_shot_in = 0.0
            _opponent_next_fire = elapsed + _opponent_fire_interval()
    blue.call("set_command", ai_move, _opponent_locked_aim if opponent_winding_up or ai_fire else red_position, ai_fire)

func _aim_point() -> Vector3:
    var camera := get_viewport().get_camera_3d()
    if camera == null:
        return Vector3.ZERO
    var pointer := _virtual_aim if _has_virtual_aim else get_viewport().get_mouse_position()
    var origin := camera.project_ray_origin(pointer)
    var direction := camera.project_ray_normal(pointer)
    var hit: Variant = Plane(Vector3.UP, 0.7).intersects_ray(origin, direction)
    return hit if hit != null else Vector3.ZERO

func set_virtual_move(movement: Vector2) -> void:
    _virtual_move = movement.limit_length(1.0)

func set_virtual_fire(fire: bool) -> void:
    _virtual_fire = fire and running and not match_finished

func set_virtual_aim(screen_position: Vector2) -> void:
    _yield_gamepad_aim()
    _virtual_aim = screen_position
    _has_virtual_aim = true

func clear_virtual_input() -> void:
    _virtual_move = Vector2.ZERO
    _virtual_fire = false
    _has_virtual_aim = false

func set_gamepad_enabled(enabled: bool) -> void:
    if is_instance_valid(_gamepad):
        _gamepad.set_enabled(enabled)

func has_connected_controller() -> bool:
    return is_instance_valid(_gamepad) and _gamepad.has_controller()

func controller_aim_direction() -> Vector3:
    if not gamepad_enabled or _mouse_fire or _virtual_fire:
        return Vector3.ZERO
    return _gamepad.aim_direction()

func _yield_gamepad_aim() -> void:
    if gamepad_enabled:
        _gamepad.yield_aim()

func clear_gamepad_input() -> void:
    if is_instance_valid(_gamepad):
        _gamepad.clear_context()

func _clear_commands() -> void:
    clear_gamepad_input()
    # Keyboard actions are polled. Preserve native menu input while requiring
    # each held direction to return to neutral before the player can drive.
    _blocked_move_actions = 0
    for i in MOVE_ACTIONS.size():
        if Input.is_action_pressed(MOVE_ACTIONS[i]):
            _blocked_move_actions |= 1 << i
    _mouse_fire = false
    _keyboard_fire = false
    clear_virtual_input()
    var controls := get_node_or_null("TouchControls")
    if controls != null:
        controls.call("release_all")
    for robot in robots:
        if is_instance_valid(robot):
            robot.call("set_command", Vector2.ZERO, robot.global_position, false)
            robot.set("velocity", Vector3.ZERO)

func spawn_projectile(shooter: Node, target: Vector3) -> void:
    if not running or match_finished or not is_instance_valid(shooter) or bool(shooter.get("disabled_state")):
        return
    var projectile: Node = ProjectileScene.new()
    arena.add_child(projectile)
    projectile.call("configure", shooter.get("global_position"), target, shooter.get("team"), shooter)
    if practice_mode and int(shooter.get("team")) == 1:
        projectile.set("damage", PRACTICE_OPPONENT_DAMAGE)
    projectiles.append(projectile)
    projectile.tree_exiting.connect(_forget_projectile.bind(projectile), CONNECT_ONE_SHOT)

func _forget_projectile(projectile: Node) -> void:
    projectiles.erase(projectile)

func _update_objectives(delta: float) -> void:
    for team in range(mini(robots.size(), 2)):
        var actor: Node = robots[team]
        if bool(actor.get("disabled_state")):
            continue
        var zones: Array = arena.get("zones")
        if team < zones.size() and zones[team].overlaps_body(actor):
            _score_progress[team] += delta * 10.0
            score[team] = int(floor(_score_progress[team] + 0.000001))

func _opponent_opening_delay() -> float:
    return PRACTICE_OPENING_DELAY if practice_mode else OPPONENT_OPENING_DELAY

func _opponent_fire_interval() -> float:
    return PRACTICE_FIRE_INTERVAL if practice_mode else OPPONENT_FIRE_INTERVAL

func set_practice_mode(enabled: bool) -> bool:
    if match_started or match_finished:
        return false
    practice_mode = enabled
    _opponent_next_fire = _opponent_opening_delay()
    hud.call("refresh")
    return true

func get_match_phase() -> StringName:
    if match_finished:
        return &"finished"
    if not match_started:
        return &"ready"
    return &"active" if running else &"paused"

func start_match() -> void:
    if match_started or match_finished:
        return
    match_started = true
    running = true
    _clear_commands()
    camera_rig.call("cancel_gesture")
    _log_event("Practice started · Opponent opens after 4 seconds" if practice_mode else "Standard started · Opponent opens after 3 seconds")
    hud.call("refresh")

func set_running(value: bool) -> void:
    # Resume is not consent to start: only the explicit Start action leaves ready.
    if match_finished or not match_started:
        return
    if running == value:
        return
    running = value
    _clear_commands()
    camera_rig.call("cancel_gesture")
    _log_event("Simulation " + ("resumed" if running else "paused"))
    hud.call("refresh")

static func _empty_match_result() -> Dictionary:
    var result: Dictionary = {}
    result.make_read_only()
    return result

func _snapshot_match_result(result_reason: StringName, disabled_team: int) -> Dictionary:
    # Capture scalar values only, so callers cannot change the game through a
    # nested collection or a live actor reference. Unknown callers retain the
    # conservative "completed" reason rather than parsing their display text.
    var result := {
        "reason": result_reason,
        "winner_team": winner_team,
        "elapsed_ms": roundi(elapsed * 1000.0),
        "score_red": int(score[0]),
        "score_blue": int(score[1]),
        "hp_red": int(robots[0].get("hp")),
        "hp_blue": int(robots[1].get("hp")),
        "disabled_team": disabled_team,
        "arena_id": _arena_id,
        "practice_mode": practice_mode,
    }
    result.make_read_only()
    return result

func _finish_match(winner: int, reason: String, result_reason: StringName = &"completed", disabled_team: int = -1) -> void:
    if match_finished:
        return
    match_finished = true
    running = false
    winner_team = winner
    opponent_winding_up = false
    opponent_shot_in = 0.0
    _clear_commands()
    _log_event(reason + " · " + ("Draw" if winner < 0 else ("RED wins" if winner == 0 else "BLUE wins")) + " · Restart to play again")
    _match_result = _snapshot_match_result(result_reason, disabled_team)
    match_result_changed.emit()

func reset_match() -> void:
    var had_result := not _match_result.is_empty()
    _match_result = _empty_match_result()
    match_audio.reset_round()
    _clear_commands()
    for projectile in projectiles.duplicate():
        if is_instance_valid(projectile):
            projectile.free()
    projectiles.clear()
    for robot in robots:
        robot.free()
    robots.clear()
    elapsed = 0.0
    score = [0, 0]
    _score_progress = [0.0, 0.0]
    events.clear()
    running = false
    match_started = false
    _opponent_next_fire = _opponent_opening_delay()
    _opponent_fire_at = -1.0
    opponent_winding_up = false
    opponent_shot_in = 0.0
    match_finished = false
    winner_team = -1
    _spawn_match()
    hud.call("refresh")
    if had_result:
        match_result_changed.emit()

func _on_robot_hp_changed(actor: Node) -> void:
    _log_event(str(actor.get("display_name")) + " HP " + str(actor.get("hp")))

func _on_robot_disabled(actor: Node) -> void:
    _log_event(str(actor.get("display_name")) + " disabled")
    _finish_match(1 - int(actor.get("team")), "Robot disabled", &"disabled", int(actor.get("team")))

func _log_event(message: String) -> void:
    events.push_front(message)
    if events.size() > 12:
        events.resize(12)
