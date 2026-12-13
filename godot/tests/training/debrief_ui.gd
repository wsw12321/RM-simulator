extends SceneTree
## Exercises the actual result overlay after driving through native checkpoint Areas.
const Scene := preload("res://scenes/driving_trials.tscn")
const State := preload("res://training/trial_state.gd")
const Language := preload("res://ui/interface_language.gd")
const Records := preload("res://training/trial_records.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
var checks := 0
var failures := 0
var path := "user://trial-review-ui-%d.cfg" % OS.get_process_id()
var lang_path := "user://trial-review-ui-lang-%d.cfg" % OS.get_process_id()
var capture_dir := OS.get_environment("RM_REVIEW_CAPTURES")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Language.prefs_path = lang_path
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var game: Node3D = Scene.instantiate()
	game.record_file = path
	root.add_child(game)
	current_scene = game
	var hud: CanvasLayer = game.hud
	var report_view: Control = hud.debrief
	await _frames()
	_check(not hud.debrief_open() and not hud.review_button.visible, "fresh timed course has no review")
	await _tap(hud.start_button)
	_check(game.state.phase == State.Phase.COUNTDOWN, "raw touch takes actual Start action")
	if not await _drive(game):
		_done()
		return
	await _frames()
	var first: Dictionary = game.finish_report
	_check(hud.debrief_open() and not hud.top_margin.visible and not hud.footer.visible, "native finish opens modal and takes inactive controls out of focus")
	_check(not hud.brake_held and not hud.touch_row.visible, "modal releases and hides steering controls")
	_check(root.get_visible_rect().encloses(report_view.panel.get_global_rect()), "wide first layout remains inside viewport")
	_check(report_view.title.text == "Run debrief" and report_view.course_label.text == "01 / FLOW", "presentation has course context")
	_check(report_view.total_label.text == _seconds(first.total_ms), "official time renders exact rounded milliseconds")
	_check(_labels_contain(report_view.panel, "No penalties."), "clean run reports no penalty")
	_check(_labels_contain(report_view.panel, "Gold ≤ 7.500 s") and _labels_contain(report_view.panel, "Silver ≤ 11.000 s"), "medal cutoff explanation matches Flow")
	_check(report_view.record_label.text == "First recorded time on this course.", "first run has explicit no-history result")
	_check(report_view.splits_label.text.contains("No earlier checkpoint times") and _labels_contain(report_view.split_rows, "—"), "first run makes no prior or delta claim")
	_check(report_view.split_rows.get_child_count() == 6, "table shows one header and five real gates")
	_check(root.gui_get_focus_owner() == report_view.close_button, "initial keyboard focus is the safe close action")
	await _capture("first")
	var stored := RecordFixture.snapshot(path)
	await _key(KEY_P)
	await _key(KEY_R)
	_check(game.state.phase == State.Phase.FINISHED and hud.debrief_open() and game.finish_report == first, "game shortcuts do not mutate reviewed result")
	await _key(KEY_ESCAPE)
	_check(is_instance_valid(game) and current_scene == game and not hud.debrief_open() and hud.review_button.visible, "Esc closes modal first, not the scene")
	_check(game.state.phase == State.Phase.FINISHED and RecordFixture.snapshot(path) == stored, "closing is read-only")
	await _tap(hud.review_button)
	_check(hud.debrief_open() and report_view.report == first, "raw tap reopens the same run without recomputation")
	await _key(KEY_ENTER)
	_check(not hud.debrief_open() and game.state.phase == State.Phase.FINISHED, "focused Enter closes once, does not restart")
	await _tap(hud.review_button)
	await _tap(report_view.retry_button)
	_check(not hud.debrief_open() and not hud.review_button.visible and game.finish_report.is_empty(), "Retry clears prior review")
	_check(game.state.phase == State.Phase.COUNTDOWN, "Retry begins exactly one new countdown")
	for frame in 240:
		if game.state.phase == State.Phase.RUNNING:
			break
		await physics_frame
	# An actual obstacle contact and recovery are added to the second result.
	game.test_input_enabled = true
	game.test_movement = Vector3.LEFT
	for frame in 180:
		await physics_frame
		if game.state.contacts > 0:
			break
	game.test_movement = Vector3.ZERO
	await _key(KEY_R)
	_check(game.state.contacts > 0 and game.state.recoveries == 1, "native obstacle and Recovery produce the tested penalties")
	if not await _drive(game):
		_done()
		return
	await _frames()
	var second: Dictionary = game.finish_report
	_check(hud.debrief_open() and second.penalty_ms >= 4000, "subsequent finish opens with real penalty data")
	_check(report_view.total_label.text == _seconds(second.total_ms), "second official time includes penalty")
	_check(_labels_contain(report_view.panel, "Contacts: %d (+%s)" % [second.contacts, _seconds(second.contact_penalty_ms)]) and _labels_contain(report_view.panel, "Recoveries: 1 (+3.000 s)"), "penalty categories show corresponding amounts")
	_check(_labels_contain(report_view.panel, "Before this run: " + _seconds(first.total_ms)) and report_view.record_label.text.contains("slower than your previous best"), "compares against pre-run best")
	_check(not report_view.splits_label.text.contains("No earlier") and _labels_contain(report_view.split_rows, "behind"), "real split deltas have text as well as color")
	await _capture("comparison")

	root.size = Vector2i(640, 360)
	await _frames()
	_check(report_view.columns.vertical and root.get_visible_rect().encloses(report_view.panel.get_global_rect()), "compact report stacks inside landscape viewport")
	_check(report_view.close_button.size.y >= 48 and report_view.retry_button.size.y >= 48, "compact actions keep large touch hit areas")
	_check(root.get_visible_rect().encloses(report_view.retry_button.get_global_rect()), "compact retry stays within visible viewport")
	await _key(KEY_PAGEDOWN)
	_check(report_view.scroll.scroll_vertical > 0, "Page Down moves report without firing a game action")
	await _key(KEY_HOME)
	_check(report_view.scroll.scroll_vertical == 0, "Home scrolls back to the start")
	var content: Rect2 = report_view.scroll.get_global_rect()
	var from := Vector2(content.get_center().x, content.end.y - 12.0)
	await _finger(from, true)
	for i in range(1, 5):
		await _drag(from - Vector2(0, 30 * i), Vector2(0, -30))
	await _finger(from - Vector2(0, 120), false)
	_check(report_view.scroll.scroll_vertical > 32, "real ScreenDrag scrolls with emulated buttons still enabled")
	var retry_at: Vector2 = report_view.retry_button.get_global_rect().get_center()
	await _finger(from, true)
	await _drag(retry_at, retry_at - from)
	await _finger(retry_at, false)
	_check(hud.debrief_open() and game.state.phase == State.Phase.FINISHED, "scroll gesture released over Retry never starts run")
	await _finger(retry_at, true)
	await _finger(retry_at, false, true)
	_check(hud.debrief_open() and game.state.phase == State.Phase.FINISHED, "canceled Retry tap never starts run")
	await _key(KEY_END)
	var last_row: Control = report_view.split_rows.get_child(-1)
	_check(report_view.scroll.get_global_rect().encloses(last_row.get_global_rect()), "last split reachable in compact keyboard scroll")
	await _capture("compact-splits")
	await _tap(report_view.close_button)
	_check(not hud.debrief_open() and game.state.phase == State.Phase.FINISHED, "raw compact close stops only review")
	root.size = Vector2i(1280, 800)
	await _frames()
	await _tap(hud.language_button)
	await _tap(hud.review_button)
	await _frames()
	_check(report_view.title.text == "赛后复盘" and report_view.course_label.text == "01 / 流线", "reopen respects current interface language")
	_check(report_view.total_label.text.ends_with(" 秒") and report_view.record_label.text.begins_with("比原个人纪录慢"), "time units and record rationale are localized")
	_check(report_view.scroll.scroll_vertical == 0, "reopen starts at official time")
	await _capture("comparison-cn")

	await _key(KEY_ESCAPE)
	await _tap(hud.course_picker.next)
	await _tap(hud.start_button)
	var other := Records.new(path)
	_check(other.consider("switchback-v1", 1.0).saved, "another record reader writes a faster result during countdown")
	if not await _drive(game):
		_done()
		return
	await _frames()
	var superseded: Dictionary = game.finish_report
	_check(superseded.record_status == "FIRST" and superseded.previous_best_ms == -1 and superseded.save_status == "SUPERSEDED" and not superseded.personal_best, "the debrief keeps its departure baseline without claiming a new best")
	_check(report_view.record_label.text == "本轮期间已保存相同或更快的成绩。" and Records.new(path).best("switchback-v1") == 1.0, "localized message explains which result stayed saved")
	await _key(KEY_ESCAPE)
	await _tap(hud.back)
	await _frames(5)
	_check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main.tscn", "completed report exits through native main-scene change")
	_check(not Input.emulate_mouse_from_touch and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "result round trip restores match input")
	_check(not current_scene.match_started and not current_scene.running, "main round trip remains in safe briefing")
	_check(roundi(Records.new(path).best("flow-v1") * 1000.0) == first.total_ms, "review interactions did not modify the stored best")
	_done()

func _drive(game: Node3D) -> bool:
	for frame in 240:
		if game.state.phase == State.Phase.RUNNING:
			break
		await physics_frame
	game.test_input_enabled = true
	for frame in 1800:
		if game.state.phase != State.Phase.RUNNING:
			break
		var target: Vector3 = game.course.gates[game.state.next_gate]
		var to_goal: Vector3 = target - game.driver.global_position
		to_goal.y = 0.0
		game.test_movement = (to_goal * 1.5).limit_length(1.0)
		await physics_frame
	game.test_movement = Vector3.ZERO
	var done: bool = game.state.phase == State.Phase.FINISHED and not game.finish_report.is_empty()
	_check(done, "drove all real checkpoint triggers and completed")
	return done

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("DEBRIEF_UI: " + reason)

func _frames(count: int = 3) -> void:
	for frame in count:
		await process_frame

func _capture(suffix: String) -> void:
	if capture_dir.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(capture_dir.path_join("debrief-%s.png" % suffix)) == OK, "native capture " + suffix)

func _tap(button: Button) -> void:
	var pos := button.get_global_rect().get_center()
	await _finger(pos, true)
	await _finger(pos, false)
	await _frames()

func _finger(pos: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = pos
	event.pressed = pressed
	event.canceled = canceled
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _drag(pos: Vector2, rel: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = pos
	event.relative = rel
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await process_frame

func _labels_contain(node: Node, expected: String) -> bool:
	if node is Label and node.text.contains(expected):
		return true
	for child in node.get_children():
		if _labels_contain(child, expected):
			return true
	return false

func _seconds(ms: int) -> String:
	return "%0.3f s" % (ms / 1000.0)

func _done() -> void:
	RecordFixture.remove(path)
	DirAccess.remove_absolute(lang_path)
	print("DRIVING_DEBRIEF_UI_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
