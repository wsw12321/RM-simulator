extends RefCounted
## Exercised by pitwall_qa on the real entry scene with shipped canvas stretch.
## Do not call ensure_control_visible, grab_focus, or press button signals here:
## this probe must detect controls that are in the tree but below the fold.
const Language := preload("res://ui/interface_language.gd")

func run(tree: SceneTree, check: Callable) -> void:
	var win := tree.root
	var old_size := win.size
	var old_prefs := Language.prefs_path
	Language.prefs_path = "user://first-view-%d.cfg" % OS.get_process_id()
	win.size = Vector2i(640, 360)
	for en: bool in [false, true]:
		Language.select(en)
		tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
		await _frames(tree)
		var game: Node = tree.current_scene
		var hud: CanvasLayer = game.hud
		var locale := "en" if en else "zh"
		check.call(not game.running and not game.match_started and hud.shade.visible, locale + ": fresh launch stays stopped")
		check.call(hud.scroll.scroll_vertical == 0 and hud.resume.has_focus(), locale + ": focus starts at the first action without scrolling")
		var clip := _pixels(win, hud.scroll).intersection(Rect2(Vector2.ZERO, Vector2(win.size)))
		for target: Button in [hud.resume, hud.trials, hud.control_desk_button]:
			var pixels := _pixels(win, target)
			check.call(target.is_visible_in_tree() and clip.grow(0.5).encloses(pixels), locale + ": " + target.name + " fully on the first page in physical pixels")
			check.call(pixels.size.x >= 44.0 and pixels.size.y >= 44.0, locale + ": " + target.name + " has a 44px touch target")
		check.call(not _pixels(win, hud.resume).intersects(_pixels(win, hud.trials)), locale + ": main launch actions do not overlap")
		await _capture(tree, locale + "-first-640")
		await _key(tree, KEY_TAB)
		check.call(hud.trials.has_focus(), locale + ": next Tab reaches trials without touching the scrollbar")
		await _key(tree, KEY_ENTER)
		check.call(tree.current_scene.scene_file_path == "res://scenes/driving_trials.tscn", locale + ": actual keyboard opens driving school")
		if tree.current_scene.scene_file_path == "res://scenes/driving_trials.tscn":
			await _key(tree, KEY_ESCAPE)
		if tree.current_scene.scene_file_path != "res://scenes/main.tscn":
			check.call(false, locale + ": school returns to the stopped launch screen")
			tree.change_scene_to_file("res://scenes/main.tscn")
			await _frames(tree)
		game = tree.current_scene
		hud = game.hud
		await _touch(tree, hud.control_desk_button)
		check.call(hud.control_desk_open and not game.running and not game.match_started, locale + ": raw touch opens settings, never starts play")
		await _key(tree, KEY_ESCAPE)
		check.call(not hud.control_desk_open and hud.control_desk_button.has_focus(), locale + ": closing settings restores the launch focus")
		await _touch(tree, hud.resume)
		check.call(game.match_started and game.running and not hud.shade.visible, locale + ": raw touch starts from the first page")
	tree.unload_current_scene()
	await _frames(tree)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Language.prefs_path))
	Language.prefs_path = old_prefs
	win.size = old_size
	await _frames(tree)

func _pixels(win: Window, node: Control) -> Rect2:
	return (win.get_final_transform() * node.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, node.size)

func _touch(tree: SceneTree, target: Control) -> void:
	# Local viewport coordinates, through native GUI routing, no mouse emulation.
	var point := target.get_global_transform_with_canvas() * (target.size * 0.5)
	for down in [true, false]:
		var evt := InputEventScreenTouch.new()
		evt.index = 6
		evt.position = point
		evt.pressed = down
		tree.root.push_input(evt, true)
		await _frames(tree)

func _key(tree: SceneTree, code: Key) -> void:
	for down in [true, false]:
		var evt := InputEventKey.new()
		evt.keycode = code
		evt.physical_keycode = code
		evt.pressed = down
		tree.root.push_input(evt, true)
		await _frames(tree)

func _frames(tree: SceneTree) -> void:
	for n in 4:
		await tree.process_frame

func _capture(tree: SceneTree, stem: String) -> void:
	var output := OS.get_environment("RM_HUD_CAPTURE_DIR")
	if not output.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		tree.root.get_texture().get_image().save_png(output.path_join(stem + ".png"))
