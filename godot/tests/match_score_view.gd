extends RefCounted
## Shipped entry scene with the real window transform, not a mocked HUD.
const Language := preload("res://ui/interface_language.gd")

func run(tree: SceneTree, check: Callable) -> void:
	var win := tree.root
	var original := win.size
	var pref := Language.prefs_path
	var had_touch := OS.has_environment("RM_FORCE_TOUCH")
	var touch_value := OS.get_environment("RM_FORCE_TOUCH")
	OS.set_environment("RM_FORCE_TOUCH", "1")
	Language.prefs_path = "user://match-score-view-%d.cfg" % OS.get_process_id()
	for en: bool in [false, true]:
		Language.select(en)
		win.size = Vector2i(640, 360)
		tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
		await _frames(tree)
		var game: Node = tree.current_scene
		var hud: CanvasLayer = game.hud
		var role: Label = hud.team_columns[0].find_child("TeamRole", true, false)
		var tag := "en: " if en else "zh: "
		check.call(not game.match_started and hud.phase_label.text == ("READY" if en else "待开始"), tag + "ready is stopped and labeled")
		var ready := _rect(win, hud.score_card)
		await _tap(tree, hud.resume)
		check.call(game.running and hud.phase_label.text == ("LIVE" if en else "进行中"), tag + "real touch starts play")
		var live := _rect(win, hud.score_card)
		var overlap := _covered_floor(win, game, live)
		check.call(live.size.y <= 72.0 and live.end.y <= 79.0, tag + "live scoreboard does not cover the upper third")
		check.call(absf(live.size.y - ready.size.y) <= 1.0, tag + "compact score does not add a row at live start")
		check.call(overlap < 1.0, tag + "default camera's projected court is unobstructed by the board")
		print("MATCH_SCORE_VIEW ", tag, "rect=", live, " floor_overlap=", overlap)
		game.set_physics_process(false)
		game.set("score", [17, 8])
		game.set("elapsed", 64.0)
		game.robots[0].take_damage(23, Vector3.ZERO)
		hud.refresh()
		await _frames(tree)
		check.call(hud.scores[0].text == "17" and hud.scores[1].text == "8" and hud.timer_label.text == "05:56", tag + "scores and clock show the match snapshot")
		check.call(hud.health[0].value == 77 and hud.conditions[0].text == "77 HP", tag + "HP remains visible as a bar and value")
		check.call(hud.unit_names[0].text == ("RED" if en else "红方") and hud.unit_names[1].text == ("BLUE" if en else "蓝方"), tag + "teams are identified without color")
		check.call(hud.zone_labels[0].visible and hud.zone_labels[0].text.contains("Scoring" if en else "计分中"), tag + "zone status retains native text")
		for label: Label in [hud.phase_label, hud.timer_label, hud.conditions[0], hud.zone_labels[0], hud.zone_labels[1]]:
			check.call(_rect(win, hud.score_card).grow(0.5).encloses(_rect(win, label)), tag + "wholly visible: " + label.text)
		_safety(tree, game, check, tag)
		await _capture(tree, "score-live-" + ("en" if en else "zh"))
		var camera: Node3D = game.camera_rig
		var yaw: float = camera.yaw
		var p := _point(hud.score_card)
		await _finger(tree, 16, p, true)
		check.call(camera.touch_points.has(16), tag + "scoreboard passes raw touch through to camera")
		var drag := InputEventScreenDrag.new()
		drag.index = 16
		drag.position = p + Vector2(42, 6)
		drag.relative = Vector2(42, 6)
		win.push_input(drag, true)
		await _frames(tree)
		await _finger(tree, 16, drag.position, false)
		check.call(camera.yaw != yaw and camera.touch_points.is_empty(), tag + "normal orbit and release")
		yaw = camera.yaw
		win.size = Vector2i(1280, 800)
		await _frames(tree)
		check.call(role.is_visible_in_tree() and hud.brand.visible, tag + "desktop restores station and team roles")
		check.call(game.running and is_equal_approx(yaw, camera.yaw) and hud.conditions[0].text == "77 HP", tag + "live resize preserves match state and orbit")
		await _capture(tree, "score-desktop-" + ("en" if en else "zh"))
		win.size = Vector2i(400, 270)
		await _frames(tree)
		check.call(not role.visible and _rect(win, hud.score_card).size.y < 96.0, tag + "narrow status layout stays bounded")
		_safety(tree, game, check, tag + "400x270: ")
		await _tap(tree, hud.controls)
		check.call(not game.running and hud.shade.visible and hud.phase_label.text == ("PAUSED" if en else "暂停"), tag + "touch still pauses on narrow layout")
		await _capture(tree, "score-pause-" + ("en" if en else "zh"))
	tree.unload_current_scene()
	await _frames(tree)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Language.prefs_path))
	Language.prefs_path = pref
	if had_touch:
		OS.set_environment("RM_FORCE_TOUCH", touch_value)
	else:
		OS.unset_environment("RM_FORCE_TOUCH")
	win.size = original
	await _frames(tree)

