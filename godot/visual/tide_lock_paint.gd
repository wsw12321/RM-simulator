extends Node3D
## A single unlit overlay, grounded in this layout's real objective positions.
## The paired bypass markings lead clear of the physical gate blocks.
const Language := preload("res://ui/interface_language.gd")
const GOLD := Color("#f2ba73")
const MINT := Color("#9ce0d3")
const CHALK := Color("#d7e7df")
const RED := Color("#ef8c76")
const BLUE := Color("#7bcced")
var zones: Array = []
var field_size := Vector2(22, 14)
var strokes := ImmediateMesh.new()

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var coating := StandardMaterial3D.new()
	coating.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	coating.vertex_color_use_as_albedo = true
	coating.cull_mode = BaseMaterial3D.CULL_DISABLED
	strokes.surface_begin(Mesh.PRIMITIVE_TRIANGLES, coating)
	var edge := field_size.y * 0.5
	for lane in [-1, 1]:
		var side := float(lane)
		var ink := GOLD if lane < 0 else MINT
		var track_z := side * (edge - 1.20)
		_line(Vector2(-8.9, side * (edge - 0.51)), Vector2(8.9, side * (edge - 0.51)), 0.055, ink)
		# Arrow pairs are mirrored, so entering from either starting bay sees an
		# inward waypoint. Symbols remain distinguishable without team colors.
		for end in [-1, 1]:
			for i in 2:
				var x := float(end) * (6.85 + 0.64 * i)
				var tip := Vector2(x - end * 0.31, track_z)
				_line(Vector2(x, track_z - 0.20), tip, 0.09, ink)
				_line(Vector2(x, track_z + 0.20), tip, 0.09, ink)
			var stop := Vector2(end * 9.42, track_z)
			_line(stop + Vector2(0, -0.28), stop + Vector2(0, 0.28), 0.09, CHALK)
		for i in range(-7, 8):
			if absi(i) > 2:
				_line(Vector2(i * 0.74, track_z - side * 0.29), Vector2(i * 0.74 + 0.34, track_z - side * 0.29), 0.036, ink)
		_stencil("BYPASS A" if lane < 0 else "BYPASS B", Vector2(0, track_z), ink, 0)
		for i in 9:
			var x := 1.06 * (i - 4)
			var z := side * (edge - 0.24)
			_line(Vector2(x, z), Vector2(x + 0.45, z), 0.041, CHALK)
	for i in zones.size():
		var center: Vector3 = zones[i]
		var at := Vector2(center.x, center.z)
		var ink := RED if i == 0 else BLUE
		for n in 8:
			var a := TAU * n / 8.0
			_arc(at, 2.29, a + 0.10, a + 0.55, 0.068, ink)
		_stencil("R / HOME" if i == 0 else "B / HOME", at + Vector2(0, -0.73 if i == 0 else 0.73), ink, 0 if i == 0 else 180)
	strokes.surface_end()
	var overlay := MeshInstance3D.new()
	overlay.name = "TideLockWayfinding"
	overlay.mesh = strokes
	overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(overlay)

func _stencil(value: String, at: Vector2, tint: Color, facing: float) -> void:
	var label := Label3D.new()
	label.text = value
	label.font = Language.font()
	label.font_size = 58
	label.pixel_size = 0.007
	label.modulate = tint
	label.outline_size = 0
	label.position = Vector3(at.x, 0.046, at.y)
	label.rotation_degrees = Vector3(-90, facing, 0)
	add_child(label)

func _arc(at: Vector2, radius: float, from: float, to: float, width: float, tint: Color) -> void:
	var last := at + Vector2.RIGHT.rotated(from) * radius
	for i in range(1, 10):
		var point := at + Vector2.RIGHT.rotated(lerpf(from, to, float(i) / 9.0)) * radius
		_line(last, point, width, tint)
		last = point

func _line(a: Vector2, b: Vector2, width: float, tint: Color) -> void:
	var n := (b - a).normalized().orthogonal() * width * 0.5
	for p: Vector2 in [a - n, a + n, b + n, a - n, b + n, b - n]:
		strokes.surface_set_color(tint)
		strokes.surface_add_vertex(Vector3(p.x, 0.032, p.y))
