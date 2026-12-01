extends Node3D
## Original diorama surroundings, not map geometry. All vertices are below
## the playing surface. No lights, colliders, animated shader or postprocess.
const MAX_SCENERY_Y := -0.16
const CONCRETE := Color("#2b3941")
const CONCRETE_INSET := Color("#202e37")
const RIB := Color("#344650")
const VOID := Color("#15212a")
const PAINT := Color("#526169")
const SEPIA := Color("#796c52")
const QUAY := Color("#263d46")
const QUAY_RIB := Color("#3b5361")
const QUAY_VOID := Color("#162b34")
const QUAY_INK := Color("#66746d")
const WATER_INK := Color("#21454f")

var map_id: StringName
var field_size := Vector2(22, 14)
static var _cache: Dictionary = {}

func _ready() -> void:
	name = "ArenaBackdrop"
	if DisplayServer.get_name() == "headless":
		return
	var key := "%s/%s" % [map_id, field_size]
	if not _cache.has(key):
		var draft := SetPieces.new()
		if map_id == &"tide_lock":
			_tide(draft)
		else:
			_pitwall(draft)
		_cache[key] = draft.finish()
	var instance := MeshInstance3D.new()
	instance.name = "BackdropBatch"
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.mesh = _cache[key]
	add_child(instance)

func _pitwall(d: SetPieces) -> void:
	var half := field_size * 0.5
	# A service yard under the sports deck, not another part of the pitch.
	d.land(Vector2(83, 76), -3.25)
	d.plinth(Vector2.ZERO, Vector2(half.x * 2 + 11, half.y * 2 + 13), -2.49, -1.69, 2.2, VOID)
	d.plinth(Vector2.ZERO, Vector2(half.x * 2 + 3.4, half.y * 2 + 3.6), -1.69, -0.83, 0.94, CONCRETE_INSET)
	for side in [-1.0, 1.0]:
		var z: float = side * (half.y + 3.98)
		var x: float = side * (half.x + 3.05)
		d.plinth(Vector2(side * 1.1, z), Vector2(half.x * 2 + 5.7, 3.6), -1.69, -0.86, 0.54, CONCRETE)
		d.plinth(Vector2(x, -side * 1.2), Vector2(3.48, half.y * 2 + 2.1), -1.68, -1.02, 0.58, CONCRETE)
		d.streak(Vector2(-12.2, z + side * 1.04), Vector2(12.2, z + side * 1.04), -0.85, 0.09, PAINT)
		d.streak(Vector2(x + side * 1.02, -6.4), Vector2(x + side * 1.02, 6.4), -1.01, 0.08, PAINT)
		for i in 5:
			var at := Vector2((i - 2) * 4.94 + side * 0.72, z)
			d.plinth(at, Vector2(4.38, 1.18), -0.86, -0.72, 0.18, CONCRETE_INSET)
			d.streak(at + Vector2(-1.43, 0), at + Vector2(1.43, 0), -0.71, 0.086, RIB)
			for mark in 2:
				var corner := at + Vector2(-1.72 + mark * 3.44, side * 0.38)
				d.streak(corner, corner + Vector2(0.33, 0), -0.70, 0.082, SEPIA)
		for gate in [-1.0, 1.0]:
			var at := Vector2(side * (half.x + 1.14), gate * (half.y + 0.88))
			d.plinth(at, Vector2(1.52, 1.40), -1.76, -0.52, 0.16, RIB)
			d.plinth(at, Vector2(0.80, 0.70), -0.52, -0.41, 0.11, PAINT)
			# Narrow short slots on the low support housings.
			for mark in 3:
				var p := at + Vector2(-0.24 + 0.17 * mark, -0.19)
				d.streak(p, p + Vector2(0.0, 0.36), -0.402, 0.044, CONCRETE_INSET)
		var gantry := Vector2(side * 17.25, side * 4.4)
		d.plinth(gantry, Vector2(2.08, 5.7), -2.39, -1.60, 0.28, CONCRETE_INSET)
		for i in 4:
			var p := gantry + Vector2(-side * 0.61, (i - 1.5) * 1.21)
			d.streak(p, p + Vector2(side * 1.12, 0.27), -1.59, 0.09, RIB)

