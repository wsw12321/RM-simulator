extends "res://tests/training/free_practice_render.gd"
## Native UI acceptance. Dark route cards contain only a private synthetic file's
## validated values and choosing a route must not start practice or a timed run.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("LOGBOOK_RENDER needs a graphical display")
		quit(2)
		return
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = Vector2i(640,360)
	var main := Main.instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(6)
	await _tap_screen(main.hud.trials)
	await _frames(6)
	if current_scene.scene_file_path != "res://scenes/driving_trials.tscn":
		_check(false,"compact real training entry")
		_done()
		return
	var game := current_scene
	var hud: CanvasLayer = game.hud
	game.record_file = path
	game.records = Records.new(path)
	hud.touch_row.show()
	await _frames(4)
	var bounds := Rect2(Vector2.ZERO, root.size)
	for button in [hud.start_button,hud.map_button,hud.logbook_button]:
		var hit := _screen_rect(button)
		_check(hit.size.y >= 43.9 and bounds.encloses(hit), "READY independent 44px hit target " + str(button.name))
	_check(_screen_rect(hud.start_button).position.y == _screen_rect(hud.logbook_button).position.y, "compact target keeps Start on same row")
	await _tap_screen(hud.logbook_button)
	var logbook: Control = hud.logbook
	_check(logbook.visible and logbook.route_buttons[0].has_focus(), "raw touch opens and focus begins with selected course")
	_check(logbook.count_label.text == "0 / 4 已有记录" and not hud.touch_pad.is_visible_in_tree(), "empty view and no driving controls underneath")
	for i in 4:
		_check(logbook.time_labels[i].text == "—" and logbook.status_labels[i].text == "暂无成绩", "missing records show no fabricated time")
		_check(logbook.goal_labels[i].text.begins_with("银牌 ≤ "), "each empty route offers a first medal target")
	await _key(KEY_ESCAPE)
	_check(not logbook.visible and hud.logbook_button.has_focus() and hud.touch_pad.is_visible_in_tree(), "Escape only closes and restores focus and touch controls")
	_check(not FileAccess.file_exists(path), "empty logbook did not create a record")
	var fixture := ConfigFile.new()
	fixture.set_value("flow-v1","best_seconds",7.5)
	fixture.set_value("switchback-v1","best_seconds",17.001)
	fixture.set_value("precision-v1","best_seconds","14.0")
	fixture.set_value("crossover-v1","best_seconds",15.001)
	_check(fixture.save(path) == OK, "test fixture file is private")
	before = FileAccess.get_file_as_bytes(path)
	game.records.load_records()
	await _key(KEY_ENTER)
	await _frames(4)
	_check(logbook.visible and logbook.count_label.text == "3 / 4 已有记录", "focused ready activation shows exactly three validated results")

	# Actual locale strings come from the same built-in translation as the picker.
	for i in 4:
		_check(logbook.route_labels[i].text == hud.course_picker.get_item_text(i) and logbook.route_labels[i].text.begins_with("%02d" % (i+1)), "same translated course name and order")
		var route_rect := _screen_rect(logbook.route_buttons[i])
		_check(bounds.encloses(route_rect) and route_rect.size.y >= 43.9, "all four course buttons fit compact view")
		_check(bounds.encloses(_screen_rect(logbook.goal_labels[i])) and bounds.encloses(_screen_rect(logbook.status_labels[i])), "medal and target fit on every Chinese row")
	_check(bounds.encloses(_screen_rect(logbook.close_button)), "compact Close remains visible")
	_check(logbook.time_labels[0].text == "00:07.500" and logbook.time_labels[3].text == "00:15.001", "actual personal times stay precise to the millisecond")
	_check(logbook.time_labels[2].text == "—", "nonnumeric time remains unrecorded")
	_check(logbook.status_labels[0].text == "本机最佳 · 金牌" and logbook.goal_labels[0].text == "金牌 ≤ 7.500 秒", "exact gold cutoff counts as gold")
	_check(logbook.status_labels[1].text == "本机最佳 · 完赛" and logbook.goal_labels[1].text == "再快 0.001 秒可获银牌", "one millisecond beyond silver shows the honest gap")
	_check(logbook.status_labels[3].text == "本机最佳 · 银牌" and logbook.goal_labels[3].text == "再快 0.001 秒可获金牌", "one millisecond beyond gold shows the honest gap")
	await _capture("logbook-compact-zh")
	await _key(KEY_UP)
	_check(logbook.close_button.has_focus(), "native Up from first route reaches Close")
	await _key(KEY_UP)
	_check(logbook.route_buttons[3].has_focus(), "native Up wraps inside sheet")
	await _key(KEY_ENTER)
	await _frames(4)
	_check(not logbook.visible and game.course.id == "crossover-v1" and game.state.phase == State.Phase.READY and game.state.elapsed == 0, "keyboard selects course without departure")
	await _tap_screen(hud.language_button)
	await _tap_screen(game.practice_controls.button)
	_check(Language.english and game.free_practice and not hud.timer_label.visible, "English READY free-practice mode")
	await _tap_screen(hud.logbook_button)
	await _frames(4)
	_check(logbook.visible and logbook.count_label.text == "3 / 4 recorded" and logbook.time_labels[0].text == "00:07.500", "English logbook distinguishes saved timed records while in free practice")
	_check(logbook.status_labels[0].text == "Local best · GOLD" and logbook.goal_labels[0].text == "Gold ≤ 7.500 s", "English exact gold displays the cutoff")
	_check(logbook.status_labels[1].text == "Local best · COMPLETE" and logbook.goal_labels[1].text == "0.001 s faster for Silver", "English completed row shows next target")
	_check(logbook.status_labels[3].text == "Local best · SILVER" and logbook.goal_labels[3].text == "0.001 s faster for Gold", "English silver row shows next target")
	for i in 4:
		_check(bounds.encloses(_screen_rect(logbook.route_buttons[i])) and bounds.encloses(_screen_rect(logbook.goal_labels[i])), "all English compact rows visible")
	await _capture("logbook-compact-en")
	root.size = Vector2i(568,320)
	await _frames(7)
	var narrow := Rect2(Vector2.ZERO, root.size)
	_check(narrow.encloses(_screen_rect(logbook.card)), "narrow English card fits")
	for i in 4:
		_check(narrow.encloses(_screen_rect(logbook.route_buttons[i])) and narrow.encloses(_screen_rect(logbook.goal_labels[i])), "all narrow compact actions and goals visible")
	root.size = Vector2i(1280,800)
	await _frames(7)
	_check(Rect2(Vector2.ZERO,root.size).encloses(_screen_rect(logbook.card)) and _screen_rect(logbook.card).size.y > 380, "desktop card and all rows fit after resize")
	await _capture("logbook-desktop-en")
	await _tap_screen(logbook.route_buttons[1])
	_check(not logbook.visible and game.course.id == "switchback-v1" and game.free_practice and game.state.phase == State.Phase.READY, "desktop touch selects a route and preserves free practice without starting")
	await _tap_screen(hud.tutorial_button)
	_check(game.tutorial and not hud.logbook_button.is_visible_in_tree(), "lesson keeps its existing controls")
	await _tap_screen(hud.tutorial_button)
	await _tap_screen(hud.start_button)
	_check(game.state.phase in [State.Phase.COUNTDOWN,State.Phase.RUNNING] and not hud.logbook_button.is_visible_in_tree() and hud.restart_button.is_visible_in_tree(), "manual start restores actual Restart action")
	await _tap_screen(hud.back)
	await _frames(6)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.match_started, "exit returns stopped home")
	_check(FileAccess.get_file_as_bytes(path) == before, "viewing and picking a route never modified local records")
	_done()

func _done() -> void:
	for file in [path,lang_path]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("DRIVING_LOGBOOK_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)
