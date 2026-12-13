extends CanvasLayer
## Pitwall: a live scoreboard, a non-blocking field and a keyboard/touch pit menu.
const UI = preload("res://visual/pitwall_ui.gd")
const MatchScoreLayout := preload("res://ui/match_score_layout.gd")
const BriefingLayout := preload("res://ui/briefing_layout.gd")
const Mark = preload("res://visual/pitwall_mark.gd")
const ArenaPicker := preload("res://visual/arena_picker.gd")
const ControlDesk := preload("res://settings/control_desk.gd")
const MatchResultPanel := preload("res://results/match_result_panel.gd")
const Feedback := preload("res://visual/match_feedback.gd")
const LiveCue := preload("res://visual/live_match_cue.gd")
const FieldGuide := preload("res://visual/field_guide.gd")
const ControllerReticle := preload("res://ui/controller_reticle.gd")
const Language := preload("res://ui/interface_language.gd")
const GARAGE := "res://scenes/livery_garage.tscn"
const TouchScroll := preload("res://ui/touch_scroll.gd")
const TRIALS := "res://scenes/driving_trials.tscn"

var game: Node3D
var root: Control
var frame: MarginContainer
var brand: PanelContainer
var field_index: Label
var arena_picker: ArenaPicker
var control_desk: ControlDesk
var control_desk_button: Button
var controller_hint: Label
var control_desk_open := false
var result_panel: MatchResultPanel
var review_result: Button
var results_open := false
var match_feedback := Feedback.new()
var zone_labels: Array[Label] = []
var cue_anchor: CenterContainer
var live_cue: LiveCue
var field_guide: FieldGuide
var controller_reticle: ControllerReticle
var left_slot: HBoxContainer
var right_slot: HBoxContainer
var score_row: HBoxContainer
var clock_stack: VBoxContainer
var team_columns: Array[VBoxContainer] = []
var team_footers: Array[BoxContainer] = []
var team_roles: Array[Label] = []
var score_layout := MatchScoreLayout.new()
var score_card: PanelContainer
var controls: Button
var timer_label: Label
var phase_label: Label
var scores: Array[Label] = []
var health: Array[ProgressBar] = []
var conditions: Array[Label] = []
var unit_names: Array[Label] = []
var tape: PanelContainer
var tape_label: Label
var shade: ColorRect
var menu: PanelContainer
var center: CenterContainer
var brief_layout := BriefingLayout.new()
var compact_brief := false
var section_label: Label
var scroll: ScrollContainer
var heading: Label
var meta: Label
var guide: Label
var resume: Button
var restart: Button
var pace_group: HBoxContainer
var pace_title: Label
var practice: Button
var standard: Button
var pace_description: Label
var garage: Button
var trials: Button
var language: Button
var english := true
var restarting := false
var last_event := ""
var _end_shown := false
var _translated: Array = []

func _ready() -> void:
	Language.initialize()
	english = Language.english
	layer = 12
	root = Control.new()
	root.name = "Pitwall"
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font = Language.font()
	root.theme = theme
	controller_reticle = ControllerReticle.new()
	root.add_child(controller_reticle)
	_build_scoreboard()
	_build_feedback()
	score_layout.bind(frame, cue_anchor, score_card, score_row, clock_stack, left_slot, right_slot, team_columns, team_footers, team_roles, conditions, zone_labels)
	field_guide = FieldGuide.new()
	root.add_child(field_guide)
	score_card.item_rect_changed.connect(func(): _place_field_guide.call_deferred())
	_build_tape()
	_build_menu()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_apply_language()

func bind_game(owner_node: Node3D) -> void:
	game = owner_node
	controller_reticle.game = game
	field_guide.bind(game)
	control_desk.bind(game)
	if game.has_signal("match_result_changed"):
		game.match_result_changed.connect(_match_result_changed)
	if game.has_method("arena_choices"):
		arena_picker.set_choices(game.arena_choices())
		game.arena.layout_changed.connect(_update_arena_previews)
		_update_arena_previews()
	refresh()

