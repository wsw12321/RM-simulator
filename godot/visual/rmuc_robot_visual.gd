class_name RMUCRobotVisual
extends Node3D
## Render-only body for the actual simulation actor. Garage and native field
## share the same mesh, paint and non-color markings.

const Sculpt := preload("res://visual/unit_sculpt.gd")
const Materials := preload("res://visual/rmuc_materials.gd")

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
var health_bar: Label3D
var _health_max := 100

func _ready() -> void:
	set_team(team)
	if DisplayServer.get_name() != "headless":
		build_robot()

func set_team(value: String) -> void:
	team = value.to_lower()
	team_color = Materials.BLUE if team == "blue" else Materials.RED

func apply_livery(value: String) -> void:
	var next := value if Sculpt.PAINTS.has(value) else "factory"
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
	var art := Sculpt.fixture(team, livery_id)
	_mount(body_root, "LowerHull", art.chassis)
	_mount(turret_root, "SensorHead", art.head)
	set_process(driven_by_actor)
	if showroom:
		# Product view has its own HUD. Keep the model clear while you orbit.
		return
	var name_label := Label3D.new()
	name_label.name = "Callsign"
	name_label.text = callsign + "  /  " + unit_role
	name_label.position = Vector3(0.0, 2.38, 0.0)
	name_label.modulate = team_color.lightened(0.32)
	name_label.font_size = 30
	name_label.pixel_size = 0.006
	name_label.outline_size = 7
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(name_label)
	health_bar = Label3D.new()
	health_bar.name = "HealthBar"
	health_bar.position = Vector3(0.0, 2.0, 0.0)
	health_bar.font_size = 20
	health_bar.pixel_size = 0.0056
	health_bar.outline_size = 5
	health_bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(health_bar)
	set_health(_health_max if _last_hp < 0 else _last_hp, _health_max)

func _mount(parent: Node3D, name_: String, mesh: ArrayMesh) -> void:
	var piece := MeshInstance3D.new()
	piece.name = name_
	piece.mesh = mesh
	parent.add_child(piece)

func _process(_delta: float) -> void:
	if not driven_by_actor or not is_instance_valid(turret_root):
		return
	var actor := get_parent()
	var turret := actor.get("turret_mesh") as Node3D
	if is_instance_valid(turret):
		turret_root.rotation.y = turret.rotation.y

func observe_health(actor: Node) -> void:
	set_health(int(actor.get("hp")), int(actor.get("max_hp")))

func set_health(current: int, maximum: int) -> void:
	_last_hp = current
	_health_max = maximum
	if not is_instance_valid(health_bar):
		return
	var ratio := clampf(float(current) / maxf(float(maximum), 1.0), 0.0, 1.0)
	var segments := int(round(ratio * 8.0))
	health_bar.text = "HP  " + "█".repeat(segments) + "·".repeat(8 - segments)
	health_bar.modulate = Color("#9bffcf") if ratio > 0.35 else Color("#ffbf82")