func _tide(d: SetPieces) -> void:
	var half := field_size * 0.5
	# The shipped game's still water remains. The two banks and short piers
	# rest within that water plane; avoid a second full-screen water surface.
	for side in [-1.0, 1.0]:
		var bank := Vector2(-side * 2.85, side * (half.y + 5.24))
		d.plinth(bank, Vector2(half.x * 2 + 5.2, 3.80), -1.05, -0.38, 1.45, QUAY)
		var inside := bank - Vector2(0.0, side * 1.29)
		d.streak(inside + Vector2(-12.22, 0), inside + Vector2(12.22, 0), -0.373, 0.12, QUAY_RIB)
		for i in 7:
			var berth := inside + Vector2((i - 3) * 3.55, -side * 0.72)
			d.plinth(berth, Vector2(1.06, 1.35), -0.96, -0.30, 0.19, QUAY_RIB)
			d.streak(berth + Vector2(-0.26, 0.11), berth + Vector2(0.26, 0.11), -0.29, 0.11, QUAY_INK)
			var brace := bank + Vector2((i - 3) * 3.55, side * 0.56)
			d.streak(brace + Vector2(-0.74, 0), brace + Vector2(0.74, 0), -0.372, 0.07, QUAY_RIB)
		var pier := Vector2(side * (half.x + 4.02), -side * 3.9)
		d.plinth(pier, Vector2(5.15, 2.92), -1.05, -0.35, 0.64, QUAY)
		d.plinth(pier + Vector2(side * 1.34, 0), Vector2(1.06, 2.12), -0.35, -0.23, 0.22, QUAY_RIB)
		d.streak(pier + Vector2(-side * 1.9, -0.81), pier + Vector2(side * 0.57, -0.81), -0.342, 0.095, QUAY_INK)
		for side_wake in [-1.0, 1.0]:
			for i in 3:
				var start := pier + Vector2(-1.57 + i * 0.47, side_wake * (1.63 + i * 0.46))
				d.streak(start, start + Vector2(2.0 + i * 0.24, side_wake * 0.11), -0.543, 0.078, WATER_INK)
		var cleat := Vector2(side * (half.x + 7.0), side * 7.65)
		d.plinth(cleat, Vector2(1.72, 1.72), -0.99, -0.33, 0.36, QUAY_VOID)
		d.plinth(cleat, Vector2(0.59, 0.59), -0.33, MAX_SCENERY_Y, 0.19, QUAY_RIB)

class SetPieces:
	var surface := SurfaceTool.new()

	func _init() -> void:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(material)

	func land(size_: Vector2, y: float) -> void:
		# Gentle vertex fade into the same low-key color family as the sky.
		var centre := Vector3(0.0, y, 0.0)
		var rim := _ring(Vector2.ZERO, size_, y, 8.0)
		for i in rim.size():
			_triangle(centre, rim[i], rim[(i + 1) % rim.size()], Color("#273438"), Color("#0e171e"), Color("#0e171e"))

	func plinth(anchor: Vector2, size_: Vector2, bottom: float, top: float, bevel: float, tint: Color) -> void:
		var height := minf(top, MAX_SCENERY_Y)
		var faces := _ring(anchor, size_, bottom, bevel)
		var roof := _ring(anchor, size_, height, bevel)
		var centre := Vector3(anchor.x, height, anchor.y)
		# Keep the materials independent of live shadows and team accents.
		for i in roof.size():
			var j := (i + 1) % roof.size()
			var side_color := tint.darkened(0.29 if i in [0, 1, 2, 3] else 0.44)
			_solid(centre, roof[i], roof[j], tint)
			_solid(roof[i], faces[i], faces[j], side_color)
			_solid(roof[i], faces[j], roof[j], side_color)

	func streak(a: Vector2, b: Vector2, y: float, span: float, ink: Color) -> void:
		var n := (b - a).orthogonal().normalized() * span * 0.5
		var p := _at(a - n, y)
		var q := _at(a + n, y)
		var r := _at(b + n, y)
		var s := _at(b - n, y)
		_solid(p, q, r, ink)
		_solid(p, r, s, ink)

	func finish() -> ArrayMesh:
		surface.index()
		return surface.commit()

	func _ring(anchor: Vector2, size_: Vector2, y: float, k: float) -> PackedVector3Array:
		var x := size_.x * 0.5
		var z := size_.y * 0.5
		var corners := [Vector2(-x + k, -z), Vector2(x - k, -z), Vector2(x, -z + k),
			Vector2(x, z - k), Vector2(x - k, z), Vector2(-x + k, z),
			Vector2(-x, z - k), Vector2(-x, -z + k)]
		var points := PackedVector3Array()
		for p: Vector2 in corners:
			points.append(_at(p + anchor, y))
		return points

	func _at(point: Vector2, y: float) -> Vector3:
		return Vector3(point.x, minf(y, MAX_SCENERY_Y), point.y)

	func _solid(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
		_triangle(a, b, c, tint, tint, tint)

	func _triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
		surface.set_color(ca)
		surface.add_vertex(a)
		surface.set_color(cb)
		surface.add_vertex(b)
		surface.set_color(cc)
		surface.add_vertex(c)
