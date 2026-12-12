extends SceneTree
## Actual scene transitions and pointer routing. Persistence uses only private
## test files, even if this script is run from a regular player's editor.
const Profile := preload("res://garage/livery_profile.gd")
const Lang := preload("res://ui/interface_language.gd")
var checks := 0
var failures: Array[String] = []
var shots := OS.get_environment("RM_GARAGE_CAPTURES")
var fixture := "user://garage_qa_%d.cfg" % OS.get_process_id()
var language_fixture := "user://garage_qa_language_%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	_run.call_deferred()

func check(value: bool, why: String) -> void:
	checks += 1
	if not value:
		failures.append(why)
		push_error(why)

func _frames(n := 2) -> void:
	for i in n:
		await process_frame

func _click(btn: Control) -> void:
	var sc := btn.find_parent("CatalogueScroll") as ScrollContainer
	if sc:
		sc.ensure_control_visible(btn)
		await _frames(2)
	var p := btn.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = p
	root.push_input(motion, true)
	for pressed: bool in [true,false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		e.pressed = pressed
		root.push_input(e,true)
		await _frames()

func _tap(control: Control,index := 0) -> void:
	var scroll := control.find_parent("CatalogueScroll") as ScrollContainer
	if scroll:
		scroll.ensure_control_visible(control)
		await _frames()
	var at := control.get_global_transform_with_canvas() * (control.size*0.5)
	for down: bool in [true,false]:
		var event := InputEventScreenTouch.new()
		event.position = at
		event.index = index
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _frames()

func _drag(control: Control, change: Vector2, touch: bool) -> void:
	var p := control.get_global_rect().get_center()
	for pressed: bool in [true,false]:
		var event: InputEvent
		if touch:
			event = InputEventScreenTouch.new()
			event.index = 2
		else:
			event = InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
		event.position = p if pressed else p+change
		event.pressed = pressed
		root.push_input(event,true)
		await _frames(1)
		if pressed:
			var drag: InputEvent
			if touch:
				drag = InputEventScreenDrag.new()
				drag.index = 2
			else:
				drag = InputEventMouseMotion.new()
				drag.button_mask = MOUSE_BUTTON_MASK_LEFT
			drag.position = p+change
			drag.relative = change
			root.push_input(drag,true)
			await _frames(1)

func _capture(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	check(img != null and not img.is_empty(), "showroom screenshot must render")
	if img:
		check(img.save_png(shots.path_join(name+".png"))==OK, "capture failed")

func _run() -> void:
	Lang.prefs_path = language_fixture
	Lang.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280,800)
	change_scene_to_file("res://scenes/main.tscn")
	await _frames(4)
	check(current_scene.hud.shade.visible and current_scene.hud.garage.visible, "briefing lacks garage entry")
	await _tap(current_scene.hud.garage)
	await _frames(3)
	var g := current_scene
	check(g.scene_file_path.ends_with("livery_garage.tscn"), "actual button did not enter garage")
	if not g.scene_file_path.ends_with("livery_garage.tscn"):
		quit(1)
		return
	g.profile_path = fixture
	g.applied = "factory"
	g._select("factory")
	check(g.preview.skin.team == "red" and g.preview.skin.showroom, "preview must depict the actual red player skin")
	check(g.selected == "factory" and g.apply.disabled, "applied finish was not announced")
	await _capture("factory-studio")
	await _tap(g.samples[1])
	check(g.selected == "ivory" and g.preview.skin.livery_id == "ivory", "sample did not change actual preview skin")
	check(not FileAccess.file_exists(fixture) and not g.apply.disabled and g.back.text.contains("Discard"), "preview wrote the profile or hides discard")
	var yaw: float = g.preview.yaw
	await _drag(g.orbit,Vector2(68,13),false)
	check(not is_equal_approx(g.preview.yaw,yaw) and not g.orbit.mouse_drag, "mouse drag did not orbit and release")
	yaw = g.preview.yaw
	await _drag(g.orbit,Vector2(-25,-12),true)
	check(not is_equal_approx(g.preview.yaw,yaw) and g.orbit.pointer == -1, "native touch did not orbit and release")
	await _tap(g.home_view)
	check(is_equal_approx(g.preview.yaw,g.preview.START_YAW), "Reset view must restore default pose")
	var before: float = g.preview.distance
	await _click(g.zoom_in)
	check(g.preview.distance<before, "zoom control did not move camera")
	await _click(g.apply)
	check(Profile.load_id(fixture) == "ivory" and g.apply.disabled, "Apply did not persist the explicit selection")
	await _click(g.samples[2])
	await _click(g.lang)
	check(g.heading.text == "石墨三线" and g.status.text.contains("预览"), "translated selection status is not live")
	check(g.preview.skin.livery_id == "graphite" and Profile.load_id(fixture) == "ivory", "another preview silently overwrote previous choice")
	if DisplayServer.get_name() != "headless":
		check(g.preview.skin.body_root.get_node("LowerHull").mesh is ArrayMesh and g.preview.skin.get_node_or_null("Callsign") == null, "real studio must use finished art and no combat HUD")
	await _capture("graphite-studio-cn")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640,360)
	await _frames(4)
	check(g.scroll.get_v_scroll_bar().visible and root.get_visible_rect().encloses(g.side.get_global_rect()), "short screen must preserve scroll access without cropping")
	g.scroll.scroll_vertical = 0
	await _frames()
	var swipe_origin: Control = g.samples[0]
	await _drag(swipe_origin,Vector2(0,-65),true)
	check(g.scroll.scroll_vertical > 0 and g.selected == "graphite", "raw drag over a swatch must scroll without selecting it")
	await _tap(g.factory)
	check(g.selected == "factory" and Profile.load_id(fixture) == "ivory", "Factory preview must not replace the applied finish")
	await _capture("studio-compact")
	await _click(g.samples[2])
	var normal_path: String = g.profile_path
	g.profile_path = "user://missing-garage-dir-%d/cannot-save.cfg" % OS.get_process_id()
	await _click(g.apply)
	check(g.save_failed and g.status.text.contains("未能保存") and g.applied == "ivory", "failed save must not report the unapplied finish as applied")
	g.profile_path = normal_path
	await _tap(g.back)
	await _frames(3)
	check(current_scene.scene_file_path == "res://scenes/main.tscn" and not current_scene.running and current_scene.hud.shade.visible, "return should land on a stopped match")
	check(Profile.load_id(fixture)=="ivory", "discard on exit changed the saved finish")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(language_fixture))
	print("%s checks=%d failures=%d" % ["GODOT_LIVERY_STUDIO_OK" if failures.is_empty() else "GODOT_LIVERY_STUDIO_FAIL", checks, failures.size()])
	quit(0 if failures.is_empty() else 1)