func _build_scoreboard() -> void:
	frame = MarginContainer.new()
	frame.name = "Gutter"
	root.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := UI.hbox(10)
	frame.add_child(row)
	left_slot = UI.hbox(0)
	row.add_child(left_slot)
	brand = UI.panel("Station")
	left_slot.add_child(brand)
	var identity := UI.hbox(7)
	brand.add_child(identity)
	identity.add_child(Mark.new())
	var lines := UI.vbox(0)
	identity.add_child(lines)
	lines.add_child(UI.label("PITWALL", 22, UI.WHITE, true))
	field_index = UI.label("RM  /  FIELD 01", 13, UI.DIM)
	lines.add_child(field_index)
	_spacer(row)
	score_card = UI.panel("LiveScore", 15, 8)
	row.add_child(score_card)
	score_row = UI.hbox(17)
	score_card.add_child(score_row)
	_team(score_row, 0, UI.RED)
	clock_stack = UI.vbox(0)
	clock_stack.custom_minimum_size.x = 79
	score_row.add_child(clock_stack)
	phase_label = UI.label("", 13, UI.MINT, true)
	phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_stack.add_child(phase_label)
	timer_label = UI.label("07:00", 25, UI.WHITE, true)
	timer_label.name = "MatchClock"
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock_stack.add_child(timer_label)
	_team(score_row, 1, UI.BLUE)
	_spacer(row)
	controls = UI.button("", toggle_menu)
	controls.name = "OpenMenu"
	controls.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_slot = UI.hbox(0)
	right_slot.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(right_slot)
	right_slot.add_child(controls)
	_translated.append([controls, "Menu", "菜单"])

func _team(parent: Control, team: int, color: Color) -> void:
	var column := UI.vbox(2)
	team_columns.append(column)
	column.custom_minimum_size.x = 105
	parent.add_child(column)
	var top := UI.hbox(8)
	column.add_child(top)
	var name_label := UI.label("", 14, color, true)
	unit_names.append(name_label)
	top.add_child(name_label)
	_translated.append([name_label, "RED" if team == 0 else "BLUE", "红方" if team == 0 else "蓝方"])
	_spacer(top)
	var score_value := UI.label("0", 22, UI.WHITE, true)
	score_value.name = "RedScore" if team == 0 else "BlueScore"
	scores.append(score_value)
	top.add_child(score_value)
	var bar := ProgressBar.new()
	bar.name = "Integrity"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.show_percentage = false
	bar.custom_minimum_size.y = 4
	bar.add_theme_stylebox_override("background", UI.style(UI.STROKE, UI.STROKE, 0, 0, 1))
	bar.add_theme_stylebox_override("fill", UI.style(color, color, 0, 0, 1))
	column.add_child(bar)
	health.append(bar)
	var condition := UI.label("", 13, UI.SOFT)
	column.add_child(condition)
	conditions.append(condition)
	var role := UI.label("", 12, UI.SOFT, true)
	role.name = "TeamRole"
	team_roles.append(role)
	column.add_child(role)
	_translated.append([role, "YOU" if team == 0 else "CPU", "玩家" if team == 0 else "电脑"])
	var state := UI.label("", 12, UI.MINT, true)
	state.name = "ZoneState"
	state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	state.hide()
	column.add_child(state)
	zone_labels.append(state)
	var footer := BoxContainer.new()
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.name = "HealthAndZone"
	footer.hide()
	column.add_child(footer)
	team_footers.append(footer)

func _spacer(parent: Control) -> void:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)

func _build_feedback() -> void:
	cue_anchor = CenterContainer.new()
	cue_anchor.name = "LiveCueAnchor"
	cue_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cue_anchor)
	cue_anchor.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	live_cue = LiveCue.new()
	cue_anchor.add_child(live_cue)
	frame.resized.connect(_place_feedback)
	_place_feedback()

