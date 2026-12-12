extends RefCounted
## Original fictional sports-unit sculpture. These meshes never participate
## in physics. Both are assembled into one chassis and one moving-head batch.
const Materials := preload("res://visual/rmuc_materials.gd")
const ROOK := [Vector2(-.48,-.83), Vector2(.48,-.83), Vector2(.69,-.68), Vector2(.815,-.45),
	Vector2(.815,.47), Vector2(.65,.70), Vector2(.46,.83), Vector2(-.46,.83),
	Vector2(-.65,.70), Vector2(-.815,.47), Vector2(-.815,-.45), Vector2(-.69,-.68)]
const KITE := [Vector2(-.24,-.88), Vector2(.24,-.88), Vector2(.55,-.59), Vector2(.80,-.16),
	Vector2(.79,.55), Vector2(.56,.81), Vector2(-.56,.81), Vector2(-.79,.55),
	Vector2(-.80,-.16), Vector2(-.55,-.59)]
const ROOK_CAP := [Vector2(-.30,-.43), Vector2(.30,-.43), Vector2(.42,-.31), Vector2(.42,.28),
	Vector2(.29,.39), Vector2(-.29,.39), Vector2(-.42,.28), Vector2(-.42,-.31)]
const KITE_CAP := [Vector2(-.13,-.48), Vector2(.13,-.48), Vector2(.38,-.10), Vector2(.39,.25),
	Vector2(.25,.43), Vector2(-.25,.43), Vector2(-.39,.25), Vector2(-.38,-.10)]
const PAINTS := ["factory", "ivory", "graphite"]
static var _fixtures: Dictionary = {}

static func fixture(team: String, livery_id: String) -> Dictionary:
	var blue := team == "blue"
	var paint: String = livery_id if not blue and PAINTS.has(livery_id) else "factory"
	var key := "%s/%s" % ["kite" if blue else "rook", paint]
	if not _fixtures.has(key):
		var tones := _materials(blue, paint)
		var art := {"chassis": _chassis(blue, paint, tones), "head": _head(blue, tones)}
		art.make_read_only()
		_fixtures[key] = art
	return _fixtures[key]

static func _materials(blue: bool, livery: String) -> Dictionary:
	var hull := Color("#8198a7") if blue else Color("#aab3af")
	var insert := Color("#cad6cc")
	if livery == "ivory":
		hull = Color("#ece2c9")
		insert = Color("#a57d48")
	elif livery == "graphite":
		hull = Color("#363e46")
		insert = Color("#f2b44c")
	var team_tone := Materials.BLUE if blue else Materials.RED
	var contrast := Color("#73d9fa") if blue else Color("#ff9b87")
	var coat := Materials.metal(hull, 0.55)
	coat.metallic = 0.29
	var ceramic := Materials.metal(insert, 0.62)
	ceramic.metallic = 0.24
	var matte := Materials.metal(Color("#263541"), 0.63)
	matte.metallic = 0.26
	var gasket := Materials.metal(Color("#141c25"), 0.86)
	gasket.metallic = 0.08
	var tint := Materials.metal(team_tone, 0.54, 0.20)
	tint.metallic = 0.35
	return {
		"paint": coat, "insert": ceramic, "matte": matte, "rubber": gasket,
		"team": tint, "cream": _flat(Color("#fff0cc")), "ink": _flat(Color("#16242d")),
		"lens": _flat(contrast),
	}

static func _flat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

