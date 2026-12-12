extends MeshInstance3D
## A static set and a single active lane for the fictional Crossover driving course.
## Road paint is flat; both low timing instruments live within the solid islands.
## No new physics, fonts, textures, animation or per-frame work.
const COURSE_ID := "crossover-v1"
const INK := Color("#132531")
const SLATE := Color("#344b59")
const CLOCK := Color("#667c84")
const BONE := Color("#d8c9a9")
const COPPER := Color("#b76d4f")
const ROUTE := Color("#203f48")
const LAP := Color("#715348")
const GUIDE := Color("#38d1bb")
const SHOE := Color("#122a37")
const PAINT_Y := 0.041 # Above the common floor grid, below the gate ring.

var _st := SurfaceTool.new()
var _lane := MeshInstance3D.new()
var _legs: Array[ArrayMesh] = []
var active_leg := -1
var _clear_centers: Array[Vector3] = []

func build(course: Dictionary) -> MeshInstance3D:
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_clear_centers.assign(course.gates)
	_clear_centers.append(course.spawn)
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
	name = "CrossoverChronograph"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = _st.commit()
	material_override = material
	_lane.name = "CurrentLine"
	_lane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lane.material_override = material
	add_child(_lane)
	previous = course.spawn
	for gate: Vector3 in course.gates:
		_st = SurfaceTool.new()
		_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_current_line(previous, gate)
		_legs.append(_st.commit())
		previous = gate
	_st = null
	select_leg(0)
	return self

func select_leg(index: int) -> void:
	if index == active_leg:
		return
	active_leg = index
	_lane.mesh = _legs[index] if index >= 0 and index < _legs.size() else null
	_lane.visible = _lane.mesh != null

func _current_line(start: Vector3, finish: Vector3) -> void:
	# A solid spine encodes the active route without relying on colour. Even
	# when the two diagonals overlap, only ONE passes through the junction.
	var length := start.distance_to(finish)
	var dir := start.direction_to(finish)
	var across := Vector3(-dir.z, 0, dir.x)
	var steps := maxi(1, ceili(length / 0.18))
	var first := -1
	for i in range(steps + 2):
		var pos := start.lerp(finish, minf(float(i) / steps, 1.0))
		var free := i <= steps and _away_from_gate(pos, 1.12)
		if free and first == -1:
			first = i
		elif not free and first >= 0:
			if i - first >= 2:
				var a := start.lerp(finish, float(first) / steps) + Vector3.UP * (PAINT_Y + 0.011)
				var b := start.lerp(finish, float(i - 1) / steps) + Vector3.UP * (PAINT_Y + 0.011)
				_strip(a, b, 0.27, SHOE)
				_strip(a + Vector3.UP * 0.003, b + Vector3.UP * 0.003, 0.14, GUIDE)
			first = -1
	var n := maxi(1, floori(length / 2.45))
	# Odd count guarantees a directional arrow exactly at the diagonal crossing.
	if n % 2 == 0:
		n -= 1
	for i in n:
		var mark := start.lerp(finish, float(i + 1) / float(n + 1))
		if not _away_from_gate(mark, 1.38):
			continue
		mark.y = PAINT_Y + 0.020
		_chevron(mark, dir, across, 0.56, SHOE)
		_chevron(mark + Vector3.UP * 0.005, dir, across, 0.40, GUIDE)

func _away_from_gate(at: Vector3, radius: float) -> bool:
	for center in _clear_centers:
		if at.distance_squared_to(center) < radius * radius:
			return false
	return true

func _chevron(at: Vector3, forward: Vector3, side: Vector3, scale_by: float, colour: Color) -> void:
	var nose := at + forward * scale_by * 0.9
	var notch := at - forward * scale_by * 0.12
	var left := at - forward * scale_by * 0.64 + side * scale_by
	var right := at - forward * scale_by * 0.64 - side * scale_by
	_tri(nose, left, notch, Vector3.UP, colour)
	_tri(nose, notch, right, Vector3.UP, colour)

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
		if Vector2(at.x, at.z).length() < 1.35 or not _away_from_gate(at, 1.22):
			continue
		at.y = PAINT_Y
		var nose := at + forward * 0.28
		var notch := at + forward * 0.03
		var left := at - forward * 0.22 + side * 0.30
		var right := at - forward * 0.22 - side * 0.30
		_tri(nose, left, notch, Vector3.UP, ROUTE)
		_tri(nose, notch, right, Vector3.UP, ROUTE)

func _crossing() -> void:
	# Two quiet painter's bars flank the crossing. Leave its middle blank for
	# the active direction instead of painting a target-shaped junction marker.
	for x in [-1.0, 1.0]:
		for i in 2:
			var side := float(x)
			var mid := Vector3(side * (1.30 + i * 0.24), PAINT_Y, 0)
			_strip(mid - Vector3.BACK * 0.34, mid + Vector3.BACK * 0.34, 0.11, LAP)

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
