extends Node3D
## Self-contained, non-combat practice scene. No dependency on legacy event replay.
signal finish_report_changed

const Language := preload("res://ui/interface_language.gd")
const State := preload("res://training/trial_state.gd")
const Courses := preload("res://training/trial_courses.gd")
const Records := preload("res://training/trial_records.gd")
const Driver := preload("res://training/trial_driver.gd")
const Hud := preload("res://training/trial_hud.gd")
const GhostPath := preload("res://training/trial_ghost_path.gd")
const GhostVisual := preload("res://training/trial_ghost_visual.gd")
const Lesson := preload("res://training/trial_lesson.gd")
const CrossoverArt := preload("res://training/crossover_track_art.gd")
const PracticeControls := preload("res://training/trial_practice_controls.gd")
const TrialReport := preload("res://training/trial_report.gd")
const Score := preload("res://training/trial_score.gd")
const GameplayKeyboard := preload("res://ui/gameplay_keyboard.gd")

var state := State.new()
var courses: Array[Dictionary] = Courses.all()
var course_index := 0
var course: Dictionary
var lesson := Lesson.new()
var tutorial := false
var free_practice := false
var _practice_start_gate := 0
var practice_controls := PracticeControls.new()
var records: RefCounted
var driver: CharacterBody3D
var world: Node3D
var camera: Camera3D
var hud: CanvasLayer
var crossover_art: CrossoverArt
var gates: Array[Area3D] = []
var gate_materials: Array[StandardMaterial3D] = []
var gate_labels: Array[Label3D] = []
var camera_yaw := 0.0
var camera_zoom := 23.0
var touch_movement := Vector2.ZERO
var keyboard := GameplayKeyboard.new()
var resume_point := Vector3.ZERO
var transient_message := ""
var transient_args: Array = []
var message_remaining := 0.0
var _finish_report: Dictionary = TrialReport.empty()
var finish_report: Dictionary:
	get:
		return _finish_report
var _run_best_before := 0.0
var orbiting := false
var previous_content_scale_size := Vector2i.ZERO
var previous_touch_mouse_emulation := false
var emulated_touch_index := -1
var emulated_touch_position := Vector2.ZERO
var ghost: Node3D
var capture := GhostPath.new()
var ghost_track := PackedFloat32Array()
var comparison_splits := PackedFloat64Array()
var last_split_delta_ms := 0
var has_split := false
var ghost_enabled := false
var ghost_save_note := ""
# Tests can supply a private record file and input without changing the actual physics path.
var record_file := Records.FILE_PATH
var test_movement := Vector3.ZERO
var test_input_enabled := false

func _ready() -> void:
	# Trials use native Godot buttons alongside their two raw-touch controls.
	# Keep this scene-local; the match needs raw multitouch for camera ownership.
	previous_touch_mouse_emulation = Input.emulate_mouse_from_touch
	Input.emulate_mouse_from_touch = true
	get_window().window_input.connect(_remember_touch)
	previous_content_scale_size = get_tree().root.content_scale_size
	get_tree().root.content_scale_size = Vector2i(1100, 700)
	records = Records.new(record_file)
	ghost_enabled = records.ghost_enabled
	_build_environment()
	hud = Hud.new()
	add_child(hud)
	hud.set_courses(courses)
	hud.logbook_opening.connect(func(): records.load_records())
	hud.local_best = func(course_id: String): return records.best(course_id)
	practice_controls.install(hud, _toggle_free_practice)
	hud.interface_changed.connect(_on_display_changed)
	hud.start_requested.connect(start_run)
	hud.pause_requested.connect(toggle_pause)
	hud.restart_requested.connect(restart_run)
	hud.recover_requested.connect(recover_driver)
	hud.exit_requested.connect(exit_to_match)
	hud.course_selected.connect(select_course)
	hud.tutorial_requested.connect(_toggle_tutorial)
	hud.practice_leg_requested.connect(_practice_from_leg)
	hud.rotate_requested.connect(func(step: float): camera_yaw += step * PI / 4.0)
	hud.zoom_requested.connect(func(step: float): camera_zoom = clampf(camera_zoom + step * 2.0, 17.0, 34.0))
	hud.ghost_toggled.connect(_set_ghost_enabled)
	hud.movement_changed.connect(func(value: Vector2): touch_movement = value)
	state.finished.connect(_finished)
	state.changed.connect(_on_display_changed)
	finish_report_changed.connect(_sync_debrief)
	select_course(0)

