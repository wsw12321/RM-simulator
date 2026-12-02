extends SceneTree
## Run from the shipped scene. Optional base shaders enable same-frame A/B.
## RM_ARENA_SURFACE_BASELINE names a directory of the two previous GLSL sources;
## RM_ARENA_SURFACE_CAPTURES names an existing PNG output directory.
const Main := preload("res://scenes/main.tscn")
const Language := preload("res://ui/interface_language.gd")
const CameraPrefs := preload("res://settings/camera_preferences.gd")
const COMPACT := Vector2i(640, 360)
const DESKTOP := Vector2i(1280, 800)
const OLD_FILES := {&"pitwall": "court_surface.gdshader", &"tide_lock": "tide_lock_surface.gdshader"}
const EXPECTED_SOLIDS := {&"pitwall": 8, &"tide_lock": 9}
var evidence := OS.get_environment("RM_ARENA_SURFACE_CAPTURES")
var baseline := OS.get_environment("RM_ARENA_SURFACE_BASELINE")
var pref := "user://arena-floor-render-%d.cfg" % OS.get_process_id()
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Language.prefs_path = pref
	Language.select(false)
	root.size = COMPACT
	var game := Main.instantiate()
	root.add_child(game)
	current_scene = game
	var graphical := DisplayServer.get_name() != "headless"
	await _frames()
	for id: StringName in OLD_FILES:
		await _activate(game.hud.arena_picker.buttons[0 if id == &"pitwall" else 1])
		_check(game.arena_id == id and not game.match_started and game.hud.shade.visible, "%s briefing keeps the match stopped" % id)
		var bodies: Array[Node] = game.arena.find_children("*", "StaticBody3D", true, false)
		var areas: Array[Node] = game.arena.find_children("*", "Area3D", true, false)
		_check(bodies.size() == EXPECTED_SOLIDS[id] and areas.size() == 2, "%s original solids and zone Areas only" % id)
		var shape := game.arena.get_node("Floor").get_child(0) as CollisionShape3D
		var size: Vector2 = game.arena.layout.field_size
		_check(shape.shape.size == Vector3(size.x, 0.35, size.y) and is_equal_approx(shape.position.y, -0.18), "%s floor retains native collision size/transform" % id)
		if not graphical:
			_check(not game.arena.has_node("ArenaSurface"), "%s headless scene skips GPU-only materials" % id)
			continue
		var floor := _floor(game)
		_check(floor != null and floor.mesh.size == shape.shape.size and floor.position.y == shape.position.y, "%s renders on exactly the existing floor" % id)
		if floor == null:
			break
		var paint := floor.material_override as ShaderMaterial
		_check(paint.shader.resource_path.ends_with(OLD_FILES[id]) and paint.get_shader_parameter("half_extent") == size * 0.5, "%s renders the correct material using native layout dimensions" % id)
		_check("TIME" not in paint.shader.code and "sampler" not in paint.shader.code and "EMISSION" not in paint.shader.code, "%s coating has no time, texture, or glow" % id)
		var old: ShaderMaterial
		if not baseline.is_empty():
			var old_code := FileAccess.get_file_as_string(baseline.path_join(OLD_FILES[id]))
			_check(not old_code.is_empty(), "%s previous coating fixture is available" % id)
			var previous := Shader.new()
			previous.code = old_code
			old = ShaderMaterial.new()
			old.shader = previous
		await _compare(game, floor, old, "%s-640-ready" % id, COMPACT, false)

		await _activate(game.hud.resume)
		_check(game.running and game.match_started and not game.hud.shade.visible, "%s explicit Start enters real match" % id)
		var origin: Vector3 = game.robots[0].global_position
		await _key_edge(KEY_W, true)
		for tick in 12:
			await physics_frame
		await _key_edge(KEY_W, false)
		_check(origin.distance_to(game.robots[0].global_position) > 0.15, "%s original drive input still moves the chassis" % id)
		await _compare(game, floor, old, "%s-640-active" % id, COMPACT, true)

		root.size = DESKTOP
		await _frames()
		var motion := CameraPrefs.defaults()
		motion.reduced_motion = true
		game.camera_rig.apply_view_preferences(motion)
		var yaw: float = game.camera_rig.yaw
		await _key_edge(KEY_E, true)
		await _key_edge(KEY_E, false)
		await _frames()
		_check(game.camera_rig.yaw > yaw + 10.0 and root.get_camera_3d() == game.camera_rig.get_node("Camera3D"), "%s native orbit keeps the canonical camera with reduced motion" % id)
		await _compare(game, floor, old, "%s-1280-orbit" % id, DESKTOP, true)
		game.reset_match()
		game.camera_rig.reset_view()
		root.size = COMPACT
		await _frames()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pref))
	print("GODOT_ARENA_SURFACE_%s checks=%d failures=%d renderer=%s" % ["OK" if failures == 0 else "FAIL", checks, failures, DisplayServer.get_name()])
	quit(0 if failures == 0 else 1)

