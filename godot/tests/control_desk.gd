extends SceneTree
## Actual viewport keyboard, mouse and raw touch with normal defaults preserved.
const Pref := preload("res://settings/camera_preferences.gd")
const Language := preload("res://ui/interface_language.gd")
var captures := OS.get_environment("RM_CONTROL_CAPTURES")
var path := "user://settings-probe-%d.cfg" % OS.get_process_id()
var locale_path := "user://settings-probe-locale-%d.cfg" % OS.get_process_id()
var checks := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Language.prefs_path = locale_path
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(4)
	var hud: CanvasLayer = game.hud
	var desk: PanelContainer = hud.control_desk
	var camera: Node3D = game.camera_rig
	camera.apply_view_preferences(Pref.defaults())
	desk.prefs_path = path
	_check(_text(hud.team_columns[0], "YOU") and _text(hud.team_columns[1], "CPU"), "team roles do not depend on color")
	await _tap(hud.control_desk_button)
	_check(hud.control_desk_open and not hud.menu.visible and not game.running and not game.match_started and game.elapsed == 0.0, "raw entry keeps the stopped match")
	_check(root.get_visible_rect().encloses(desk.get_global_rect()) and root.gui_get_focus_owner() == desk.back_button, "wide desk fits with safe initial focus")
	_check(desk.speed.text == "100%" and desk.apply_button.disabled and not FileAccess.file_exists(path), "no auto-write or change on open")
	await _capture("control-camera-en")
	await _tap(desk.help_tab)
	_check(desk.help_page.visible and _text(desk.help_page, "Mouse & keyboard") and _text(desk.help_page, "Touch"), "native Input guide separates both modes")
	_check(_text(desk.help_page, "RED-01 is your unit."), "guide explicitly identifies player team")
	await _capture("control-guide-en")
	_check(desk.gamepad_card.visible and not game.gamepad_enabled, "desktop controller starts off")
	_check(await _reveal(desk.scroll, desk.gamepad_toggle), "scroll reaches controller opt-in")
	await _tap(desk.gamepad_toggle)
	_check(game.gamepad_enabled and desk.gamepad_toggle.text.ends_with("On") and not FileAccess.file_exists(path), "session toggle is explicit and does not write profile")
	await _tap(desk.gamepad_toggle)
	_check(not game.gamepad_enabled, "controller can be reversed before play")
	desk.camera_tab.grab_focus()
	await _key(KEY_ENTER)
	_check(desk.view_page.visible and not desk.help_page.visible, "focused keyboard action switches settings tab")
	var where := _center(desk.faster)
	await _finger(where, true)
	await _finger(where, false, true)
	_check(desk.speed.text == "100%" and desk.apply_button.disabled, "canceled touch does not change draft")
	await _tap(desk.faster)
	for toggle: Button in [desk.invert_x, desk.invert_y, desk.motion]:
		await _reveal(desk.scroll, toggle)
		await _tap(toggle)
	var edited := {"invert_x": true, "invert_y": true, "sensitivity_percent": 125, "reduced_motion": true}
	_check(desk.draft == edited and desk.back_button.text == "Discard changes", "changes stay staged")
	_check(camera.view_preferences() == Pref.defaults() and not FileAccess.file_exists(path), "draft leaves runtime and disk untouched")
	desk.prefs_path = "user://settings-absent-%d/profile.cfg" % OS.get_process_id()
	await _tap(desk.apply_button)
	_check(camera.view_preferences() == Pref.defaults() and desk.feedback.text.begins_with("Not saved"), "failed save is explicit and leaves live camera unchanged")
	desk.prefs_path = path
	await _tap(desk.apply_button)
	_check(camera.view_preferences() == edited and Pref.read(path) == edited and desk.feedback.text == "Saved on this device.", "Apply saves and activates one coherent snapshot")
	var before := FileAccess.get_file_as_bytes(path)
	await _reveal(desk.scroll, desk.invert_x)
	await _tap(desk.invert_x)
	await _key(KEY_ESCAPE)
	_check(not hud.control_desk_open and hud.menu.visible and root.gui_get_focus_owner() == hud.control_desk_button, "Escape closes only this desk and restores focus")
	_check(not game.match_started and camera.view_preferences() == edited and FileAccess.get_file_as_bytes(path) == before, "Escape loses draft only")
	hud.scroll.ensure_control_visible(hud.resume)
	await _frames()
	await _tap(hud.resume)
	_check(game.running, "normal Start works after settings")
	var p := Vector2(465, 440)
	var yaw_before: float = camera.yaw
	var pitch_before: float = camera.pitch
	await _mouse_look(p, Vector2(12, 8))
	_check(is_equal_approx(camera.yaw, yaw_before + 4.8) and is_equal_approx(camera.pitch, pitch_before + 3.2), "real mouse inversion and sensitivity affect both axes")
	_check(is_equal_approx(camera._shown_yaw, camera.yaw) and is_equal_approx(camera._shown_pitch, camera.pitch), "reduced easing directly updates rendered view")
	yaw_before = camera.yaw
	await _finger(p, true)
	await _drag(p + Vector2(6, 5), Vector2(6, 5))
	await _finger(p + Vector2(6, 5), false)
	_check(is_equal_approx(camera.yaw, yaw_before + 2.4) and camera.touch_points.is_empty() and not game._mouse_fire, "raw touch uses same setting and releases without firing")
	await _tap(hud.controls)
	_check(not game.running and game.match_started, "game paused through normal Menu")
	var elapsed: float = game.elapsed
	hud.scroll.scroll_vertical = ceili(hud.scroll.get_v_scroll_bar().max_value)
	await _frames()
	await _tap(hud.language)
	_check(not hud.english and _text(hud.team_columns[0], "玩家") and _text(hud.team_columns[1], "电脑"), "roles and language update together")
	hud.scroll.ensure_control_visible(hud.control_desk_button)
	await _frames()
	await _tap(hud.control_desk_button)
	root.size = Vector2i(640, 360)
	await _frames(5)
	_check(hud.control_desk_open and root.get_visible_rect().encloses(desk.get_global_rect()), "640x360 desk fits")
	_check(root.get_visible_rect().encloses(desk.apply_button.get_global_rect()) and root.get_visible_rect().encloses(desk.back_button.get_global_rect()), "sticky touch actions fully visible")
	_check(desk.apply_button.size.y >= 48 and desk.back_button.size.y >= 48 and desk.camera_tab.text == "镜头设置", "large localized targets")
	_check(desk.scroll.get_v_scroll_bar().visible and desk.speed.text == "125%", "compact body scrolls and saved setting is shown")
	await _capture("control-camera-compact-cn")
	var revealed := await _reveal(desk.scroll, desk.defaults_button)
	_check(revealed and desk.scroll.scroll_vertical > 0, "actual raw swipe reaches lower complete target")
	await _tap(desk.defaults_button)
	_check(desk.draft == Pref.defaults() and camera.view_preferences() == edited and FileAccess.get_file_as_bytes(path) == before, "restore is staged until Apply")
	await _tap(desk.apply_button)
	_check(camera.view_preferences() == Pref.defaults() and Pref.read(path) == Pref.defaults() and desk.feedback.text == "已保存在本机。", "compact Apply restores settings with Chinese save confirmation")
	await _tap(desk.help_tab)
	_check(_text(desk.help_page, "键盘和鼠标") and _text(desk.help_page, "触屏"), "compact guide is translated")
	await _capture("control-guide-compact-cn")
	root.size = Vector2i(420, 235)
	await _frames(5)
	_check(root.get_visible_rect().encloses(desk.apply_button.get_global_rect()) and root.get_visible_rect().encloses(desk.back_button.get_global_rect()), "dense landscape preserves both complete actions")
	await _tap(desk.back_button)
	_check(not game.running and game.elapsed == elapsed and not hud.control_desk_open and hud.shade.visible, "Touch Back does not resume or restart")
	_check(not Input.emulate_mouse_from_touch and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), "underlying input policy unchanged")
	for f in [path, locale_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	print("GODOT_CONTROL_DESK_%s checks=%d failures=%d" % ["OK" if errors == 0 else "FAIL", checks, errors])
	quit(0 if errors == 0 else 1)

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("CONTROL_DESK: " + label)

func _reveal(s: ScrollContainer, target: Control) -> bool:
	for attempt in 5:
		var viewport := s.get_global_rect()
		var bounds := target.get_global_rect()
		if viewport.encloses(bounds):
			return true
		var movement := bounds.end.y - viewport.end.y + 10.0 if bounds.end.y > viewport.end.y else bounds.position.y - viewport.position.y - 10.0
		var distance := clampf(absf(movement), 18.0, viewport.size.y - 25.0)
		var point := Vector2(viewport.get_center().x, viewport.end.y - 11.0 if movement > 0.0 else viewport.position.y + 11.0)
		var by := Vector2(0, -signf(movement) * distance)
		await _finger(point, true)
		await _drag(point + by, by)
		await _finger(point + by, false)
		await _frames()
	return s.get_global_rect().encloses(target.get_global_rect())

func _capture(name: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(captures.path_join(name + ".png")) == OK, "rendered " + name)

func _text(node: Node, value: String) -> bool:
	if node is Label and node.is_visible_in_tree() and node.text.contains(value):
		return true
	for child in node.get_children():
		if _text(child, value):
			return true
	return false

func _frames(n: int = 2) -> void:
	for f in n:
		await process_frame

func _input_and_wait(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _center(b: Control) -> Vector2:
	return b.get_global_transform_with_canvas() * (b.size * 0.5)

func _tap(b: Button) -> void:
	var p := _center(b)
	await _finger(p, true)
	await _finger(p, false)
	await _frames()

func _finger(p: Vector2, down: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.position = p
	event.pressed = down
	event.canceled = canceled
	await _input_and_wait(event)

func _drag(p: Vector2, by: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 3
	event.position = p
	event.relative = by
	await _input_and_wait(event)

func _right(p: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = p
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = down
	await _input_and_wait(event)

func _mouse_look(p: Vector2, by: Vector2) -> void:
	await _right(p, true)
	var move := InputEventMouseMotion.new()
	move.position = p + by
	move.relative = by
	await _input_and_wait(move)
	await _right(p + by, false)

func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		await _input_and_wait(event)