func select_course(index: int) -> void:
	var selection := clampi(index, 0, courses.size() - 1)
	if course_index != selection:
		_practice_start_gate = 0
	course_index = selection
	tutorial = false
	course = courses[course_index]
	hud.course_picker.select(course_index)
	_load_course()

func _toggle_free_practice() -> void:
	# Mode changes never start a run or discard an in-flight attempt.
	if tutorial or state.phase not in [State.Phase.READY, State.Phase.FINISHED]:
		return
	free_practice = not free_practice
	_practice_start_gate = 0
	_load_course()

func _practice_from_leg(leg: int) -> void:
	if tutorial or state.phase != State.Phase.READY or leg < 0 or leg >= course.gates.size():
		return
	free_practice = true
	_practice_start_gate = leg
	_load_course()
	hud.start_button.grab_focus()

func _toggle_tutorial() -> void:
	free_practice = false
	_practice_start_gate = 0
	if tutorial:
		select_course(course_index)
	else:
		tutorial = true
		course = Lesson.layout()
		_load_course()

func _load_course() -> void:
	var had_report := not _finish_report.is_empty()
	_finish_report = TrialReport.empty()
	_run_best_before = 0.0
	hud.set_tutorial_mode(tutorial)
	crossover_art = null
	if world != null:
		remove_child(world)
		world.queue_free()
	gates.clear()
	gate_materials.clear()
	gate_labels.clear()
	world = Node3D.new()
	world.name = "TrainingCourse"
	add_child(world)
	_build_course()
	ghost_track = PackedFloat32Array()
	comparison_splits = PackedFloat64Array()
	capture = GhostPath.new()
	last_split_delta_ms = 0
	has_split = false
	lesson.reset(course.spawn, camera_yaw)
	state.reset(course.gates.size(), not free_practice, _practice_start_gate)
	var first_gate := state.next_gate
	resume_point = course.spawn if first_gate == 0 else course.gates[first_gate - 1]
	driver.teleport(resume_point)
	_clear_driving_controls()
	test_movement = Vector3.ZERO
	transient_message = ""
	message_remaining = 0.0
	ghost_save_note = ""
	_refresh_gate_visuals()
	if had_report:
		finish_report_changed.emit()

func _build_course() -> void:
	_add_solid(Vector3(0, -0.2, 0), Vector3(24, 0.4, 16), Color("152c3b"), "Floor")
	for x in [-12.0, 12.0]:
		_add_solid(Vector3(x, 0.4, 0), Vector3(0.35, 0.8, 16.35), Color("2a495d"), "Wall")
	for z in [-8.0, 8.0]:
		_add_solid(Vector3(0, 0.4, z), Vector3(24.35, 0.8, 0.35), Color("2a495d"), "Wall")
	for x in range(-10, 12, 2):
		_add_box(world, Vector3(x, 0.012, 0), Vector3(0.025, 0.012, 15.6), _material(Color("1e394a")))
	for z in range(-6, 8, 2):
		_add_box(world, Vector3(0, 0.013, z), Vector3(23.6, 0.012, 0.025), _material(Color("1e394a")))
	for obstacle in course.obstacles:
		var size: Vector3 = obstacle[1]
		var center: Vector3 = obstacle[0] + Vector3.UP * size.y * 0.5
		_add_solid(center, size, Color("385063"), "Obstacle")
		_add_box(world, center + Vector3.UP * (size.y * 0.5 + 0.01), Vector3(size.x, 0.035, size.z), _material(Color("c9bea6")))
	var bespoke_track: bool = course.id == CrossoverArt.COURSE_ID
	if bespoke_track and DisplayServer.get_name() != "headless":
		crossover_art = CrossoverArt.new()
		world.add_child(crossover_art.build(course))
	var previous: Vector3 = course.spawn
	for i in course.gates.size():
		var point: Vector3 = course.gates[i]
		if not bespoke_track:
			_add_route_marks(previous, point)
		_build_gate(i, point)
		previous = point
	var pad := _disc(course.spawn + Vector3.UP * 0.035, 0.95, _material(Color("40a3bb")))
	world.add_child(pad)
	driver = Driver.new()
	driver.name = "TrialDriver"
	world.add_child(driver)
	driver.obstacle_contact.connect(_on_contact)
	ghost = GhostVisual.new()
	ghost.name = "PersonalBestGhost"
	world.add_child(ghost)

