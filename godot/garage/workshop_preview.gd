extends SubViewportContainer
## A separate, purely visual studio. No arena actors or physics world are driven.
const RobotSkin := preload("res://visual/rmuc_robot_visual.gd")
const START_YAW := -0.64
const START_TILT := 0.44
const START_DISTANCE := 4.72
var camera: Camera3D
var skin: Node3D
var yaw := START_YAW
var tilt := START_TILT
var distance := START_DISTANCE
var viewport_3d: SubViewport

func _ready() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport_3d = SubViewport.new()
	viewport_3d.name = "ShowroomViewport"
	viewport_3d.own_world_3d = true
	viewport_3d.handle_input_locally = false
	viewport_3d.gui_disable_input = true
	viewport_3d.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport_3d)
	var stage := Node3D.new()
	viewport_3d.add_child(stage)
	camera = Camera3D.new()
	camera.name = "ShowroomCamera"
	camera.fov = 37
	camera.near = 0.08
	camera.far = 160
	stage.add_child(camera)
	camera.current = true
	skin = RobotSkin.new()
	skin.name = "LiveryPreview"
	skin.showroom = true
	skin.unit_role = "PILOT"
	skin.callsign = "RED-01"
	stage.add_child(skin)
	if DisplayServer.get_name() != "headless":
		_build_studio(stage)
	_update_camera()

func turn(offset: Vector2) -> void:
	yaw = wrapf(yaw - offset.x * 0.009, -PI, PI)
	tilt = clampf(tilt + offset.y * 0.006, 0.09, 1.15)
	_update_camera()

func orbit_step(direction: float) -> void:
	yaw = wrapf(yaw + direction * PI / 5.0, -PI, PI)
	_update_camera()

func zoom_step(step: float) -> void:
	distance = clampf(distance + step * 0.38, 3.08, 5.65)
	_update_camera()

func reset_view() -> void:
	yaw = START_YAW
	tilt = START_TILT
	distance = START_DISTANCE
	_update_camera()

func _update_camera() -> void:
	if not camera:
		return
	var pivot := Vector3(0, 0.56, 0)
	var look := Vector3(sin(yaw)*cos(tilt), sin(tilt), -cos(yaw)*cos(tilt))
	camera.position = pivot + distance * look
	camera.look_at(pivot)

func set_livery(id: String) -> void:
	if skin:
		skin.apply_livery(id)

func _build_studio(stage: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#18282e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d0dfe1")
	env.ambient_light_energy = 0.66
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)
	_light(stage, Vector3(-2.2, 6.0, -4.3), Color("#fff3db"), 1.35, true)
	_light(stage, Vector3(3.1, 2.3, 1.6), Color("#c5ddef"), 0.70, false)
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(170, 0.16, 170)
	var floor := MeshInstance3D.new()
	floor.mesh = floor_mesh
	floor.position.y = -0.26
	var floor_coat := _coat(Color("#18282e"), 0, 1)
	floor_coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	floor.material_override = floor_coat
	stage.add_child(floor)
	_disc(stage, "TableBase", 1.57, -0.125, 0.095, _coat(Color("#34454a"), 0.25, 0.45))
	_disc(stage, "Rim", 1.545, -0.072, 0.016, _coat(Color("#a9b4ac"), 0.53, 0.35))
	_disc(stage, "Turntable", 1.55, -0.039, 0.052, _coat(Color("#434f50"), 0.18, 0.67))
	var tick_mesh := BoxMesh.new()
	tick_mesh.size = Vector3(0.024, 0.009, 0.085)
	var ticks := MultiMesh.new()
	ticks.transform_format = MultiMesh.TRANSFORM_3D
	ticks.mesh = tick_mesh
	ticks.instance_count = 48
	for i in 48:
		var a := TAU * i / 48.0
		var basis := Basis(Vector3.UP, a).scaled(Vector3(2.0 if i%6 == 0 else 1.0, 1.0, 1.0))
		ticks.set_instance_transform(i, Transform3D(basis, Vector3(sin(a)*1.455, -0.009, cos(a)*1.455)))
	var graduations := MultiMeshInstance3D.new()
	graduations.multimesh = ticks
	graduations.material_override = _coat(Color("#9daaa7"), 0.18, 0.66)
	stage.add_child(graduations)

func _disc(stage: Node3D, id: String, radius: float, y: float, h: float, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = 72
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = h
	var node := MeshInstance3D.new()
	node.name = id
	node.mesh = mesh
	node.position.y = y
	node.material_override = mat
	stage.add_child(node)

func _coat(color: Color, metal: float, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = roughness
	return mat

func _light(stage: Node3D, at: Vector3, color: Color, energy: float, shadows: bool) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.position = at
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.shadow_enabled = shadows
	stage.add_child(lamp)
	lamp.look_at(Vector3.ZERO)
