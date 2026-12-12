extends CanvasLayer
const Language := preload("res://ui/interface_language.gd")
const Mark := preload("res://visual/pitwall_mark.gd")
const TouchPad := preload("res://training/trial_touch_pad.gd")
const HoldButton := preload("res://training/trial_hold_button.gd")
const State := preload("res://training/trial_state.gd")
const Score := preload("res://training/trial_score.gd")
const Lesson := preload("res://training/trial_lesson.gd")
const Logbook := preload("res://training/trial_logbook.gd")
const Atlas := preload("res://training/trial_route_atlas.gd")
const RaceLayout := preload("res://training/trial_race_layout.gd")
const Debrief := preload("res://training/trial_debrief.gd")

const CoursePicker := preload("res://training/trial_course_picker.gd")
signal interface_changed
signal start_requested
signal pause_requested
signal restart_requested
signal recover_requested
signal exit_requested
signal course_selected(index: int)
signal rotate_requested(step: float)
signal zoom_requested(step: float)
signal movement_changed(value: Vector2)
signal ghost_toggled(enabled: bool)
signal tutorial_requested
signal practice_leg_requested(leg: int)
signal logbook_opening
var timer_label: Label
var detail_label: Label
var best_label: Label
var split_label: Label
var tutorial_button: Button
var lesson_mode := false
var ghost_button: CheckButton
var status_label: Label
var start_button: Button
var pause_button: Button
var recover_button: Button
var course_picker: CoursePicker
var touch_pad: Control
var brake_held := false
var brake_button: Button
var top_margin: MarginContainer
var footer: MarginContainer
var screen_root: Control
var debrief: Debrief
var review_button: Button
var _touch_before_debrief := false
var touch_row: HBoxContainer
var comparison_cache := []
var courses_cache: Array[Dictionary] = []
var back: Button
var title: Label
var hint: Label
var language_button: Button
var _captions: Array = []
var layout: RaceLayout
var restart_button: Button
var atlas: Atlas
var map_button: Button
var _touch_before_atlas := false
var _ready_start_gate := 0
var logbook: Logbook
var logbook_button: Button
var _touch_before_logbook := false
var local_best: Callable