func _build_gate(index: int, point: Vector3) -> void:
	var area := Area3D.new()
	area.name = "Gate%02d" % (index + 1)
	area.collision_layer = 8
	area.collision_mask = 2
	area.position = point
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.7, 2.4, 1.7)
	shape.shape = box
	shape.position.y = 1.0
	area.add_child(shape)
	var material := _material(Color("446174"), true)
	if DisplayServer.get_name() != "headless":
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.78
		torus.outer_radius = 1.04
		ring.mesh = torus
		ring.position.y = 0.06
		ring.scale.y = 0.12
		ring.material_override = material
		area.add_child(ring)
		for x in [-0.96, 0.96]:
			_add_box(area, Vector3(x, 0.7, 0), Vector3(0.07, 1.4, 0.07), material)
		var label := Label3D.new()
		label.position.y = 2.0
		label.text = "%02d" % (index + 1)
		label.font = Language.font()
		label.font_size = 48
		label.pixel_size = 0.009
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = false
		area.add_child(label)
		gate_labels.append(label)
	area.body_entered.connect(func(body: Node3D): _gate_entered(index, body))
	world.add_child(area)
	gates.append(area)
	gate_materials.append(material)

func _gate_entered(index: int, body: Node3D) -> void:
	if body != driver or (tutorial and lesson.step != Lesson.Step.GATES):
		return
	if state.phase == State.Phase.RUNNING and index == state.next_gate and index < comparison_splits.size():
		last_split_delta_ms = Score.milliseconds(state.total()) - Score.milliseconds(comparison_splits[index])
		has_split = true
	if state.accept_gate(index):
		# The gate center is a clear, reproducible recovery point. It does not award another gate.
		resume_point = course.gates[index]
		if state.phase != State.Phase.FINISHED:
			if not free_practice:
				_show_message("GATE %02d  /  clean line to %02d", [index + 1, index + 2])
	elif state.phase == State.Phase.RUNNING and index > state.next_gate:
		if free_practice:
			_show_message(PracticeControls.copy("Follow the order: gate %02d is next", "请依次通过：下一道门是 %02d") % (state.next_gate + 1))
		else:
			_show_message("Follow the order: gate %02d is next", [state.next_gate + 1])

func _on_display_changed() -> void:
	_refresh_gate_visuals()
	_present_hud()

func _refresh_gate_visuals() -> void:
	if is_instance_valid(crossover_art):
		crossover_art.select_leg(state.next_gate)
	for i in gate_materials.size():
		var is_next := i == state.next_gate and (not tutorial or lesson.step == Lesson.Step.GATES)
		var color := Color("42e4ca") if is_next else Color("385266")
		if i < state.next_gate:
			color = Color("37524f") if is_instance_valid(crossover_art) else Color("6ea797")
		gate_materials[i].albedo_color = color
		gate_materials[i].emission = color
		if i >= gate_labels.size():
			continue
		gate_labels[i].modulate = Color("d9fff4") if is_next else Color("7492a0")
		gate_labels[i].text = (tr("%02d  NEXT") if is_next else "%02d") % (i + 1)

