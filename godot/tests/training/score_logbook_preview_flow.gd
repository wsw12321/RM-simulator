extends "res://tests/training/logbook_render.gd"
## Same cold-boot journey, real scoreboard + pause, then choose a course read-only.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("SCORE_LOGBOOK_PREVIEW needs a graphical display")
		quit(2)
		return
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = Vector2i(640,360)
	var menu: Node3D = Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(6)
	_check(menu.hud.phase_label.text == "待开始" and not menu.match_started, "cold Chinese briefing is idle")
	await _tap_screen(menu.hud.resume)
	var status := _screen_rect(menu.hud.score_card)
	_check(menu.running and menu.hud.phase_label.text == "进行中" and status.size.y <= 72 and status.end.y <= 79, "touch starts a match with the actual compact live scoreboard")
	_check(Rect2(Vector2.ZERO,root.size).encloses(_screen_rect(menu.hud.controls)) and _screen_rect(menu.hud.controls).size.y >= 43.9, "real pause target on screen")
	await _capture("score-logbook-live-640")
	await _tap_screen(menu.hud.controls)
	_check(not menu.running and menu.hud.shade.visible and menu.hud.phase_label.text == "暂停", "touch pause routes correctly")
	menu.hud.trials.grab_focus()
	await _key(KEY_ENTER)
	await _frames(6)
	var game: Node3D = current_scene
	if game.scene_file_path != "res://scenes/driving_trials.tscn":
		_check(false,"real pause desk reaches training")
		_done()
		return
	var fixture := ConfigFile.new()
	fixture.set_value("flow-v1","best_seconds",9.654)
	fixture.set_value("crossover-v1","best_seconds",15.001)
	_check(fixture.save(path) == OK,"isolated timed record fixture")
	before = FileAccess.get_file_as_bytes(path)
	game.record_file = path
	game.records = Records.new(path)
	var hud: CanvasLayer = game.hud
	var logbook: Control = hud.logbook
	_check(game.state.phase == State.Phase.READY and game.course.id != "crossover-v1", "training opens ready without starting the route")
	await _tap_screen(hud.logbook_button)
	_check(logbook.is_visible_in_tree() and logbook.route_buttons.size() == 4 and logbook.count_label.text == "2 / 4 已有记录", "all four routes shown with only two valid times")
	_check(logbook.time_labels[3].text == "00:15.001" and logbook.status_labels[3].text == "本机最佳 · 银牌" and logbook.goal_labels[3].text == "再快 0.001 秒可获金牌", "standalone logbook distinguishes a one-millisecond gold miss")
	for codepoint in "叉档案无":
		_check(Language.HAN.has_char(codepoint.unicode_at(0)), "bundled imported fallback includes " + codepoint)
	_check(not hud.start_button.is_visible_in_tree(), "logbook prevents click-through to Start")
	await _capture("score-logbook-sheet-640")
	await _tap_screen(logbook.route_buttons[3])
	_check(not logbook.visible and game.course.id == "crossover-v1" and game.state.phase == State.Phase.READY and game.state.elapsed == 0, "raw native selection picks route 04 without starting")
	_check(hud.start_button.is_visible_in_tree() and FileAccess.get_file_as_bytes(path) == before, "manual Start restored, timed contents unchanged byte for byte")
	await _tap_screen(hud.back)
	await _frames(6)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.match_started, "native return goes back to the cold briefing")
	_done()

func _done() -> void:
	for file in [path,lang_path]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("SCORE_LOGBOOK_PREVIEW_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)
