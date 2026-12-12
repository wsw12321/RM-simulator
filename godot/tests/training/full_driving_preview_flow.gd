extends "res://tests/training/free_practice_render.gd"
## Integration-only native 640x360 journey through the shipped compact menu,
## all ten gates in free practice, and a subsequent clean timed entry.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("FULL_DRIVING_PREVIEW requires a graphical display")
		quit(2)
		return
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = Vector2i(640, 360)
	var seed := ConfigFile.new()
	for id in ["flow-v1", "switchback-v1", "precision-v1", "crossover-v1"]:
		seed.set_value(id, "best_seconds", 28.0)
	_check(seed.save(path) == OK, "synthetic timed scores saved to isolated path")
	before = FileAccess.get_file_as_bytes(path)
	var menu: Node3D = Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(6)
	_check(menu.hud.scroll.scroll_vertical == 0 and Rect2(Vector2.ZERO, root.size).encloses(_screen_rect(menu.hud.trials)), "Chinese compact briefing shows actual trial entry above the fold")
	_set_keys(Vector3.FORWARD)
	_physical_key(KEY_SPACE, true)
	await _tap_screen(menu.hud.trials)
	await _frames(5)
	if current_scene.scene_file_path != "res://scenes/driving_trials.tscn":
		_check(false,"physical touch must enter training")
		_done()
		return
	var game: Node3D = current_scene
	var hud: CanvasLayer = game.hud
	game.records = Records.new(path)
	game.record_file = path
	hud.touch_row.show()
	await _frames(4)
	await _tap_screen(hud.course_picker.previous)
	_check(game.course.id == "crossover-v1" and not game.free_practice and game.state.phase == State.Phase.READY, "fourth course has an explicit idle timed entry")
	var course_position: Vector3 = game.driver.position
	await _tap_screen(game.practice_controls.button)
	_check(game.free_practice and game.state.phase == State.Phase.READY and game.driver.position.is_equal_approx(course_position), "mode selection doesn't start or move the driver")
	_check_mode(game)
	_check(_screen_rect(hud.start_button).size.y >= 43.9 and hud.layout.compact, "actual compact start touch target is at least 44px")
	await _capture("full-compact-practice-ready")
	await _tap_screen(hud.start_button)
	_check(game.state.phase == State.Phase.RUNNING and game.state.elapsed == 0.0, "touch starts practice immediately without a countdown or clock")
	for frame in 24: await physics_frame
	_check(game.driver.position.distance_to(course_position) < 0.1 and not game.driver.braking, "keys carried from the briefing cannot steer or brake in the untimed run")
	await _tap_screen(hud.pause_button)
	_check(game.state.phase == State.Phase.PAUSED and game.state.elapsed == 0.0, "native touch pauses without a hidden clock")
	await _tap_screen(hud.pause_button)
	await _drive_physical(game)
	_check_practice_finished(game,"compact physical touch with held keyboard")
	_check(game.state.contacts == 0 and game.state.recoveries == 0, "compact touch completed all ten gates cleanly")
	_set_keys(Vector3.ZERO)
	_physical_key(KEY_SPACE, false)
	_check(hud.detail_label.text.contains("10 / 10") and hud.status_label.text.contains("没有保存成绩"), "untimed finish plainly reports practice completion")
	await _capture("full-compact-practice-finished")
	await _tap_screen(game.practice_controls.button)
	_check(not game.free_practice and game.course.id == "crossover-v1" and game.state.phase == State.Phase.READY, "mode toggle restores the same timed course, still stopped")
	_check(hud.timer_label.visible and hud.best_label.visible and hud.split_label.visible and hud.ghost_button.visible and hud.layout.compact, "timed clock, PB, split and ghost restored to compact layout")
	await _capture("full-compact-timed-ready")
	await _tap_screen(hud.start_button)
	_check(game.state.phase == State.Phase.COUNTDOWN and game.state.elapsed == 0.0, "native timed start preserves countdown instead of using instant practice start")
	await _tap_screen(hud.back)
	await _frames(5)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.running and not current_scene.match_started, "touch leave returns to stopped main")
	_check(FileAccess.get_file_as_bytes(path) == before, "all old timed scores still match every byte after practice and an abandoned timed countdown")
	_done()

func _drive_physical(game: Node3D) -> void:
	var center := _screen_rect(game.hud.touch_pad).get_center()
	await _finger(0, center, true)
	var previous := center
	for frame in 2100:
		if game.state.phase != State.Phase.RUNNING:
			break
		var delta: Vector3 = game.course.gates[game.state.next_gate] - game.driver.position
		var next := center + Vector2(delta.x, delta.z).limit_length(1.0) * 48.0
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = next
		drag.relative = next - previous
		Input.parse_input_event(drag)
		Input.flush_buffered_events()
		previous = next
		await physics_frame
	await _finger(0, previous, false)

func _done() -> void:
	_set_keys(Vector3.ZERO)
	_physical_key(KEY_SPACE, false)
	for file in [path,lang_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("FULL_DRIVING_PREVIEW_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)
