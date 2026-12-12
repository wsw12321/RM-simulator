extends Node3D

## Navigation for virtual arena actors only. The mesh is baked from the same
## StaticBody3D collision shapes that constrain the player, never a second map.
var region: NavigationRegion3D
var bake_available := false
var bake_milliseconds := 0.0
var _map_iteration_at_bake := 0

func build(arena: Node3D) -> bool:
    if region != null:
        return bake_available
    region = NavigationRegion3D.new()
    region.name = "WalkableArena"
    add_child(region)
    var mesh := NavigationMesh.new()
    mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
    mesh.geometry_collision_mask = 1
    mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
    mesh.agent_radius = 0.75
    mesh.agent_height = 1.25
    mesh.agent_max_climb = 0.0
    mesh.agent_max_slope = 20.0
    mesh.filter_walkable_low_height_spans = true
    mesh.filter_ledge_spans = true
    # Keep the project's navigation-map cell dimensions, including custom maps.
    var map := get_world_3d().navigation_map
    _map_iteration_at_bake = NavigationServer3D.map_get_iteration_id(map)
    mesh.cell_size = NavigationServer3D.map_get_cell_size(map)
    mesh.cell_height = NavigationServer3D.map_get_cell_height(map)
    var geometry := NavigationMeshSourceGeometryData3D.new()
    var started := Time.get_ticks_usec()
    NavigationServer3D.parse_source_geometry_data(mesh, geometry, arena)
    NavigationServer3D.bake_from_source_geometry_data(mesh, geometry)
    bake_milliseconds = (Time.get_ticks_usec() - started) / 1000.0
    bake_available = mesh.get_polygon_count() > 0
    if bake_available:
        region.navigation_mesh = mesh
    return bake_available

func is_ready_for_paths() -> bool:
    if not bake_available or region == null or not region.enabled:
        return false
    var map := region.get_navigation_map()
    if not map.is_valid():
        return false
    var iteration := NavigationServer3D.map_get_iteration_id(map)
    # A replacement region may share the old map RID. Do not follow its
    # stale geometry until the server has synchronized this layout's region.
    return iteration > 0 and iteration != _map_iteration_at_bake

func movement_toward(actor: CharacterBody3D, destination: Vector3) -> Vector2:
    var direct := destination - actor.global_position
    direct.y = 0.0
    var clear := _unblocked(actor, destination)
    if direct.length() < 3.5 and clear:
        return Vector2.ZERO
    if not is_ready_for_paths():
        # A missing or not-yet-synchronized navigation map must not break play.
        return Vector2(direct.x, direct.z).normalized()
    var agent := actor.get_node_or_null("RouteAgent") as NavigationAgent3D
    if agent == null:
        agent = NavigationAgent3D.new()
        agent.name = "RouteAgent"
        agent.path_desired_distance = 0.45
        agent.target_desired_distance = 0.65
        agent.path_max_distance = 1.5
        agent.radius = 0.5
        agent.avoidance_enabled = false
        actor.add_child(agent)
    if not agent.has_meta("route_target") or agent.target_position.distance_squared_to(destination) > 0.64:
        agent.target_position = destination
        agent.set_meta("route_target", true)
    if agent.is_navigation_finished():
        return Vector2.ZERO
    var next := agent.get_next_path_position() - actor.global_position
    next.y = 0.0
    return Vector2(next.x, next.z).normalized()

func _unblocked(actor: CharacterBody3D, destination: Vector3) -> bool:
    var from := actor.global_position + Vector3.UP * 0.7
    var to := Vector3(destination.x, from.y, destination.z)
    if from.distance_squared_to(to) < 0.001:
        return true
    var query := PhysicsRayQueryParameters3D.create(from, to, 1)
    query.exclude = [actor.get_rid()]
    return actor.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