func _safety(tree: SceneTree, game: Node, check: Callable, tag: String) -> void:
	var win := tree.root
	var hud: CanvasLayer = game.hud
	var bounds := Rect2(Vector2.ZERO, Vector2(win.size)).grow(0.5)
	var menu := _rect(win, hud.controls)
	var card := _rect(win, hud.score_card)
	var touch: CanvasLayer = game.get_node("TouchControls")
	var move := _rect(win, touch.move_stick)
	var aim := _rect(win, touch.aim_stick)
	check.call(menu.size.x >= 44.0 and menu.size.y >= 44.0 and bounds.encloses(menu), tag + "pause target stays large and on screen")
	check.call(bounds.encloses(card) and bounds.encloses(move) and bounds.encloses(aim), tag + "score and joystick rectangles stay in view")
	check.call(not move.intersects(aim) and not card.intersects(move) and not card.intersects(aim) and not menu.intersects(move) and not menu.intersects(aim), tag + "score/menu do not overlap large stick areas")

func _covered_floor(win: Window, game: Node, overlay: Rect2) -> float:
	var camera := win.get_camera_3d()
	var half: Vector2 = game.arena.layout.field_size * 0.5
	var court := PackedVector2Array()
	for corner in [Vector3(-half.x, 0, -half.y), Vector3(half.x, 0, -half.y), Vector3(half.x, 0, half.y), Vector3(-half.x, 0, half.y)]:
		court.append(win.get_final_transform() * camera.unproject_position(corner))
	var box := PackedVector2Array([overlay.position, Vector2(overlay.end.x, overlay.position.y), overlay.end, Vector2(overlay.position.x, overlay.end.y)])
	var area := 0.0
	for piece: PackedVector2Array in Geometry2D.intersect_polygons(court, box):
		var twice := 0.0
		for i in piece.size():
			twice += piece[i].cross(piece[(i + 1) % piece.size()])
		area += absf(twice) * 0.5
	return area

func _rect(win: Window, node: Control) -> Rect2:
	return (win.get_final_transform() * node.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, node.size)

func _point(node: Control) -> Vector2:
	return node.get_global_transform_with_canvas() * (node.size * 0.5)

func _tap(tree: SceneTree, node: Button) -> void:
	var p := _point(node)
	await _finger(tree, 7, p, true)
	await _finger(tree, 7, p, false)

func _finger(tree: SceneTree, id: int, p: Vector2, pressed: bool) -> void:
	var evt := InputEventScreenTouch.new()
	evt.index = id
	evt.position = p
	evt.pressed = pressed
	tree.root.push_input(evt, true)
	await _frames(tree)

func _frames(tree: SceneTree) -> void:
	for n in 4:
		await tree.process_frame

func _capture(tree: SceneTree, stem: String) -> void:
	var out := OS.get_environment("RM_HUD_CAPTURE_DIR")
	if not out.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png(out.path_join(stem + ".png"))
