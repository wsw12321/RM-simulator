extends SceneTree
## Native static collisions, objective Areas and navigation paths on two fictional courts.
const Main := preload("res://scenes/main.tscn")
const Catalog := preload("res://scripts/arena_catalog.gd")
const PITWALL := &"pitwall"
const TIDE := &"tide_lock"
var checks := 0
var failures := 0
var changes := 0

func _initialize() -> void:
    call_deferred("_run")

func _check(ok: bool, reason: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        push_error("ARENA_LAYOUTS: " + reason)

func _run() -> void:
    var defaults := Catalog.find(PITWALL)
    var tide := Catalog.find(TIDE)
    _check(Catalog.all().size() == 2 and Catalog.find(&"missing").is_empty(), "two distinct named choices with explicit invalid-ID handling")
    _check(defaults.field_size == Vector2(22, 14) and tide.field_size == defaults.field_size, "both use the published court bounds")
    _check(tide.spawns[0].is_equal_approx(-Vector3(tide.spawns[1])), "Tide Lock spawn positions are symmetric")
    _check(Vector2(tide.zones[0].x, tide.zones[0].z).is_equal_approx(-Vector2(tide.zones[1].x, tide.zones[1].z)), "Tide Lock native area positions are symmetric")
    var game: Node3D = Main.instantiate()
    root.add_child(game)
    current_scene = game
    await _frames(4)
    var arena: Node3D = game.arena
    var default_nav: Node3D = game.navigation
    var default_red: CharacterBody3D = game.robots[0]
    var default_zone: Area3D = arena.zones[0]
    arena.layout_changed.connect(func(): changes += 1)
    var examples: Array[Dictionary] = game.arena_choices()
    examples[0].spawns[0] = Vector3(999, 0, 0)
    _check(game.arena_choices()[0].spawns[0] == Vector3(-6.5, 0, 0), "readers cannot mutate the authored spawn data")
    _compare_board(game, defaults)
    _check(game.arena_id == PITWALL and default_red.global_position == Vector3(-6.5, 0, 0), "original remains default with identical Red spawn")
    _check(_wall_cut(arena, Vector3(-3.5, 0.55, -1.5)) and not _wall_cut(arena, Vector3(-2.8, 0.55, 1.7)), "default only has its original left cover signature")
    _check(not game.set_arena(&"unknown") and game.set_arena(PITWALL), "unknown is denied and current ID is idempotent")
    _check(game.robots[0] == default_red and game.navigation == default_nav and changes == 0, "invalid or reselect does not respawn or issue a terrain event")
    game.set_practice_mode(false)
    _check(game.set_arena(TIDE) and game.arena_id == TIDE, "briefing can select Tide Lock")
    _check(game.arena == arena and changes == 1, "layout swaps only generated terrain, preserving Arena owner and emits once")
    _check(not is_instance_valid(default_nav) and not is_instance_valid(default_red), "no stale navigation region or robot survives swap")
    _check(not is_instance_valid(default_zone) or not default_zone.is_inside_tree(), "old score volume is detached before the new bake")
    _check(not game.navigation.is_ready_for_paths(), "previous native nav iteration cannot be mistaken for new terrain")
    await _frames(6)
    _check(not is_instance_valid(default_zone), "old score volume is freed after the change frame")
    _compare_board(game, tide)
    _check(_wall_cut(arena, Vector3(-2.8, 0.55, 1.7)), "Tide baffle is a real static collider")
    _check(not _wall_cut(arena, Vector3(-3.5, 0.55, -1.5)), "old left collider did not leak into Tide Lock")
    var red: CharacterBody3D = game.robots[0]
    var blue: CharacterBody3D = game.robots[1]
    var tide_nav: Node3D = game.navigation
    _check(not game.practice_mode and game.get_match_phase() == &"ready", "arena selection preserves chosen pace and needs explicit Start")
    game.set_running(true)
    await _frames(120)
    _check(game.elapsed == 0.0 and game.score == [0, 0] and red.hp == 100 and blue.hp == 100 and game.projectiles.is_empty(), "selected ready court waits at zero clocks, score, and damage")
    _check(arena.zones[0].overlaps_body(red) and arena.zones[1].overlaps_body(blue), "shifted objective Areas overlap their clean, distinct spawn points")
    var map: RID = tide_nav.region.get_navigation_map()
    var direct_path: PackedVector3Array = NavigationServer3D.map_get_path(map, blue.global_position, red.global_position, true)
    _check(not tide_nav._unblocked(blue, red.global_position) and direct_path.size() > 2, "engine routes around staggered baffles instead of crossing them")
    if direct_path.size() > 0:
        _check(direct_path[0].distance_to(blue.global_position) < 0.8 and direct_path[-1].distance_to(red.global_position) < 0.8, "native route connects both real spawn platforms")
    for side in [-1.0, 1.0]:
        var lane_from := Vector3(-6.6, 0, side * 5.85)
        var lane_to := Vector3(6.6, 0, side * 5.85)
        var lane: PackedVector3Array = NavigationServer3D.map_get_path(map, lane_from, lane_to, true)
        _check(lane.size() >= 2 and lane[0].distance_to(lane_from) < 0.7 and lane[-1].distance_to(lane_to) < 0.7, "both marked outer bypasses are traversable (side %.0f)" % side)
    game.start_match()
    _check(game.running and game.get_match_phase() == &"active" and not game.set_arena(PITWALL), "explicit start locks court selection while active")
    await _frames(21)
    _check(game.score[0] > 0 and game.score[1] > 0, "shifted areas increment existing live objective scoring")
    var followed_live_route := false
    for tick in 260:
        await _frames(1)
        if tide_nav._unblocked(blue, red.global_position) and blue.global_position.distance_to(red.global_position) < 3.7:
            followed_live_route = true
            break
    print("ARENA_LIVE_ROUTE reached=%s from=%s end=%s" % [followed_live_route, tide.spawns[1], blue.global_position])
    _check(followed_live_route and blue.get_node_or_null("RouteAgent") is NavigationAgent3D, "ordinary live match takes a native bypass and does not stall")
    game.set_running(false)
    _check(not game.set_arena(PITWALL) and game.arena_id == TIDE, "paused game also rejects changing its terrain")
    game.set_running(true)
    game.set_physics_process(false)
    blue.set_physics_process(false)
    red.global_position = Vector3(-6.1, 0, 1.7)
    red.velocity = Vector3.ZERO
    red.set_command(Vector2.RIGHT, Vector3.ZERO, false)
    await _frames(75)
    _check(red.global_position.x > -4.4 and red.global_position.x < -3.94, "native CharacterBody movement stops at the actual Tide baffle, no penetration")
    red.set_command(Vector2.ZERO, Vector3.ZERO, false)
    game._finish_match(-1, "Test completion")
    _check(not game.set_arena(PITWALL) and game.arena_id == TIDE, "finished match keeps terrain until explicit reset")
    game.reset_match()
    game.set_physics_process(true)
    await _frames(4)
    _check(game.arena_id == TIDE and game.navigation == tide_nav and changes == 1, "ordinary retry retains this choice and reuses its synchronized navigation bake")
    _check(game.get_match_phase() == &"ready" and game.elapsed == 0.0 and game.score == [0, 0] and game.projectiles.is_empty(), "retry restores a safe unset round and clears old effects")
    _compare_board(game, tide)

    _check(game.set_arena(PITWALL), "ready round can switch back to original")
    await _frames(5)
    _compare_board(game, defaults)
    _check(changes == 2 and not is_instance_valid(tide_nav) and _wall_cut(arena, Vector3(-3.5, 0.55, -1.5)) and not _wall_cut(arena, Vector3(-2.8, 0.55, 1.7)), "swap back restores exact default blocking and drops Tide baffles")
    game.free()
    await process_frame
    var fresh: Node3D = Main.instantiate()
    root.add_child(fresh)
    current_scene = fresh
    await _frames(4)
    _check(fresh.arena_id == PITWALL and fresh.get_match_phase() == &"ready", "fresh scene does not persist alternate terrain or start automatically")
    fresh.free()
    await process_frame
    print("GODOT_ARENA_LAYOUTS_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
    quit(0 if failures == 0 else 1)

func _compare_board(game: Node3D, layout: Dictionary) -> void:
    var arena: Node3D = game.arena
    _check(arena.layout.id == layout.id and arena.zones.size() == 2, "world and objectives use same catalog entry: " + str(layout.id))
    _check(game.navigation.bake_available and game.navigation.is_ready_for_paths(), "new static collision bake synchronizes: " + str(layout.id))
    for team in 2:
        var actor: CharacterBody3D = game.robots[team]
        var zone: Area3D = arena.zones[team]
        _check(actor.global_position.is_equal_approx(layout.spawns[team]) and zone.global_position.is_equal_approx(layout.zones[team]), "native spawn and objective match team %d" % team)
        _check(_spawn_clear(actor), "explicit active chassis fits its platform for team %d" % team)

func _spawn_clear(actor: CharacterBody3D) -> bool:
    var query := PhysicsShapeQueryParameters3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.50
    capsule.height = 1.10
    query.shape = capsule
    query.collision_mask = 1
    query.transform = Transform3D(Basis.IDENTITY, actor.global_position + Vector3.UP * 0.55)
    return actor.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _wall_cut(arena: Node3D, center: Vector3) -> bool:
    var q := PhysicsRayQueryParameters3D.create(center - Vector3.RIGHT * 0.20, center + Vector3.RIGHT * 0.20, 1)
    q.hit_from_inside = true
    return not arena.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _frames(count: int) -> void:
    for _frame in count:
        await physics_frame
    await process_frame
