extends SceneTree
## No fixture scene: test the same main scene, controls, camera and actors as a player.
## Optional RM_HUD_CAPTURE_DIR writes screenshots with a real display driver.
var failures: Array[String] = []
var checks := 0
var capture_dir := OS.get_environment("RM_HUD_CAPTURE_DIR")

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		push_error(message)

func _run() -> void:
	root.size = Vector2i(1280, 800)
	var game := (load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene).instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	await process_frame
	var hud: Node = game.get_node("HUD")
	var units: Array = game.get("robots")
	check(units.size() == 2, "expected two runtime units")
	check(game.get_node("Arena").is_visible_in_tree(), "collision arena must be visible")
	check(root.get_camera_3d() == game.get_node("CameraRig/Camera3D"), "canonical camera lost")
	check(game.find_children("*", "Camera3D", true, false).size() == 1, "second camera")
	for actor in units:
		var skin: Node = actor.get_node_or_null("UnitSkin")
		check(is_instance_valid(skin), "actor has no visible skin")
		if skin:
			check(skin.team == ("red" if actor.team == 0 else "blue"), "wrong team skin")
			check(skin.callsign == actor.display_name, "wrong callsign")
	check(hud.shade.visible == false, "match should open on the field")
	game.set("elapsed", 64.0)
	game.set("score", [12, 6])
	units[0].call("take_damage", 23, Vector3.ZERO)
	hud.call("refresh")
	check(hud.timer_label.text == "05:56", "clock did not use live time remaining")
	check(hud.scores[0].text == "12" and hud.scores[1].text == "6", "scoreboard is stale")
	check(hud.health[0].value == 77 and hud.conditions[0].text == "77 HP", "health not sourced from live actor")
	await _capture("field")
	await _click(hud.controls)
	check(hud.shade.visible and not bool(game.get("running")), "opening menu did not pause")
	check(hud.resume.has_focus(), "pause desk did not take keyboard focus")
	var paused_score := int(game.score[0])
	var original_actor := game.robots[0].get_instance_id() as int
	await _capture("race-desk")
	await _click(hud.restart)
	check(hud.restarting and int(game.score[0]) == paused_score, "restart was destructive without confirmation")
	await _click(hud.restart)
	check(not hud.restarting and not game.running, "cancel reset did not preserve pause")
	await _click(hud.language)
	check(hud.heading.text == ("Race desk" if hud.english else "赛场控制台"), "language toggle did not update menu")
	await _capture("race-desk-alternate")
	await _click(hud.resume)
	check(game.running and not hud.shade.visible, "resume did not dismiss modal")
	hud.toggle_menu()
	await _click(hud.restart)
	await _click(hud.resume)
	await process_frame
	await process_frame
	check(game.running and game.robots[0].get_instance_id() != original_actor and game.elapsed < 10.0 and not hud.shade.visible, "restart did not start a clean round")
	check(game.find_children("UnitSkin", "", true, false).size() == 2, "reset kept stale skins")
	check(hud.health[0].value == game.robots[0].hp, "reset retained stale health")
	# Force a narrow logical canvas rather than merely resizing the OS surface.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 360)
	await process_frame
	await process_frame
	check(not hud.brand.visible and not hud.tape.visible, "compact view did not adapt")
	hud.toggle_menu()
	await process_frame
	await process_frame
	check(root.get_visible_rect().encloses(hud.menu.get_global_rect()), "race desk is cropped in compact view")
	check(hud.scroll.get_v_scroll_bar().visible, "short view lacks scroll access")
	await _capture("compact")
	await _click(hud.resume)
	if game.get("match_finished") != null:
		game.call("_finish_match", 1, "Time limit")
		hud.refresh()
		check(hud.shade.visible and hud.heading.text == ("Blue wins" if hud.english else "蓝方获胜"), "results did not name the winner")
		game.call("reset_match")
		await process_frame
		check(not hud.shade.visible and game.running, "external restart left results covering a running match")
	if ResourceLoader.exists("res://scenes/driving_trials.tscn"):
		# Verify discoverability, scene transition and the actual back button.
		root.size = Vector2i(1280, 800)
		await process_frame
		await process_frame
		hud.toggle_menu()
		await process_frame
		await process_frame
		check(hud.trials.visible, "driving trials missing from race desk")
		await _click(hud.trials)
		await process_frame
		await process_frame
		check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/driving_trials.tscn", "driving trials did not launch")
		var back: Button
		if is_instance_valid(current_scene):
			for candidate: Node in current_scene.find_children("*", "Button", true, false):
				if candidate.get("text") == "Back to match":
					back = candidate as Button
		check(is_instance_valid(back), "driving trials have no return action")
		if is_instance_valid(back):
			await _click(back)
			await process_frame
			await process_frame
			check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main.tscn", "return did not restore the playable match")
	var result := "GODOT_PITWALL_OK" if failures.is_empty() else "GODOT_PITWALL_FAIL"
	print("%s checks=%d failures=%d" % [result, checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _click(button: Control) -> void:
	var scroll := button.find_parent("ScrollContainer") as ScrollContainer
	if scroll:
		scroll.ensure_control_visible(button)
		await process_frame
	var pos := button.get_global_rect().get_center()
	# Input via the viewport's GUI pipeline, not a direct call to pressed.emit.
	var motion := InputEventMouseMotion.new()
	motion.position = pos
	root.push_input(motion, true)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = pos
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(click, true)
		await process_frame

func _capture(stem: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and not image.is_empty(), "viewport capture not rendered")
	if image != null and not image.is_empty():
		check(image.save_png(capture_dir.path_join(stem + ".png")) == OK, "could not write capture")
