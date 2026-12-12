extends CharacterBody3D
signal obstacle_contact
const MAX_SPEED := 6.8
const ACCELERATION := 14.0
const BRAKE_DECELERATION := 32.0
var movement := Vector3.ZERO
var braking := false
var enabled := false
var contact_cooldown := 0.0
var visuals: Node3D

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.43
	capsule.height = 0.8
	shape.shape = capsule
	shape.position.y = 0.42
	add_child(shape)
	visuals = Node3D.new()
	add_child(visuals)
	if DisplayServer.get_name() == "headless":
		return
	_add_box(Vector3(0, 0.38, 0), Vector3(0.94, 0.36, 1.22), Color("355265"))
	_add_box(Vector3(0, 0.62, -0.08), Vector3(0.65, 0.22, 0.72), Color("d9f1ee"))
	_add_box(Vector3(0, 0.51, -0.65), Vector3(0.76, 0.11, 0.04), Color("42e4ca"), true)
	_add_box(Vector3(0, 0.51, 0.65), Vector3(0.62, 0.08, 0.04), Color("ffa969"), true)
	for x in [-0.54, 0.54]:
		for z in [-0.42, 0.42]:
			_add_box(Vector3(x, 0.21, z), Vector3(0.18, 0.32, 0.32), Color("111e2a"))

func _add_box(pos: Vector3, size: Vector3, color: Color, glow: bool = false) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.metallic = 0.45
	material.roughness = 0.35
	material.emission_enabled = glow
	material.emission = color
	mesh.material_override = material
	visuals.add_child(mesh)

func _physics_process(delta: float) -> void:
	contact_cooldown = maxf(0.0, contact_cooldown - delta)
	if not enabled:
		velocity = Vector3.ZERO
		return
	var desired := movement.limit_length(1.0) * MAX_SPEED
	if braking:
		desired *= 0.3
	var rate := BRAKE_DECELERATION if braking or movement.is_zero_approx() else ACCELERATION
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(desired, rate * delta)
	velocity = Vector3(flat.x, -1.0, flat.z)
	move_and_slide()
	if flat.length_squared() > 0.08:
		visuals.rotation.y = lerp_angle(visuals.rotation.y, atan2(-flat.x, -flat.z), 1.0 - exp(-12.0 * delta))
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if absf(collision.get_normal().y) < 0.5 and flat.length() > 0.7 and contact_cooldown <= 0.0:
			contact_cooldown = 1.0
			obstacle_contact.emit()
			break

func visual_yaw() -> float:
	return wrapf(visuals.rotation.y, -PI, PI)

func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	movement = Vector3.ZERO
	braking = false
	contact_cooldown = 0.5
