extends SceneTree

## Fictional game locomotion only: the actual main scene, static cover and agent.
var failures: Array[String] = []
var checks := 0

func _init() -> void:
    call_deferred("_run")

func _check(value: bool, message: String) -> void:
    checks += 1
    if not value:
        failures.append(message)
        push_error("NAVIGATION: " + message)

func _frames(count: int) -> void:
    for _i in count:
        await physics_frame
    await process_frame

func _run() -> void:
    var game: Node3D = load("res://scenes/main.tscn").instantiate()
    root.add_child(game)
    await _frames(4)
    game.start_match()
    game.set_physics_process(false)
    var red: CharacterBody3D = game.robots[0]
    var blue: CharacterBody3D = game.robots[1]
    red.set_physics_process(false)
    var nav: Node3D = game.navigation
    _check(nav.bake_available, "static-collider geometry bakes to a native navigation mesh")
    _check(nav.is_ready_for_paths(), "navigation map synchronizes before path queries")
    _check(nav.region.navigation_mesh.get_polygon_count() > 0, "walkable polygons exist")
    _check(nav.region.navigation_mesh.geometry_parsed_geometry_type == NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS, "navigation uses physics geometry, not display-only meshes")
    _check(nav.region.navigation_mesh.geometry_collision_mask == 1, "only static arena shapes contribute")
    print("NAVIGATION_BAKE polygons=%d elapsed_ms=%.2f" % [nav.region.navigation_mesh.get_polygon_count(), nav.bake_milliseconds])

    # Cross cover in both directions; then cross the second cover elsewhere.
    var routes := [
        [Vector3(-3.5, 0, -3.4), Vector3(-3.5, 0, 1.5)],
        [Vector3(-3.5, 0, 1.5), Vector3(-3.5, 0, -3.4)],
        [Vector3(3.4, 0, -0.8), Vector3(3.4, 0, 4.5)],
    ]
    for route in routes:
        blue.set_physics_process(false)
        blue.set_command(Vector2.ZERO, Vector3.ZERO, false)
        blue.global_position = route[0]
        blue.velocity = Vector3.ZERO
        red.global_position = route[1]
        var old_agent := blue.get_node_or_null("RouteAgent")
        if old_agent != null:
            old_agent.free()
        await _frames(3)
        blue.set_physics_process(true)
        var native_path: PackedVector3Array = NavigationServer3D.map_get_path(nav.region.get_navigation_map(), blue.global_position, red.global_position, true)
        _check(native_path.size() > 2, "native path bends around the intervening cover")
        var largest_offset := 0.0
        var arrived := false
        var biggest_step := 0.0
        for _tick in 360:
            var direction: Vector2 = nav.movement_toward(blue, red.global_position)
            blue.set_command(direction, red.global_position, false)
            var prior: Vector3 = blue.global_position
            var prior_tick := Engine.get_physics_frames()
            await _frames(1)
            # A slow CI process frame can contain several fixed physics ticks.
            # Measure per actual tick, not per coroutine wake-up.
            var ticks_elapsed := maxi(1, Engine.get_physics_frames() - prior_tick)
            biggest_step = maxf(biggest_step, blue.global_position.distance_to(prior) / ticks_elapsed)
            largest_offset = maxf(largest_offset, absf(blue.global_position.x - Vector3(route[0]).x))
            if direction == Vector2.ZERO and nav._unblocked(blue, red.global_position):
                arrived = true
                break
        print("NAV_ROUTE from=%s to=%s final=%s arrived=%s side=%.2f distance=%.2f" % [route[0], route[1], blue.global_position, arrived, largest_offset, blue.global_position.distance_to(red.global_position)])
        _check(biggest_step < 0.09, "path following advances smoothly without waypoint teleports")
        _check(arrived, "native agent reaches an unobstructed stopping position instead of stalling at cover")
        _check(largest_offset > 1.5, "actor physically takes the side route")
        _check(blue.global_position.distance_to(red.global_position) < 3.7, "route finishes within the stopping radius")
        _check(blue.get_node_or_null("RouteAgent") is NavigationAgent3D, "locomotion is driven by an engine NavigationAgent3D")

    blue.global_position = Vector3(5, 0, -4)
    red.global_position = Vector3(-5, 0, -4)
    blue.velocity = Vector3.ZERO
    nav.bake_available = false
    var fallback: Vector2 = nav.movement_toward(blue, red.global_position)
    _check(fallback.distance_to(Vector2.LEFT) < 0.001, "unavailable bake falls back to basic direct movement")
    nav.bake_available = true
    nav.region.enabled = false
    fallback = nav.movement_toward(blue, red.global_position)
    _check(fallback.distance_to(Vector2.LEFT) < 0.001, "disabled navigation also falls back safely")
    nav.region.enabled = true
    await _frames(3)
    var polygons: int = nav.region.navigation_mesh.get_polygon_count()
    var old_blue := blue
    game.reset_match()
    game.start_match()
    await _frames(3)
    _check(not is_instance_valid(old_blue), "restart frees the previous navigation agent with its actor")
    _check(nav.region.navigation_mesh.get_polygon_count() == polygons, "restart reuses the same baked static arena")
    var empty := Node3D.new()
    game.add_child(empty)
    var empty_nav: Node3D = load("res://scripts/arena_navigation.gd").new()
    game.add_child(empty_nav)
    _check(not empty_nav.build(empty), "empty geometry returns an explicit unavailable bake")
    empty_nav.free()
    empty.free()
    game.reset_match()
    game.start_match()
    red = game.robots[0]
    blue = game.robots[1]
    red.set_physics_process(false)
    blue.set_physics_process(false)
    red.global_position = Vector3(-3.5, 0, 1.5)
    blue.global_position = Vector3(-3.5, 0, -3.4)
    await _frames(3)
    red.set_physics_process(true)
    blue.set_physics_process(true)
    game.set_physics_process(true)
    var live_route_finished := false
    for _tick in 240:
        await _frames(1)
        if nav._unblocked(blue, red.global_position) and blue.global_position.distance_to(red.global_position) < 3.7:
            live_route_finished = true
            break
    _check(live_route_finished, "unmodified live match command loop sends opponent around cover")
    _check(blue.get_node_or_null("RouteAgent") is NavigationAgent3D, "live match creates the native route agent without test injection")
    game.free()
    await process_frame
    if failures.is_empty():
        print("GODOT_NAVIGATION_OK checks=%d" % checks)
        quit(0)
    else:
        print("GODOT_NAVIGATION_FAIL checks=%d failures=%d" % [checks, failures.size()])
        quit(1)