func _ready() -> void:
	Language.initialize()
	var root := Control.new()
	screen_root = root
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	root.size = get_viewport().get_visible_rect().size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)
	top_margin = MarginContainer.new()
	top_margin.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_margin.add_theme_constant_override("margin_left", 18)
	top_margin.add_theme_constant_override("margin_right", 18)
	top_margin.add_theme_constant_override("margin_top", 14)
	root.add_child(top_margin)
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	top_margin.add_child(top)
	var heading := HBoxContainer.new()
	top.add_child(heading)
	heading.add_child(Mark.new())
	title = _label("", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	language_button = _button("", _toggle_language)
	language_button.name = "Language"
	heading.add_child(language_button)
	back = _button("Back to match", func(): exit_requested.emit())
	back.name = "ReturnToMatch"
	heading.add_child(back)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 16)
	top.add_child(row)
	course_picker = CoursePicker.new()
	course_picker.item_selected.connect(func(index: int): course_selected.emit(index))
	row.add_child(course_picker)
	tutorial_button = _button("", func(): tutorial_requested.emit())
	tutorial_button.name = "DrivingBasics"
	row.add_child(tutorial_button)
	timer_label = _label("00:00.00", 30, Color("42e4ca"))
	timer_label.custom_minimum_size.x = 160
	row.add_child(timer_label)
	detail_label = _label("", 17)
	detail_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(detail_label)
	best_label = _label("", 16, Color("9bb6c6"))
	best_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(best_label)
	split_label = _label("SPLIT  —", 15, Color("adc1ce"))
	split_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	split_label.custom_minimum_size.x = 154
	row.add_child(split_label)

	footer = MarginContainer.new()
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	footer.add_theme_constant_override("margin_left", 18)
	footer.add_theme_constant_override("margin_right", 18)
	footer.add_theme_constant_override("margin_bottom", 14)
	root.add_child(footer)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	footer.add_child(box)
	status_label = _label("", 19)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.y = 30
	box.add_child(status_label)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 6)
	box.add_child(actions)
	start_button = _button("Start run", func(): start_requested.emit())
	actions.add_child(start_button)
	review_button = _button("Review run", _open_debrief)
	review_button.name = "ReviewRun"
	review_button.hide()
	actions.add_child(review_button)
	pause_button = _button("Pause [P]", func(): pause_requested.emit())
	actions.add_child(pause_button)
	recover_button = _button("Recover +3s [R]", func(): recover_requested.emit())
	actions.add_child(recover_button)
	map_button = _button("", _open_atlas)
	map_button.name = "PreviewRoute"
	actions.add_child(map_button)
	restart_button = _button("Restart [Enter]", func(): restart_requested.emit())
	actions.add_child(restart_button)
	logbook_button = _button("", _open_logbook)
	logbook_button.name = "ShowTrainingProgress"
	actions.add_child(logbook_button)
	actions.add_child(_button("Orbit <", func(): rotate_requested.emit(-1.0)))
	actions.add_child(_button("Orbit >", func(): rotate_requested.emit(1.0)))
	actions.add_child(_button("Zoom +", func(): zoom_requested.emit(-1.0)))
	actions.add_child(_button("Zoom -", func(): zoom_requested.emit(1.0)))
	ghost_button = CheckButton.new()
	ghost_button.text = "Ghost"
	ghost_button.custom_minimum_size = Vector2(146, 44)
	ghost_button.toggled.connect(func(value: bool): ghost_toggled.emit(value))
	actions.add_child(ghost_button)
	hint = _label("", 15, Color("adc1ce"))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	touch_row = HBoxContainer.new()
	touch_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(touch_row)
	touch_row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	touch_row.offset_left = 18
	touch_row.offset_right = -18
	touch_row.offset_top = -300
	touch_row.offset_bottom = -150
	touch_pad = TouchPad.new()
	touch_pad.moved.connect(func(value: Vector2): movement_changed.emit(value))
	touch_row.add_child(touch_pad)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_row.add_child(spacer)
	brake_button = HoldButton.new()
	brake_button.text = tr("Hold to brake")
	brake_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brake_button.custom_minimum_size = Vector2(110, 110)
	brake_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	brake_button.connect("held_changed", func(value: bool): brake_held = value)
	touch_row.add_child(brake_button)
	# Keep touch controls accessible on touch-capable desktop devices too.
	touch_row.visible = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	screen_root.resized.connect(_layout_touch_row)
	top_margin.resized.connect(_layout_touch_row)
	footer.resized.connect(_layout_touch_row)
	touch_row.visibility_changed.connect(_layout_touch_row)
	_layout_touch_row.call_deferred()
	debrief = Debrief.new()
	root.add_child(debrief)
	debrief.dismissed.connect(dismiss_debrief)
	debrief.retried.connect(func():
		dismiss_debrief(false)
		restart_requested.emit()
	)
	atlas = Atlas.new()
	root.add_child(atlas)
	atlas.dismissed.connect(_close_atlas)
	atlas.practice_requested.connect(_practice_atlas_leg)
	logbook = Logbook.new()
	root.add_child(logbook)
	logbook.dismissed.connect(_close_logbook)
	logbook.course_chosen.connect(_choose_logged_course)
	layout = RaceLayout.new()
	layout.bind(self, heading, row, actions)
	get_viewport().size_changed.connect(_fit_screen)
	_fit_screen()
	_apply_language()

func _fit_screen() -> void:
	var window := get_window()
	if window == null or not is_inside_tree():
		return
	var extent := window.get_visible_rect().size
	if extent.x <= 0 or extent.y <= 0:
		return
	var local_scale := window.get_final_transform().get_scale().abs()
	var physical := extent * local_scale
	# A minimized window or the 64px headless dummy isn't a usable device.
	var compact := physical.x >= 320.0 and physical.y >= 200.0 and (physical.x <= 920.0 or physical.y <= 560.0)
	# Compact training has an independent physical-pixel HUD. Leave the
	# 3-D viewport, camera math and project-wide canvas stretch untouched.
	var factor := 1.0 / maxf(0.01, local_scale.y) if compact else 1.0
	# Protect a narrow landscape window from reflow beneath the touch pads.
	if compact:
		factor *= clampf(minf(physical.x / 600.0, physical.y / 320.0), 0.60, 1.0)
	screen_root.scale = Vector2.ONE * factor
	screen_root.size = extent / factor
	if layout.fit(compact, local_scale.y * factor):
		_apply_language()
	_layout_touch_row.call_deferred()

func set_courses(courses: Array[Dictionary]) -> void:
	courses_cache = courses
	course_picker.clear()
	for course in courses:
		course_picker.add_item(tr(course.title))

func _toggle_language() -> void:
	var err := Language.select(not Language.english)
	_apply_language()
	if err != OK:
		language_button.tooltip_text = tr("Language was not saved on this device.")
	interface_changed.emit()

