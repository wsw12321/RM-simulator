extends SceneTree
## No fixture scene: test the same main scene, controls, camera and actors as a player.
## Optional RM_HUD_CAPTURE_DIR writes screenshots with a real display driver.
const MatchScoreView := preload("res://tests/match_score_view.gd")
const FirstView := preload("res://tests/briefing_first_view.gd")
const Language := preload("res://ui/interface_language.gd")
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
	await FirstView.new().run(self, check)
	await MatchScoreView.new().run(self, check)
	Language.prefs_path = "user://pitwall_qa_%d.cfg" % OS.get_process_id()
	var fixture := ConfigFile.new()
	fixture.set_value("unrelated", "preserve", 17)
	fixture.save(Language.prefs_path)
	Language.select(true)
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
	check(hud.shade.visible and not game.running and hud.resume.text == "Start match", "fresh game should wait on the driver brief")
	check(hud.pace_group.visible and hud.practice.button_pressed and not hud.standard.button_pressed, "briefing should default to the practice opponent")
	await _click(hud.standard)
	check(not game.practice_mode and hud.standard.button_pressed and hud.pace_description.text.contains("3 s") and not game.match_started, "standard pace selection must not start or mislabel the match")
	await _click(hud.practice)
	check(game.practice_mode and hud.practice.button_pressed and hud.pace_description.text.contains("4 s"), "practice pace selection did not update its description")
	await _capture("driver-brief")
	await _click(hud.resume)
	check(game.running and not hud.shade.visible and game.match_started, "explicit start did not enter the field")
	game.set("elapsed", 64.0)
	game.set("score", [12, 6])
	units[0].call("take_damage", 23, Vector3.ZERO)
	hud.call("refresh")
	check(hud.timer_label.text == "05:56", "clock did not use live time remaining")
	check(hud.scores[0].text == "12" and hud.scores[1].text == "6", "scoreboard is stale")
	check(hud.health[0].value == 77 and hud.conditions[0].text == "77 HP", "health not sourced from live actor")
	var current_windup: bool = game.opponent_winding_up
	game.opponent_winding_up = true
	hud.refresh()
	check(hud.conditions[1].text.contains("WIND-UP"), "opponent telegraph should not rely only on color")
	game.opponent_winding_up = current_windup
	hud.refresh()
	await _capture("field")
	await _click(hud.controls)
	check(hud.shade.visible and not bool(game.get("running")) and not hud.pace_group.visible, "opening menu did not pause or left the pace selector active mid-match")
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
	check(not game.running and not game.match_started and game.robots[0].get_instance_id() != original_actor and game.elapsed == 0.0 and hud.shade.visible, "restart must reset to an unstarted round")
	await _click(hud.resume)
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
		check(hud.shade.visible and not game.running and not game.match_started, "external restart must lead to the driver brief")
	if ResourceLoader.exists("res://scenes/driving_trials.tscn"):
		# Verify discoverability, scene transition and the actual back button.
		root.size = Vector2i(1280, 800)
		await process_frame
		await process_frame
		if not hud.shade.visible:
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
			var school: CanvasLayer = current_scene.hud
			back = school.back
			check(school.title.text == "驾驶试炼" and school.back.text == "返回赛场" and school.hint.text.contains("驾驶"), "trials did not retain Chinese from the brief")
			check(school.course_picker.get_item_text(0) == "01 / 流线" and school.status_label.text.contains("金牌"), "course selection and guidance not localized")
			check(school.ghost_button.text.contains("影迹") and school.split_label.text == "分段  —", "timing or ghost label not localized")
			await _capture("trials-cn")
			current_scene.select_course(2)
			current_scene.start_run()
			await process_frame
			check(school.status_label.text.contains("准备"), "countdown not localized")
			current_scene.toggle_pause()
			await process_frame
			check(school.status_label.text.contains("已暂停"), "pause message not localized")
			await _click(school.language_button)
			await process_frame
			check(school.title.text == "Driving trials" and school.status_label.text.contains("PAUSED"), "language did not switch live on a paused course")
			check(current_scene.course_index == 2 and school.course_picker.selected == 2, "changing language discarded chosen course")
		check(is_instance_valid(back), "driving trials have no return action")
		if is_instance_valid(back):
			await _click(back)
			await process_frame
			await process_frame
			check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main.tscn", "return did not restore the playable match")
			check(current_scene.hud.english and current_scene.hud.shade.visible and current_scene.hud.resume.text == "Start match", "return to the match lost language or bypassed the briefing")
	var saved := ConfigFile.new()
	check(saved.load(Language.prefs_path) == OK and saved.get_value("unrelated", "preserve") == 17 and saved.get_value("hud", "english"), "shared preference damaged another setting or was not persisted")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Language.prefs_path))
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
