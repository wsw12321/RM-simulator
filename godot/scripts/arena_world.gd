extends Node3D
## Generated arena geometry and objectives; actors stay on the stable Arena root.
signal layout_changed
const ArenaCatalog := preload("res://scripts/arena_catalog.gd")
const TideStructure := preload("res://visual/tide_lock_structure.gd")
const TIDE_SURFACE := preload("res://visual/tide_lock_surface.gdshader")
const FIELD_SIZE := Vector2(22.0, 14.0)
const FLOOR_Y := 0.0
const ZONE_RADIUS := 2.25

var zones: Array[Area3D] = []
var layout: Dictionary = {}
var _terrain: Array[Node3D] = []
var _skin: Node3D
const ArenaTrim = preload("res://visual/arena_trim.gd")
const COURT_SHADER = preload("res://visual/court_surface.gdshader")

func _ready() -> void:
    apply_layout(ArenaCatalog.find(ArenaCatalog.DEFAULT_ID))

func apply_layout(definition: Dictionary) -> void:
    # Detach explicitly before baking another nav mesh. queue_free never leaves
    # old colliders participating in the new map or a previous visual stack.
    for old in _terrain:
        if is_instance_valid(old):
            remove_child(old)
            old.queue_free()
    _terrain.clear()
    zones.clear()
    _skin = null
    layout = definition.duplicate(true)
    if DisplayServer.get_name() != "headless":
        _skin = Node3D.new()
        _skin.name = "ArenaSurface"
        _mount_terrain(_skin)
        if layout.id == &"tide_lock":
            TideStructure.surround(_skin, layout.field_size)
    _build_floor()
    _build_walls()
    _build_cover()
    _build_zones()
    layout_changed.emit()

func _mount_terrain(node: Node3D) -> void:
    _terrain.append(node)
    add_child(node)

func _build_floor() -> void:
    var field: Vector2 = layout.field_size
    var floor_body := StaticBody3D.new()
    floor_body.name = "Floor"
    floor_body.collision_layer = 1
    floor_body.collision_mask = 0
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(field.x, 0.35, field.y)
    shape.shape = box
    shape.position.y = -0.18
    floor_body.add_child(shape)
    _mount_terrain(floor_body)
    if _skin == null:
        return
    var mesh := MeshInstance3D.new()
    var plane := BoxMesh.new()
    plane.size = Vector3(field.x, 0.35, field.y)
    mesh.mesh = plane
    mesh.position.y = -0.18
    var coating := ShaderMaterial.new()
    coating.shader = TIDE_SURFACE if layout.id == &"tide_lock" else COURT_SHADER
    coating.set_shader_parameter("half_extent", field * 0.5)
    mesh.material_override = coating
    _skin.add_child(mesh)

func _build_walls() -> void:
    var field: Vector2 = layout.field_size
    _add_wall(Vector3(0, 0.8, -field.y * 0.5), Vector3(field.x, 1.6, 0.35), true)
    _add_wall(Vector3(0, 0.8, field.y * 0.5), Vector3(field.x, 1.6, 0.35), true)
    _add_wall(Vector3(-field.x * 0.5, 0.8, 0), Vector3(0.35, 1.6, field.y), true)
    _add_wall(Vector3(field.x * 0.5, 0.8, 0), Vector3(0.35, 1.6, field.y), true)

func _add_wall(pos: Vector3, size: Vector3, perimeter := false) -> void:
    var body := StaticBody3D.new()
    body.collision_layer = 1
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.add_child(shape)
    body.position = pos
    _mount_terrain(body)
    if _skin == null:
        return
    if layout.id == &"tide_lock":
        TideStructure.barrier(_skin, pos, size, perimeter)
        return
    var mesh := MeshInstance3D.new()
    var cube := BoxMesh.new()
    cube.size = size
    mesh.mesh = cube
    mesh.position = pos
    mesh.material_override = _mat(Color("#344449"), 0.16, 0.63)
    _skin.add_child(mesh)
    ArenaTrim.build(_skin, pos, size)

func _build_cover() -> void:
    for data: Array in layout.cover:
        _add_wall(data[0], data[1])

func _build_zones() -> void:
    _add_zone("RED_BASE", layout.zones[0], Color("#f0785b"))
    _add_zone("BLUE_BASE", layout.zones[1], Color("#5bb3d4"))

func _add_zone(id: String, pos: Vector3, tint: Color) -> void:
    var area := Area3D.new()
    area.name = id
    area.collision_layer = 8
    area.collision_mask = 2
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = ZONE_RADIUS
    shape.shape = sphere
    area.add_child(shape)
    area.position = pos
    _mount_terrain(area)
    zones.append(area)
    if _skin == null:
        return
    var ring := MeshInstance3D.new()
    var torus := TorusMesh.new()
    torus.inner_radius = ZONE_RADIUS - 0.12
    torus.outer_radius = ZONE_RADIUS
    torus.rings = 32
    torus.ring_segments = 8
    ring.mesh = torus
    ring.position = pos
    ring.material_override = _mat(tint, 0.25, 0.22, true)
    _skin.add_child(ring)
    var beacon := MeshInstance3D.new()
    var cyl := CylinderMesh.new()
    cyl.top_radius = 0.29
    cyl.bottom_radius = 0.38
    cyl.height = 0.16
    beacon.mesh = cyl
    beacon.position = pos + Vector3.UP * 0.08
    beacon.material_override = _mat(tint, 0.35, 0.2, true)
    _skin.add_child(beacon)

func _mat(color: Color, metallic: float, roughness: float, emission := false) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.metallic = metallic
    mat.roughness = roughness
    if emission:
        mat.emission_enabled = true
        mat.emission = color
        mat.emission_energy_multiplier = 0.18
    return mat

func is_inside_zone(position: Vector3, team: int) -> bool:
    var target := zones[team].global_position
    return Vector2(position.x - target.x, position.z - target.z).length() <= ZONE_RADIUS
