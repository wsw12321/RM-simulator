extends SceneTree
## Tests the shipped entry, both actual finish sources, genuine viewport events,
## and a stopped return without overwriting the immutable final snapshot.
const Lang := preload("res://ui/interface_language.gd")
const MAX_TIME := 420.0
var checks := 0
var failures := 0
var locale_path := "user://match-result-probe-%d.cfg" % OS.get_process_id()
var captures := OS.get_environment("RM_RESULT_CAPTURES")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Lang.prefs_path = locale_path
	Lang.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(4)
	var hud: CanvasLayer = game.hud
	var result: PanelContainer = hud.result_panel
	_check(not hud.results_open and not result.is_visible_in_tree() and not hud.review_result.visible, "fresh stopped briefing has no fabricated result")
	var notifications := [0]
	game.match_result_changed.connect(func(): notifications[0] += 1)
	_check(game.set_arena(&"tide_lock"), "choose a real second arena for report identity")
	await _tap(hud.resume)
	_check(game.running and not result.is_visible_in_tree(), "active round has no result")
	await _near_timeout(game, 37, 21)
	_check(game.match_finished and not game.running and hud.results_open and notifications[0] == 1, "natural clock expiry opens a single end panel")
	_check(result.title.text == "Red wins" and result.reason_label.text.contains("higher score"), "time-limit win explains the actual rule")
	_check(result.snapshot == game.match_result and result.team_scores[0].text == "37" and result.team_scores[1].text == "21", "panel reads exact final scores from sealed snapshot")
	_check(result.time_value.text == "07:00.000" and result.field_value.text == "Tide Lock", "elapsed time is not confused with remaining time")
	_check(result.team_roles[0].text.begins_with("YOU") and result.team_roles[1].text.begins_with("CPU"), "both roles named, red explicitly player")
	_check(not hud.menu.visible and root.gui_get_focus_owner() == result.back_button, "result takes focus on safe Back")
	await _capture("timeout-en")
	var finished_scores: Dictionary = game.match_result
	await _key(KEY_ESCAPE)
	_check(not hud.results_open and hud.shade.visible and hud.menu.visible and not game.running, "Escape returns to the stopped race desk only")
	_check(hud.review_result.visible and hud.trials.visible and hud.garage.visible and hud.control_desk_button.visible, "result does not hide existing mode routes")
	_check(root.gui_get_focus_owner() == hud.review_result and game.match_result == finished_scores, "reopen focus and match data retained")
	hud.scroll.ensure_control_visible(hud.language)
	await _frames()
	await _tap(hud.language)
	_check(not hud.english, "switch locale through preserved race desk")
	hud.scroll.ensure_control_visible(hud.review_result)
	await _frames()
	await _tap(hud.review_result)
	_check(result.title.text == "红方获胜" and result.score_caption.text == "最终比分" and result.time_label.text == "实际用时", "reopen translated, no re-simulation")
	_check(game.match_result == finished_scores and notifications[0] == 1, "viewing and language never change the completed result")
	await _tap(result.restart_button)
	_check(not game.match_started and not game.running and game.match_result.is_empty() and game.arena_id == &"tide_lock", "rematch resets to stopped same-arena briefing")
	_check(not hud.results_open and hud.timer_label.text == "07:00" and notifications[0] == 2, "result clears when a new round is prepared")

	root.size = Vector2i(640, 360)
	await _frames(5)
	hud.scroll.ensure_control_visible(hud.resume)
	await _frames()
	await _tap(hud.resume)
	_check(game.running, "compact briefing can deliberately start again")
	await _near_timeout(game, 45, 45)
	_check(hud.results_open and game.winner_team == -1 and result.title.text == "平局" and result.reason_label.text == "时间到，双方同分。", "equal time-limit scores are a clearly explained draw")
	_check(root.get_visible_rect().encloses(result.get_global_rect()), "640x360 result panel is fully fitted")
	for action: Button in [result.back_button, result.restart_button]:
		_check(action.size.y >= 48 and root.get_visible_rect().encloses(action.get_global_rect()), "compact touch action is fully visible")
	_check(result.team_scores[0].text == "45" and result.team_scores[1].text == "45" and result.time_value.text == "07:00.000", "compact draw contains exact scores and elapsed")
	await _capture("draw-compact-cn")
	var target := _center(result.restart_button)
	await _finger(target, true)
	await _finger(target, false, true)
	_check(hud.results_open and game.match_finished, "canceled touch does not reset")
	await _finger(target, true)
	await _drag(target - Vector2(0, 75), Vector2(0, -75))
	await _finger(target - Vector2(0, 75), false)
	_check(hud.results_open and game.match_finished, "dragging out does not reset")
	await _key(KEY_ENTER)
	_check(not hud.results_open and game.match_finished and hud.menu.visible, "safe initial Enter is Back, not rematch")
	hud.scroll.ensure_control_visible(hud.review_result)
	await _frames()
	await _tap(hud.review_result)
	_check(hud.results_open and result.title.text == "平局", "compact raw touch can reopen exact same draw")
	await _tap(result.restart_button)
	hud.scroll.ensure_control_visible(hud.resume)
	await _frames()
	await _tap(hud.resume)
	_check(game.running, "third round started only after explicit input")

	# Native HP signal wins for BLUE despite a higher RED score.
	game._score_progress = [87.0, 31.0]
	game.score = [87, 31]
	game.elapsed = 2.789
	game.robots[0].take_damage(100, game.robots[0].global_position)
	await _frames(4)
	_check(hud.results_open and game.match_result.reason == &"disabled" and game.winner_team == 1 and result.title.text == "蓝方获胜", "real unit disabled event overrides the higher score")
	_check(result.reason_label.text.begins_with("RED-01") and result.reason_label.text.contains("不按分数") and result.team_health[0].text == "耐久 0", "result shows true disabled unit and actual zero HP")
	_check(result.team_scores[0].text == "87" and result.team_scores[1].text == "31" and result.time_value.text == "00:02.789", "score is shown accurately but not falsely used as the cause")
	await _capture("disabled-compact-cn")
	root.size = Vector2i(420, 235)
	await _frames(5)
	_check(result.scroll.get_v_scroll_bar().visible and root.get_visible_rect().encloses(result.back_button.get_global_rect()), "dense landscape keeps back accessible while details scroll")
	await _key(KEY_PAGEDOWN)
	_check(result.scroll.scroll_vertical > 0 and game.match_finished, "keyboard can reach lower data in a dense viewport")
	await _tap(result.back_button)
	_check(game.match_finished and not game.running and not hud.results_open and not Input.emulate_mouse_from_touch and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "return keeps finished state and preserves input policy")
	game.reset_match()
	game.set_arena(&"pitwall")
	await _frames(4)
	_check(not game.running and game.match_result.is_empty() and not hud.results_open, "immediate reset and arena change keeps a stopped briefing")
	_check(game.find_children("UnitSkin", "", true, false).size() == 2, "only the two live actor skins survive the immediate rebuild")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(locale_path))
	print("GODOT_MATCH_RESULT_UI_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _near_timeout(game: Node3D, red: int, blue: int) -> void:
	# Seed clock and score counters to test the real next physics step, rather
	# than run seven minutes with private inputs or fabricate a result object.
	game._score_progress = [float(red), float(blue)]
	game.score = [red, blue]
	game.elapsed = MAX_TIME - 0.004
	for frame in 10:
		if game.match_finished:
			break
		await physics_frame
	await _frames(4)

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MATCH_RESULT_UI: " + message)

func _capture(name: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(captures.path_join(name + ".png")) == OK, "rendered " + name)

func _center(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)

func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame

func _tap(button: Button) -> void:
	var p := _center(button)
	await _finger(p, true)
	await _finger(p, false)
	await _frames()

func _input_event(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _finger(p: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.position = p
	event.pressed = down
	event.canceled = canceled
	await _input_event(event)

func _drag(p: Vector2, by: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 3
	event.position = p
	event.relative = by
	await _input_event(event)

func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		await _input_event(event)
