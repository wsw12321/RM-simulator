extends SceneTree
## Read the actual live HUD and two marks, and measure their rendered contrast.
const Lang := preload("res://ui/interface_language.gd")
const Prefs := preload("res://settings/camera_preferences.gd")
var cap := OS.get_environment("RM_CUE_CAPTURES")
var locale_path := "user://match-cue-test-%d.cfg" % OS.get_process_id()
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Lang.prefs_path = locale_path
	Lang.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(4)
	var hud: CanvasLayer = game.hud
	var marks: Node3D = game.get_node("VisualPresentation/ScoreZoneMarks")
	var camera: Node3D = game.camera_rig
	var graphical := DisplayServer.get_name() != "headless"
	_check(hud.phase_label.text == "READY" and not hud.live_cue.visible and not hud.zone_labels[0].visible and game.score == [0, 0], "ready shows no invented countdown or scoring")
	await _tap(hud.resume)
	_check(game.running and hud.live_cue.kind == &"start" and hud.live_cue.caption.text == "Match live" and hud.phase_label.text == "LIVE", "start cue follows an actual Start")
	_check(hud.zone_labels[0].visible and hud.zone_labels[0].text.contains("Scoring"), "player's true scoring overlap is textual")
	_check(hud.live_cue.mouse_filter == Control.MOUSE_FILTER_IGNORE and hud.live_cue.glyph.mouse_filter == Control.MOUSE_FILTER_IGNORE and hud.live_cue.modulate == Color.WHITE, "shape is steady and click-through")
	if graphical:
		_check(marks.marks.size() == 2 and marks.marks[0].visible and marks.marks[0].mesh == marks.marks[1].mesh, "score cues are at most two instances of a shared batch")
	await _capture("start-en")
	var prev := float(camera.yaw)
	await _orbit_through_cue(hud.live_cue)
	_check(not is_equal_approx(prev, float(camera.yaw)) and not game._mouse_fire, "right drag through the cue still controls the camera without firing")

	var red: Node3D = game.robots[0]
	var skin: Node3D = red.get_node("UnitSkin")
	red.take_damage(8, red.global_position)
	await _physics(4)
	_check(hud.live_cue.kind == &"hp" and hud.live_cue.caption.text.contains("92 HP") and hud.health[0].value == 92, "feedback reflects only the actual changed HP")
	if graphical:
		_check(skin.body_root.scale == Vector3.ONE and skin.muzzle.scale == Vector3.ONE and skin.signal_core.scale == Vector3.ONE, "no live skin hit growth or decorative pulse even at defaults")
	var reduced := Prefs.defaults()
	reduced.reduced_motion = true
	camera.apply_view_preferences(reduced)
	camera.reset_view()
	await _frames()
	_check(hud.live_cue.kind == &"hp" and hud.live_cue.modulate == Color.WHITE, "reduced-motion view keeps the same stable HP information")
	if graphical:
		_check(skin.body_root.scale == Vector3.ONE and skin.signal_core.scale == Vector3.ONE, "reduced-motion doesn't introduce hit motion")
	await _capture("hp-en")

	for frame in 370:
		if game.opponent_winding_up:
			break
		await physics_frame
	await _frames()
	_check(game.opponent_winding_up and hud.live_cue.kind == &"wind_up" and hud.live_cue.caption.text == "Blue winding up" and hud.conditions[1].text.contains("WIND-UP"), "real rival wind-up is redundant in text and shape")
	await _capture("wind-up-en")
	await _tap(hud.controls)
	_check(!game.running and hud.phase_label.text == "PAUSED" and not hud.live_cue.visible and not hud.zone_labels[0].visible, "pause hides active cues and names the stopped state")
	if graphical:
		_check(not marks.marks[0].visible and not marks.marks[1].visible, "paused scene does not show active zone brackets")
	hud.scroll.ensure_control_visible(hud.language)
	await _frames()
	await _tap(hud.language)
	_check(not hud.english and hud.phase_label.text == "暂停", "shared language setting translates current pause")
	await _capture("pause-cn")
	hud.scroll.ensure_control_visible(hud.resume)
	await _frames()
	await _tap(hud.resume)
	_check(game.running and hud.live_cue.kind != &"start", "resume does not advertise a second start")
	red.global_position = Vector3(-4.0, 0, 4.0)
	red.velocity = Vector3.ZERO
	await _physics(5)
	_check(hud.zone_labels[0].text.contains("区外"), "real departure has a readable outside marker")
	var stopped_score: int = game.score[0]
	await _physics(6)
	_check(stopped_score == int(game.score[0]) and hud.zone_labels[0].visible, "outside marker matches stopped own-zone gain")
	if graphical:
		_check(not marks.marks[0].visible, "native departure removes the real bracket")

	root.size = Vector2i(640, 360)
	await _frames(5)
	for field_id: StringName in [&"pitwall", &"tide_lock"]:
		game.reset_match()
		game.set_arena(field_id)
		camera.reset_view()
		await _frames(5)
		hud.scroll.ensure_control_visible(hud.resume)
		await _frames()
		await _tap(hud.resume)
		_check(game.running and game.arena_id == field_id and hud.zone_labels[0].text.contains("计分中"), "compact Chinese scoring is actual on " + str(field_id))
		_check(root.get_visible_rect().encloses(hud.live_cue.get_global_rect()) and not hud.live_cue.get_global_rect().intersects(hud.score_card.get_global_rect()), "640x360 cue avoids score/edge on " + str(field_id))
		if graphical:
			game.get_node("KeyLight").light_energy = 1.45
			game.get_node("WorldEnvironment").environment.ambient_light_energy = 0.64
			await _frames(2)
			await _capture("day-" + str(field_id) + "-640-cn")
			var measured := await _contrast(game, marks)
			print("MATCH_CUE_DAY_CONTRAST arena=%s ratio=%.2f pixels=%d" % [field_id, measured.ratio, measured.pixels])
			_check(measured.pixels >= 9 and measured.ratio >= 3.0, "actual two-tone cue remains clear in bright field on " + str(field_id))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(locale_path))
	print("GODOT_MATCH_CUE_UI_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _contrast(game: Node3D, node: Node3D) -> Dictionary:
	# Compare two normal frames with the same camera, light and actors.
	node.set_process(false)
	game.set_physics_process(false)
	for actor in game.robots:
		actor.set_physics_process(false)
	var mark: Node3D = node.marks[0]
	await _frames()
	await RenderingServer.frame_post_draw
	var on := root.get_texture().get_image()
	mark.hide()
	await _frames()
	await RenderingServer.frame_post_draw
	var off := root.get_texture().get_image()
	mark.show()
	node.set_process(true)
	game.set_physics_process(true)
	for actor in game.robots:
		actor.set_physics_process(true)

	var lo := 1.0
	var hi := 0.0
	var pixels := 0
	var viewport := Rect2i(Vector2i.ZERO, on.get_size())
	var camera := root.get_camera_3d()
	for probe: Vector3 in node.sample_centers(0):
		var center := Vector2i(camera.unproject_position(probe))
		var patch := Rect2i(center - Vector2i(5, 5), Vector2i(11, 11)).intersection(viewport)
		for y in range(patch.position.y, patch.end.y):
			for x in range(patch.position.x, patch.end.x):
				var pixel := _luma(on.get_pixel(x, y))
				if absf(pixel - _luma(off.get_pixel(x, y))) >= 0.026:
					lo = minf(lo, pixel)
					hi = maxf(hi, pixel)
					pixels += 1
	return {"ratio": (hi + 0.05) / (lo + 0.05), "pixels": pixels}

func _luma(color: Color) -> float:
	var linear := color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b

func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MATCH_CUE_UI: " + description)

func _capture(name: String) -> void:
	if cap.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(cap.path_join(name + ".png")) == OK, "rendered " + name)

func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func _physics(n: int) -> void:
	for i in n:
		await physics_frame
	await _frames()

func _input_event(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame

func _center(node: Control) -> Vector2:
	return node.get_global_transform_with_canvas() * (node.size * 0.5)

func _tap(button: Button) -> void:
	var p := _center(button)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 2
		event.position = p
		event.pressed = down
		await _input_event(event)
	await _frames()

func _orbit_through_cue(cue: Control) -> void:
	var p := _center(cue)
	var press := InputEventMouseButton.new()
	press.position = p
	press.pressed = true
	press.button_index = MOUSE_BUTTON_RIGHT
	await _input_event(press)
	var move := InputEventMouseMotion.new()
	move.position = p + Vector2(12, 0)
	move.relative = Vector2(12, 0)
	await _input_event(move)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_RIGHT
	release.position = move.position
	await _input_event(release)