func _apply_language() -> void:
	title.text = tr("Driving basics") if lesson_mode else tr("Driving trials")
	logbook_button.text = "Progress" if Language.english else "训练进度"
	logbook_button.tooltip_text = "Compare locally saved timed results across courses" if Language.english else "查看各赛道保存在本机的计时成绩"
	map_button.text = "Route map" if Language.english else "路线图"
	map_button.tooltip_text = "Preview the gates in order" if Language.english else "按过门顺序预读路线"
	tutorial_button.text = tr("Timed trials") if lesson_mode else tr("Driving basics")

	course_picker.set_actions(tr("Previous course"), tr("Next course"))
	language_button.text = "简体中文" if Language.english else "English"
	brake_button.text = tr("Hold to brake")
	for pair in _captions:
		pair[0].text = tr(pair[1])
	var selected := course_picker.selected
	set_courses(courses_cache)
	if selected >= 0:
		course_picker.select(selected)
	hint.text = tr("Steer with the left pad. Hold the brake through tight turns. Use the view buttons to orbit and zoom.") if touch_row.visible else tr("WASD / arrows to drive. Hold Space to brake. Right-drag to orbit; scroll to zoom.")
	comparison_cache.clear()
	if layout != null:
		layout.localize()
	debrief._apply_copy()

func logbook_open() -> bool:
	return logbook != null and logbook.visible

func _open_logbook() -> void:
	var selected := course_picker.selected
	if not logbook_button.is_visible_in_tree() or selected < 0 or selected >= courses_cache.size() or not local_best.is_valid():
		return
	_touch_before_logbook = touch_row.visible
	clear_controls()
	top_margin.hide()
	footer.hide()
	touch_row.hide()
	logbook_opening.emit()
	logbook.open_sheet(courses_cache,selected,local_best)

func _close_logbook() -> void:
	if not logbook_open():
		return
	logbook.hide()
	top_margin.show()
	footer.show()
	touch_row.visible = _touch_before_logbook
	if logbook_button.is_visible_in_tree():
		logbook_button.grab_focus()

func _choose_logged_course(index: int) -> void:
	_close_logbook()
	if index != course_picker.selected:
		course_selected.emit(index)

func atlas_open() -> bool:
	return atlas != null and atlas.visible

func _open_atlas() -> void:
	var selected := course_picker.selected
	if not map_button.is_visible_in_tree() or selected < 0 or selected >= courses_cache.size():
		return
	_touch_before_atlas = touch_row.visible
	clear_controls()
	top_margin.hide()
	footer.hide()
	touch_row.hide()
	atlas.open_sheet(courses_cache[selected], _ready_start_gate)

func _close_atlas() -> void:
	if not atlas_open():
		return
	atlas.hide()
	top_margin.show()
	footer.show()
	touch_row.visible = _touch_before_atlas
	if map_button.is_visible_in_tree():
		map_button.grab_focus()

func _practice_atlas_leg(leg: int) -> void:
	if atlas_open():
		_close_atlas()
		practice_leg_requested.emit(leg)

func set_debrief(report: Dictionary, course_title: String) -> void:
	if report.is_empty():
		dismiss_debrief(false)
		review_button.hide()
		debrief.set_result(report, "")
		return
	review_button.show()
	_hide_course_controls()
	debrief.set_result(report, course_title)

func debrief_open() -> bool:
	return debrief != null and debrief.visible

func _open_debrief() -> void:
	if not debrief.report.is_empty():
		_hide_course_controls()
		debrief.open()

func _hide_course_controls() -> void:
	if not debrief_open():
		_touch_before_debrief = touch_row.visible
	clear_controls()
	top_margin.hide()
	footer.hide()
	touch_row.hide()

func dismiss_debrief(restore_focus: bool = true) -> void:
	if not debrief_open():
		return
	debrief.hide()
	top_margin.show()
	footer.show()
	touch_row.visible = _touch_before_debrief
	if restore_focus:
		_focus_review.call_deferred()

func _focus_review() -> void:
	if review_button.is_visible_in_tree() and not debrief_open():
		review_button.grab_focus()

func set_tutorial_mode(value: bool) -> void:
	lesson_mode = value
	course_picker.visible = not value
	timer_label.visible = not value
	best_label.visible = not value
	split_label.visible = not value
	ghost_button.visible = not value
	_apply_language()

func refresh_lesson(state: RefCounted, step: int, message: String) -> void:
	map_button.hide()
	logbook_button.hide()
	restart_button.show()
	recover_button.show()
	detail_label.text = tr("Lesson complete") if step == Lesson.Step.DONE else tr("Step %d / %d") % [step + 1, Lesson.COUNT]
	status_label.text = message
	start_button.visible = state.phase == State.Phase.READY
	start_button.text = _caption("Start lesson")
	pause_button.visible = state.phase in [State.Phase.RUNNING, State.Phase.PAUSED]
	pause_button.text = _caption("Resume [P]") if state.phase == State.Phase.PAUSED else _caption("Pause [P]")
	recover_button.text = _caption("Recover [R]")
	recover_button.disabled = state.phase != State.Phase.RUNNING