func _place_feedback() -> void:
	var top := frame.position.y + frame.size.y + 6.0
	cue_anchor.offset_top = top
	cue_anchor.offset_bottom = top + 30.0

func _refresh_feedback() -> void:
	match_feedback.update(game)
	game.match_audio.observe_state(match_feedback.zone_status[0])
	for i in zone_labels.size():
		var state: StringName = match_feedback.zone_status[i]
		var label := zone_labels[i]
		var text := ""
		match state:
			&"scoring": text = "●  " + tr("Scoring")
			&"outside": text = "○  " + tr("Outside")
			&"disabled": text = "×  " + tr("Inactive")
		if label.text != text:
			label.text = text
		label.visible = not text.is_empty()
		label.modulate = Color.WHITE if state == &"scoring" else UI.SOFT
	var copy := ""
	match match_feedback.notice_kind:
		&"start":
			copy = tr("Match live")
		&"wind_up":
			copy = tr("Blue winding up")
		&"hp":
			var unit_tag := "RED-01" if match_feedback.notice_team == 0 else "BLUE-01"
			copy = tr("%s  /  %d HP remaining") % [unit_tag, match_feedback.notice_hp]
	live_cue.present(match_feedback.notice_kind, copy)

func _build_tape() -> void:
	tape = UI.panel("FieldFeed", 15, 9)
	root.add_child(tape)
	var row := UI.hbox(12)
	tape.add_child(row)
	row.add_child(UI.label("01  /  FEED", 13, UI.GOLD, true))
	tape_label = UI.label("", 16, UI.WHITE)
	tape_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tape_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tape_label)

func _build_menu() -> void:
	shade = ColorRect.new()
	shade.name = "MenuShade"
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("#0b141dcf")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	center = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu = UI.panel("RaceDesk", 20, 16)
	center.add_child(menu)
	scroll = TouchScroll.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	menu.add_child(scroll)
	var box := UI.vbox(9)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var eyebrow := UI.hbox(10)
	box.add_child(eyebrow)
	eyebrow.add_child(Mark.new())
	section_label = UI.label("", 15, UI.GOLD, true)
	eyebrow.add_child(section_label)
	box.add_child(UI.rule(UI.STROKE))
	heading = UI.label("", 28, UI.WHITE, true)
	box.add_child(heading)
	controller_hint = UI.label("", 13, UI.MINT)
	controller_hint.name = "ControllerHint"
	controller_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controller_hint.hide()
	box.add_child(controller_hint)
	meta = UI.label("", 16, UI.SOFT)
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(meta)
	pace_group = UI.hbox(8)
	box.add_child(pace_group)
	pace_title = UI.label("", 16, UI.SOFT, true)
	pace_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pace_group.add_child(pace_title)
	practice = _pace_button(true)
	standard = _pace_button(false)
	pace_description = UI.label("", 15, UI.MINT)
	pace_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(pace_description)
	resume = UI.button("", _primary, true)
	resume.name = "Continue"
	box.add_child(resume)
	arena_picker = ArenaPicker.new()
	box.add_child(arena_picker)
	arena_picker.requested.connect(_select_arena)
	review_result = UI.button("", _open_results)
	review_result.name = "ReviewMatchResult"
	_translated.append([review_result, "View match result", "查看本局结果"])
	review_result.hide()
	box.add_child(review_result)
	control_desk_button = UI.button("", _open_control_desk)
	control_desk_button.name = "OpenControlDesk"
	_translated.append([control_desk_button, "Controls & settings", "操作与设置"])
	box.add_child(control_desk_button)
	restart = UI.button("", _request_restart)
	restart.name = "Restart"
	box.add_child(restart)
	trials = UI.button("", _enter_trials)
	trials.name = "DrivingTrials"
	trials.visible = ResourceLoader.exists(TRIALS)
	box.add_child(trials)
	_translated.append([trials, "Driving trials", "驾驶试炼"])
	garage = UI.button("", _enter_garage)
	garage.name = "LiveryGarage"
	box.add_child(garage)
	_translated.append([garage, "Livery garage", "涂装车库"])
	language = UI.button("", _switch_language)
	language.name = "Language"
	box.add_child(language)
	guide = UI.label("", 15, UI.SOFT)
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(guide)
	brief_layout.bind(menu, box, controller_hint, arena_picker, [resume, trials, control_desk_button, garage])
	control_desk = ControlDesk.new()
	center.add_child(control_desk)
	control_desk.close_requested.connect(_close_control_desk)
	result_panel = MatchResultPanel.new()
	center.add_child(result_panel)
	result_panel.back_requested.connect(_back_from_results)
	result_panel.restart_requested.connect(_restart_from_results)
	shade.hide()

