extends "res://tests/training/race_hud_render.gd"
## Combined #27/#28/#29 entry-to-return test. Graphical display required.
## Uses production canvas scaling and only native keyboard/screen events.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("COMPACT_PREVIEW requires a graphical renderer")
		quit(2)
		return
	path = "user://preview-record-%d.cfg" % OS.get_process_id()
	lang_path = "user://preview-language-%d.cfg" % OS.get_process_id()
	Language.prefs_path = lang_path
	Language.select(false)
	var seed := ConfigFile.new()
	for id in ["flow-v1", "switchback-v1", "precision-v1"]:
		seed.set_value(id, "best_seconds", 28.0)
	_check(seed.save(path) == OK, "isolated legacy record fixture")
	root.size = COMPACT
	root.add_child(Main.instantiate())
	current_scene = root.get_child(root.get_child_count() - 1)
	await _frames(6)
	var menu: Node = current_scene
	_check(not menu.running and not menu.match_started, "cold main is not already started")
	for control in [menu.hud.resume,menu.hud.trials,menu.hud.control_desk_button]:
		_check(Rect2(Vector2.ZERO,COMPACT).encloses(_rect(control)), "three main actions visible without scrolling")
	await _capture_view("integration-briefing")
	await _tap_physical(menu.hud.trials)
	await _frames(5)
	var game: Node = current_scene
	if not _is_trial(game):
		_finish()
		return
	_bind_records(game)
	game.hud.touch_row.show()
	await _tap_physical(game.hud.course_picker.previous)
	_check(game.course.id == "crossover-v1" and game.state.phase == State.Phase.READY, "native course selector chooses fourth course without starting")
	_check_compact(game.hud)
	await _capture_view("integration-ready")
	game.hud.start_button.grab_focus()
	await _key(KEY_ENTER)
	_check(game.state.phase == State.Phase.COUNTDOWN, "real focused Enter requests a countdown")
	await _running(game)
	await _drive_keyboard(game)
	_check_finished(game,"combined-compact")
	await _frames(4)
	_check(game.hud.debrief.columns.vertical, "compact measured result is a real single column")
	await _capture_view("integration-debrief")
	await _tap_physical(game.hud.debrief.close_button)
	_check(not game.hud.debrief_open(), "physical result Close keeps finished trial")
	await _tap_physical(game.hud.back)
	await _frames(5)
	menu = current_scene
	_check(menu != game and not menu.running and not menu.match_started and menu.hud.shade.visible, "touch return reaches stopped main briefing")
	_check(menu.hud.scroll.scroll_vertical == 0 and Rect2(Vector2.ZERO,COMPACT).encloses(_rect(menu.hud.trials)), "return keeps first-view actions on screen")
	var saved := Records.new(path)
	for id in ["flow-v1", "switchback-v1", "precision-v1"]:
		_check(is_equal_approx(saved.best(id),28.0), "unrelated record retained: " + id)
	_check(saved.best("crossover-v1") > 0, "real new course result persists independently")
	await _capture_view("integration-return")
	# New window size is the actual display size; Enter is not shortcut-emitted.
	root.size = DESK
	await _frames(5)
	menu.hud.trials.grab_focus()
	await _key(KEY_ENTER)
	await _frames(5)
	_check(_is_trial(current_scene), "desktop keyboard entry still works")
	game = current_scene
	_check(not game.hud.layout.compact, "desktop restores expanded cockpit")
	await _key(KEY_ESCAPE)
	await _frames(5)
	_check(current_scene != game and not current_scene.match_started, "desktop keyboard return stays gated")
	_finish()

func _finish() -> void:
	_set_keys(Vector3.ZERO)
	for file in [path,lang_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("RM_COMPACT_PREVIEW_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)