func _physics_process(delta: float) -> void:
	if not tutorial:
		state.tick(delta)
	if driver == null:
		return
	driver.enabled = state.phase == State.Phase.RUNNING
	if driver.enabled and not tutorial and not free_practice:
		capture.capture(state.elapsed, driver.global_position, driver.visual_yaw())
	var movement := keyboard.read_movement()
	if not touch_movement.is_zero_approx():
		movement = touch_movement
	var right := Vector3(cos(camera_yaw), 0, -sin(camera_yaw))
	var back := Vector3(sin(camera_yaw), 0, cos(camera_yaw))
	driver.movement = test_movement if test_input_enabled else (right * movement.x + back * movement.y)
	driver.braking = keyboard.read_brake() or hud.brake_held
	if tutorial and driver.enabled and lesson.observe(driver.global_position, driver.velocity, camera_yaw, driver.braking):
		transient_message = ""
		message_remaining = 0.0
		_on_display_changed()
	if state.phase == State.Phase.RUNNING and driver.position.y < -2.0:
		recover_driver()

func _process(delta: float) -> void:
	_update_camera()
	_update_ghost()
	message_remaining = maxf(0.0, message_remaining - delta)
	_present_hud()

func _present_hud() -> void:
	if hud == null or course.is_empty() or records == null:
		return
	if tutorial:
		hud.refresh_lesson(state, lesson.step, _lesson_message())
		practice_controls.present(hud, state, false, true)
		return
	if free_practice:
		hud.refresh(state, 0.0, _practice_message())
		practice_controls.present(hud, state, true, false, _practice_start_gate)
		return
	var message: String = course.get("subtitle", "")
	match state.phase:
		State.Phase.READY:
			message = tr("%s  GOLD %.1fs / SILVER %.1fs") % [tr(course.subtitle), course.gold, course.silver]
		State.Phase.COUNTDOWN:
			message = tr("READY  %d  /  follow the glowing numbered gates") % maxi(1, int(ceil(state.countdown)))
		State.Phase.RUNNING:
			if message_remaining > 0.0:
				message = tr(transient_message)
				if not transient_args.is_empty():
					message = message % transient_args
			else:
				message = tr("Next: gate %02d  |  obstacle contact +1s  |  recovery +3s") % (state.next_gate + 1)
		State.Phase.PAUSED:
			message = tr("PAUSED  /  timer and driving are frozen")
		State.Phase.FINISHED:
			message = _finish_text()
	if hud != null:
		hud.refresh(state, records.best(course.id), message + ("  |  " + tr(ghost_save_note) if not ghost_save_note.is_empty() else ""))
		hud.refresh_comparison(ghost_enabled, not records.best_ghost(course.id).is_empty(), has_split, last_split_delta_ms)
		practice_controls.present(hud, state, false, false)

func _practice_message() -> String:
	match state.phase:
		State.Phase.READY:
			if _practice_start_gate > 0:
				return tr("Start after gate %02d and drive to the finish. No times are saved.") % _practice_start_gate
			return PracticeControls.copy("Explore this course without a clock. Times and ghosts are not saved.", "按自己的节奏熟悉赛道。不计时，不保存成绩或影迹。")
		State.Phase.RUNNING:
			if message_remaining > 0.0:
				return transient_message
			return PracticeControls.copy("Next: gate %02d  |  recovery is free", "下一道门：%02d  |  可随时免费复位") % (state.next_gate + 1)
		State.Phase.PAUSED:
			return PracticeControls.copy("Practice paused. Resume when ready.", "练习已暂停。准备好后继续。")
		State.Phase.FINISHED:
			if _practice_start_gate > 0:
				return tr("Section complete. Retry this section or choose Timed trials.")
			return PracticeControls.copy("Course complete. Practice again or choose Timed trials. No result saved.", "路线已完成。可以再练一次或切换计时试炼。本次没有保存成绩。")
	return ""

