extends SceneTree
## Native match input through the real viewport, not a mock stick controller.
const Main := preload("res://scenes/main.tscn")
const Prefs := preload("res://settings/touch_layout_preferences.gd")
var game: Node3D
var sticks: CanvasLayer
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("TOUCH_LAYOUT: " + reason)

func _frames(count := 3) -> void:
	for _i in count:
		await process_frame

func _center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

func _touch(index: int, at: Vector2, down: bool, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	e.canceled = canceled
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _drag(index: int, at: Vector2, delta: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	e.relative = delta
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap(control: Control, index: int) -> void:
	var at := _center(control)
	_touch(index, at, true)
	await _frames(1)
	_touch(index, at, false)
	await _frames()

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _capture(move_id: int, aim_id: int) -> Array[Vector2]:
	var m := _center(sticks.move_stick) + Vector2(53, 0)
	var a := _center(sticks.aim_stick) + Vector2(-53, 0)
	_touch(move_id, m, true)
	_touch(aim_id, a, true)
	return [m, a]

func _clear() -> bool:
	return sticks.move_stick.pointer == -1 and sticks.aim_stick.pointer == -1 and game._virtual_move == Vector2.ZERO and not game._virtual_fire and not game._has_virtual_aim

func _check_preferences() -> void:
	var path := "user://touch-layout-probe-%d.cfg" % OS.get_process_id()
	_check(Prefs.defaults() == {"left_handed": false} and Prefs.read(path) == Prefs.defaults() and not FileAccess.file_exists(path), "default stays stock and reading does not create a file")
	_check(Prefs.save({"left_handed": 1}, path) == ERR_INVALID_PARAMETER and Prefs.save({"left_handed": true, "other": true}, path) == ERR_INVALID_PARAMETER and not FileAccess.file_exists(path), "strict complete boolean draft only")
	var cfg := ConfigFile.new()
	cfg.set_value("unrelated", "keep", true)
	cfg.set_value(Prefs.SECTION, Prefs.KEY, "true")
	_check(cfg.save(path) == OK, "isolated fixture seeds a wrong type")
	var before := FileAccess.get_file_as_bytes(path)
	_check(Prefs.read(path) == Prefs.defaults() and FileAccess.get_file_as_bytes(path) == before, "wrong type falls back without rewriting")
	_check(Prefs.save({"left_handed": true}, path) == OK and Prefs.read(path).left_handed, "explicit Apply persists the exact selected layout")
	_check(cfg.load(path) == OK and cfg.get_value("unrelated", "keep"), "atomically replaced config retains unrelated data")
	_check(Prefs.save(Prefs.defaults(), path) == OK and not Prefs.read(path).left_handed, "explicit default restoration persists")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _run() -> void:
	OS.set_environment("RM_FORCE_TOUCH", "1")
	_check_preferences()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	game = Main.instantiate()
	root.add_child(game)
	current_scene = game
	sticks = game.get_node("TouchControls")
	await _frames(5)
	_check(sticks.is_left_handed() == Prefs.read().left_handed, "native scene binds the loaded local preference")
	sticks.apply_left_handed(false)
	_check(not sticks.visible and not game.running and _clear(), "ready control geometry is present but accepts no gameplay touch")
	var stock_move: Vector2 = sticks.move_stick.position
	var stock_aim: Vector2 = sticks.aim_stick.position
	_check(stock_move.x == 20.0 and stock_aim.x > 1000.0 and stock_aim.y == stock_move.y, "stock move-left and aim-right layout remains unchanged")
	await _tap(game.hud.resume, 7)
	_check(game.running and sticks.visible and not Input.emulate_mouse_from_touch, "ordinary touch Start activates the native controls without mouse emulation")
	var old := _capture(1, 2)
	await _frames()
	var stock_axis: Vector2 = game._virtual_move
	var stock_aim_axis: Vector2 = sticks.aim_stick.vector
	_check(sticks.move_stick.pointer == 1 and sticks.aim_stick.pointer == 2 and stock_axis.x > 0.0 and stock_aim_axis.x < 0.0 and game._virtual_fire, "two real stock pointers exclusively own movement and aim+fire")
	_key(KEY_SPACE, true)
	await _frames(1)
	_check(game._keyboard_fire, "actual keyboard fire starts independently of touch")
	sticks.apply_left_handed(true)
	_check(sticks.is_left_handed() and sticks.move_stick.position == stock_aim and sticks.aim_stick.position == stock_move, "only the two placements swap, scale and roles stay intact")
	_check(_clear() and game._keyboard_fire, "swapping releases old contact, cached aim and fire without clearing keyboard")
	_key(KEY_SPACE, false)
	_drag(1, old[0] + Vector2(10, 0), Vector2(10, 0))
	_drag(2, old[1] + Vector2(-10, 0), Vector2(-10, 0))
	await _frames()
	_check(_clear() and not game._keyboard_fire and game.camera_rig.touch_points.is_empty(), "stale drags cannot reassign actions or start camera ownership")
	_touch(1, old[0], false)
	_touch(2, old[1], false)
	await _frames()

	var mirrored := _capture(1, 2)
	await _frames()
	_check(mirrored[0].x > mirrored[1].x and sticks.move_stick.pointer == 1 and sticks.aim_stick.pointer == 2, "released IDs can capture correct mirrored pads")
	_check(game._virtual_move.is_equal_approx(stock_axis) and sticks.aim_stick.vector.is_equal_approx(stock_aim_axis) and game._virtual_fire, "mirroring never reflects input axes or swaps action semantics")
	sticks.apply_left_handed(true)
	_check(sticks.move_stick.pointer == 1 and sticks.aim_stick.pointer == 2, "reapplying current layout does not interrupt intended held gestures")
	var map: Control = game.hud.field_guide
	_check(map.trigger.is_visible_in_tree(), "normal viewport offers the real optional field guide")
	await _tap(map.trigger, 3)
	_check(map.expanded and sticks.move_stick.pointer == 1 and sticks.aim_stick.pointer == 2 and game.camera_rig.touch_points.is_empty(), "separate minimap tap does not steal either current gameplay finger")
	_touch(2, Vector2(800, 460), false, true)
	await _frames()
	_check(sticks.aim_stick.pointer == -1 and not game._virtual_fire and sticks.move_stick.pointer == 1 and game._virtual_move.length() > 0.0, "off-control cancellation stops only its own action even with map open")
	_touch(1, Vector2(800, 450), false)
	await _frames()
	_check(sticks.move_stick.pointer == -1 and game._virtual_move == Vector2.ZERO, "off-control release cannot stick movement after map toggle")
	await _tap(map.trigger, 3)

	mirrored = _capture(1, 2)
	await _frames()
	await _tap(game.hud.controls, 3)
	_check(not game.running and not sticks.visible and _clear(), "real pause menu stops both mirrored pads and cached aim")
	_touch(1, mirrored[0], false)
	_touch(2, mirrored[1], false)
	await _tap(game.hud.resume, 3)
	_check(game.running and sticks.is_left_handed() and _clear(), "resuming retains layout but does not restore stale contacts")
	mirrored = _capture(1, 2)
	await _frames()
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames()
	_check(not game.running and _clear(), "focus loss clears both mirrored pointers")
	_touch(1, mirrored[0], false)
	_touch(2, mirrored[1], false)
	game.set_running(true)
	await _frames()

	mirrored = _capture(1, 2)
	await _frames()
	root.size = Vector2i(640, 360)
	await _frames(5)
	_check(_clear() and sticks.is_left_handed() and sticks.move_stick.position.x > sticks.aim_stick.position.x, "compact resize cancels pre-resize input and retains orientation")
	var board := root.get_visible_rect()
	_check(board.encloses(sticks.aim_stick.get_global_rect()) and board.encloses(sticks.move_stick.get_global_rect()) and not sticks.aim_stick.get_global_rect().intersects(sticks.move_stick.get_global_rect()), "both compact touch rectangles are onscreen and disjoint")
	_touch(1, mirrored[0], false)
	_touch(2, mirrored[1], false)
	await _frames()
	mirrored = _capture(1, 2)
	await _frames()
	_check(sticks.move_stick.pointer == 1 and sticks.aim_stick.pointer == 2 and game._virtual_move.length_squared() > 0.0 and game._virtual_fire, "both exact mirrored pads remain playable at 640x360")
	game.reset_match()
	await _frames()
	_check(not game.running and _clear() and sticks.is_left_handed(), "match reset keeps the layout but clears every old hold")
	_touch(1, mirrored[0], false)
	_touch(2, mirrored[1], false)
	game.start_match()
	await _frames()
	mirrored = _capture(1, 2)
	await _frames()
	var departing := sticks
	_check(change_scene_to_packed(Main) == OK, "native scene transition accepted")
	await _frames(6)
	game = current_scene
	sticks = game.get_node("TouchControls")
	_check(not is_instance_valid(departing) and not game.running and _clear() and sticks.is_left_handed() == Prefs.read().left_handed, "scene replacement frees holders and reloads only the saved preference")
	_touch(1, mirrored[0], false)
	_touch(2, mirrored[1], false)
	await _frames()
	_check(not game.running and _clear() and not Input.emulate_mouse_from_touch, "stale release cannot affect the new ready scene")
	game.free()
	await process_frame
	print("GODOT_TOUCH_LAYOUT_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
