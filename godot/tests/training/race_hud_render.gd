extends "res://tests/training/crossover_smoke.gd"
## Native viewport, production stretch and actual focus/touch routing.
## Run with a graphical Godot 4.3 display, optionally RM_HUD_CAPTURES=/path.
const COMPACT := Vector2i(640, 360)
const DESK := Vector2i(1280, 800)
var starts := 0
var brakes := 0
var dir := OS.get_environment("RM_HUD_CAPTURES")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("RACE_HUD_RENDER requires a graphical display")
		quit(2)
		return
	path = "user://hud-render-record-%d.cfg" % OS.get_process_id()
	lang_path = "user://hud-render-lang-%d.cfg" % OS.get_process_id()
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = COMPACT
	var menu := Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(5)
	menu.hud.trials.grab_focus()
	await _key(KEY_ENTER)
	await _frames(5)
	var game := current_scene
	if not _is_trial(game):
		_finish()
		return
	_bind_records(game)
	var hud: CanvasLayer = game.hud
	hud.touch_row.show()
	await _frames(4)
	hud.start_requested.connect(func(): starts += 1)
	hud.brake_button.held_changed.connect(func(value: bool):
		if value:
			brakes += 1)
	await _tap_physical(hud.course_picker.previous)
	_check(game.course.id == "crossover-v1", "window-space native tap to the fourth course")
	_check_compact(hud)
	await _capture_view("compact-zh-ready")
	await _tap_physical(hud.language_button)
	_check(Language.english and hud.course_picker.name_label.text == "04 / CROSSOVER", "live English keeps course")
	await _frames(4)
	_check_compact(hud)
	await _capture_view("compact-en-ready")

	# Focused Enter retains the ordinary single activation, then raw touch
	# pauses/resumes without touching the keyboard. Nothing calls start_run.
	hud.start_button.grab_focus()
	await _key(KEY_ENTER)
	_check(starts == 1 and game.state.phase == State.Phase.COUNTDOWN, "focused compact Start fires exactly once")
	await _running(game)
	await _tap_physical(hud.pause_button)
	_check(game.state.phase == State.Phase.PAUSED, "physical-screen native Pause hitbox")
	await _tap_physical(hud.pause_button)
	_check(game.state.phase == State.Phase.RUNNING, "physical-screen native Resume hitbox")
	var p := _rect(hud.touch_pad).get_center()
	var b := _rect(hud.brake_button).get_center()
	await _finger(0, p + Vector2(25, 0), true)
	await _finger(1, b, true)
	_check(game.touch_movement.x > 0.75 and absf(game.touch_movement.y) < 0.05 and hud.brake_held and brakes == 1, "transformed joystick + independent brake finger")
	await _finger(0, p + Vector2(25, 0), false)
	_check(game.touch_movement.is_zero_approx() and hud.brake_held, "releasing pad leaves only brake engaged")
	await _finger(1, b, false)
	_check(not hud.brake_held and hud.touch_pad.finger < 0, "brake release and pointer capture clear")
	await _tap_physical(hud.language_button)
	await _drive_keyboard(game)
	_check_finished(game, "compact-native")
	await _frames(5)
	var review: Control = hud.debrief
	var bounds := Rect2(Vector2.ZERO, COMPACT)
	_check(review.columns.vertical and bounds.encloses(_rect(review.panel)), "compact debrief fits, real stack not shrunk desktop")
	_check(_font_px(review.total_label) >= 32 and _font_px(review.record_label) >= 14, "debrief official time and rationale are readable physical type")
	for button in [review.close_button,review.retry_button]:
		_check(_rect(button).size.y >= 44 and bounds.encloses(_rect(button)), "always-visible debrief action: " + str(button.name))
	await _capture_view("compact-zh-debrief")
	await _key(KEY_END)
	await _frames()
	_check(_rect(review.scroll).encloses(_rect(review.split_rows.get_child(-1))), "last measured split reachable by keyboard")
	await _key(KEY_HOME)
	await _tap_physical(review.close_button)
	_check(not hud.debrief_open() and game.state.phase == State.Phase.FINISHED, "physical Close dismisses only result")
	await _tap_physical(hud.review_button)
	_check(hud.debrief_open(), "compact replay of same report via real button")
	await _tap_physical(review.retry_button)
	_check(not hud.debrief_open() and game.state.phase == State.Phase.COUNTDOWN, "actual Retry begins a fresh countdown")
	root.size = DESK
	hud.touch_row.hide()
	await _frames(8)
	await _tap_physical(hud.language_button)
	_check(Language.english and not hud.layout.compact and hud.hint.visible and hud.title.visible, "desktop restores full original reading order")
	_check(hud.course_picker.previous.text == "Previous course" and hud.restart_button.text.contains("Enter"), "desktop exposes full English control names and shortcuts")
	_check(_rect(hud.footer).end.y <= DESK.y + 1 and _rect(hud.footer).position.y > DESK.y * 0.60, "desktop footer stays anchored")
	await _capture_view("desktop-en-run")
	root.size = COMPACT
	await _frames(6)
	_check_compact(hud)
	_check(starts == 1 and game.state.phase != State.Phase.READY, "re-layout does not restart the run or duplicate callbacks")
	_finish()

