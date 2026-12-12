extends "res://tests/training/crossover_smoke.gd"
## Render-only supplement to the full keyboard/touch course test. Do not pass
## --headless. The 640x360 frames use the production project stretch settings.
const COMPACT := Vector2i(640, 360)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("CROSSOVER_RENDER requires an actual graphical renderer")
		quit(2)
		return
	path = "user://trial-crossover-art-record-%d.cfg" % OS.get_process_id()
	lang_path = "user://trial-crossover-art-locale-%d.cfg" % OS.get_process_id()
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = COMPACT
	var menu := Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(5)
	await _activate(menu.hud.trials)
	await _frames(5)
	var game: Node3D = current_scene
	if not _is_trial(game):
		_finish_proof()
		return
	_bind_records(game)
	_check(game.crossover_art == null, "Flow has no crossover artwork")
	await _activate(game.hud.course_picker.previous)
	var art: MeshInstance3D = game.crossover_art
	_check(game.course.id == "crossover-v1" and is_instance_valid(art), "fourth route mounts the authored set")
	if not is_instance_valid(art):
		_finish_proof()
		return
	var lane := art.get_node("CurrentLine") as MeshInstance3D
	_check(art.mesh.get_surface_count() == 1 and lane.mesh.get_surface_count() == 1 and art.material_override == lane.material_override, "set and active line are one surface each with a shared material")
	_check(art.find_children("*", "CollisionObject3D", true, false).is_empty(), "art adds no physics objects")
	_check(not art.is_processing() and not art.is_physics_processing(), "art has no animation or tick callbacks")
	_check(art.active_leg == 0 and lane.visible, "first segment is ready before a run starts")
	game.hud.touch_row.visible = true
	await _frames(5)
	_check(game.hud.course_picker.name_label.text == "04 / 交叉回环", "compact Chinese label is displayed")
	await _frame("compact-ready", COMPACT)
	await _activate(game.hud.start_button)
	var pictures := {}
	for tick in 2400:
		await physics_frame
		if game.state.phase == State.Phase.FINISHED:
			break
		if game.state.phase != State.Phase.RUNNING:
			continue
		var idx: int = game.state.next_gate
		var delta: Vector3 = game.course.gates[idx] - game.driver.position
		_set_keys(delta)
		# Both traversals sampled just before the junction, with genuine
		# keyboard movement and Area entry. No gate calls or teleports.
		if idx in [3, 8] and not pictures.has(idx) and game.driver.position.z > -2.7 and game.driver.position.z < 0.0:
			_check(art.active_leg == idx and lane.visible, "one leg switches at native gate %d" % (idx + 1))
			pictures[idx] = await _frame("compact-leg-%02d" % (idx + 1), COMPACT)
	_set_keys(Vector3.ZERO)
	_check(game.state.phase == State.Phase.FINISHED and game.state.contacts == 0, "clean native drive reaches the result overlay")
	_check(not lane.visible and lane.mesh == null, "no directional guide survives the finish")
	if pictures.size() == 2:
		# Sample identical world points on opposing diagonals. Neither is a
		# gate, the moving chassis, text, or the common center pixel. A clear
		# switch is required, not simply any difference between screenshots.
		var a := _screen_sample(game.camera, Vector3(0.82, 0.064, 1.48))
		var b := _screen_sample(game.camera, Vector3(-0.82, 0.064, 1.48))
		var d4 := _green(pictures[3], a) - _green(pictures[8], a)
		var d9 := _green(pictures[8], b) - _green(pictures[3], b)
		print("CROSSOVER_PIXEL active-green deltas=", d4, ", ", d9, " physical points=", a, ", ", b)
		_check(d4 > 0.24 and d9 > 0.24, "each traversal reverses which diagonal is visibly highlighted")
	else:
		_check(false, "both real junction traversals were rendered")
	# Let the overlay finish its deferred default-focus placement first.
	await _frames(4)
	await _activate(game.hud.debrief.retry_button)
	await _frames(3)
	_check(game.crossover_art.active_leg == 0 and game.crossover_art.get_node("CurrentLine").visible, "retry starts with only the first line")
	await _activate(game.hud.tutorial_button)
	await _frames(3)
	_check(game.tutorial and game.crossover_art == null, "untimed tutorial has no crossover guide")
	await _activate(game.hud.tutorial_button)
	await _frames()
	_check(game.course.id == "crossover-v1" and game.crossover_art.active_leg == 0, "leaving tutorial restores the timed route, ready")
	game.hud.touch_row.hide()
	await _activate(game.hud.language_button)
	root.size = Vector2i(1280, 800)
	await _frames(4)
	var orbit: Button
	for button in game.hud.screen_root.find_children("*", "Button", true, false):
		if button.text == "Orbit >":
			orbit = button
			break
	_check(orbit != null, "English HUD exposes a real Orbit button")
	if orbit:
		_check(game.hud.hint.text.begins_with("WASD"), "desktop capture shows the real keyboard and mouse hint")
		await _activate(orbit)
		await _frames(4)
		_check(absf(game.camera_yaw) > 0.7 and game.hud.course_picker.name_label.text == "04 / CROSSOVER", "orbit and language changes are reflected in the live view")
		await _frame("desktop-orbit", root.size)
	print("CROSSOVER_SET single-surface triangles=", _triangles(game.crossover_art), " active-leg=", _triangles(game.crossover_art.get_node("CurrentLine")))
	_finish_proof()

func _activate(button: Button) -> void:
	var scroller := button.find_parent("ScrollContainer") as ScrollContainer
	if scroller:
		scroller.ensure_control_visible(button)
		await process_frame
	button.grab_focus()
	await process_frame
	await _key(KEY_ENTER)
	await process_frame

func _frame(label: String, physical: Vector2i) -> Image:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_check(img.get_size() == physical, label + " renders at the actual window size")
	if not capture_dir.is_empty():
		_check(img.save_png(capture_dir.path_join("crossover-" + label + ".png")) == OK, label + " writes an unmodified viewport image")
	return img

func _screen_sample(camera: Camera3D, location: Vector3) -> Vector2i:
	return Vector2i(root.get_final_transform() * camera.unproject_position(location))

func _green(img: Image, at: Vector2i) -> float:
	var peak := 0.0
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			var pos := at + Vector2i(x, y)
			if Rect2i(Vector2i.ZERO, img.get_size()).has_point(pos):
				peak = maxf(peak, img.get_pixelv(pos).g)
	return peak

func _triangles(instance: MeshInstance3D) -> int:
	return instance.mesh.surface_get_array_len(0) / 3 if instance != null and instance.mesh != null else 0

func _finish_proof() -> void:
	_set_keys(Vector3.ZERO)
	for file in [path, lang_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("DRIVING_CROSSOVER_RENDER_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
