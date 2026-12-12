extends SceneTree
## Graphical gate for the render-only arena surroundings. The old frames are
## sampled with only the new background hidden; nothing else changes. No claim
## about handset FPS or actual hardware performance.
var out := OS.get_environment("RM_BACKDROP_CAPTURES")
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("ARENA_BACKDROP: this visual gate needs a renderer")
		quit(2)
		return
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 360)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _draw(5)
	var previous: Node3D
	for map in [&"pitwall", &"tide_lock"]:
		game.match_audio.set_preferences(true, 0)
		if map == &"tide_lock":
			game.reset_match()
			_check(game.set_arena(map), "the original alternate map still loads")
			await _draw(6)
			_check(not is_instance_valid(previous), "the prior noninteractive backdrop is freed on layout change")
		game.hud.hide()
		var rig: Node3D = game.camera_rig
		rig.reset_view()
		rig._snap_view()
		var camera := rig.get_node("Camera3D") as Camera3D
		var decoration := game.get_node("VisualPresentation/FieldGraphics/ArenaBackdrop") as Node3D
		previous = decoration
		var batch := decoration.get_node_or_null("BackdropBatch") as MeshInstance3D
		_check(batch != null and batch.mesh.get_surface_count() == 1, "%s uses one material and one native mesh" % map)
		_check(decoration.find_children("*", "CollisionObject3D", true, false).is_empty(), "%s adds no interaction or scene collider" % map)
		_check(batch.get_aabb().end.y <= -0.15 and batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s scenery stays below the live plane and casts no shadow" % map)
		await _compare(game, camera, decoration, "ready-view")

		var yaw: float = rig.yaw
		# Real key route and actual drive input, not a replacement camera.
		for step in 7:
			await _key(KEY_Q, true)
			await _key(KEY_Q, false)
		_check(not is_equal_approx(yaw, rig.yaw) and root.get_camera_3d() == camera, "%s turns through the original camera input route" % map)
		rig.pitch = -35.0
		rig._snap_view()
		game.start_match()
		var initial: Vector3 = game.robots[0].global_position
		await _key(KEY_W, true)
		for i in 18:
			await physics_frame
		await _key(KEY_W, false)
		_check(initial.distance_to(game.robots[0].global_position) > 0.18, "%s player still drives with the camera turned" % map)
		game.set_running(false)
		game.hud.hide()
		await _compare(game, camera, decoration, "after-drive-and-orbit")

		# Diagnostic vertical camera pose; production camera defaults and
		# clamp remain unmodified. Both samples use this same exact transform.
		rig.set_process(false)
		camera.global_position = Vector3(0.0, 25.5, 0.0)
		camera.look_at(Vector3.ZERO, Vector3.FORWARD)
		await _compare(game, camera, decoration, "nadir")
		camera.transform = Transform3D.IDENTITY
		rig.set_process(true)
		game.reset_match()
		await _draw(5)
	game.free()
	await _draw(2)
	print("GODOT_ARENA_BACKDROP_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _compare(game: Node3D, camera: Camera3D, scenery: Node3D, pose: String) -> void:
	scenery.hide()
	await _draw(5)
	var old_metrics := await _metrics()
	var old := root.get_texture().get_image()
	scenery.show()
	await _draw(5)
	var new_metrics := await _metrics()
	var new := root.get_texture().get_image()
	var name := "%s-%s" % [game.arena_id, pose]
	var samples := _tactics(game, camera)
	var difference := 0.0
	for p in samples:
		var a := old.get_pixelv(p)
		var b := new.get_pixelv(p)
		difference = maxf(difference, maxf(maxf(absf(a.r-b.r), absf(a.g-b.g)), absf(a.b-b.b)))
	_check(old.get_size() == Vector2i(640, 360) and new.get_size() == old.get_size(), "%s exact compact samples" % name)
	_check(old.get_data() != new.get_data(), "%s scenery changes the rendered background" % name)
	_check(samples.size() >= 45 and difference <= 0.004, "%s live units, lanes, rings and cover pixels unchanged" % name)
	_check(new_metrics.x - old_metrics.x >= 0 and new_metrics.x - old_metrics.x <= 2 and new_metrics.y - old_metrics.y <= 1000, "%s scene counter stays in a tight batch and primitive budget" % name)
	if not out.is_empty():
		_check(old.save_png(out.path_join(name + "-before.png")) == OK and new.save_png(out.path_join(name + "-after.png")) == OK, "save " + name)
	print("ARENA_BACKDROP_COUNT view=%s draws_before=%d draws_after=%d primitive_before=%d primitive_after=%d tactical_samples=%d tactical_delta=%.4f" % [name, old_metrics.x,new_metrics.x,old_metrics.y,new_metrics.y,samples.size(),difference])

func _tactics(game: Node3D, camera: Camera3D) -> Array[Vector2i]:
	var points: Array[Vector3] = []
	for actor in game.robots:
		points.append(actor.global_position + Vector3.UP * 0.7)
	for zone in game.arena.zones:
		points.append(zone.global_position + Vector3.UP * 0.1)
	for gate: Array in game.arena.layout.cover:
		points.append(gate[0] + Vector3.UP * gate[1].y * 0.5)
	for x in [-8.0, 0.0, 8.0]:
		for z in [-3.9, 3.9]:
			points.append(Vector3(x, 0.01, z))
	var result: Array[Vector2i] = []
	var bounds := Rect2i(4, 4, root.size.x - 8, root.size.y - 8)
	for p in points:
		if camera.is_position_behind(p):
			continue
		var center := Vector2i(camera.unproject_position(p))
		if not bounds.has_point(center):
			continue
		for x in [-1, 0, 1]:
			for y in [-1, 0, 1]:
				result.append(center + Vector2i(x, y))
	return result

func _metrics() -> Vector2i:
	var calls: Array[int] = []
	var prims: Array[int] = []
	for i in 5:
		await RenderingServer.frame_post_draw
		calls.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		prims.append(root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	calls.sort()
	prims.sort()
	return Vector2i(calls[2], prims[2])

func _draw(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("ARENA_BACKDROP: " + message)
