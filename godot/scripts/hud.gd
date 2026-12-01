extends CanvasLayer
## Pitwall: a live scoreboard, a non-blocking field and a keyboard/touch pit menu.
const UI = preload("res://visual/pitwall_ui.gd")
const Mark = preload("res://visual/pitwall_mark.gd")
const HAN = preload("res://visual/type/pitwall-han.otf")
const TRIALS := "res://scenes/driving_trials.tscn"
const PREFS := "user://pitwall_ui.cfg"

var game: Node3D
var root: Control
var frame: MarginContainer
var brand: PanelContainer
var left_slot: HBoxContainer
var right_slot: HBoxContainer
var score_row: HBoxContainer
var clock_stack: VBoxContainer
var team_columns: Array[VBoxContainer] = []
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
var scroll: ScrollContainer
var heading: Label
var meta: Label
var guide: Label
var resume: Button
var restart: Button
var trials: Button
var language: Button
var english := true
var restarting := false
var last_event := ""
var _end_shown := false
var _translated: Array = []

func _ready() -> void:
	var prefs := ConfigFile.new()
	english = not TranslationServer.get_locale().begins_with("zh")
	if prefs.load(PREFS) == OK:
		english = prefs.get_value("hud", "english", english) == true
	layer = 12
	root = Control.new()
	root.name = "Pitwall"
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var typeface := FontVariation.new()
	typeface.base_font = ThemeDB.fallback_font
	typeface.fallbacks = [HAN]
	var theme := Theme.new()
	theme.default_font = typeface
	root.theme = theme
	_build_scoreboard()
	_build_tape()
	_build_menu()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_apply_language()

func bind_game(owner_node: Node3D) -> void:
	game = owner_node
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
	lines.add_child(UI.label("RM  /  FIELD 01", 13, UI.DIM))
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

func _spacer(parent: Control) -> void:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(spacer)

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
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu = UI.panel("RaceDesk", 20, 16)
	center.add_child(menu)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	menu.add_child(scroll)
	var box := UI.vbox(9)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var eyebrow := UI.hbox(10)
	box.add_child(eyebrow)
	eyebrow.add_child(Mark.new())
	eyebrow.add_child(UI.label("PITWALL   /   FIELD CONTROL", 15, UI.GOLD, true))
	box.add_child(UI.rule(UI.STROKE))
	heading = UI.label("", 28, UI.WHITE, true)
	box.add_child(heading)
	meta = UI.label("", 16, UI.SOFT)
	meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(meta)
	resume = UI.button("", _primary, true)
	resume.name = "Continue"
	box.add_child(resume)
	restart = UI.button("", _request_restart)
	restart.name = "Restart"
	box.add_child(restart)
	trials = UI.button("", _enter_trials)
	trials.name = "DrivingTrials"
	trials.visible = ResourceLoader.exists(TRIALS)
	box.add_child(trials)
	_translated.append([trials, "Driving trials", "驾驶试炼"])
	language = UI.button("", _switch_language)
	language.name = "Language"
	box.add_child(language)
	guide = UI.label("", 15, UI.SOFT)
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(guide)
	shade.hide()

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
	var gutter := 10 if compact else 24
	frame.add_theme_constant_override("margin_left", gutter)
	frame.add_theme_constant_override("margin_right", gutter)
	frame.add_theme_constant_override("margin_top", gutter)
	left_slot.visible = not compact
	left_slot.custom_minimum_size.x = 175 if not compact else 0
	right_slot.custom_minimum_size.x = 175 if not compact else 0
	brand.visible = not compact
	for col in team_columns:
		col.custom_minimum_size.x = 62 if s.x < 510 else 105
	score_row.add_theme_constant_override("separation", 7 if s.x < 510 else 17)
	clock_stack.custom_minimum_size.x = 62 if s.x < 510 else 79
	var size_limit := minf(540, s.x - gutter * 2)
	tape.visible = not compact and s.y > 440
	tape.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tape.offset_left = -size_limit * 0.5
	tape.offset_right = size_limit * 0.5
	tape.offset_top = -64
	tape.offset_bottom = -24
	menu.custom_minimum_size = Vector2(minf(404, maxf(260, s.x - 24)), 0)
	# A real scroll viewport keeps the last actions reachable in short aspect ratios.
	scroll.custom_minimum_size.y = minf(432.0 if ResourceLoader.exists(TRIALS) else 378.0, maxf(130, s.y - 78))
	_update_menu()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
		toggle_menu()
		get_viewport().set_input_as_handled()

