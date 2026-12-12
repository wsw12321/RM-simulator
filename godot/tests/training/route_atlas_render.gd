extends "res://tests/training/free_practice_render.gd"
## Actual briefing + viewport input. No direct opening/closing or game state edits.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("ROUTE_ATLAS_RENDER needs a graphical display")
		quit(2)
		return
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = Vector2i(640,360)
	var menu := Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(6)
	await _tap_screen(menu.hud.trials)
	await _frames(6)
	if current_scene.scene_file_path != "res://scenes/driving_trials.tscn":
		_check(false, "trial entry reachable")
		_done()
		return
	var game: Node3D = current_scene
	var hud: CanvasLayer = game.hud
	var atlas: Control = hud.atlas
	game.records = Records.new(path)
	hud.touch_row.show()
	await _frames(4)
	for i in 4:
		var ready_rect := Rect2(Vector2.ZERO,root.size)
		_check(game.course_index == i and ready_rect.encloses(_screen_rect(hud.map_button)) and _screen_rect(hud.map_button).size.y >= 44, "ready chart entry is accessible")
		_check(ready_rect.encloses(_screen_rect(hud.start_button)) and _screen_rect(hud.map_button).position.x >= _screen_rect(hud.start_button).end.x, "Start keeps its own unobstructed hit target")
		await _tap_screen(hud.map_button)
		await _frames(4)
		_check(atlas.visible and atlas.course.id == game.course.id and atlas.leg == 0 and atlas.chart.course.gates == game.course.gates, "chart follows selected course, starts at first leg")
		_check(atlas.title.text == hud.course_picker.name_label.text and not hud.start_button.is_visible_in_tree() and not hud.touch_pad.is_visible_in_tree(), "modal has correct localized title; no input below it")
		for button in [atlas.next_button,atlas.prev_button,atlas.close_button,atlas.practice_button]:
			var r := _screen_rect(button)
			_check(r.size.x >= 43.9 and r.size.y >= 43.9 and ready_rect.encloses(r), "course %d %s within chart / target: %s" % [i,button.name,r])
		var size_px := _screen_rect(atlas.chart).size
		_check(size_px.y >= 150 and size_px.x >= 400, "chart has an actual visible plot")
		await _key(KEY_LEFT)
		_check(atlas.leg == game.course.gates.size()-1 and atlas.detail.text.contains("终点"), "previous wraps to exact finish gate")
		await _tap_screen(atlas.next_button)
		_check(atlas.leg == 0 and atlas.detail.text.contains("起点"), "native touch wraps to start")
		if i==3:
			for step in 3:
				await _key(KEY_RIGHT)
			_check(atlas.leg == 3 and atlas.detail.text == "03  →  04", "first crossing direction")
			await _capture("atlas-compact-zh-leg04")
			var palette_one := await _cross_ink(atlas, game.course)
			_check(palette_one.x > 0.25 and palette_one.y < 0.01, "first crossing leg is inked in the actual framebuffer")
			var convert: Transform2D = root.get_final_transform() * atlas.chart.get_global_transform_with_canvas()
			var gate_px: Vector2 = convert * atlas.chart.field_to_sheet(game.course.gates[8])
			await _finger(0,gate_px,true)
			await _finger(0,gate_px,false)
			await _frames(3)
			_check(atlas.leg == 8 and atlas.detail.text == "08  →  09", "second crossing direction")
			await _capture("atlas-compact-zh-leg09")
			var palette_two := await _cross_ink(atlas, game.course)
			_check(palette_two.x < 0.01 and palette_two.y > 0.25, "second crossing reverses the highlighted pixels")
		await _key(KEY_P)
		await _key(KEY_R)
		_check(atlas.visible and game.state.phase == State.Phase.READY and game.state.next_gate == 0 and game.state.elapsed == 0, "chart inspection is read-only")
		if i%2==0:
			await _key(KEY_ESCAPE)
		else:
			await _tap_screen(atlas.close_button)
		await _frames(3)
		_check(not atlas.visible and hud.touch_pad.is_visible_in_tree() and hud.map_button.has_focus() and game.state.phase == State.Phase.READY, "Escape/Close restores READY and map focus")
		if i<3:
			await _tap_screen(hud.course_picker.next)
	await _tap_screen(hud.language_button)
	await _tap_screen(game.practice_controls.button)
	hud.map_button.grab_focus()
	await _key(KEY_ENTER)
	await _frames(4)
	_check(Language.english and game.free_practice and atlas.visible and atlas.title.text == "04 / CROSSOVER", "focused Enter opens English free practice atlas, not practice")
	_check(atlas.next_button.has_focus() and atlas.detail.text.begins_with("Start"), "modal focus starts on next leg")
	await _key(KEY_TAB)
	_check(atlas.practice_button.has_focus() and atlas.practice_button.text == "Practice from here", "Tab exposes the new practice action with English copy")
	await _key(KEY_TAB)
	_check(atlas.close_button.has_focus(), "Tab stays within dialog and reaches Close")
	await _key(KEY_TAB)
	_check(atlas.prev_button.has_focus(), "Tab cycles through only visible controls")
	root.size = Vector2i(568,320)
	await _frames(6)
	_check(Rect2(Vector2.ZERO, root.size).encloses(_screen_rect(atlas.practice_button)) and _screen_rect(atlas.chart).size.y >= 135, "narrow layout keeps the practice action and chart visible")
	root.size = Vector2i(1280,800)
	await _frames(7)
	_check(Rect2(Vector2.ZERO, root.size).encloses(_screen_rect(atlas.card)) and _screen_rect(atlas.chart).size.y > 250, "resizing an open atlas preserves desktop map")
	await _key(KEY_RIGHT)
	await _capture("atlas-desktop-en")
	await _key(KEY_ESCAPE)
	await _tap_screen(hud.start_button)
	_check(game.state.phase == State.Phase.RUNNING and not hud.map_button.is_visible_in_tree() and hud.recover_button.is_visible_in_tree(), "free practice starts only from explicit Start and restores Recover")
	await _tap_screen(hud.back)
	await _frames(6)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.match_started, "return to stopped briefing")
	_check(not FileAccess.file_exists(path), "preview and an abandoned practice created no course record")
	_done()

func _cross_ink(atlas: Control, course: Dictionary) -> Vector2:
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var tr_chart: Transform2D = root.get_final_transform() * atlas.chart.get_global_transform_with_canvas()
	var values := Vector2.ZERO
	for i in [0,1]:
		var leg := 3 if i == 0 else 8
		var sample: Vector3 = course.gates[leg-1].lerp(course.gates[leg],0.28)
		var xy: Vector2 = tr_chart * atlas.chart.field_to_sheet(sample)
		var color := frame.get_pixelv(Vector2i(xy.round()))
		values[i] = color.r - color.b
	return values

func _done() -> void:
	for file in [path,lang_path]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("ROUTE_ATLAS_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)
