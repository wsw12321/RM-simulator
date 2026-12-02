extends RefCounted
## One static, original vertex-coloured mesh for the Crossover driving course.
## Road paint is flat; both low timing instruments live within the solid islands.
## No new physics, fonts, textures, animation or per-frame work.
const COURSE_ID := "crossover-v1"
const INK := Color("#132531")
const SLATE := Color("#344b59")
const CLOCK := Color("#667c84")
const BONE := Color("#d8c9a9")
const COPPER := Color("#b76d4f")
const ROUTE := Color("#57828a")
const LAP := Color("#aa785f")
const PAINT_Y := 0.041 # Above the common floor grid, below the gate ring.

var _st := SurfaceTool.new()

func build(course: Dictionary) -> MeshInstance3D:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Native course data is authoritative. Do not give the art its own route.
	var previous: Vector3 = course.spawn
	for i in course.gates.size():
		var gate: Vector3 = course.gates[i]
		_road_marks(previous, gate)
		previous = gate
	for i in course.obstacles.size():
		var obstacle: Array = course.obstacles[i]
		_timing_island(obstacle[0], obstacle[1], i)
	_crossing()
	# The bank boards are printed directly on the existing boundary walls.
	# Their blocks echo those on the islands, but never resemble an active gate.
	for s in [-1.0, 1.0]:
		var side := float(s)
		var z := side * 8.0
		_plate(Vector3(0, 0.808, z), Vector2(3.25, 0.25), SLATE)
		for i in 3:
			_plate(Vector3(side * (0.62 + i * 0.35), 0.814, z), Vector2(0.20, 0.24), COPPER)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.92
	var result := MeshInstance3D.new()
	result.name = "CrossoverChronograph"
	result.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	result.mesh = _st.commit()
	result.material_override = material
	return result

func _road_marks(start: Vector3, finish: Vector3) -> void:
	var length := start.distance_to(finish)
	if length < 2.5:
		return
	var forward := (finish - start).normalized()
	var side := Vector3(-forward.z, 0, forward.x)
	# The shared center is left open. Sparse, tapered chevrons show direction
	# even without colour; the bright numbered gates remain the first read.
	var count := maxi(1, floori((length - 1.8) / 1.6))
	for i in count:
		var at := start.lerp(finish, float(i + 1) / float(count + 1))
		if Vector2(at.x, at.z).length() < 1.35:
			continue
		at.y = PAINT_Y
		var nose := at + forward * 0.28
		var notch := at + forward * 0.03
		var left := at - forward * 0.22 + side * 0.30
		var right := at - forward * 0.22 - side * 0.30
		_tri(nose, left, notch, Vector3.UP, ROUTE)
		_tri(nose, notch, right, Vector3.UP, ROUTE)

func _crossing() -> void:
	# Four tangent brackets, not a ring or an arrow: mark the junction without
	# implying an eleventh checkpoint or giving either diagonal priority.
	var center := Vector3(0, PAINT_Y, 0)
	for i in 4:
		var angle := PI / 2.0 * i
		var normal := Vector3(cos(angle), 0, sin(angle))
		var tangent := Vector3(-normal.z, 0, normal.x)
		var mid := center + normal * 1.16
		_strip(mid - tangent * 0.41, mid + tangent * 0.41, 0.12, LAP)
		for sign_value in [-1.0, 1.0]:
			var elbow := mid + tangent * 0.41 * float(sign_value)
			_strip(elbow, elbow - normal * 0.24, 0.12, LAP)
	_plate(center, Vector2(0.24, 0.24), ROUTE)

func _timing_island(base: Vector3, footprint: Vector3, index: int) -> void:
	# A stepped suitcase chronograph and instrument legend. The long plinth
	# is the existing physics body, not a second hull or screen-space label.
	var cap := base + Vector3.UP * (footprint.y + 0.045)
	var span := minf(footprint.x / 3.0, footprint.z / 4.4)
	var flip := -1.0 if index % 2 == 0 else 1.0
	var enamel := BONE if index % 2 == 0 else COPPER
	_plate(cap, Vector2(footprint.x - 0.12, footprint.z - 0.12), INK)
	var dial := cap + Vector3(0, 0, -flip * 0.53 * span)
	_drum(dial, 1.27 * span, 0.18, 12, SLATE, CLOCK)
	_drum(dial + Vector3.UP * 0.18, 1.13 * span, 0.085, 24, CLOCK, enamel)
	var face := dial + Vector3.UP * 0.268
	_drum(face, 0.98 * span, 0.02, 24, INK, INK)
	face.y += 0.023
	for i in 12:
		var angle := TAU * i / 12.0
		var ray := Vector3(sin(angle), 0, cos(angle))
		var major := i % 3 == 0
		_strip(face + ray * (0.65 if major else 0.81) * span,
				face + ray * 0.93 * span, (0.11 if major else 0.06) * span, enamel if major else CLOCK)
	var hand := Vector3(0.61 * flip, 0, -0.65).normalized()
	_strip(face - hand * 0.21 * span + Vector3.UP * 0.005,
			face + hand * 0.76 * span + Vector3.UP * 0.005, 0.12 * span, BONE)
	_drum(face + Vector3.UP * 0.010, 0.14 * span, 0.045, 12, COPPER, enamel)
	var key := cap + Vector3(0, 0.005, flip * 1.43 * span)
	_plate(key, Vector2(2.32, 0.62) * span, SLATE)
	for i in (index + 1):
		var x := (float(i) - float(index) * 0.5) * 0.38 * span
		_plate(key + Vector3(x, 0.004, 0), Vector2(0.22, 0.40) * span, enamel)

func _drum(base: Vector3, radius: float, height: float, segments: int, rim: Color, top: Color) -> void:
	var crown := base + Vector3.UP * height
	for i in segments:
		var a := TAU * i / segments
		var b := TAU * (i + 1) / segments
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		var u := da * radius
		var v := db * radius
		_tri(crown, crown + u, crown + v, Vector3.UP, top)
		var outward := (da + db).normalized()
		_tri(base + u, base + v, crown + v, outward, rim)
		_tri(base + u, crown + v, crown + u, outward, rim)

func _plate(center: Vector3, size: Vector2, color: Color) -> void:
	_strip(center - Vector3.FORWARD * size.y * 0.5,
			center + Vector3.FORWARD * size.y * 0.5, size.x, color)

func _strip(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var dir := (b - a).normalized()
	var side := Vector3(-dir.z, 0, dir.x) * width * 0.5
	_tri(a - side, a + side, b + side, Vector3.UP, color)
	_tri(a - side, b + side, b - side, Vector3.UP, color)

func _tri(a: Vector3, b: Vector3, c: Vector3, normal: Vector3, tint: Color) -> void:
	# Godot uses clockwise winding when viewed from the visible face.
	var reverse := (b - a).cross(c - a).dot(normal) > 0.0
	_st.set_normal(normal)
	_st.set_color(tint)
	_st.add_vertex(a)
	_st.add_vertex(c if reverse else b)
	_st.add_vertex(b if reverse else c)