func _pace_button(is_practice: bool) -> Button:
	var btn := UI.button("", func():
		if is_instance_valid(game) and _ready_to_start() and game.has_method("set_practice_mode"):
			game.call("set_practice_mode", is_practice)
			_update_menu()
	)
	btn.name = "PracticePace" if is_practice else "StandardPace"
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.toggle_mode = true
	btn.add_theme_stylebox_override("pressed", UI.style(Color("#25423f"), UI.MINT, 14, 6))
	pace_group.add_child(btn)
	return btn

func _layout() -> void:
	if not is_instance_valid(menu):
		return
	var logical := get_viewport().get_visible_rect().size
	var touch := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	var physical := get_window().size
	# The dummy server starts at 64×64 without a real output device.
	if physical.x < 240 or physical.y < 180:
		physical = Vector2i(logical)
	var compact := touch or logical.x < 840 or (physical.x > 0 and physical.x < 820)
	var factor := 1.0
	if compact and physical.x > 0:
		# Stretch coordinates normally fit a 1440×900 desktop layout. Keep buttons
		# usable on a small window or a high-density phone instead of shrinking it.
		var density := maxf(1.0, DisplayServer.screen_get_dpi() / 160.0) if touch else 1.0
		var ideal := 0.95 * density * logical.x / float(physical.x)
		factor = clampf(ideal, 1.0, maxf(1.0, minf(logical.x / 345.0, logical.y / 235.0)))
	root.scale = Vector2.ONE * factor
	root.size = logical / factor
	var s := root.size
	compact_brief = compact or physical.y < 520
	control_desk.fit(s)
	result_panel.fit(s)
	var gutter := 10 if compact else 24
	frame.add_theme_constant_override("margin_left", gutter)
	frame.add_theme_constant_override("margin_right", gutter)
	frame.add_theme_constant_override("margin_top", gutter)
	brand.visible = not compact
	var score_scale := (get_viewport().get_final_transform() * root.get_global_transform_with_canvas()).get_scale().x
	score_layout.fit(compact, compact or physical.y < 480, s.x, score_scale)
	var size_limit := minf(540, s.x - gutter * 2)
	tape.visible = not compact and s.y > 440
	tape.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tape.offset_left = -size_limit * 0.5
	tape.offset_right = size_limit * 0.5
	tape.offset_top = -64
	tape.offset_bottom = -24
	menu.custom_minimum_size = Vector2(minf(436, maxf(260, s.x - 24)), 0)
	# A real scroll viewport keeps the last actions reachable in short aspect ratios.
	scroll.custom_minimum_size.y = minf(432.0 if ResourceLoader.exists(TRIALS) else 378.0, maxf(130, s.y - 78))
	_update_menu()
	_place_field_guide.call_deferred()

