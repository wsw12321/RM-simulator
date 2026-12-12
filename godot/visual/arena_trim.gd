extends RefCounted
## An edge-painted frame and removable crash barriers. Only decorates collider
## boxes supplied by the arena; never introduces new obstructions.
const CHALK := Color("#ccd1bd")
const ASPHALT := Color("#202c30")
const CAUTION := Color("#e7ac63")
const METAL := Color("#727c77")

static func build(owner_node: Node3D, at: Vector3, extent: Vector3) -> void:
	var long_x := extent.x > extent.z
	var length := maxf(extent.x, extent.z)
	var depth := minf(extent.x, extent.z)
	var rim := length > 10.0
	var orientation := Basis.IDENTITY if long_x else Basis(Vector3.UP, PI * 0.5)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	# Each barrier is one instanced batch. Paint sits just outside visible faces.
	for side: int in [-1, 1]:
		var face := side * (depth * 0.5 + 0.008)
		_add(transforms, colors, Vector3(length - 0.10, 0.09, 0.018), Vector3(0, extent.y * 0.30, face), CHALK)
		_add(transforms, colors, Vector3(length - 0.10, 0.17, 0.023), Vector3(0, -extent.y * 0.18, face), ASPHALT)
		var bays := maxi(1, floori(length / 2.0))
		for i in range(bays):
			var x := (-0.5 + (i + 0.5) / bays) * length
			_add(transforms, colors, Vector3(0.10, extent.y * 0.82, 0.038), Vector3(x, 0, face), METAL)
			if i % 2 == 0:
				_add(transforms, colors, Vector3(0.34, 0.055, 0.030), Vector3(x + 0.35, -extent.y * 0.18, face), CAUTION)
	var top := extent.y * 0.5 + 0.009
	_add(transforms, colors, Vector3(length - 0.04, 0.022, depth * 0.78), Vector3(0, top, 0), ASPHALT)
	for end in [-1.0, 1.0]:
		var cap_x := float(end) * (length * 0.5 - (0.32 if rim else 0.18))
		_add(transforms, colors, Vector3(0.40 if rim else 0.22, 0.028, depth * 0.83), Vector3(cap_x, top + 0.006, 0), CAUTION)
	if not rim:
		_add(transforms, colors, Vector3(length * 0.37, 0.026, 0.11), Vector3(0, top + 0.009, 0), CHALK)
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.77
	cube.material = paint
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = cube
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
		batch.set_instance_color(i, colors[i])
	var graphics := MultiMeshInstance3D.new()
	graphics.name = "RailDetail" if rim else "BarrierDetail"
	graphics.transform = Transform3D(orientation, at)
	graphics.multimesh = batch
	graphics.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	owner_node.add_child(graphics)

static func _add(transforms: Array[Transform3D], colors: Array[Color], size: Vector3, at: Vector3, color: Color) -> void:
	transforms.append(Transform3D(Basis.from_scale(size), at))
	colors.append(color)
