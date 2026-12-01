extends RefCounted
## Decorative meshes for the fictional Tide Lock. The deck and rails keep the
## exact rectangular faces of their colliders; all outer dressing sits behind walls.
const WATER := preload("res://visual/tide_lock_water.gdshader")
const Language := preload("res://ui/interface_language.gd")
const RAIL := Color("#385966")
const IRON := Color("#1e3540")
const EDGE := Color("#638990")
const WORN := Color("#62858b")
const MINT := Color("#8dd5cb")
const GOLD := Color("#edb473")
const PICK := Color("#dfeadd")

static func surround(to: Node3D, field: Vector2) -> void:
	var waves := MeshInstance3D.new()
	waves.name = "StillWater"
	var water_mesh := PlaneMesh.new()
	water_mesh.size = Vector2(61, 56)
	waves.mesh = water_mesh
	var water := ShaderMaterial.new()
	water.shader = WATER
	waves.material_override = water
	waves.position.y = -0.55
	waves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(waves)
	_box(to, "FloatingDeck", Vector3(0, -0.42, 0), Vector3(field.x + 0.24, 0.43, field.y + 0.24), IRON)
	var forms: Array[Transform3D] = []
	var tints: Array[Color] = []
	for side in [-1, 1]:
		var x := float(side) * (field.x * 0.5 + 0.42)
		var z := float(side) * (field.y * 0.5 + 0.44)
		_piece(forms, tints, Vector3(x, -0.15, 0), Vector3(0.34, 0.16, field.y + 0.4), EDGE)
		_piece(forms, tints, Vector3(0, -0.15, z), Vector3(field.x + 0.40, 0.16, 0.36), EDGE)
		for end in [-1, 1]:
			var dock := Vector3(x, -0.2, end * (field.y * 0.5 + 0.32))
			_piece(forms, tints, dock, Vector3(0.93, 0.65, 0.93), RAIL)
			_piece(forms, tints, dock + Vector3.UP * 0.34, Vector3(0.52, 0.09, 0.52), MINT if side * end > 0 else GOLD)
	_batch(to, "FloatingDockFittings", forms, tints)

static func barrier(to: Node3D, pos: Vector3, extent: Vector3, perimeter: bool) -> void:
	_box(to, "DockRail" if perimeter else "GateColliderShell", pos, extent, RAIL if perimeter else IRON)
	var long_x := extent.x >= extent.z
	var length := maxf(extent.x, extent.z)
	var breadth := minf(extent.x, extent.z)
	var height := extent.y
	var rotation := Basis.IDENTITY if long_x else Basis(Vector3.UP, PI * 0.5)
	var basis := Transform3D(rotation, pos)
	var forms: Array[Transform3D] = []
	var tints: Array[Color] = []
	var cap := height * 0.5
	var accent := GOLD if perimeter or pos.z >= 0.0 else MINT
	if perimeter:
		_piece(forms, tints, Vector3(0, cap + 0.012, 0), Vector3(length - 0.04, 0.024, breadth * 0.88), EDGE)
	else:
		_piece(forms, tints, Vector3(0, cap + 0.012, 0), Vector3(length - 0.07, 0.024, breadth * 0.87), RAIL)
		_piece(forms, tints, Vector3(0, cap + 0.028, 0), Vector3(length - 0.30, 0.026, breadth * 0.57), IRON)
	for side in [-1, 1]:
		var face := float(side) * (breadth * 0.5 + 0.008)
		_piece(forms, tints, Vector3(0, -height * 0.24, face), Vector3(length - 0.09, height * 0.12, 0.018), IRON)
		var sections := maxi(2, roundi(length / (2.1 if perimeter else 0.83)))
		for i in sections:
			var x := length * ((float(i) + 0.5) / sections - 0.5)
			_piece(forms, tints, Vector3(x, 0.0, face), Vector3(0.08 if perimeter else 0.19, height * 0.72, 0.036), WORN)
			if not perimeter or i % 2 == 0:
				_piece(forms, tints, Vector3(x, height * 0.23, face), Vector3(0.30, 0.052, 0.048), accent)
		if not perimeter:
			_piece(forms, tints, Vector3(0, cap + 0.021, side * breadth * 0.38), Vector3(length - 0.14, 0.026, 0.09), accent)
	if not perimeter:
		for end in [-1, 1]:
			var x := float(end) * (length * 0.5 - 0.12)
			_piece(forms, tints, Vector3(x, cap + 0.028, 0), Vector3(0.10, 0.028, breadth * 0.85), PICK)
	var detail := _batch(to, "RailCapAndRibs" if perimeter else "GateCapAndRibs", forms, tints)
	detail.transform = basis
	if not perimeter and height >= 1.1:
		var label := Label3D.new()
		label.text = "LOCK 01" if pos.z > 0.0 else "LOCK 02"
		label.font = Language.font()
		label.font_size = 52
		label.pixel_size = 0.009
		label.modulate = PICK
		label.outline_size = 0
		label.rotation_degrees = Vector3(-90, 90 if pos.z > 0 else -90, 0)
		label.position = pos + Vector3.UP * (cap + 0.045)
		to.add_child(label)

static func _box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var model := MeshInstance3D.new()
	model.name = node_name
	var shape := BoxMesh.new()
	shape.size = size
	model.mesh = shape
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.72
	paint.metallic = 0.12
	model.material_override = paint
	model.position = pos
	parent.add_child(model)

static func _piece(forms: Array[Transform3D], tints: Array[Color], pos: Vector3, size: Vector3, tint: Color) -> void:
	forms.append(Transform3D(Basis.from_scale(size), pos))
	tints.append(tint)

static func _batch(to: Node3D, node_name: String, forms: Array[Transform3D], tints: Array[Color]) -> MultiMeshInstance3D:
	var cube := BoxMesh.new()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.72
	cube.material = paint
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = cube
	batch.instance_count = forms.size()
	for i in forms.size():
		batch.set_instance_transform(i, forms[i])
		batch.set_instance_color(i, tints[i])
	var model := MultiMeshInstance3D.new()
	model.name = node_name
	model.multimesh = batch
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(model)
	return model