func _place_field_guide() -> void:
	# A deferred score-card resize can still be queued when the scene exits.
	if not is_inside_tree() or not is_instance_valid(field_guide):
		return
	var gutter := float(frame.get_theme_constant("margin_left"))
	var inverse := root.get_global_transform_with_canvas().affine_inverse()
	var score_left := (inverse * score_card.get_global_transform_with_canvas().origin).x
	var y := gutter
	var room := score_left - gutter - 7.0
	if brand.visible:
		var logo := brand.get_global_transform_with_canvas() * Vector2(0.0, brand.size.y)
		y = (inverse * logo).y + 9.0
	var safe_bottom := root.size.y - gutter
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or OS.get_environment("RM_FORCE_TOUCH") == "1":
		var view_size := get_viewport().get_visible_rect().size
		var extent := clampf(minf(view_size.x * 0.22, view_size.y * 0.33), 150.0, 220.0)
		safe_bottom = (inverse * Vector2(0.0, view_size.y - extent - 29.0)).y
	field_guide.fit(Vector2(gutter, y), room, safe_bottom)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			toggle_menu()
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_M and field_guide.is_visible_in_tree():
			field_guide.toggle()
			get_viewport().set_input_as_handled()

func toggle_menu() -> void:
	if not is_instance_valid(game):
		return
	if results_open:
		_back_from_results()
		return
	if control_desk_open:
		_close_control_desk()
		return
	if shade.visible:
		if restarting:
			restarting = false
			_update_menu()
			resume.grab_focus()
		elif not _finished() and not _ready_to_start():
			_close_menu()
	else:
		_open_menu()

func _open_menu() -> void:
	restarting = false
	shade.show()
	if not _finished() and not _ready_to_start():
		game.call("set_running", false)
	controls.hide()
	if game.has_method("clear_virtual_input"):
		game.call("clear_virtual_input")
	_update_menu()
	resume.grab_focus()
	refresh()

func _close_menu() -> void:
	restarting = false
	shade.hide()
	controls.show()
	# Drop keyboard focus; Space is a gameplay action outside the desk.
	var current := get_viewport().gui_get_focus_owner()
	if current:
		current.release_focus()
	game.call("set_running", true)
	refresh()

func _open_control_desk() -> void:
	if not is_instance_valid(game) or not shade.visible or game.running or restarting:
		return
	control_desk_open = true
	menu.hide()
	center.anchor_left = 0.0
	game.clear_virtual_input()
	game.camera_rig.cancel_gesture()
	_clear_optional_controller()
	control_desk.open()

func _close_control_desk(restore_focus: bool = true) -> void:
	if not control_desk_open:
		return
	control_desk_open = false
	control_desk.discard_and_hide()
	_clear_optional_controller()
	menu.show()
	_update_menu()
	if restore_focus:
		_focus_control_desk_button.call_deferred()

func _focus_control_desk_button() -> void:
	if control_desk_button.is_visible_in_tree() and not control_desk_open:
		control_desk_button.grab_focus()

func _clear_optional_controller() -> void:
	if is_instance_valid(game) and game.has_method("clear_gamepad_input"):
		game.clear_gamepad_input()

func gamepad_cancel() -> void:
	toggle_menu()

func controller_shortcut_available() -> bool:
	return _ready_to_start() and not _finished() and shade.visible and not control_desk_open and not restarting

func focus_match_start() -> void:
	if controller_shortcut_available():
		resume.grab_focus()

func _result_snapshot() -> Dictionary:
	if is_instance_valid(game) and game.has_signal("match_result_changed"):
		return game.match_result
	return {}

func _match_result_changed() -> void:
	if _result_snapshot().is_empty():
		_hide_results()
		_end_shown = false
		_update_menu()
	else:
		_open_results()

func _open_results() -> void:
	var result := _result_snapshot()
	if result.is_empty():
		return
	_close_control_desk(false)
	_end_shown = true
	results_open = true
	restarting = false
	shade.show()
	controls.hide()
	menu.hide()
	center.anchor_left = 0.0
	game.clear_virtual_input()
	game.camera_rig.cancel_gesture()
	_clear_optional_controller()
	_update_menu()
	result_panel.open(result)

func _hide_results() -> void:
	if not results_open:
		return
	results_open = false
	result_panel.clear_result()
	menu.show()
	_clear_optional_controller()

