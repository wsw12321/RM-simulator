extends PanelContainer
## Read-only rendering of one finished 3D round, not the driving-trial debrief.
signal back_requested
signal restart_requested
const UI := preload("res://visual/pitwall_ui.gd")
const Catalog := preload("res://scripts/arena_catalog.gd")
const TouchScroll := preload("res://ui/touch_scroll.gd")

var snapshot: Dictionary = {}
var header: Label
var field_value: Label
var title: Label
var reason_label: Label
var time_label: Label
var time_value: Label
var score_caption: Label
var team_roles: Array[Label] = []
var team_scores: Array[Label] = []
var team_health: Array[Label] = []
var scroll: ScrollContainer
var back_button: Button
var restart_button: Button

func _ready() -> void:
	name = "MatchResults"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UI.style(Color("#121f2a"), Color("#5d7886"), 13, 10, 10))
	var body := UI.vbox(7)
	add_child(body)
	var mast := UI.hbox(8)
	body.add_child(mast)
	header = UI.label("", 17, UI.GOLD, true)
	header.size_flags_horizontal = SIZE_EXPAND_FILL
	mast.add_child(header)
	field_value = UI.label("", 14, UI.SOFT)
	field_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	field_value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	field_value.size_flags_horizontal = SIZE_EXPAND_FILL
	field_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mast.add_child(field_value)
	body.add_child(UI.rule(UI.STROKE))
	scroll = TouchScroll.new()
	scroll.name = "MatchResultScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var detail := UI.vbox(6)
	detail.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(detail)
	var summary := UI.hbox(9)
	detail.add_child(summary)
	title = UI.label("", 30, UI.WHITE, true)
	title.name = "MatchWinner"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_child(title)
	var clock := UI.vbox(0)
	clock.custom_minimum_size.x = 117
	summary.add_child(clock)
	time_label = UI.label("", 13, UI.DIM, true)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock.add_child(time_label)
	time_value = UI.label("", 23, UI.WHITE, true)
	time_value.name = "ElapsedTime"
	time_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock.add_child(time_value)
	reason_label = UI.label("", 16, UI.SOFT)
	reason_label.name = "FinishReason"
	reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(reason_label)
	score_caption = UI.label("", 13, UI.DIM, true)
	detail.add_child(score_caption)
	var scores := UI.hbox(8)
	detail.add_child(scores)
	_team(scores, 0)
	_team(scores, 1)
	var footer := UI.hbox(8)
	body.add_child(footer)
	back_button = _button(footer, "BackToRaceDesk", back_requested.emit, false)
	restart_button = _button(footer, "RestartToBriefing", restart_requested.emit, true)
	back_button.focus_next = back_button.get_path_to(restart_button)
	back_button.focus_previous = back_button.get_path_to(restart_button)
	restart_button.focus_next = restart_button.get_path_to(back_button)
	restart_button.focus_previous = restart_button.get_path_to(back_button)
	hide()

func _team(to: HBoxContainer, index: int) -> void:
	var color := UI.RED if index == 0 else UI.BLUE
	var card := UI.panel("PlayerResult" if index == 0 else "ComputerResult", 11, 6)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UI.style(Color("#2a2b34") if index == 0 else Color("#1a303f"), color.darkened(0.25), 10, 6, 8))
	to.add_child(card)
	var stack := UI.vbox(0)
	card.add_child(stack)
	var ident := UI.label("", 14, color, true)
	ident.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(ident)
	team_roles.append(ident)
	var score_row := UI.hbox(5)
	stack.add_child(score_row)
	var count := UI.label("", 32, UI.WHITE, true)
	count.name = "RedFinalScore" if index == 0 else "BlueFinalScore"
	count.size_flags_horizontal = SIZE_EXPAND_FILL
	score_row.add_child(count)
	team_scores.append(count)
	var hp := UI.label("", 14, UI.SOFT)
	hp.name = "RedFinalHP" if index == 0 else "BlueFinalHP"
	hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score_row.add_child(hp)
	team_health.append(hp)

func fit(available: Vector2) -> void:
	custom_minimum_size.x = minf(576.0, available.x - 22.0)
	scroll.custom_minimum_size.y = clampf(available.y - 140.0, 60.0, 218.0)

func open(report: Dictionary) -> void:
	if report.is_empty():
		return
	snapshot = report
	refresh_language()
	scroll.scroll_vertical = 0
	scroll.set_deferred("scroll_vertical", 0)
	show()
	_focus_back.call_deferred()

func clear_result() -> void:
	hide()
	snapshot = {}

func refresh_language() -> void:
	if snapshot.is_empty():
		return
	header.text = tr("Match result")
	var field := Catalog.find(snapshot.arena_id)
	field_value.text = tr(field.get("title", "Arena"))
	var winner: int = snapshot.winner_team
	title.text = tr("Red wins") if winner == 0 else (tr("Blue wins") if winner == 1 else tr("Draw"))
	title.add_theme_color_override("font_color", UI.RED if winner == 0 else (UI.BLUE if winner == 1 else UI.GOLD))
	time_label.text = tr("Elapsed time")
	time_value.text = _time(snapshot.elapsed_ms)
	match snapshot.reason:
		&"time_limit":
			reason_label.text = tr("Time expired with equal scores.") if winner < 0 else tr("Time expired. The higher score decides the match.")
		&"disabled":
			var disabled: int = snapshot.disabled_team
			if disabled == 0 or disabled == 1:
				reason_label.text = tr("%s was disabled. Score did not decide the result.") % ("RED-01" if disabled == 0 else "BLUE-01")
			else:
				reason_label.text = tr("A unit was disabled. Score did not decide the result.")
		_:
			reason_label.text = tr("The round ended.")
	score_caption.text = tr("Final score")
	team_roles[0].text = tr("YOU  /  RED-01")
	team_roles[1].text = tr("CPU  /  BLUE-01")
	team_scores[0].text = str(snapshot.score_red)
	team_scores[1].text = str(snapshot.score_blue)
	team_health[0].text = tr("%d HP") % snapshot.hp_red if snapshot.hp_red >= 0 else "—"
	team_health[1].text = tr("%d HP") % snapshot.hp_blue if snapshot.hp_blue >= 0 else "—"
	back_button.text = tr("Back to race desk")
	restart_button.text = tr("Set up rematch")
	restart_button.tooltip_text = tr("Return to the briefing. The next match stays stopped until you start it.")

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed:
		return
	var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var page := maxi(30, floori(scroll.size.y * 0.8))
	match key:
		KEY_PAGEUP: scroll.scroll_vertical -= page
		KEY_PAGEDOWN: scroll.scroll_vertical += page
		KEY_HOME: scroll.scroll_vertical = 0
		KEY_END: scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
		_: return
	get_viewport().set_input_as_handled()

func _focus_back() -> void:
	if back_button.is_visible_in_tree():
		back_button.grab_focus()

func _button(parent: Control, node_name: String, intent: Callable, primary: bool) -> Button:
	var button := UI.button("", intent, primary)
	button.name = node_name
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", UI.style(UI.GOLD if primary else UI.SURFACE, UI.GOLD if primary else UI.STROKE, 8, 6))
	parent.add_child(button)
	return button

func _time(ms: int) -> String:
	var whole := floori(ms / 1000.0)
	return "%02d:%02d.%03d" % [floori(whole / 60.0), whole % 60, ms % 1000]
