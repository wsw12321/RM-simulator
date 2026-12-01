extends Node3D
## Flat, non-interactive field markings. The floor, cover and objective volumes
## remain the only source of arena geometry. These meshes share one draw batch.
const CHALK := Color("#c0cbc1")
const FAINT := Color("#375762")
const RED := Color("#f48269")
const BLUE := Color("#69c8ed")
var _mesh := ImmediateMesh.new()
var _material := StandardMaterial3D.new()

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.vertex_color_use_as_albedo = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	for side in [-1.0, 1.0]:
		var accent: Color = BLUE if side > 0.0 else RED
		# Start bays and distance notches echo markings found on sports courts.
		var x := 8.5 * float(side)
		_arc(Vector2(x, 0.0), 2.27, 0, TAU, 0.045, accent)
		for angle in range(0, 360, 45):
			var d := Vector2.RIGHT.rotated(deg_to_rad(angle))
			_line(Vector2(x, 0) + d * 2.28, Vector2(x, 0) + d * 2.45, 0.065, accent)
		for edge in [-1.0, 1.0]:
			var start := Vector2(side * 10.40, edge * 6.40)
			_line(start, start + Vector2(-side * 2.3, 0), 0.065, CHALK)
			_line(start, start + Vector2(0, -edge * 1.4), 0.065, CHALK)
			for n in range(5):
				var p := Vector2(side * (8.02 + n * 0.21), edge * 6.01)
				_line(p, p + Vector2(side * 0.24, -edge * 0.34), 0.087, accent)
		for z in range(-6, 7):
			var length := 0.36 if z % 2 == 0 else 0.18
			_line(Vector2(side * 10.43, z), Vector2(side * (10.43 - length), z), 0.042, FAINT)
	for z in range(-12, 13):
		if abs(z) >= 3:
			_line(Vector2(0, z * 0.50), Vector2(0, z * 0.50 + 0.24), 0.032, CHALK)
	_bay_stencil(Vector2(-7.9, 3.32), false, RED)
	_bay_stencil(Vector2(7.2, -3.78), true, BLUE)
	for n in range(4):
		_arc(Vector2.ZERO, 1.13, n * PI / 2.0 + 0.08, (n + 1) * PI / 2.0 - 0.08, 0.04, CHALK)
	_line(Vector2(-0.28, 0), Vector2(0.28, 0), 0.052, CHALK)
	_line(Vector2(0, -0.28), Vector2(0, 0.28), 0.052, CHALK)
	_mesh.surface_end()
	var graphics := MeshInstance3D.new()
	graphics.name = "CourtMarkings"
	graphics.mesh = _mesh
	graphics.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(graphics)

func _arc(at: Vector2, r: float, a: float, b: float, width: float, ink: Color) -> void:
	var steps := maxi(2, int(ceil((b - a) * 13.0)))
	var from := at + Vector2.RIGHT.rotated(a) * r
	for i in range(1, steps + 1):
		var to := at + Vector2.RIGHT.rotated(lerpf(a, b, float(i) / steps)) * r
		_line(from, to, width, ink)
		from = to

func _line(a: Vector2, b: Vector2, width: float, ink: Color) -> void:
	var n := (b - a).normalized().orthogonal() * width * 0.5
	for p: Vector2 in [a - n, a + n, b + n, a - n, b + n, b - n]:
		_mesh.surface_set_color(ink)
		_mesh.surface_add_vertex(Vector3(p.x, 0.033, p.y))

func _bay_stencil(origin: Vector2, second: bool, ink: Color) -> void:
	# Small stencilled 01/02 bay identifiers; drawn in the same batch as the paint.
	var w := 0.35
	var h := 0.64
	for start in [0.0, 0.51]:
		var x := float(start)
		var segments: Array
		if x == 0:
			segments = [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h), Vector2(0, 0)]
		elif second:
			segments = [Vector2(0, 0), Vector2(w, 0), Vector2(w, h / 2), Vector2(0, h / 2), Vector2(0, h), Vector2(w, h)]
		else:
			segments = [Vector2(0.05, 0.15), Vector2(w * 0.57, 0), Vector2(w * 0.57, h)]
		for i in range(segments.size() - 1):
			_line(origin + Vector2(x, 0) + Vector2(segments[i]), origin + Vector2(x, 0) + Vector2(segments[i + 1]), 0.065, ink)