func refresh(state: RefCounted, best: float, message: String) -> void:
	map_button.visible = state.phase == State.Phase.READY
	if map_button.visible:
		_ready_start_gate = state.next_gate
	recover_button.visible = not map_button.visible
	logbook_button.visible = map_button.visible
	restart_button.visible = not logbook_button.visible
	start_button.text = _caption("Start run")
	recover_button.text = _caption("Recover +3s [R]")
	timer_label.text = Score.clock(Score.milliseconds(state.total())) if state.phase == State.Phase.FINISHED else State.format_time(state.total())
	detail_label.text = tr("GATES %02d / %02d   +%.0fs") % [state.next_gate, state.gate_count, state.penalty]
	best_label.text = tr("BEST  %s") % (Score.clock(Score.milliseconds(best)) if best > 0.0 else "--:--.---")
	status_label.text = message
	start_button.visible = state.phase == State.Phase.READY
	pause_button.visible = state.phase in [State.Phase.COUNTDOWN, State.Phase.RUNNING, State.Phase.PAUSED]
	pause_button.text = _caption("Resume [P]") if state.phase == State.Phase.PAUSED else _caption("Pause [P]")
	recover_button.disabled = state.phase != State.Phase.RUNNING

func refresh_comparison(enabled: bool, available: bool, has_split: bool, delta_ms: int) -> void:
	var snapshot := [enabled, available, has_split, delta_ms]
	if snapshot == comparison_cache:
		return
	comparison_cache = snapshot
	ghost_button.set_pressed_no_signal(enabled)
	ghost_button.text = _caption("Ghost") if available else _caption("Ghost (none)")
	ghost_button.tooltip_text = tr("Show the marker of your personal best on this course.") if available else tr("Finish a new personal best without penalties to unlock its ghost.")
	if not has_split:
		split_label.text = tr("SPLIT  —")
		split_label.add_theme_color_override("font_color", Color("adc1ce"))
	elif delta_ms == 0:
		split_label.text = tr("SPLIT  TIED")
		split_label.add_theme_color_override("font_color", Color("adc1ce"))
	else:
		var ahead := delta_ms < 0
		split_label.text = (tr("%s ahead") if ahead else tr("%s behind")) % Score.seconds_text(absi(delta_ms))
		split_label.add_theme_color_override("font_color", Color("83e2cc") if ahead else Color("ffc178"))

func _caption(full: String) -> String:
	return layout.caption(full) if layout != null and layout.compact else tr(full)

func play_area() -> Rect2:
	var viewport_size := get_viewport().get_visible_rect().size
	var top := top_margin.get_global_rect().end.y + 16.0
	var bottom := footer.get_global_rect().position.y - 16.0
	var touch_active := touch_row.visible or (debrief_open() and _touch_before_debrief)
	var side := touch_pad.get_global_rect().end.x + 10.0 if touch_active else 32.0
	return Rect2(Vector2(side, top), Vector2(maxf(160, viewport_size.x - 2.0 * side), maxf(120, bottom - top)))

func _layout_touch_row() -> void:
	if not touch_row.visible:
		return
	var top := top_margin.position.y + top_margin.size.y + 5.0
	var bottom := footer.position.y - 5.0
	var is_compact := layout != null and layout.compact
	var pad_size := clampf(bottom - top, 56.0, 76.0 if is_compact else 150.0)
	var center := (top + bottom) * 0.5 - screen_root.size.y
	touch_row.offset_top = center - pad_size * 0.5
	touch_row.offset_bottom = center + pad_size * 0.5
	touch_pad.custom_minimum_size = Vector2(pad_size, pad_size)
	brake_button.custom_minimum_size = Vector2(maxf(70.0 if is_compact else 84.0, pad_size * 0.733), maxf(48.0, pad_size * 0.733))

func clear_controls() -> void:
	brake_held = false
	if touch_pad != null:
		touch_pad.clear()
	if brake_button != null:
		brake_button.call("clear")

func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = tr(text) if not text.is_empty() else ""
	if not text.is_empty():
		_captions.append([button, text])
	button.custom_minimum_size.y = 44
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(callback)
	return button

func _label(text: String, font_size: int, color: Color = Color("dbeaf1")) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = 16
	theme.default_font = Language.font()
	for style_name in ["normal", "hover", "pressed", "focus", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("173143") if style_name != "pressed" else Color("285365")
		style.border_color = Color("42e4ca") if style_name in ["hover", "focus"] else Color("38566a")
		style.set_border_width_all(2 if style_name == "focus" else 1)
		style.set_corner_radius_all(7)
		style.content_margin_left = 12
		style.content_margin_right = 12
		style.content_margin_top = 8
		style.content_margin_bottom = 8
		theme.set_stylebox(style_name, "Button", style)
	return theme