func _back_from_results() -> void:
	_hide_results()
	_update_menu()
	_focus_review_result.call_deferred()

func _focus_review_result() -> void:
	if review_result.is_visible_in_tree() and not results_open:
		review_result.grab_focus()

func _restart_from_results() -> void:
	_hide_results()
	_primary()

func _request_restart() -> void:
	if restarting:
		restarting = false
	else:
		restarting = true
	_update_menu()
	# Destructive acceptance requires a fresh selection, not repeated Enter.
	restart.grab_focus()

func _primary() -> void:
	if restarting or _finished():
		restarting = false
		_end_shown = false
		game.call("reset_match")
		_update_menu()
		resume.grab_focus()
	elif _ready_to_start():
		game.call("start_match")
		_close_menu()
	else:
		_close_menu()

func _select_arena(id: StringName) -> void:
	if _ready_to_start() and not restarting and game.has_method("set_arena"):
		game.set_arena(id)
	_update_arena_previews()

func _update_arena_previews() -> void:
	if not is_instance_valid(game) or not game.has_method("arena_choices"):
		return
	arena_picker.select(game.arena_id)
	field_index.text = "RM  /  FIELD 02" if game.arena_id == &"tide_lock" else "RM  /  FIELD 01"

func _enter_garage() -> void:
	if not (_ready_to_start() or _finished()):
		return
	if get_tree().change_scene_to_file(GARAGE) != OK:
		meta.text = _t("Could not open the livery garage.", "未能打开涂装车库。")

func _enter_trials() -> void:
	if not ResourceLoader.exists(TRIALS):
		return
	var err := get_tree().change_scene_to_file(TRIALS)
	if err != OK:
		meta.text = _t("Could not load the driving trials.", "未能加载驾驶试炼。")

func _switch_language() -> void:
	var err := Language.select(not english)
	english = Language.english
	language.tooltip_text = tr("Language was not saved on this device.") if err != OK else ""
	_apply_language()
	refresh()

func _t(en: String, zh: String) -> String:
	return en if english else zh

func _apply_language() -> void:
	for entry in _translated:
		entry[0].text = _t(entry[1], entry[2])
	language.text = "Language  /  简体中文" if english else "界面语言  /  English"
	arena_picker.refresh_language()
	control_desk.refresh_language()
	result_panel.refresh_language()
	field_guide.refresh_language(english)
	_update_menu()

func _ready_to_start() -> bool:
	return is_instance_valid(game) and game.get("match_started") == false

func _finished() -> bool:
	return is_instance_valid(game) and (game.get("match_finished") == true or float(game.get("elapsed")) >= 420.0)

