extends "res://tests/training/route_atlas_render.gd"
## Actual match start → pause menu → selected route atlas → free practice.
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("VISUAL_ATLAS_PREVIEW needs a graphical display")
		quit(2)
		return
	Language.prefs_path = lang_path
	Language.select(false)
	root.size = Vector2i(640,360)
	var menu: Node3D = Main.instantiate()
	root.add_child(menu)
	current_scene = menu
	await _frames(6)
	_check(menu.hud.scroll.scroll_vertical == 0 and not menu.match_started, "compact Chinese cold start is idle")
	await _tap_screen(menu.hud.resume)
	_check(menu.running and menu.match_started and not menu.hud.shade.visible, "actual first-page touch starts the match")
	var floor_paint: ShaderMaterial
	for node in menu.arena.get_node("ArenaSurface").get_children():
		if node is MeshInstance3D and node.mesh is BoxMesh and node.material_override is ShaderMaterial:
			floor_paint = node.material_override
			break
	_check(floor_paint != null and floor_paint.shader.resource_path.ends_with("court_surface.gdshader"), "playing field has the real GPU coating")
	_check(menu.arena.find_children("*","StaticBody3D",true,false).size() == 8, "original collision body count")
	await _capture("combined-match-640-zh")
	await _key(KEY_ESCAPE)
	_check(not menu.running and menu.hud.shade.visible, "native pause opens control menu")
	menu.hud.trials.grab_focus()
	await _key(KEY_ENTER)
	await _frames(6)
	var game: Node3D = current_scene
	if game.scene_file_path != "res://scenes/driving_trials.tscn":
		_check(false,"pause menu must reach trials")
		_done()
		return
	var hud: CanvasLayer = game.hud
	var atlas: Control = hud.atlas
	var fixture := ConfigFile.new()
	fixture.set_value("crossover-v1","best_seconds",28.0)
	_check(fixture.save(path) == OK, "isolated timed record fixture")
	before = FileAccess.get_file_as_bytes(path)
	game.record_file = path
	game.records = Records.new(path)
	await _tap_screen(hud.course_picker.previous)
	_check(game.course.id == "crossover-v1" and game.state.phase == State.Phase.READY, "selected fourth course stays ready")
	await _tap_screen(hud.map_button)
	_check(atlas.visible and atlas.course.id == "crossover-v1" and not hud.start_button.is_visible_in_tree(), "course-specific atlas opens modally")
	for step in 3:
		await _tap_screen(atlas.next_button)
	_check(atlas.detail.text == "03  →  04", "Chinese atlas selects first crossover leg")
	await _capture("combined-atlas-640-zh")
	root.size = Vector2i(1280,800)
	await _frames(6)
	_check(Rect2(Vector2.ZERO,root.size).encloses(_screen_rect(atlas.card)), "same atlas fits actual desktop viewport")
	await _capture("combined-atlas-1280-zh")
	root.size = Vector2i(640,360)
	await _frames(6)
	await _tap_screen(atlas.close_button)
	_check(not atlas.visible and hud.map_button.has_focus() and game.state.phase == State.Phase.READY, "native Close restores ready controls without starting")
	await _tap_screen(hud.map_button)
	await _key(KEY_LEFT)
	_check(atlas.leg == 9 and atlas.practice_button.text == "练习此路段", "selected finish leg exposes the localized practice action")
	await _tap_screen(atlas.practice_button)
	_check(game.free_practice and game.state.phase == State.Phase.READY and not atlas.visible and game.state.next_gate == 9, "raw touch stages the selected leg without starting")
	_check(game.driver.position.distance_to(game.course.gates[8]) < 0.1 and not hud.timer_label.is_visible_in_tree() and hud.detail_label.text == "路段  00 / 01", "actual last checkpoint is the staged start with only one gate remaining")
	await _capture("combined-section-ready-640-zh")
	await _tap_screen(hud.start_button)
	_check(game.state.phase == State.Phase.RUNNING and game.state.elapsed == 0 and not hud.map_button.is_visible_in_tree(), "actual start enters untimed practice without a map overlay")
	await _drive_keyboard(game)
	_check_practice_finished(game, "selected finish leg on the native track")
	await _tap_screen(hud.back)
	await _frames(6)
	_check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.match_started, "native return opens stopped briefing")
	_check(FileAccess.get_file_as_bytes(path) == before, "inspection and practice preserve the timed record byte-for-byte")
	_done()

func _done() -> void:
	for file in [path,lang_path]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("VISUAL_ATLAS_PREVIEW_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL",checks,failures])
	quit(0 if failures == 0 else 1)