static func _chassis(blue: bool, livery: String, tones: Dictionary) -> ArrayMesh:
	var b := Batch.new(tones)
	var plan: Array = KITE if blue else ROOK
	b.shell("rubber", plan, Vector2.ZERO, .14, .19, .94, .026)
	b.shell("team", plan, Vector2.ZERO, .30, .087, 0.998, .016)
	b.shell("paint", plan, Vector2.ZERO, .375, .226, .99, .050)
	b.shell("matte", KITE_CAP if blue else ROOK_CAP, Vector2(0,.17), .59, .145, 1.13, .027)
	for side in [-1.0, 1.0]:
		for fore in [-1.0, 1.0]:
			var at := Vector3(side * (.626 if blue else .662), .244, fore * .51)
			b.drum("rubber", at, .232, .27, 12)
			b.drum("matte", at + Vector3(side * .144, 0, 0), .148, .044, 10)
			b.drum("insert", at + Vector3(side * .170, 0, 0), .087, .013, 8)
		if blue:
			var blade := [Vector2(-.11,-.52), Vector2(.035,-.38), Vector2(.135,.16), Vector2(.14,.45),
				Vector2(.01,.53), Vector2(-.13,.50), Vector2(-.16,.19)]
			b.shell("matte", _mirror(blade, side), Vector2(side * .57,.06), .513, .150, 1.0, .023)
			b.shell("team", _mirror(blade, side), Vector2(side * .58,.055), .644, .045, .91, .016)
			b.stripe("ink", Vector2(side*.54,-.24), Vector2(side*.64,.33), .115, .692)
			b.stripe("cream", Vector2(side*.54,-.24), Vector2(side*.64,.33), .044, .695)
			b.stripe("lens", Vector2(side*.50,-.466), Vector2(side*.56,-.312), .059, .606)
		else:
			var fender := [Vector2(-.105,-.47), Vector2(.080,-.47), Vector2(.160,-.355), Vector2(.164,.315),
				Vector2(.081,.455), Vector2(-.105,.455), Vector2(-.148,.329), Vector2(-.148,-.339)]
			b.shell("matte", _mirror(fender, side), Vector2(side*.630,.02), .507, .153, 1.0, .024)
			b.shell("team", _mirror(fender, side), Vector2(side*.630,.02), .634, .055, .94, .017)
			b.stripe("ink", Vector2(side*.64,-.34), Vector2(side*.64,.337), .129, .691)
			b.stripe("cream", Vector2(side*.64,-.335), Vector2(side*.64,-.071), .057, .694)
			b.stripe("cream", Vector2(side*.64,.04), Vector2(side*.64,.302), .057, .694)
			b.stripe("lens", Vector2(side*.31,-.775), Vector2(side*.54,-.744), .046, .601)
		var count := 1 if livery == "ivory" else (3 if livery == "graphite" else 2)
		for tick in count:
			var x: float = side * (.286 + .067 * tick)
			b.stripe("insert", Vector2(x,.534), Vector2(x + side*.037,.655), .032, .604)
	if blue:
		var gem := [Vector2(0,-.17), Vector2(.19,0), Vector2(0,.17), Vector2(-.19,0)]
		b.badge(gem, Vector2(0,-.598), .607, .69)
	else:
		var block := [Vector2(-.185,-.121), Vector2(.185,-.121), Vector2(.185,.121), Vector2(-.185,.121)]
		b.badge(block, Vector2(0,-.622), .607, .70)
		b.stripe("ink", Vector2(-.148,-.623), Vector2(.148,-.623), .041, .615)
	return b.mesh()

static func _head(blue: bool, tones: Dictionary) -> ArrayMesh:
	var b := Batch.new(tones)
	var plan: Array = KITE_CAP if blue else ROOK_CAP
	var cap := Vector2(0,.021)
	b.shell("rubber", plan, cap, .758, .122, .91, .014)
	b.shell("paint", plan, cap, .843, .285, .82 if blue else .87, .064)
	b.shell("team", plan, cap, 1.091, .080, .78, .022)
	b.shell("matte", plan, cap, 1.150, .097, .67, .026)
	var sight := [Vector2(-.085,-.18), Vector2(.085,-.18), Vector2(.131,.14), Vector2(-.131,.14)]
	b.shell("matte", sight, Vector2(0,-.47), .974, .113, 1.0, .016)
	b.stripe("ink", Vector2(-.076,-.610), Vector2(.076,-.610), .135, 1.092)
	b.stripe("lens", Vector2(-.071,-.610), Vector2(.071,-.610), .058, 1.095)
	var sign_: Array
	if blue:
		sign_ = [Vector2(0,-.212), Vector2(.185,0), Vector2(0,.212), Vector2(-.185,0)]
	else:
		sign_ = [Vector2(-.161,-.161), Vector2(.161,-.161), Vector2(.161,.161), Vector2(-.161,.161)]
	b.badge(sign_, Vector2(0,.035), 1.253, .70)
	for side in [-1.0, 1.0]:
		b.stripe("insert", Vector2(side * .225, .112), Vector2(side * .232, .211), .038, 1.247)
	return b.mesh()

static func _mirror(ring: Array, side: float) -> Array:
	var copy: Array = []
	for p: Vector2 in ring:
		copy.append(Vector2(p.x * side,p.y))
	return copy

