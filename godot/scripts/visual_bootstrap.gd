extends Node3D
## Decorate, never replace, the canonical game scene. Robot skins live on their
## physics actor so respawns, interpolation and disabled animations stay in sync.
const RobotSkin = preload("res://visual/rmuc_robot_visual.gd")
const FieldPaint = preload("res://visual/field_paint.gd")
const Livery = preload("res://garage/livery_profile.gd")

func _ready() -> void:
	var arena := get_node("../Arena")
	arena.child_entered_tree.connect(_on_arena_child)
	for child in arena.get_children():
		_on_arena_child(child)
	var paint := FieldPaint.new()
	paint.name = "FieldGraphics"
	add_child(paint)

func _on_arena_child(child: Node) -> void:
	if child is CharacterBody3D and child.has_signal("hp_changed"):
		# child_entered_tree can fire while the child is still constructing.
		_attach_skin.call_deferred(child)

func _attach_skin(actor: Node3D) -> void:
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
