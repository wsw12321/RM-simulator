extends RefCounted
## Three faceted rings for a painted, stamped housing. Art mesh only.
## No collision shape, skeleton or parameters exposed to simulation.
static func shell(dim: Vector3, corner: float, bevel: float) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := dim.y * 0.5
	var lo := _ring(dim.x * 0.5 - bevel, dim.z * 0.5 - bevel, -y, corner * 0.83)
	var a := _ring(dim.x * 0.5, dim.z * 0.5, -y + bevel, corner)
	var b := _ring(dim.x * 0.5, dim.z * 0.5, y - bevel, corner)
	var hi := _ring(dim.x * 0.5 - bevel, dim.z * 0.5 - bevel, y, corner * 0.83)
	for i in 8:
		var j := (i + 1) % 8
		_face(s, Vector3(0, -y, 0), lo[i], lo[j], Vector3.DOWN)
		_face(s, Vector3(0, y, 0), hi[i], hi[j], Vector3.UP)
		for band in [[lo, a], [a, b], [b, hi]]:
			var p: Vector3 = band[0][i]
			var q: Vector3 = band[0][j]
			var r: Vector3 = band[1][j]
			var t: Vector3 = band[1][i]
			var outside := Vector3(p.x + q.x, 0, p.z + q.z).normalized()
			_face(s, p, q, r, outside)
			_face(s, p, r, t, outside)
	return s.commit()

static func _ring(x: float, z: float, y: float, k: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(-x + k,y,-z), Vector3(x-k,y,-z), Vector3(x,y,-z+k),
		Vector3(x,y,z-k), Vector3(x-k,y,z), Vector3(-x+k,y,z), Vector3(-x,y,z-k), Vector3(-x,y,-z+k)])

static func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var normal := (b-a).cross(c-a).normalized()
	var direct := normal.dot(outward) < 0.0
	if direct:
		normal = -normal
	for p in ([a,b,c] if direct else [a,c,b]):
		s.set_normal(normal)
		s.add_vertex(p)
