extends "res://tests/training/free_practice_smoke.gd"
## Real production canvas and raw window-coordinate input, not a layout mock.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("FREE_PRACTICE_RENDER requires a graphical display")
		quit(2)
		return
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = Vector2i(640, 360)
	var menu := Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(5)
	menu.hud.trials.grab_focus()
	await _key(KEY_ENTER)
	await _frames(5)
	var game: Node3D = current_scene
	game.record_file = path
	game.records = Records.new(path)
	before = RecordFixture.snapshot(path)
	var hud: CanvasLayer = game.hud
	hud.touch_row.show()
	await _frames(5)
	await _tap_screen(game.practice_controls.button)
	_check(game.free_practice and game.state.phase == State.Phase.READY, "physical screen touch selects practice without starting")
	await _frames(5)
	_check_mode(game)
	await _capture("640-zh")
	await _tap_screen(hud.language_button)
	await _frames(5)
	_check_mode(game)
	await _capture("640-en")
	await _tap_screen(hud.start_button)
	_check(game.state.phase == State.Phase.RUNNING, "physical compact start enters untimed native driving")
	await _tap_screen(hud.pause_button)
	_check(game.state.phase == State.Phase.PAUSED and game.state.elapsed == 0, "compact native pause does not advance a clock")
	await _tap_screen(hud.pause_button)
	root.size = Vector2i(1280, 800)
	await _frames(8)
	_check_mode(game)
	await _capture("1280-en")
	root.size = Vector2i(640, 360)
	await _frames(8)
	_check_mode(game)
	_check(game.state.phase == State.Phase.RUNNING and game.state.elapsed == 0, "resizing retains started mode without time")
	await _tap_screen(hud.back)
	await _frames(5)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn", "physical back exits practice")
	_check(RecordFixture.snapshot(path) == before, "native practice leaves record storage untouched")
	_done()

func _screen_rect(node: Control) -> Rect2:
	return (root.get_final_transform() * node.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, node.size)

func _tap_screen(node: Control) -> void:
	var point := _screen_rect(node).get_center()
	await _finger(0, point, true)
	await _finger(0, point, false)
	await _frames(3)

func _check_mode(game: Node3D) -> void:
	var hud: CanvasLayer = game.hud
	var bounds := Rect2(Vector2.ZERO, root.size)
	for node in [game.practice_controls.button, hud.course_picker, hud.back, hud.language_button]:
		_check(node.is_visible_in_tree() and bounds.encloses(_screen_rect(node)), "mode/navigation visible: " + str(node.name))
	_check(not hud.timer_label.visible and not hud.best_label.visible and not hud.split_label.visible and not hud.ghost_button.visible, "no timed elements reappear after language/resize")
	_check(hud.detail_label.text.contains("00 /"), "untimed gate progress remains readable")
