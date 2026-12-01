extends Node3D
## Marker only: no collision object, collider, areas, sound, or input.
func _ready() -> void:
	visible = false
	if DisplayServer.get_name() == "headless":
		return
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(0.71, 0.61, 1.0, 0.58)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.50
	ring.outer_radius = 0.58
	ring.rings = 24
	ring.ring_segments = 8
	_add_mesh(ring, Vector3(0, 0.06, 0), paint, Vector3(1, 0.16, 1))
	var dot := SphereMesh.new()
	dot.radius = 0.105
	dot.height = 0.21
	dot.radial_segments = 8
	dot.rings = 4
	_add_mesh(dot, Vector3(0, 0.08, -0.64), paint, Vector3.ONE)
	var center := BoxMesh.new()
	center.size = Vector3(0.50, 0.17, 0.70)
	_add_mesh(center, Vector3(0, 0.22, 0), paint, Vector3.ONE)

func show_pose(pose: Vector3) -> void:
	position = Vector3(pose.x, 0, pose.y)
	rotation.y = pose.z
	visible = true

func _add_mesh(mesh: Mesh, offset: Vector3, material: StandardMaterial3D, dimensions: Vector3) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.position = offset
	visual.scale = dimensions
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