class Batch extends RefCounted:
	var materials: Dictionary
	var batches: Dictionary = {}

	func _init(tones: Dictionary) -> void:
		materials = tones

	func _s(key: String) -> SurfaceTool:
		if not batches.has(key):
			var t := SurfaceTool.new()
			t.begin(Mesh.PRIMITIVE_TRIANGLES)
			t.set_material(materials[key])
			batches[key] = t
		return batches[key]

	func mesh() -> ArrayMesh:
		var result := ArrayMesh.new()
		for tool: SurfaceTool in batches.values():
			tool.index()
			tool.commit(result)
		return result

	func shell(key: String, outline: Array, offset: Vector2, bottom: float, height: float, taper: float, bevel: float) -> void:
		var s := _s(key)
		var rings := [_ring(outline,offset,bottom,.89),
			_ring(outline,offset,bottom + bevel,1.0),
			_ring(outline,offset,bottom + height - bevel,taper),
			_ring(outline,offset,bottom + height,taper*.90)]
		var floor_ := Vector3(offset.x,bottom,offset.y)
		var roof := Vector3(offset.x,bottom+height,offset.y)
		for i in outline.size():
			var j := (i + 1) % outline.size()
			_face(s,floor_,rings[0][i],rings[0][j],Vector3.DOWN)
			_face(s,roof,rings[3][i],rings[3][j],Vector3.UP)
			var outward := (outline[i] + outline[j]) as Vector2
			var normal := Vector3(outward.x,0,outward.y).normalized()
			for tier in 3:
				_face(s,rings[tier][i],rings[tier][j],rings[tier+1][j],normal)
				_face(s,rings[tier][i],rings[tier+1][j],rings[tier+1][i],normal)

	func drum(key: String, at: Vector3, radius: float, depth: float, cuts: int) -> void:
		var s := _s(key)
		var a := at - Vector3(depth * .5,0,0)
		var b := at + Vector3(depth * .5,0,0)
		for i in cuts:
			var angle := TAU * i / float(cuts)
			var next := TAU * (i + 1) / float(cuts)
			var p := Vector3(0,cos(angle),sin(angle)) * radius
			var q := Vector3(0,cos(next),sin(next)) * radius
			var normal := (p + q).normalized()
			_face(s,a,a+p,a+q,Vector3.LEFT)
			_face(s,b,b+p,b+q,Vector3.RIGHT)
			_face(s,a+p,a+q,b+q,normal)
			_face(s,a+p,b+q,b+p,normal)

	func stripe(key: String, a: Vector2, b: Vector2, width: float, height: float) -> void:
		var n := (b - a).normalized().orthogonal() * width * .5
		var s := _s(key)
		var p := _up(a-n,height)
		var q := _up(a+n,height)
		var r := _up(b+n,height)
		var t := _up(b-n,height)
		_face(s,p,q,r,Vector3.UP)
		_face(s,p,r,t,Vector3.UP)

	func badge(outline: Array, anchor: Vector2, y: float, inside: float) -> void:
		_plate("ink", outline, anchor, y, 1.19)
		_plate("cream", outline, anchor, y+.0025, 1.00)
		_plate("ink", outline, anchor, y+.005, inside)
		_plate("lens", outline, anchor, y+.007, inside*.53)

	func _plate(key: String, outline: Array, offset: Vector2, y: float, scale_: float) -> void:
		var s := _s(key)
		var points := _ring(outline, offset, y, scale_)
		for i in points.size():
			_face(s, _up(offset,y), points[i], points[(i+1)%points.size()], Vector3.UP)

	func _ring(outline: Array, offset: Vector2, height: float, scale_: float) -> PackedVector3Array:
		var result := PackedVector3Array()
		for p: Vector2 in outline:
			result.append(_up(p * scale_ + offset, height))
		return result

	func _up(xz: Vector2, y: float) -> Vector3:
		return Vector3(xz.x,y,xz.y)

	func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outside: Vector3) -> void:
		var n := (b - a).cross(c - a).normalized()
		var clockwise := n.dot(outside) < 0.0
		if clockwise:
			n = -n
		for p: Vector3 in ([a,b,c] if clockwise else [a,c,b]):
			s.set_normal(n)
			s.add_vertex(p)