func _floor(game: Node3D) -> MeshInstance3D:
	for node in game.arena.get_node("ArenaSurface").get_children():
		if node is MeshInstance3D and node.mesh is BoxMesh and node.material_override is ShaderMaterial:
			return node
	return null

func _compare(game: Node3D, floor: MeshInstance3D, old: ShaderMaterial, label: String, size: Vector2i, active: bool) -> void:
	# Freeze only the test runner's simulation snapshot. UI remains in the
	# exact phase reached via native input and the camera is not replaced.
	paused = true
	var age: float = game.elapsed
	var mode: StringName = game.get_match_phase()
	var score: Array = game.score.duplicate()
	var new_paint := floor.material_override
	var art := await _frame()
	_check(art.get_size() == size, label + " actual window size")
	var counts := _counts()
	_save(art, label + "-after")
	if old != null:
		floor.material_override = old
		var before := await _frame()
		var old_counts := _counts()
		_save(before, label + "-before")
		_check(old_counts == counts, label + " unchanged visible draw calls and primitive count")
		var effects := _difference(before, art)
		print("ARENA_SURFACE_AB %s draw=%d primitives=%d changed_pixels=%d unchanged_hud=%s" % [label, counts.x, counts.y, effects.x, bool(effects.y)])
		_check(effects.y > 0, label + " upper HUD pixels remain byte-identical")
		if active:
			_check(effects.x > int(size.x * size.y / 100), label + " floor changes visibly in the active match")
	_check(game.get_match_phase() == mode and game.elapsed == age and game.score == score, label + " render comparison leaves actual match state untouched")
	floor.material_override = new_paint
	await _frame()
	paused = false

func _frame() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _counts() -> Vector2i:
	return Vector2i(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))

func _difference(before: Image, after: Image) -> Vector2i:
	var changed := 0
	var hud_same := true
	for y in after.get_height():
		for x in after.get_width():
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			if a == b:
				continue
			if y < 48 and x < 100: # The unchanged clickable card on both viewports.
				hud_same = false
			if absf(a.r - b.r) > 0.025 or absf(a.g - b.g) > 0.025 or absf(a.b - b.b) > 0.025:
				changed += 1
	return Vector2i(changed, int(hud_same))

func _save(image: Image, label: String) -> void:
	if not evidence.is_empty():
		_check(image.save_png(evidence.path_join(label + ".png")) == OK, label + " capture was saved")

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("ARENA_SURFACE: " + reason)

func _activate(button: Button) -> void:
	var scroll := button.find_parent("ScrollContainer") as ScrollContainer
	if scroll:
		scroll.ensure_control_visible(button)
		await _frames()
	button.grab_focus()
	await process_frame
	await _key_edge(KEY_ENTER, true)
	await _key_edge(KEY_ENTER, false)
	await _frames()

func _key_edge(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _frames() -> void:
	for i in 5:
		await process_frame
