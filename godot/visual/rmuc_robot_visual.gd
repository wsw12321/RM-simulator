class_name RMUCRobotVisual
extends Node3D

const Shell := preload("res://garage/chamfer_shell.gd")
const Materials = preload("res://visual/rmuc_materials.gd")

@export var livery_id := "factory"
@export var showroom := false
@export var team := "red"
@export var unit_role := "INFANTRY"
@export var callsign := "R-01"

var driven_by_actor := false
var _last_hp := -1
var team_color := Materials.RED
var body_root: Node3D
var turret_root: Node3D
var signal_core: MeshInstance3D
var muzzle: MeshInstance3D
var health_bar: Label3D
var hit_flash := 0.0
var motion_time := 0.0

func _ready() -> void:
	set_team(team)
	if DisplayServer.get_name() != "headless":
		build_robot()

func set_team(value: String) -> void:
	team = value.to_lower()
	team_color = Materials.BLUE if team == "blue" else Materials.RED

func apply_livery(value: String) -> void:
	var next := value if value in ["factory", "ivory", "graphite"] else "factory"
	if livery_id == next:
		return
	livery_id = next
	if is_node_ready() and DisplayServer.get_name() != "headless":
		build_robot()

func build_robot() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	body_root = Node3D.new()
	body_root.name = "Chassis"
	add_child(body_root)
	turret_root = Node3D.new()
	turret_root.name = "Gimbal"
	add_child(turret_root)
	# Paint affects removable body panels only. Plate lights, callsign, collision
	# and every gameplay state always belong to the underlying red/blue team.
	var paint := Color("#82919a")
	var insert := Color("#cad2c8")
	var stripe_count := 2
	if team == "red":
		match livery_id:
			"ivory":
				paint = Color("#ece2c9")
				insert = Color("#a57d48")
				stripe_count = 1
			"graphite":
				paint = Color("#363e46")
				insert = Color("#f2b44c")
				stripe_count = 3
	var body_material := Materials.metal(paint, 0.45)
	body_material.metallic = 0.37
	var dark_material := Materials.metal(Color("#344048"), 0.65)
	var accent_material := Materials.metal(team_color, 0.46, 0.28)
	var glass_material := Materials.glass(team_color, 0.62)
	body_root.add_child(_shell("LowerHull", Vector3(1.38, 0.34, 1.58), Vector3(0.0, 0.34, 0.0), 0.21, 0.055, body_material))
	body_root.add_child(_shell("UpperHull", Vector3(1.14, 0.34, 1.22), Vector3(0.0, 0.66, 0.0), 0.16, 0.055, dark_material))
	for x in [-0.58, 0.58]:
		for z in [-0.54, 0.54]:
			var wheel := cylinder("Wheel", 0.246, 0.19, Vector3(signf(x)*0.702, 0.27, z), dark_material)
			wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			body_root.add_child(wheel)
	var ceramic := Materials.metal(insert, 0.54)
	ceramic.metallic = 0.24
	# Fixed team-color strips on the bumper and the two side plates still identify
	# both teams even when the coating and the number of deck bars change.
	for side in [-1, 1]:
		body_root.add_child(box("BumperLamp", Vector3(0.29, 0.045, 0.018), Vector3(side * 0.31, 0.385, -0.792), accent_material))
	for stripe in stripe_count:
		var mark := box("RoofMark", Vector3(0.05, 0.022, 0.19), Vector3(-0.32 + stripe * 0.085, 0.516, -0.646), ceramic)
		mark.rotation.y = -0.28
		body_root.add_child(mark)
	for side in [-1, 1]:
		body_root.add_child(box("DeckInset", Vector3(0.15, 0.045, 0.76), Vector3(side * 0.48, 0.855, -0.06), ceramic))
		for end in [-1, 1]:
			body_root.add_child(box("Mudguard", Vector3(0.25, 0.14, 0.49), Vector3(side * 0.68, 0.48, end * 0.57), body_material))
			var hub := cylinder("Hub", 0.154, 0.03, Vector3(side * 0.801, 0.27, end * 0.54), dark_material)
			hub.rotation.z = PI * 0.5
			body_root.add_child(hub)
			var cap := cylinder("WheelInset", 0.108, 0.016, Vector3(side * 0.821, 0.27, end*0.54), ceramic)
			cap.rotation.z = PI * 0.5
			body_root.add_child(cap)
		var plaque_mat := Materials.metal(team_color.darkened(0.48),0.50)
		plaque_mat.metallic = 0.25
		var plate := _shell("ArmorPlate",Vector3(1.08,0.31,0.088),Vector3(side*0.723,0.65,0),0.027,0.014,plaque_mat)
		plate.rotation.y = PI * 0.5
		body_root.add_child(plate)
		body_root.add_child(box("TeamStripe",Vector3(0.012,0.044,0.97),Vector3(side*0.770,0.755,0),accent_material))
		var number := Label3D.new()
		number.name = "PlateNumber"
		number.text = callsign.get_slice("-",1)
		number.position = Vector3(side*0.781,0.635,-0.26)
		number.rotation.y = side*PI/2
		number.font_size = 78
		number.pixel_size = 0.00175
		number.outline_size = 0
		number.modulate = Color("#fff0d4")
		body_root.add_child(number)
		for mark_index in stripe_count:
			var stripe := box("IdentityStroke",Vector3(0.008,0.095,0.036),Vector3(side*0.779,0.624,0.27 + mark_index*0.073),ceramic)
			stripe.rotation.x = -0.29
			body_root.add_child(stripe)
	_build_wheel_detail(body_root, dark_material)
	# Short recessed grille separates the two persistent identity lamps.
	body_root.add_child(box("FrontBadge",Vector3(0.61,0.111,0.022),Vector3(0,0.308,-0.784),dark_material))
	for grille in 5:
		body_root.add_child(box("FrontSlot",Vector3(0.07,0.02,0.011),Vector3(-0.208+grille*0.103,0.305,-0.801),body_material))
	var mast := cylinder("TurretRing", 0.44, 0.09, Vector3(0.0, 0.92, 0.0), dark_material)
	turret_root.add_child(mast)
	turret_root.add_child(_shell("Turret", Vector3(0.72, 0.36, 0.80), Vector3(0.0, 1.13, 0.0), 0.13, 0.035, body_material))
	turret_root.add_child(box("TurretRoof", Vector3(0.48, 0.06, 0.58), Vector3(0.0, 1.34, 0.0), accent_material))
	for fin in range(4):
		turret_root.add_child(box("Vent", Vector3(0.30, 0.023, 0.044), Vector3(0, 1.382, -0.11 + fin * 0.085), dark_material))
	var barrel := cylinder("Barrel", 0.065, 0.82, Vector3(0.0, 1.14, -0.5), dark_material)
	barrel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	turret_root.add_child(barrel)
	muzzle = cylinder("Muzzle", 0.11, 0.1, Vector3(0.0, 1.14, -0.9), glass_material)
	muzzle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	turret_root.add_child(muzzle)
	turret_root.add_child(cylinder("BeaconSocket",0.148,0.070,Vector3(0,1.416,0),dark_material))
	signal_core = cylinder("SignalCore",0.112,0.061,Vector3(0,1.476,0),glass_material)
	turret_root.add_child(signal_core)
	var team_light := OmniLight3D.new()
	team_light.name = "TeamLight"
	team_light.position = Vector3(0.0, 1.25, 0.0)
	team_light.light_color = team_color
	team_light.light_energy = 0.13
	team_light.omni_range = 1.5
	turret_root.add_child(team_light)
	if showroom:
		# The showroom already names the vehicle in 2D. Do not paint HUD labels
		# across a deliberately close, orbitable product view.
		return
	var name_label := Label3D.new()
	name_label.name = "Callsign"
	name_label.text = callsign + "  /  " + unit_role
	name_label.position = Vector3(0.0, 2.38, 0.0)
	name_label.modulate = team_color.lightened(0.32)
	name_label.font_size = 30
	name_label.pixel_size = 0.0060
	name_label.outline_size = 7
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(name_label)
	health_bar = Label3D.new()
	health_bar.name = "HealthBar"
	health_bar.text = "HP  ████████"
	health_bar.position = Vector3(0.0, 2.0, 0.0)
	health_bar.modulate = Color("#9bffcf")
	health_bar.font_size = 20
	health_bar.pixel_size = 0.0056
	health_bar.outline_size = 5
	health_bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(health_bar)