func _update_menu() -> void:
	if not is_instance_valid(guide):
		return
	var ended := _finished()
	var ready_now := _ready_to_start() and not ended
	section_label.text = _t("PITWALL   /   DRIVER BRIEF", "PITWALL   /   赛前简报") if ready_now else _t("PITWALL   /   FIELD CONTROL", "PITWALL   /   赛场控制")
	shade.color = Color("#07111b60") if ready_now else Color("#0b141dcf")
	# Keep the player's red starting bay visible next to its briefing.
	center.anchor_left = 0.45 if ready_now and root.size.x >= 940 and not control_desk_open and not results_open else 0.0
	heading.text = _t("Restart the match?", "重新开始比赛？") if restarting else _t("Race desk", "赛场控制台")
	meta.text = _t("Your current score will reset.", "当前比分将清零。") if restarting else _t("Match paused. The field is on hold.", "比赛已暂停，可继续比赛或切换模式。")
	if ready_now:
		heading.text = _t("Take the red lane", "进入红方赛道")
		meta.text = _t("Pilot RED-01. Stay inside the red scoring zone to earn points. The clock starts only when you do.", "你将驾驶红方 01 号机器人。留在红方得分区内可积累分数，点击开始后才会计时。")
	if ended and not restarting:
		var winner: Variant = game.get("winner_team")
		var results: Array = game.get("score")
		heading.text = _t("Red wins", "红方获胜") if winner == 0 else (_t("Blue wins", "蓝方获胜") if winner == 1 else _t("Full time", "比赛结束"))
		meta.text = _t("Final score", "最终比分") + "    %d : %d" % [results[0], results[1]]
	resume.text = _t("Confirm restart", "确认重新开始") if restarting else (_t("Play again", "再来一局") if ended else _t("Resume match", "继续比赛"))
	restart.text = _t("Keep this match", "保留本局") if restarting else _t("Restart match", "重新开始")
	if ready_now:
		resume.text = _t("Start match", "开始比赛")
	arena_picker.visible = ready_now and not restarting and not arena_picker.choices.is_empty()
	pace_group.visible = ready_now and game.has_method("set_practice_mode")
	pace_description.visible = pace_group.visible
	if pace_group.visible:
		var easy := bool(game.get("practice_mode"))
		pace_title.text = _t("Pace", "节奏")
		practice.text = _t("Practice", "练习")
		standard.text = _t("Standard", "标准")
		practice.set_pressed_no_signal(easy)
		standard.set_pressed_no_signal(not easy)
		pace_description.text = _t("Practice: 4 s to get moving. Lighter, slower hits.", "练习：开局有 4 秒准备时间，对手节奏较慢，每次命中扣除的耐久较少。") if easy else _t("Standard: 3 s to get moving. Stronger, faster hits.", "标准：开局有 3 秒准备时间，对手出手更快，每次命中扣除的耐久更多。")
		var target_height := minf(615 if arena_picker.visible else 510, maxf(130, root.size.y - 78))
		scroll.custom_minimum_size.y = target_height
	else:
		scroll.custom_minimum_size.y = minf(432, maxf(130, root.size.y - 78))
	restart.visible = (not ended and not ready_now) or restarting
	trials.visible = not restarting and ResourceLoader.exists(TRIALS)
	garage.visible = not restarting and (ready_now or ended)
	language.visible = not restarting
	control_desk_button.visible = not restarting
	review_result.visible = ended and not restarting and not _result_snapshot().is_empty()
	guide.visible = not restarting
	var compact_launch := compact_brief and ready_now and not restarting
	control_desk_button.text = _t("Settings", "设置") if compact_launch else _t("Controls & settings", "操作与设置")
	var display_scale := (get_viewport().get_final_transform() * root.get_global_transform_with_canvas()).get_scale().x
	brief_layout.fit(compact_launch, menu.custom_minimum_size.x - 48.0, display_scale)
	refresh_input_guide()

func refresh_input_guide() -> void:
	if not is_instance_valid(controller_hint):
		return
	var attached: bool = is_instance_valid(game) and game.has_connected_controller()
	var using_pad: bool = attached and game.gamepad_enabled
	controller_hint.visible = attached and controller_shortcut_available()
	if controller_hint.visible:
		controller_hint.text = tr("Controller ready · A selects") if using_pad else tr("Press Y / △ to enable controller")
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or OS.get_environment("RM_FORCE_TOUCH") == "1":
		var touch := game.get_node_or_null("TouchControls") as CanvasLayer if is_instance_valid(game) else null
		if is_instance_valid(touch) and touch.is_left_handed():
			guide.text = _t("Right pad to drive; left pad to aim and fire. Drag to orbit; pinch to zoom.", "右侧摇杆移动，左侧瞄准发射。拖动旋转视角，双指缩放。")
		else:
			guide.text = _t("Left pad to drive; right pad to aim and fire. Drag the field to orbit; pinch to zoom.", "左侧摇杆移动，右侧瞄准发射。拖动场地旋转视角，双指缩放。")
	elif using_pad:
		guide.text = tr("Left stick: drive · Right stick: aim · RT / R2: fire")
	else:
		guide.text = _t("WASD / arrows   Move     ·     Left click   Fire\nRight drag   Orbit     ·     Wheel   Zoom", "WASD / 方向键  移动      左键  发射\n按住右键拖动  旋转视角      滚轮  缩放")

