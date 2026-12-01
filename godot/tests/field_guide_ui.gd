extends SceneTree
## Real native scene, raw touch, keyboard and projected match state. Graphics
## captures are optional; the functional test also runs with the dummy server.
const Language := preload("res://ui/interface_language.gd")
const ViewPreferences := preload("res://settings/camera_preferences.gd")
var _out := OS.get_environment("RM_FIELD_GUIDE_CAPTURES")
var _checks := 0
var _failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	OS.set_environment("RM_FORCE_TOUCH", "1")
	Language.prefs_path = "user://field-guide-ui-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(5)
	game.match_audio.set_preferences(true, 0)
	var hud: CanvasLayer = game.hud
	var rig: Node3D = game.camera_rig
	var guide: Control = hud.field_guide
	var touch: CanvasLayer = game.get_node("TouchControls")
	_check(not guide.visible and not guide.expanded, "guide does not appear on the ready desk")
	await _key(KEY_M)
	_check(not guide.expanded, "keyboard cannot open the guide before the match")
	await _tap(hud.resume)
	_check(game.running and guide.visible and not guide.expanded and not guide.diagram.visible, "live starts with one collapsed guide button")
	_check(guide.model.units.is_empty() and not guide.is_physics_processing(), "collapsed guide has no live sample or per-tick work")
	await _capture("pitwall-wide-collapsed")

	root.size = Vector2i(640, 360)
	await _frames(6)
	_check(guide.trigger.visible and guide.trigger.get_global_rect().size.y >= 48.0, "compact guide toggle remains a full touch target")
	var trigger_rect: Rect2 = guide.trigger.get_global_rect()
	_check(root.get_visible_rect().encloses(trigger_rect) and not trigger_rect.intersects(hud.score_card.get_global_rect()), "collapsed guide stays clear of scoreboard and screen edges")
	await _tap(guide.trigger)
	await _frames(4)
	_check(guide.expanded and guide.diagram.visible and guide.is_physics_processing(), "one raw tap opens active diagram")
	_check(guide.model.units.size() == 2 and guide.model.heading.length() > 0.9 and not game._mouse_fire and rig.touch_points.is_empty(), "physics panel shows visible markers and actual heading without fire or orbit from its button")
	var diagram_rect: Rect2 = guide.diagram.get_global_rect()
	_check(root.get_visible_rect().encloses(diagram_rect) and not diagram_rect.intersects(hud.score_card.get_global_rect()), "expanded diagram fits alongside scoreboard")
	_check(not diagram_rect.intersects(touch.move_stick.get_global_rect()) and not diagram_rect.intersects(touch.aim_stick.get_global_rect()), "expanded compact diagram never hides touch sticks")
	_check(guide.mouse_filter == Control.MOUSE_FILTER_IGNORE and guide.diagram.mouse_filter == Control.MOUSE_FILTER_IGNORE and guide.trigger.focus_mode == Control.FOCUS_NONE, "only button owns input; decorative diagram is click-through and cannot retain Space")
	await _capture("pitwall-compact-en")

	var base_heading: Vector2 = guide.model.heading
	var cover: Array = guide.model.cover.duplicate()
	await _key(KEY_Q)
	await _frames(10)
	_check(base_heading.distance_to(guide.model.heading) > 0.05 and cover == guide.model.cover, "camera key changes arrow, never the fixed map geometry")
	await _capture("pitwall-compact-orbited")
	var at := _center(guide.diagram)
	var yaw_before: float = rig.yaw
	_touch(9, at, true)
	await _frames()
	_check(rig.touch_points.has(9), "a new field gesture can start through the drawing")
	_drag(9, at + Vector2(20, 0), Vector2(20, 0))
	await _frames()
	_touch(9, at + Vector2(20, 0), false)
	await _frames()
	_check(not is_equal_approx(yaw_before, rig.yaw) and rig.touch_points.is_empty(), "existing camera rotates through the diagram and releases normally")
	if guide.expanded:
		await _key(KEY_M)
	_check(guide.visible and not guide.expanded and guide.model.units.is_empty() and guide.model.heading.is_zero_approx(), "M collapses immediately with no cached contact or heading")
	await _key(KEY_M)
	await _frames(4)
	_check(guide.expanded and guide.model.heading.length() > 0.9, "M reopens with a fresh live sample")
	await _tap(hud.controls)
	_check(not game.running and not guide.visible and not guide.expanded and guide.model.units.is_empty(), "raw Match menu clears and hides the live guide")

	hud.scroll.scroll_vertical = ceili(hud.scroll.get_v_scroll_bar().max_value)
	await _frames(4)
	var language_pos := _center(hud.language)
	_check(hud.scroll.get_global_rect().has_point(language_pos), "compact language switch is reachable")
	await _tap(hud.language)
	_check(not hud.english and guide.trigger.text.begins_with("小地图"), "guide caption updates with the game language")
	game.reset_match()
	var chosen: bool = game.set_arena(&"tide_lock")
	await _frames(5)
	_check(chosen and guide.model.arena_id == &"tide_lock" and guide.model.cover.size() == 4 and not guide.visible, "arena swap replaces topology without revealing ready-state markers")
	var reduced := ViewPreferences.defaults()
	reduced.reduced_motion = true
	rig.apply_view_preferences(reduced)
	game.start_match()
	await _frames(4)
	await _tap(guide.trigger)
	await _frames(4)
	_check(guide.visible and guide.expanded and guide.diagram.heading_text == "视角", "compact Tide Lock displays Chinese heading and starts collapsed again")
	_check(guide.model.heading.length() > 0.9 and guide.model.units.size() == 2, "reduced motion uses current camera and visible units without independent animation")
	await _capture("tide-compact-zh")
	game._finish_match(0, "UI fixture final", &"time_limit")
	await _frames(4)
	_check(hud.results_open and not guide.visible and not guide.expanded and guide.model.units.is_empty() and not guide.is_physics_processing(), "final result immediately clears and hides the guide")
	game.reset_match()
	await _frames(4)
	_check(not guide.visible and not guide.expanded and not guide.is_physics_processing() and guide.model.units.is_empty(), "reset removes all live contacts")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Language.prefs_path))
	print("GODOT_FIELD_GUIDE_UI_%s checks=%d failures=%d" % ["OK" if _failed == 0 else "FAIL", _checks, _failed])
	quit(0 if _failed == 0 else 1)

func _frames(num := 2) -> void:
	for i in num:
		await process_frame

func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

func _tap(control: Control) -> void:
	var at := _center(control)
	_touch(7, at, true)
	await _frames()
	_touch(7, at, false)
	await _frames()

func _touch(index: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _drag(index: int, at: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	event.relative = relative
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _frames()

func _capture(name: String) -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(_out.path_join(name + ".png")) == OK, "render " + name)

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failed += 1
		push_error("FIELD_GUIDE_UI: " + label)