func toggle_menu() -> void:
	if not is_instance_valid(game):
		return
	if shade.visible:
		if restarting:
			restarting = false
			_update_menu()
			resume.grab_focus()
		elif not _finished():
			_close_menu()
	else:
		_open_menu()

func _open_menu() -> void:
	restarting = false
	shade.show()
	if not _finished():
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
		_close_menu()
	else:
		_close_menu()

func _enter_trials() -> void:
	if not ResourceLoader.exists(TRIALS):
		return
	var err := get_tree().change_scene_to_file(TRIALS)
	if err != OK:
		meta.text = _t("Could not load the driving trials.", "未能加载驾驶试炼。")

func _switch_language() -> void:
	english = not english
	var prefs := ConfigFile.new()
	prefs.set_value("hud", "english", english)
	prefs.save(PREFS)
	_apply_language()
	refresh()

func _t(en: String, zh: String) -> String:
	return en if english else zh

func _apply_language() -> void:
	for entry in _translated:
		entry[0].text = _t(entry[1], entry[2])
	language.text = "Language  /  简体中文" if english else "界面语言  /  English"
	_update_menu()

func _finished() -> bool:
	return is_instance_valid(game) and (game.get("match_finished") == true or float(game.get("elapsed")) >= 420.0)

func _update_menu() -> void:
	if not is_instance_valid(guide):
		return
	var ended := _finished()
	heading.text = _t("Restart the match?", "重新开始比赛？") if restarting else _t("Race desk", "赛场控制台")
	meta.text = _t("Your current score will reset.", "当前比分将清零。") if restarting else _t("Match paused. The field is on hold.", "比赛已暂停，可继续比赛或切换模式。")
	if ended and not restarting:
		var winner: Variant = game.get("winner_team")
		var results: Array = game.get("score")
		heading.text = _t("Red wins", "红方获胜") if winner == 0 else (_t("Blue wins", "蓝方获胜") if winner == 1 else _t("Full time", "比赛结束"))
		meta.text = _t("Final score", "最终比分") + "    %d : %d" % [results[0], results[1]]
	resume.text = _t("Confirm restart", "确认重新开始") if restarting else (_t("Play again", "再来一局") if ended else _t("Resume match", "继续比赛"))
	restart.text = _t("Keep this match", "保留本局") if restarting else _t("Restart match", "重新开始")
	restart.visible = not ended or restarting
	trials.visible = not restarting and ResourceLoader.exists(TRIALS)
	language.visible = not restarting
	guide.visible = not restarting
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		guide.text = _t("Drive with the left pad. Drag the field to orbit; pinch to zoom.", "左侧摇杆移动，拖动场地旋转视角，双指缩放。")
	else:
		guide.text = _t("WASD / arrows   Move     ·     Left click   Fire\nRight drag   Orbit     ·     Wheel   Zoom", "WASD / 方向键  移动      左键  发射\n按住右键拖动  旋转视角      滚轮  缩放")

func refresh() -> void:
	if not is_instance_valid(game) or not is_instance_valid(timer_label):
		return
	var seconds := maxi(0, ceili(420.0 - float(game.get("elapsed"))))
	timer_label.text = "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	var ended := _finished()
	phase_label.text = _t("FINAL", "结束") if ended else (_t("LIVE", "进行中") if game.get("running") else _t("HOLD", "暂停"))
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
	var items: Array = game.get("events")
	if not items.is_empty():
		last_event = str(items[0])
	tape_label.text = _readable_event(last_event)
	if ended and not _end_shown:
		_end_shown = true
		_open_menu()
	if not ended:
		if game.get("running") and shade.visible:
			# External resume or keyboard restart can bypass the desk button.
			shade.hide()
			controls.show()
			var focus := get_viewport().gui_get_focus_owner()
			if focus:
				focus.release_focus()
			restarting = false
		_end_shown = false
		if not game.get("running") and not shade.visible:
			_open_menu()

func _readable_event(raw: String) -> String:
	if raw.contains("simulation online") or raw.is_empty():
		return _t("Match live. Drive your red unit on the field.", "比赛开始，请操控红方机器人。")
	if raw == "Simulation resumed":
		return _t("Back on the field.", "比赛继续。")
	if raw == "Simulation paused":
		return _t("Match paused.", "比赛暂停。")
	return raw
