extends SceneTree
## The real paused Controls Desk and playable match use one local staged
## preference. Run without a graphics output for logic, or set the capture dir.
const Prefs := preload("res://settings/touch_layout_preferences.gd")
const CameraPrefs := preload("res://settings/camera_preferences.gd")
const Language := preload("res://ui/interface_language.gd")
var shots := OS.get_environment("RM_TOUCH_LAYOUT_CAPTURES")
var _fixture := "user://touch-layout-ui-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
var _checks := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.set_environment("RM_FORCE_TOUCH", "1")
	Language.prefs_path = "user://touch-layout-language-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	_check(Language.select(true) == OK, "fixed isolated English fixture")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(6)
	game.match_audio.set_preferences(true, 0)
	var hud: CanvasLayer = game.hud
	var desk: PanelContainer = hud.control_desk
	var sticks: CanvasLayer = game.get_node("TouchControls")
	desk.touch_prefs_path = _fixture
	var camera_before: Dictionary = game.camera_rig.view_preferences()
	_check(not sticks.is_left_handed() and not FileAccess.file_exists(_fixture), "fresh profile is unchanged and never writes on its own")
	await _tap(hud.resume)
	_check(game.running and _order(sticks, false), "initial playable view has original Move-left and Aim-right placement")
	await _open_map(hud)
	_check(_safe(hud, sticks), "normal standard placement stays clear of map and reserved controls")
	await _capture("wide-standard")

	root.size = Vector2i(640, 360)
	await _frames(6)
	await _open_map(hud)
	var standard_left: Rect2 = sticks.move_stick.get_global_rect()
	var standard_right: Rect2 = sticks.aim_stick.get_global_rect()
	_check(_order(sticks, false) and _safe(hud, sticks) and hud.field_guide.diagram.visible, "640×360 standard touch stays clear of the open minimap")
	await _capture("compact-standard")

	await _tap(hud.controls)
	_check(not game.running and not sticks.visible and not hud.field_guide.visible, "pause hides both gameplay controls and field guide")
	await _open_desk(hud)
	_check(desk.active_page == &"guide" and desk.touch_chooser.visible, "touch choice is in the existing Input Guide")
	_check(desk.scroll.get_global_rect().encloses(desk.touch_standard.get_global_rect()) and desk.scroll.get_global_rect().encloses(desk.touch_mirrored.get_global_rect()), "both placement choices are full touch targets immediately at 640×360")
	_check(desk.touch_standard.button_pressed and not desk.touch_mirrored.button_pressed and desk.apply_button.disabled, "standard is selected without an unapplied change")
	await _tap(desk.touch_mirrored)
	_check(desk.touch_draft.left_handed and not sticks.is_left_handed() and not FileAccess.file_exists(_fixture), "mirrored choice is an unsaved preview")
	_check(desk.touch_summary.text == "Move right · Aim + Fire left" and not desk.apply_button.disabled and desk.feedback.text.contains("not saved"), "explicit roles and Apply state")
	_check(desk.scroll.get_global_rect().encloses(desk.touch_summary.get_global_rect()), "the role pairing is readable without scrolling in landscape")
	await _capture("compact-choice-en")
	await _tap(desk.camera_tab)
	_check(desk.apply_button.disabled and desk.feedback.text.contains("Another tab") and game.camera_rig.view_preferences() == camera_before, "touch draft does not leak into camera apply")
	await _tap(desk.help_tab)
	_check(desk.touch_mirrored.button_pressed and not desk.apply_button.disabled, "draft survives returning to the Input Guide tab")
	desk.touch_prefs_path = "user://missing-touch-ui-%d/settings.cfg" % OS.get_process_id()
	await _tap(desk.apply_button)
	_check(not sticks.is_left_handed() and desk.feedback.text.begins_with("Not saved") and not FileAccess.file_exists(_fixture), "failed storage cannot activate a layout change")
	desk.touch_prefs_path = _fixture
	await _tap(desk.apply_button)
	_check(sticks.is_left_handed() and Prefs.read(_fixture).left_handed and desk.feedback.text.begins_with("Saved") and desk.apply_button.disabled, "Apply saves and updates native placement")
	_check(game.camera_rig.view_preferences() == camera_before and not game.running and not sticks.visible, "apply does not start a match or alter camera prefs")
	await _tap(desk.back_button)
	_check(hud.guide.text.begins_with("Right pad to drive") and not game.running, "original match help now reflects only the applied roles")
	hud.scroll.ensure_control_visible(hud.resume)
	await _frames()
	await _tap(hud.resume)
	await _open_map(hud)
	_check(_order(sticks, true) and _safe(hud, sticks), "compact mirrored sticks and minimap have separate regions")
	_check(sticks.move_stick.get_global_rect() == standard_right and sticks.aim_stick.get_global_rect() == standard_left, "mirroring swaps the identical safe rectangles")
	await _capture("compact-mirrored")

	root.size = Vector2i(1440, 900)
	await _frames(6)
	await _open_map(hud)
	_check(_order(sticks, true) and _safe(hud, sticks), "wide mirrored view clears the minimap and other controls")
	await _capture("wide-mirrored")
	root.size = Vector2i(360, 640)
	await _frames(6)
	_check(_order(sticks, true) and _safe(hud, sticks), "portrait-sized diagnostic resize keeps the direction and safe placements without asserting phone rotation")
	root.size = Vector2i(640, 360)
	await _frames(6)

	await _tap(hud.controls)
	hud.scroll.ensure_control_visible(hud.language)
	await _frames()
	await _tap(hud.language)
	await _open_desk(hud)
	_check(not hud.english and desk.touch_standard.text == "标准布局" and desk.touch_mirrored.text == "左手布局" and desk.touch_mirrored.button_pressed, "Chinese view names and retains the applied choice")
	await _capture("compact-choice-zh")
	await _tap(desk.touch_standard)
	_check(desk.touch_draft.left_handed == false and sticks.is_left_handed(), "previewing a reversal does not change the live layout")
	await _tap(desk.back_button)
	_check(sticks.is_left_handed() and Prefs.read(_fixture).left_handed and not hud.control_desk_open, "discard preserves saved mirrored state")
	await _open_desk(hud)
	await _tap(desk.touch_standard)
	await _tap(desk.apply_button)
	_check(not sticks.is_left_handed() and not Prefs.read(_fixture).left_handed and desk.apply_button.disabled, "explicit Standard reverts and saves")
	_check(game.camera_rig.view_preferences() == camera_before and not Input.emulate_mouse_from_touch, "camera and original input path remain unchanged")
	for path in [_fixture, Language.prefs_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("GODOT_TOUCH_LAYOUT_DESK_%s checks=%d failures=%d" % ["OK" if _failed == 0 else "FAIL", _checks, _failed])
	quit(0 if _failed == 0 else 1)

func _frames(n := 2) -> void:
	for i in n:
		await process_frame

func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

func _tap(control: Control) -> void:
	var where := _center(control)
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 7
		event.position = where
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _frames()

func _open_desk(hud: CanvasLayer) -> void:
	hud.scroll.ensure_control_visible(hud.control_desk_button)
	await _frames(4)
	await _tap(hud.control_desk_button)
	await _tap(hud.control_desk.help_tab)
	await _frames(4)

func _open_map(hud: CanvasLayer) -> void:
	if hud.field_guide.visible and not hud.field_guide.expanded:
		await _tap(hud.field_guide.trigger)

func _order(sticks: CanvasLayer, mirrored: bool) -> bool:
	return (sticks.move_stick.position.x > sticks.aim_stick.position.x) == mirrored

func _safe(hud: CanvasLayer, sticks: CanvasLayer) -> bool:
	var bounds := root.get_visible_rect()
	var move: Rect2 = sticks.move_stick.get_global_rect()
	var aim: Rect2 = sticks.aim_stick.get_global_rect()
	if not bounds.encloses(move) or not bounds.encloses(aim) or move.intersects(aim):
		return false
	for control: Control in [hud.score_card, hud.controls, hud.field_guide.trigger, hud.field_guide.diagram]:
		if control.is_visible_in_tree() and (control.get_global_rect().intersects(move) or control.get_global_rect().intersects(aim)):
			return false
	return true

func _capture(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(shots.path_join(name + ".png")) == OK, "render " + name)

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error("TOUCH_LAYOUT_DESK: " + label)