func refresh() -> void:
	if not is_instance_valid(game) or not is_instance_valid(timer_label):
		return
	var seconds := maxi(0, ceili(420.0 - float(game.get("elapsed"))))
	timer_label.text = "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var ended := _finished()
	# A match can start/reset from a keyboard or another native control while
	# the shade is already open. Synchronize the ready-only widget once.
	var has_picker := not arena_picker.choices.is_empty()
	var picker_now := _ready_to_start() and not ended and not restarting and has_picker
	if shade.visible and arena_picker.visible != picker_now:
		_update_menu()
	phase_label.text = _t("FINAL", "结束") if ended else (_t("LIVE", "进行中") if game.get("running") else _t("PAUSED", "暂停"))
	if _ready_to_start():
		phase_label.text = _t("READY", "待开始")
	phase_label.modulate = Color.WHITE if game.get("running") else UI.GOLD
	var points: Array = game.get("score")
	for i in range(mini(points.size(), 2)):
		scores[i].text = str(points[i])
	for robot in game.get("robots"):
		if not is_instance_valid(robot) or robot.is_queued_for_deletion():
			continue
		var i := int(robot.get("team"))
		if i < 0 or i >= health.size():
			continue
		var hp := clampi(int(robot.get("hp")), 0, int(robot.get("max_hp")))
		health[i].max_value = int(robot.get("max_hp"))
		health[i].value = hp
		conditions[i].text = ("%d HP" % hp) if hp > 0 else _t("DISABLED", "已退场")
		if i == 1:
			var winding: bool = game.get("opponent_winding_up") == true and game.get("running") == true
			conditions[i].modulate = UI.GOLD if winding else Color.WHITE
			if winding:
				conditions[i].text = _t("◆ WIND-UP", "◆ 准备出手")
	_refresh_feedback()
	var items: Array = game.get("events")
	if not items.is_empty():
		last_event = str(items[0])
	tape_label.text = _readable_event(last_event)
	if ended and not _end_shown:
		_end_shown = true
		if _result_snapshot().is_empty():
			_open_menu()
		else:
			_open_results()
	if not ended:
		if game.get("running") and shade.visible:
			# External resume discards any draft before leaving the desk.
			_close_control_desk(false)
			shade.hide()
			controls.show()
			var focus := get_viewport().gui_get_focus_owner()
			if focus:
				focus.release_focus()
			restarting = false
		_end_shown = false
		if not game.get("running") and not shade.visible:
			_open_menu()
	field_guide.set_live(not ended and game.get("running") and not shade.visible)

func _readable_event(raw: String) -> String:
	if _ready_to_start() or raw.begins_with("Training match ready"):
		return _t("RED-01   /   Standing by on the red lane.", "红方 01 号机器人已就位。")
	if raw.begins_with("Practice started") or raw.begins_with("Standard started"):
		return _t("Match live. Watch the blue status for its wind-up.", "比赛开始。蓝方状态栏会提示对手即将出手。")
	if raw.ends_with(" disabled"):
		return _t("%s retired.", "%s 已退场。") % raw.trim_suffix(" disabled")
	if raw.contains(" HP "):
		var bits := raw.split(" HP ", false, 1)
		if bits.size() == 2:
			return _t("%s  ·  %s HP remaining", "%s  ·  剩余耐久 %s") % [bits[0], bits[1]]
	if _finished():
		return _t("Match finished. Open the race desk for the result.", "本局已结束，可在赛场控制台查看结果。")
	if raw.contains("simulation online") or raw.is_empty():
		return _t("Match live. Drive your red unit on the field.", "比赛开始，请操控红方机器人。")
	if raw == "Simulation resumed":
		return _t("Back on the field.", "比赛继续。")
	if raw == "Simulation paused":
		return _t("Match paused.", "比赛暂停。")
	return raw