func _lesson_message() -> String:
	if state.phase == State.Phase.READY:
		return tr("Practice at your own pace. This lesson does not save a time.")
	if state.phase == State.Phase.PAUSED:
		return tr("Lesson paused. Resume to keep practicing.")
	var touch: bool = hud.touch_row.visible
	match lesson.step:
		Lesson.Step.MOVE:
			return tr("Move away from the start with the left pad.") if touch else tr("Move away from the start with WASD or the arrow keys.")
		Lesson.Step.ORBIT:
			return tr("Movement complete. Tap an Orbit button to turn the view.") if touch else tr("Movement complete. Right-drag or use Orbit to turn the view.")
		Lesson.Step.BRAKE:
			return tr("View turned. Build speed, then hold the brake with your other finger.") if touch else tr("View turned. Build speed, then hold Space to slow down.")
		Lesson.Step.GATES:
			return tr("Brake complete. Drive through glowing gate %02d of %02d.") % [state.next_gate + 1, state.gate_count]
		Lesson.Step.DONE:
			return tr("Lesson complete. Try a timed trial when you are ready.")
	return ""

func start_run() -> void:
	if state.phase != State.Phase.READY:
		return
	_clear_driving_controls()
	if not tutorial and not free_practice:
		# Capture the comparison before starting; a new PB cannot replace its own baseline.
		records.load_records()
		_run_best_before = records.best(course.id)
		comparison_splits = records.best_splits(course.id).duplicate()
		ghost_track = records.best_ghost(course.id).duplicate()
	state.start()
	if tutorial:
		state.tick(State.COUNTDOWN_SECONDS)

func restart_run() -> void:
	if tutorial:
		_load_course()
	else:
		select_course(course_index)
	start_run()

func toggle_pause() -> void:
	state.toggle_pause()
	_clear_driving_controls()

func _clear_driving_controls() -> void:
	keyboard.block_held()
	hud.clear_controls()
	if is_instance_valid(driver):
		driver.movement = Vector3.ZERO
		driver.velocity = Vector3.ZERO
		driver.braking = false

func recover_driver() -> void:
	if tutorial:
		if state.phase == State.Phase.RUNNING:
			driver.teleport(resume_point)
			hud.clear_controls()
		return
	if state.recover():
		capture.invalidate()
		driver.teleport(resume_point)
		hud.clear_controls()
		if free_practice:
			_show_message(PracticeControls.copy("Recovered to your last checkpoint. No penalty.", "已回到最后一道检查点，无罚时。"))
		else:
			_show_message("RECOVERED  +3s  /  back to your last checkpoint")

func _on_contact() -> void:
	if tutorial:
		return
	state.add_contact()
	capture.invalidate()
	if free_practice:
		_show_message(PracticeControls.copy("Obstacle contact. Slow down and try another line.", "碰到障碍了。放慢速度，试试另一条线路。"))
	else:
		_show_message("OBSTACLE CONTACT  +1s  /  brake for a cleaner line")

func _finished() -> void:
	driver.enabled = false
	_clear_driving_controls()
	if tutorial:
		lesson.step = Lesson.Step.DONE
		return
	if free_practice:
		# Practice has no timed result, best/ghost write, or timed debrief.
		return
	capture.capture(state.elapsed, driver.global_position, driver.visual_yaw(), true)
	var result: Dictionary = records.consider(course.id, state.total(), state.splits, capture.samples)
	_finish_report = TrialReport.build(course, state, _run_best_before, comparison_splits, result, not records.best_ghost(course.id).is_empty())
	finish_report_changed.emit()

