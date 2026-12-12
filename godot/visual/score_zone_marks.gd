extends Node3D
## The live HUD already reads the scoring predicate once per physics refresh.
## This node makes a pair of static, one-batch ground cues from those states.
const World := preload("res://scripts/arena_world.gd")
const INK := Color("#faf3e2")
const RIM := Color("#141d27")
const DISTANCE := World.ZONE_RADIUS - 0.52
const ANGLE_STEP := PI * 0.5
const ANGLE_START := PI * 0.25
var arena: Node3D
var hud: CanvasLayer
var marks: Array[MeshInstance3D] = []
var _paint: StandardMaterial3D

func _ready() -> void:
	name = "ScoreZoneMarks"
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_paint = StandardMaterial3D.new()
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.vertex_color_use_as_albedo = true
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	arena.layout_changed.connect(_relocate)
	_relocate()

func _relocate() -> void:
	for mark in marks:
		remove_child(mark)
		mark.queue_free()
	marks.clear()
	var glyphs := _build_mesh()
	for i in arena.zones.size():
		var mark := MeshInstance3D.new()
		mark.name = "RedScoreMarks" if i == 0 else "BlueScoreMarks"
		mark.mesh = glyphs
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark.position = to_local(arena.zones[i].global_position - Vector3.UP * 0.035)
		mark.hide()
		add_child(mark)
		marks.append(mark)

func _process(_delta: float) -> void:
	var states: Array = hud.match_feedback.zone_status
	for i in mini(states.size(), marks.size()):
		var active: bool = states[i] == &"scoring"
		if marks[i].visible != active:
			marks[i].visible = active

func _build_mesh() -> ImmediateMesh:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _paint)
	for i in 4:
		var aim := Vector2.RIGHT.rotated(ANGLE_START + ANGLE_STEP * i)
		var tip := aim * DISTANCE
		var foot := tip + aim * 0.27
		var across := aim.orthogonal() * 0.23
		for end in [foot + across, foot - across]:
			_stroke(mesh, tip, end, 0.226, 0.0, RIM)
			_stroke(mesh, tip, end, 0.111, 0.004, INK)
	mesh.surface_end()
	return mesh

func sample_centers(team: int) -> Array[Vector3]:
	# Centers lie on the marker tips, in the same coordinates as the mesh.
	var result: Array[Vector3] = []
	if team < 0 or team >= marks.size():
		return result
	for i in 4:
		var at := Vector2.RIGHT.rotated(ANGLE_START + ANGLE_STEP * i) * DISTANCE
		result.append(marks[team].global_position + Vector3(at.x, 0.004, at.y))
	return result

func _stroke(mesh: ImmediateMesh, a: Vector2, b: Vector2, width: float, lift: float, tint: Color) -> void:
	var n := (b - a).normalized().orthogonal() * width * 0.5
	for p: Vector2 in [a - n, a + n, b + n, a - n, b + n, b - n]:
		mesh.surface_set_color(tint)
		mesh.surface_add_vertex(Vector3(p.x, lift, p.y))
