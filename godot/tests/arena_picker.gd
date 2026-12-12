extends SceneTree
## Native input against the shipped entry scene; no extra arena or preview camera.
const Language := preload("res://ui/interface_language.gd")
var checks := 0
var failures := 0
var media := OS.get_environment("RM_ARENA_CAPTURES")
var pref := "user://arena-picker-test-%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Language.prefs_path = pref
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames()
	var hud: CanvasLayer = game.hud
	var pick: VBoxContainer = hud.arena_picker
	var first: Button = pick.buttons[0]
	var tide: Button = pick.buttons[1]
	var arena_changes := [0]
	game.arena.layout_changed.connect(func(): arena_changes[0] += 1)
	_check(game.arena_id == &"pitwall" and first.button_pressed and not tide.button_pressed, "new launch keeps the original arenas selected")
	_check(pick.visible and pick.diagram.layout.id == &"pitwall" and pick.title.text == "Arena  /  Pitwall Court", "ready briefing shows actual default blueprint")
	_check(hud.timer_label.text == "07:00" and game.score == [0, 0] and not game.running, "briefing does not advance while reading the selection")
	_check(root.get_camera_3d() == game.camera_rig.get_node("Camera3D"), "preview uses no second gameplay camera")
	await _capture("pitwall-ready")

	var target := _center(tide)
	await _finger(3, target, true)
	await _finger(3, target, false, true)
	_check(game.arena_id == &"pitwall" and arena_changes[0] == 0, "canceled touch does not change arena")
	await _finger(3, target, true)
	await _drag(3, target + Vector2(0, 150), Vector2(0, 150))
	await _finger(3, target + Vector2(0, 150), false)
	_check(game.arena_id == &"pitwall" and arena_changes[0] == 0, "dragged touch does not change arena")
	await _tap(tide)
	_check(game.arena_id == &"tide_lock" and arena_changes[0] == 1 and not game.running, "raw tap loads actual second arena once and stays ready")
	_check(tide.button_pressed and not first.button_pressed and pick.title.text == "Arena  /  Tide Lock", "selected styling and text identify second arena")
	_check(pick.diagram.layout.cover == game.arena.layout.cover and pick.diagram.layout.zones == game.arena.layout.zones, "preview exactly reflects real colliders and objective locations")
	_check(game.robots[0].global_position == game.arena.layout.spawns[0] and hud.field_index.text.ends_with("02"), "actual 3D deck and HUD both switched")
	_check(hud.timer_label.text == "07:00" and game.score == [0, 0] and not game.opponent_winding_up, "arena change does not advance play")
	if DisplayServer.get_name() != "headless":
		_check(game.arena.has_node("ArenaSurface/StillWater") and game.get_node("VisualPresentation/FieldGraphics").has_node("TideLockWayfinding"), "both authored water deck and floor markings exist in the live renderer")
	await _capture("tide-ready")

	await _tap(tide)
	_check(tide.button_pressed and arena_changes[0] == 1, "same selected tap does not rebuild or unselect field")
	await _tap(hud.standard)
	_check(not game.practice_mode and not game.match_started, "pace can be changed independently of arena")
	first.grab_focus()
	await _key(KEY_ENTER)
	_check(game.arena_id == &"pitwall" and not game.practice_mode and first.button_pressed and arena_changes[0] == 2, "keyboard Enter selects focused original, preserving pace")
	_check(not game.running and not game._mouse_fire, "arena keyboard activation never fires or starts match")
	if DisplayServer.get_name() != "headless":
		_check(not game.arena.has_node("ArenaSurface/StillWater") and game.get_node("VisualPresentation/FieldGraphics").has_node("CourtMarkings"), "return removes every Tide Lock decoration, restores original court")
	await _tap(tide)
	await _tap(hud.resume)
	_check(game.running and game.arena_id == &"tide_lock" and not pick.visible, "Start plays selected field and removes picker from gameplay")
	var before_angle: float = game.camera_rig.yaw
	await _key(KEY_Q)
	_check(not is_equal_approx(float(game.camera_rig.yaw), before_angle), "second field keeps the same native camera orbit")
	await _capture("tide-live")
	await _tap(hud.controls)
	_check(not game.running and game.match_started and not pick.visible, "paused match cannot select another arena")
	await _tap(hud.restart)
	await _tap(hud.resume)
	_check(not game.match_started and pick.visible and game.arena_id == &"tide_lock" and tide.button_pressed, "confirmed restart returns to ready on selected field")

	# Locale uses the existing shared preference and re-renders schematic copy.
	hud.scroll.scroll_vertical = ceili(hud.scroll.get_v_scroll_bar().max_value)
	await _frames()
	await _tap(hud.language)
	_check(not hud.english and pick.title.text == "赛场  /  潮汐闸", "shared language button translates current arena")
	_check(pick.subtitle.text.contains("旁通道") and tide.text.ends_with("潮汐闸"), "translated brief identifies the route and button")
	hud.scroll.scroll_vertical = 0
	root.size = Vector2i(640, 360)
	await _frames(4)
	_check(hud.scroll.get_v_scroll_bar().visible and pick.visible, "compact ready menu can scroll instead of clipping the choice")
	var scroller: Rect2 = hud.scroll.get_global_rect()
	var swipe := Vector2(scroller.get_center().x, scroller.end.y - 10.0)
	# Font fallback and UI scale can line-wrap the introduction differently
	# in editor and export. Aim the gesture at the real target, within this
	# viewport, not a desktop-specific magic displacement.
	var reveal_to := maxf(first.get_global_rect().end.y, tide.get_global_rect().end.y)
	var drag_distance := clampf(ceilf(reveal_to - scroller.end.y + 18.0), 26.0, scroller.size.y - 20.0)
	var displacement := Vector2(0, -drag_distance)
	var old_scroll: int = hud.scroll.scroll_vertical
	await _finger(6, swipe, true)
	await _drag(6, swipe + displacement, displacement)
	await _finger(6, swipe + displacement, false)
	_check(hud.scroll.scroll_vertical > old_scroll and game.arena_id == &"tide_lock", "real compact swipe reveals arenas without switching")
	_check(scroller.encloses(first.get_global_rect()) and scroller.encloses(tide.get_global_rect()), "both compact touch targets are fully visible after swipe")
	_check(first.size.y >= 48 and tide.size.y >= 48 and first.size.x >= 80 and tide.size.x >= 80, "both choices retain large touch targets")
	await _capture("tide-compact-cn")
	await _tap(first, 6)
	_check(game.arena_id == &"pitwall" and not game.match_started and pick.title.text.ends_with("标准赛场"), "raw compact touch applies original world and localized preview")
	_check(not Input.emulate_mouse_from_touch and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and game.camera_rig.touch_points.is_empty(), "picker never takes gameplay touch ownership or synthesizes a mouse action")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pref))
	print("GODOT_ARENA_PICKER_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("ARENA_PICKER: " + reason)

func _center(node: Control) -> Vector2:
	return node.get_global_transform_with_canvas() * (node.size * 0.5)

func _frames(n: int = 3) -> void:
	for frame in n:
		await process_frame

func _tap(node: Control, index := 3) -> void:
	var pos := _center(node)
	await _finger(index, pos, true)
	await _finger(index, pos, false)
	await _frames()

func _finger(index: int, pos: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = pos
	event.pressed = pressed
	event.canceled = canceled
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _drag(index: int, pos: Vector2, by: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	event.relative = by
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

func _capture(name: String) -> void:
	if media.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(media.path_join(name + ".png")) == OK, "actual rendered capture: " + name)