func _sync_debrief() -> void:
	if not _finish_report.is_empty():
		orbiting = false
		_cancel_emulated_touch()
	hud.set_debrief(_finish_report, course.get("title", ""))

func _finish_text() -> String:
	var report := _finish_report
	if report.is_empty():
		return ""
	var text := tr("%s  %s  |  %d contacts / %d recoveries") % [tr(report.medal), Score.clock(report.total_ms), report.contacts, report.recoveries]
	if report.save_status == "FAILED":
		text += "  |  " + tr("Best time could not be saved")
	elif report.save_status == "SAVED":
		text += "  |  " + tr("New best")
		if report.ghost_ready:
			text += "  |  " + tr("Ghost ready")
	return text

func _set_ghost_enabled(enabled: bool) -> void:
	if tutorial or free_practice:
		return
	ghost_enabled = enabled
	ghost_save_note = "" if records.set_ghost_enabled(enabled) else "Ghost setting not saved"
	_update_ghost()

func _update_ghost() -> void:
	if ghost == null:
		return
	var running := state.phase == State.Phase.RUNNING or (state.phase == State.Phase.PAUSED and state.resume_phase == State.Phase.RUNNING)
	if not free_practice and not tutorial and running and ghost_enabled and not ghost_track.is_empty() and state.elapsed <= ghost_track[ghost_track.size() - GhostPath.STRIDE]:
		ghost.show_pose(GhostPath.pose_at(ghost_track, state.elapsed))
	else:
		ghost.visible = false

func _show_message(text: String, args: Array = []) -> void:
	transient_message = text
	transient_args = args
	message_remaining = 2.5

func _input(event: InputEvent) -> void:
	keyboard.observe_release(event)

func _unhandled_input(event: InputEvent) -> void:
	if hud.atlas_open() or hud.logbook_open():
		get_viewport().set_input_as_handled()
		return
	if hud.debrief_open():
		get_viewport().set_input_as_handled()
		if event is InputEventKey and event.physical_keycode == KEY_ESCAPE and event.pressed and not event.echo:
			hud.dismiss_debrief()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_P: toggle_pause()
			KEY_R: recover_driver()
			KEY_ENTER:
				# Enter is already the native activation key for a focused control.
				# A focused CheckButton activates on release; don't start/restart on its press.
				if get_viewport().gui_get_focus_owner() != null:
					return
				if state.phase == State.Phase.READY: start_run()
				else: restart_run()
			KEY_ESCAPE: exit_to_match()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			orbiting = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_zoom = maxf(17, camera_zoom - 1.2)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_zoom = minf(34, camera_zoom + 1.2)
	elif event is InputEventMouseMotion and orbiting:
		camera_yaw -= event.relative.x * 0.006

func _remember_touch(event: InputEvent) -> void:
	# Window input is emitted before raw steering/brake controls can consume it.
	# In Godot 4.3 a canceled in-bounds emulated mouse-up otherwise acts as
	# confirmation. Use BaseButton's own press-cancellation notification.
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION and event.canceled:
		var focused := get_viewport().gui_get_focus_owner()
		if focused is BaseButton:
			focused.notification(Control.NOTIFICATION_SCROLL_BEGIN)
	elif event is InputEventScreenTouch:
		if event.pressed and emulated_touch_index < 0:
			emulated_touch_index = event.index
			emulated_touch_position = event.position
		elif not event.pressed and event.index == emulated_touch_index:
			emulated_touch_index = -1

func _cancel_emulated_touch() -> void:
	if emulated_touch_index < 0:
		return
	# Release the engine's primary touch before disabling emulation. A canceled
	# release cannot activate a focused button while leaving or losing focus.
	var canceled := InputEventScreenTouch.new()
	canceled.index = emulated_touch_index
	canceled.position = emulated_touch_position
	canceled.canceled = true
	emulated_touch_index = -1
	Input.parse_input_event(canceled)
	Input.flush_buffered_events()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and hud != null:
		_cancel_emulated_touch()
		orbiting = false
		if state.phase in [State.Phase.RUNNING, State.Phase.COUNTDOWN]:
			toggle_pause()
		else:
			_clear_driving_controls()

