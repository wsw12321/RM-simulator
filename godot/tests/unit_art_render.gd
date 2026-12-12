extends SceneTree
## A renderer-only benchmark: two actual native maps use their original fixed
## Ready view. Run with a graphical Godot 4.3 and a fresh user-data directory.
const UnitArt := preload("res://visual/rmuc_robot_visual.gd")
var out := OS.get_environment("RM_UNIT_ART_CAPTURES")
var phase := OS.get_environment("RM_UNIT_ART_LABEL")
var _checks := 0
var _errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("UNIT_ART_COMPARE: a real test display is required")
		quit(2)
		return
	if phase.is_empty():
		phase = "render"
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 360)
	for map in [&"pitwall", &"tide_lock"]:
		var game: Node3D = load("res://scenes/main.tscn").instantiate()
		root.add_child(game)
		current_scene = game
		await _drawn(5)
		if map != &"pitwall":
			_check(game.set_arena(map), "load alternate game scene")
		await _drawn(5)
		# Isolate the visible geometry at the unaltered native camera pose.
		# Keep the underlying turns and actor skeleton where Ready leaves them.
		game.hud.hide()
		var red: Node3D = game.robots[0].get_node("UnitSkin")
		var blue: Node3D = game.robots[1].get_node("UnitSkin")
		_check(red.livery_id == "factory" and blue.livery_id == "factory", "fresh isolated native user has both factory finishes")
		for i in 2:
			var actor: CharacterBody3D = game.robots[i]
			var unit := actor.get_node("UnitSkin") as Node3D
			_check(_mesh_count(unit) == 2 and _surfaces(unit) <= 16, "each skin has two bounded material batches")
			_check(unit.find_children("*", "CollisionObject3D", true, false).is_empty(), "skin never adds simulated geometry")
			_check(actor.collision_layer == 2 and actor.collision_mask == 3 and actor.max_hp == 100, "native actor gameplay structure remains intact")
			var original := actor.get("turret_mesh") as Node3D
			original.rotation.y = 0.33
			await _drawn(2)
			_check(is_equal_approx(unit.turret_root.rotation.y, original.rotation.y), "render-only sensor follows the existing aim")
			original.rotation.y = 0.0
		_check(red.body_root.get_node("LowerHull").mesh != blue.body_root.get_node("LowerHull").mesh, "team silhouette resources are not one recolored mesh")
		_check(game.elapsed == 0.0, "isolated art view never starts the match")
		await _shot(str(map))
		print("UNIT_SKIN_BATCHES stage=%s model=%s red=%s blue=%s" % [phase, map, _mesh_count(red), _mesh_count(blue)])
		game.free()
		await _drawn(3)
	await _portrait()
	print("UNIT_ART_COMPARE_%s stage=%s checks=%d" % ["OK" if _errors == 0 else "FAIL", phase, _checks])
	quit(0 if _errors == 0 else 1)

func _portrait() -> void:
	var plate := Node3D.new()
	root.add_child(plate)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#19282b")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#d6e1e1")
	env.environment.ambient_light_energy = 0.78
	plate.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-53, -27, 0)
	key.light_energy = 1.24
	key.light_color = Color("#fff3db")
	plate.add_child(key)
	var camera := Camera3D.new()
	camera.fov = 36
	plate.add_child(camera)
	camera.position = Vector3(0.0, 4.5, -5.1)
	camera.look_at(Vector3(0.0, 0.65, 0.0))
	camera.current = true
	var skins: Array[Node3D] = []
	for i in 2:
		var unit := UnitArt.new()
		unit.showroom = true
		unit.team = "red" if i == 0 else "blue"
		unit.callsign = "RED-01" if i == 0 else "BLUE-01"
		unit.position.x = -1.25 if i == 0 else 1.25
		unit.rotation.y = 0.25
		plate.add_child(unit)
		unit.set_process(false)
		skins.append(unit)
	var stock: ArrayMesh = skins[0].body_root.get_node("LowerHull").mesh
	var blue: ArrayMesh = skins[1].body_root.get_node("LowerHull").mesh
	await _shot("portrait-factory")
	skins[0].apply_livery("ivory")
	_check(skins[0].body_root.get_node("LowerHull").mesh != stock, "Ivory updates the native model")
	await _shot("portrait-ivory")
	var ivory: ArrayMesh = skins[0].body_root.get_node("LowerHull").mesh
	skins[0].apply_livery("graphite")
	var graphite: ArrayMesh = skins[0].body_root.get_node("LowerHull").mesh
	_check(graphite != stock and graphite != ivory and skins[1].body_root.get_node("LowerHull").mesh == blue, "Graphite updates red only")
	await _shot("portrait-graphite")
	skins[0].apply_livery("factory")
	_check(skins[0].body_root.get_node("LowerHull").mesh == stock and skins[0].get_node_or_null("Callsign") == null, "returns to shared original paint with no gameplay overlay in preview")
	plate.free()

func _shot(name: String) -> void:
	await _drawn(6)
	var draws: Array[int] = []
	var triangles: Array[int] = []
	var global_draws: Array[int] = []
	var global_triangles: Array[int] = []
	for i in 5:
		await RenderingServer.frame_post_draw
		var viewport_type := Viewport.RENDER_INFO_TYPE_VISIBLE
		draws.append(root.get_render_info(viewport_type, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		triangles.append(root.get_render_info(viewport_type, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		global_draws.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		global_triangles.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	draws.sort()
	triangles.sort()
	global_draws.sort()
	global_triangles.sort()
	print("UNIT_RENDER_BUDGET stage=%s view=%s viewport_draws=%d viewport_prim=%d total_draws=%d total_prim=%d" % [phase, name, draws[2], triangles[2], global_draws[2], global_triangles[2]])
	var picture := root.get_texture().get_image()
	_check(picture.get_size() == Vector2i(640, 360), "exact compact render dimensions")
	if not out.is_empty():
		_check(picture.save_png(out.path_join("%s-%s.png" % [phase, name])) == OK, "write exact image " + name)

func _drawn(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw

func _mesh_count(node: Node) -> int:
	var count := 1 if node is MeshInstance3D or node is MultiMeshInstance3D else 0
	for c in node.get_children():
		count += _mesh_count(c)
	return count

func _surfaces(unit: Node3D) -> int:
	var body_mesh: Mesh = unit.body_root.get_node("LowerHull").mesh
	var head_mesh: Mesh = unit.turret_root.get_node("SensorHead").mesh
	return body_mesh.get_surface_count() + head_mesh.get_surface_count()

func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_errors += 1
		push_error("UNIT_ART_COMPARE: " + label)