func _process(delta: float) -> void:
	if not body_root:
		return
	motion_time += delta
	if driven_by_actor:
		var actor := get_parent()
		var turret := actor.get("turret_mesh") as Node3D
		if is_instance_valid(turret):
			turret_root.rotation.y = turret.rotation.y
	if signal_core:
		signal_core.scale = Vector3.ONE * (1.0 + sin(motion_time * 4.0) * 0.12)
	if muzzle:
		muzzle.scale = Vector3.ONE * (1.0 + sin(motion_time * 7.0) * 0.05)
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
		body_root.scale = Vector3.ONE * (1.0 + hit_flash * 2.0)
	else:
		body_root.scale = Vector3.ONE

func flash_hit() -> void:
	hit_flash = 0.22

func observe_health(actor: Node) -> void:
	var current := int(actor.get("hp"))
	if _last_hp >= 0 and current < _last_hp:
		flash_hit()
	set_health(current, int(actor.get("max_hp")))

func set_health(current: int, maximum: int) -> void:
	_last_hp = current
	if health_bar == null:
		return
	var ratio := clampf(float(current) / maxf(float(maximum), 1.0), 0.0, 1.0)
	var segments := int(round(ratio * 8.0))
	health_bar.text = "HP  " + "█".repeat(segments) + "·".repeat(8 - segments)
	health_bar.modulate = Color("#9bffcf") if ratio > 0.35 else Color("#ffbf82")

func _build_wheel_detail(parent: Node3D, mat: Material) -> void:
	# All twenty hub fasteners share a single draw call, not twenty scene nodes.
	var bolt := CylinderMesh.new()
	bolt.top_radius = 0.023
	bolt.bottom_radius = 0.023
	bolt.height = 0.010
	bolt.radial_segments = 6
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = bolt
	batch.instance_count = 20
	var idx := 0
	for side in [-1, 1]:
		for end in [-1,1]:
			for j in 5:
				var a := TAU*j/5.0
				var at := Vector3(side*0.835,0.27+sin(a)*0.065,end*0.54+cos(a)*0.065)
				batch.set_instance_transform(idx,Transform3D(Basis(Vector3.FORWARD,PI/2),at))
				idx += 1
	var marks := MultiMeshInstance3D.new()
	marks.name = "WheelFasteners"
	marks.multimesh = batch
	marks.material_override = mat
	parent.add_child(marks)

func _shell(node_name: String, dimensions: Vector3, at: Vector3, corner: float, bevel: float, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = node_name
	part.mesh = Shell.shell(dimensions, corner, bevel)
	part.material_override = material
	part.position = at
	return part

func box(node_name: String, size: Vector3, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	return instance

func cylinder(node_name: String, radius: float, height: float, position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 16
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position
	instance.material_override = material
	return instance
