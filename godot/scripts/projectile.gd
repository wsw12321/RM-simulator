extends Area3D

## Swept collision is performed by Godot's ShapeCast3D, not point-distance hits.
## The area signal is retained for bodies already overlapping at spawn.
var velocity := Vector3.ZERO
var owner_team := 0
var damage := 28
var life := 2.4
var source: Node
var trail: MeshInstance3D
var sweep: ShapeCast3D
var _spent := false

func configure(origin: Vector3, target: Vector3, team: int, shooter: Node) -> void:
    global_position = origin + Vector3.UP * 0.7
    owner_team = team
    source = shooter
    var flat_target := Vector3(target.x, global_position.y, target.z)
    var direction := global_position.direction_to(flat_target)
    if direction.length_squared() < 0.001:
        direction = -shooter.global_transform.basis.z
    velocity = direction * 18.0
    collision_layer = 4
    collision_mask = 1 | 2
    var shape := CollisionShape3D.new()
    var sphere := SphereShape3D.new()
    sphere.radius = 0.12
    shape.shape = sphere
    add_child(shape)
    sweep = ShapeCast3D.new()
    sweep.shape = sphere
    sweep.collision_mask = collision_mask
    sweep.collide_with_areas = false
    sweep.collide_with_bodies = true
    sweep.max_results = 4
    if shooter is CollisionObject3D:
        sweep.add_exception(shooter)
    add_child(sweep)
    body_entered.connect(_on_body_entered)
    if DisplayServer.get_name() == "headless":
        return
    var mesh := MeshInstance3D.new()
    var ball := SphereMesh.new()
    ball.radius = 0.15
    ball.height = 0.3
    mesh.mesh = ball
    mesh.material_override = _material(team)
    add_child(mesh)
    trail = MeshInstance3D.new()
    var beam := BoxMesh.new()
    beam.size = Vector3(0.04, 0.04, 0.8)
    trail.mesh = beam
    trail.material_override = mesh.material_override
    add_child(trail)

func _physics_process(delta: float) -> void:
    if _spent:
        return
    if is_instance_valid(source):
        var game: Node = source.get("game")
        if is_instance_valid(game) and not bool(game.get("running")):
            return
    sweep.target_position = velocity * delta
    sweep.force_shapecast_update()
    if sweep.is_colliding():
        var contact: Object = sweep.get_collider(0)
        if contact is Node:
            _on_body_entered(contact)
        if _spent:
            return
    global_position += velocity * delta
    if trail and velocity.length_squared() > 0.001:
        trail.look_at(global_position - velocity.normalized(), Vector3.UP)
    life -= delta
    if life <= 0.0:
        _spent = true
        queue_free()

func _on_body_entered(body: Node) -> void:
    if _spent or body == source:
        return
    _spent = true
    if body.has_method("take_damage") and int(body.get("team")) != owner_team:
        body.call("take_damage", damage, global_position)
    # Arena cover and friendly actors also stop a projectile.
    queue_free()

func _material(team: int) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("#ff5c72") if team == 0 else Color("#55a9ff")
    mat.emission_enabled = true
    mat.emission = mat.albedo_color
    mat.emission_energy_multiplier = 4.0
    return mat
