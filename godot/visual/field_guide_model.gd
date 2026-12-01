extends RefCounted
## Read-only field projection for the two local game arenas. X points right
## and Z down; camera turns change the compass, never the court geometry.
const ArenaWorld := preload("res://scripts/arena_world.gd")
const SOLID_ARENA_AND_ACTORS := 1 | 2

var arena_id: StringName = &""
var field_size := Vector2.ZERO
var cover: Array[Rect2] = []
var zones: Array[Vector2] = []
var zone_radius := ArenaWorld.ZONE_RADIUS
var zone_radius_uv := Vector2.ZERO
var units: Array[Dictionary] = []
var heading := Vector2.ZERO
var player_heading := Vector2.ZERO
var _layout_source: Dictionary = {}

static func project_local(point: Vector3, field: Vector2) -> Vector2:
	if not point.is_finite() or not field.is_finite() or field.x <= 0.0 or field.y <= 0.0:
		return Vector2(0.5, 0.5)
	return (Vector2(point.x, point.z) / field + Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2.ONE)

func set_layout(layout: Dictionary) -> void:
	_layout_source = layout
	arena_id = &""
	field_size = Vector2.ZERO
	zone_radius_uv = Vector2.ZERO
	zones.clear()
	cover.clear()
	clear_live()
	var field: Vector2 = layout.get("field_size", Vector2.ZERO)
	if not field.is_finite() or field.x <= 0.0 or field.y <= 0.0:
		return
	field_size = field
	arena_id = StringName(layout.get("id", &""))
	zone_radius_uv = Vector2.ONE * zone_radius / field_size
	for point: Vector3 in layout.get("zones", []):
		if point.is_finite():
			zones.append(project_local(point, field_size))
	for box: Array in layout.get("cover", []):
		var position: Vector3 = box[0]
		var size: Vector3 = box[1]
		if not position.is_finite() or not size.is_finite() or size.x <= 0.0 or size.z <= 0.0:
			continue
		var first := project_local(position - size * 0.5, field_size)
		var last := project_local(position + size * 0.5, field_size)
		if first.x < last.x and first.y < last.y:
			cover.append(Rect2(first, last - first))

func clear_live() -> void:
	units.clear()
	heading = Vector2.ZERO
	player_heading = Vector2.ZERO

func sample(game: Node3D) -> void:
	clear_live()
	if not is_instance_valid(game) or not game.is_inside_tree() or not game.is_node_ready():
		set_layout({})
		return
	var arena: Node3D = game.arena
	if not is_instance_valid(arena):
		set_layout({})
		return
	var layout: Dictionary = arena.layout
	if not is_same(layout, _layout_source):
		set_layout(layout)
	if game.get_match_phase() != &"active" or field_size == Vector2.ZERO:
		return
	var camera := game.get_viewport().get_camera_3d()
	if not is_instance_valid(camera) or not game.camera_rig.is_ancestor_of(camera):
		return
	var local_basis := arena.global_basis.inverse()
	heading = _flat(local_basis * -camera.global_basis.z)
	# Direct space state is only guaranteed safe in a physics callback. A UI-only
	# refresh exposes no unit markers until the next real physics sample.
	if not Engine.is_in_physics_frame():
		return
	var space := arena.get_world_3d().direct_space_state
	for actor: Node3D in game.robots:
		if not is_instance_valid(actor) or not actor.is_inside_tree() or not actor.is_visible_in_tree() or actor.disabled_state:
			continue
		var team: int = actor.team
		if team != 0 and team != 1:
			continue
		var center := actor.to_global(Vector3(0.0, 0.55, 0.0))
		var local := arena.to_local(actor.global_position)
		if not center.is_finite() or not local.is_finite() or not camera.is_position_in_frustum(center):
			continue
		# Conservative single center-ray: a blocked or off-screen actor stays
		# absent rather than turning the field guide into a wall-through radar.
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, center, SOLID_ARENA_AND_ACTORS)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty() and hit.collider != actor:
			continue
		units.append({"team": team, "position": project_local(local, field_size)})
		if team == 0:
			player_heading = _flat(local_basis * -actor.global_basis.z)

static func _flat(direction: Vector3) -> Vector2:
	if not direction.is_finite():
		return Vector2.ZERO
	var forward := Vector2(direction.x, direction.z)
	return forward.normalized() if forward.length_squared() > 0.000001 else Vector2.ZERO