func _rect(node: Control) -> Rect2:
	return (root.get_final_transform() * node.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, node.size)

func _font_px(node: Control) -> float:
	return node.get_theme_font_size("font_size") * (root.get_final_transform() * node.get_global_transform_with_canvas()).get_scale().y

func _check_compact(hud: CanvasLayer) -> void:
	var bounds := Rect2(Vector2.ZERO, COMPACT)
	_check(hud.layout.compact and hud.layout.rail.is_visible_in_tree(), "compact telemetry strip active")
	for node in [hud.timer_label,hud.detail_label,hud.best_label,hud.split_label,hud.course_picker.name_label]:
		_check(_font_px(node) >= 13.99 and bounds.encloses(_rect(node)), "readable unclipped telemetry: "+str(node.name))
	_check(_font_px(hud.timer_label) >= 21.99, "dominant race clock")
	for node in [hud.back,hud.language_button,hud.tutorial_button,hud.course_picker.previous,hud.course_picker.next,hud.ghost_button,hud.restart_button,hud.recover_button,hud.start_button,hud.pause_button]:
		if node.is_visible_in_tree():
			var r := _rect(node)
			_check(r.size.y >= 43.9 and r.size.x >= 43.9 and bounds.encloses(r), "visible >=44x44 native hit target: "+str(node.name))
	var brake: Button = hud.brake_button
	if hud.touch_row.visible:
		var style := brake.get_theme_stylebox("normal")
		var text_width := brake.get_theme_font("font").get_string_size(brake.text, HORIZONTAL_ALIGNMENT_LEFT, -1, brake.get_theme_font_size("font_size")).x
		_check(brake.size.x >= text_width + style.get_content_margin(SIDE_LEFT) + style.get_content_margin(SIDE_RIGHT), "Brake fits one line without splitting a word")
	var top := _rect(hud.top_margin)
	var bottom := _rect(hud.footer)
	_check(bottom.position.y - top.end.y >= 178 and bottom.size.y <= 92, "world remains open; controls fit a single row")
	if hud.touch_row.visible:
		for node in [hud.touch_pad,hud.brake_button]:
			var r := _rect(node)
			_check(bounds.encloses(r) and not r.intersects(top) and not r.intersects(bottom), "independent touch rect clears both bands")

func _tap_physical(button: Button) -> void:
	var center := _rect(button).get_center()
	await _finger(0, center, true)
	await _finger(0, center, false)
	await _frames(2)

func _capture_view(label: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.get_size() == root.size, "physical rendered frame: "+label)
	if not dir.is_empty():
		_check(image.save_png(dir.path_join(label + ".png")) == OK, "write raw capture: "+label)

func _finish() -> void:
	_set_keys(Vector3.ZERO)
	for file in [path,lang_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("DRIVING_HUD_RENDER_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
