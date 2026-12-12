extends Node3D
## Decorate, never replace, the canonical game scene. Robot skins live on their
## physics actor so respawns, interpolation and disabled animations stay in sync.
const RobotSkin = preload("res://visual/rmuc_robot_visual.gd")
const FieldPaint = preload("res://visual/field_paint.gd")
const TidePaint := preload("res://visual/tide_lock_paint.gd")
const Livery = preload("res://garage/livery_profile.gd")
const ZoneMarks := preload("res://visual/score_zone_marks.gd")
const Backdrop := preload("res://visual/arena_backdrop.gd")

@onready var arena: Node3D = get_node("../Arena")
var _field_graphics: Node3D

func _ready() -> void:
	arena.child_entered_tree.connect(_on_arena_child)
	for child in arena.get_children():
		_on_arena_child(child)
	arena.layout_changed.connect(_rebuild_field_graphics)
	_rebuild_field_graphics()
	var marks := ZoneMarks.new()
	marks.arena = arena
	marks.hud = get_node("../HUD") as CanvasLayer
	add_child(marks)

func _rebuild_field_graphics() -> void:
	if is_instance_valid(_field_graphics):
		remove_child(_field_graphics)
		_field_graphics.queue_free()
	if arena.layout.id == &"tide_lock":
		var paint := TidePaint.new()
		paint.zones = arena.layout.zones
		paint.field_size = arena.layout.field_size
		_field_graphics = paint
	else:
		_field_graphics = FieldPaint.new()
	_field_graphics.name = "FieldGraphics"
	if DisplayServer.get_name() != "headless":
		var scenery := Backdrop.new()
		scenery.map_id = arena.layout.id
		scenery.field_size = arena.layout.field_size
		_field_graphics.add_child(scenery)
	add_child(_field_graphics)

func _on_arena_child(child: Node) -> void:
	if child is CharacterBody3D and child.has_signal("hp_changed"):
		# A second reset can free the actor before the deferred work runs.
		_attach_skin.call_deferred(child.get_instance_id())

func _attach_skin(actor_id: int) -> void:
	var actor := instance_from_id(actor_id) as Node3D
	if not is_instance_valid(actor) or actor.is_queued_for_deletion() or not actor.is_inside_tree() or actor.has_node("UnitSkin"):
		return
	var skin := RobotSkin.new()
	skin.name = "UnitSkin"
	skin.callsign = str(actor.get("display_name"))
	var is_red := int(actor.get("team")) == 0
	skin.team = "red" if is_red else "blue"
	if is_red and int(actor.get("robot_id")) == 0:
		skin.livery_id = Livery.load_id()
	skin.unit_role = "PILOT" if is_red else "AUTO"
	skin.scale = Vector3.ONE * 0.81
	# The original turret is still the simulation's source of facing.
	skin.driven_by_actor = true
	for child in actor.get_children():
		if child is MeshInstance3D or child is Label3D:
			child.hide()
	actor.add_child(skin)
	skin.set_health(int(actor.get("hp")), int(actor.get("max_hp")))
	actor.connect("hp_changed", Callable(skin, "observe_health"))