func _exit_tree() -> void:
	_cancel_emulated_touch()
	var window := get_window()
	if window != null and window.window_input.is_connected(_remember_touch):
		window.window_input.disconnect(_remember_touch)
	Input.emulate_mouse_from_touch = previous_touch_mouse_emulation
	if previous_content_scale_size != Vector2i.ZERO:
		get_tree().root.content_scale_size = previous_content_scale_size

func exit_to_match() -> void:
	_cancel_emulated_touch()
	_clear_driving_controls()
	# The native raw release follows the synthesized mouse-up in the same
	# dispatch. Let both finish before removing this scene from the viewport.
	get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")

func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color("091725")
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color("9db6c7")
	settings.ambient_light_energy = 0.7
	env.environment = settings
	add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, -28, 0)
	light.light_color = Color("c2dceb")
	light.light_energy = 1.5
	light.shadow_enabled = true
	add_child(light)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.current = true
	add_child(camera)
	_update_camera()

func _update_camera() -> void:
	if camera == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	camera.position = Vector3(sin(camera_yaw) * 26, 31, cos(camera_yaw) * 26)
	camera.look_at(Vector3.ZERO)
	var area := Rect2(Vector2(32, 120), viewport_size - Vector2(64, 260))
	if hud != null:
		area = hud.play_area()
	# Fit all eight course bounds into the free space between HUD panels at any orbit.
	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	var inverse := camera.global_transform.affine_inverse()
	for x in [-12.3, 12.3]:
		for y in [0.0, 2.6]:
			for z in [-8.3, 8.3]:
				var projected: Vector3 = inverse * Vector3(x, y, z)
				min_x = minf(min_x, projected.x)
				max_x = maxf(max_x, projected.x)
				min_y = minf(min_y, projected.y)
				max_y = maxf(max_y, projected.y)
	var fit_height := maxf((max_y - min_y) * viewport_size.y / maxf(area.size.y, 1), (max_x - min_x) * viewport_size.y / maxf(area.size.x, 1))
	camera.size = fit_height * camera_zoom / 23.0
	camera.v_offset = (area.get_center().y - viewport_size.y * 0.5) * camera.size / maxf(viewport_size.y, 1) + (min_y + max_y) * 0.5

func _add_route_marks(from: Vector3, to: Vector3) -> void:
	var distance := from.distance_to(to)
	var count := maxi(1, int(distance / 0.9))
	var material := _material(Color("2c5a69"))
	for i in range(1, count):
		world.add_child(_disc(from.lerp(to, float(i) / count) + Vector3.UP * 0.025, 0.055, material))

func _disc(pos: Vector3, radius: float, material: StandardMaterial3D) -> Node3D:
	if DisplayServer.get_name() == "headless":
		return Node3D.new()
	var mesh := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.025
	disc.radial_segments = 16
	mesh.mesh = disc
	mesh.position = pos
	mesh.material_override = material
	return mesh

func _add_solid(center: Vector3, size: Vector3, color: Color, label: String) -> void:
	var solid := StaticBody3D.new()
	solid.name = label
	solid.position = center
	solid.collision_layer = 1
	solid.collision_mask = 2
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	solid.add_child(collision)
	_add_box(solid, Vector3.ZERO, size, _material(color))
	world.add_child(solid)

func _add_box(parent: Node3D, pos: Vector3, size: Vector3, material: StandardMaterial3D) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.position = pos
	mesh.material_override = material
	parent.add_child(mesh)

func _material(color: Color, glow: bool = false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.75
	material.emission_enabled = glow
	material.emission = color
	material.emission_energy_multiplier = 0.4
	return material
