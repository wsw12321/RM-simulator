extends Control
## Read-only presentation of the finished run. No re-scoring or record writes.
signal dismissed
signal retried

const ReviewScroll := preload("res://training/trial_debrief_scroll.gd")
const Score := preload("res://training/trial_score.gd")
const INK := Color("122431")
const FIELD := Color("0d1c27")
const LINE := Color("2c4351")
const WHITE := Color("e5f2f7")
const MUTED := Color("9db4c1")
const MINT := Color("71e1cb")
const AMBER := Color("ffc17e")
const GOLD := Color("ffd489")
const SILVER := Color("baddf1")

var report: Dictionary = {}
var course_title := ""
var panel: PanelContainer
var scroll: ScrollContainer
var columns: BoxContainer
var banner_text: BoxContainer
var title: Label
var course_label: Label
var close_button: Button
var retry_button: Button
var total_label: Label
var record_label: Label
var splits_label: Label
var split_rows: VBoxContainer

func _ready() -> void:
	name = "RunDebrief"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color(0.016, 0.037, 0.052, 0.76)
	veil.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = _surface(INK, Color("4c7183"), 14, 0)
	add_child(panel)
	var contents := _stack(0)
	panel.add_child(contents)
	var banner := _surface(Color("193243"), Color("315265"), 0, 14)
	contents.add_child(banner)
	banner_text = BoxContainer.new()
	banner_text.vertical = true
	banner_text.mouse_filter = MOUSE_FILTER_IGNORE
	banner_text.add_theme_constant_override("separation", 3)
	banner.add_child(banner_text)
	title = _label("", 24, WHITE)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	banner_text.add_child(title)
	course_label = _label("", 16, MINT)
	course_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	course_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	course_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_text.add_child(course_label)

	scroll = ReviewScroll.new()
	scroll.name = "DebriefScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = false
	scroll.scroll_deadzone = 8
	contents.add_child(scroll)
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	scroll.add_child(margin)
	columns = BoxContainer.new()
	columns.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_theme_constant_override("separation", 14)
	margin.add_child(columns)

	var footer := _surface(Color("193243"), Color("315265"), 0, 10)
	contents.add_child(footer)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 10)
	footer.add_child(controls)
	close_button = _action("CloseReport", dismissed.emit)
	retry_button = _action("RetryRun", retried.emit)
	var primary := _style(Color("225747"), Color("76ddc4"), 7, 9)
	retry_button.add_theme_stylebox_override("normal", primary)
	retry_button.add_theme_stylebox_override("hover", _style(Color("2f705d"), MINT, 7, 9))
	retry_button.add_theme_stylebox_override("pressed", _style(Color("32745f"), MINT, 7, 9))
	controls.add_child(close_button)
	controls.add_child(retry_button)
	for button in [close_button, retry_button]:
		var other := retry_button if button == close_button else close_button
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			button.set_focus_neighbor(side, button.get_path_to(other))
		button.focus_next = button.get_path_to(other)
		button.focus_previous = button.get_path_to(other)
	resized.connect(_fit)
	# Godot can compute a larger interim minimum before text is laid out.
	panel.minimum_size_changed.connect(func(): _fit.call_deferred())
	hide()

func set_result(value: Dictionary, raw_course_title: String) -> void:
	report = value
	course_title = raw_course_title
	if report.is_empty():
		hide()
		return
	_apply_copy()
	open()

func open() -> void:
	if report.is_empty():
		return
	scroll.scroll_vertical = 0
	scroll.set_deferred("scroll_vertical", 0)
	show()
	_fit.call_deferred()
	_focus_close.call_deferred()

func _focus_close() -> void:
	if close_button.is_visible_in_tree():
		close_button.grab_focus()

func _fit() -> void:
	if panel == null or not visible:
		return
	var inset := 12.0 if size.y < 540.0 or size.x < 800.0 else 26.0
	var width := minf(1040.0, size.x - inset * 2.0)
	var height := minf(658.0, size.y - inset * 2.0)
	columns.vertical = width < 840.0
	banner_text.vertical = height >= 465.0 or width < 445.0
	course_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if banner_text.vertical else HORIZONTAL_ALIGNMENT_RIGHT
	panel.size = Vector2(width, height)
	panel.position = (size - panel.size) * 0.5

func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed:
		return
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	var distance := maxi(24, floori(scroll.size.y * 0.8))
	match code:
		KEY_PAGEUP: scroll.scroll_vertical -= distance
		KEY_PAGEDOWN: scroll.scroll_vertical += distance
		KEY_HOME: scroll.scroll_vertical = 0
		KEY_END: scroll.scroll_vertical = ceili(scroll.get_v_scroll_bar().max_value)
		_: return
	get_viewport().set_input_as_handled()

func _apply_copy() -> void:
	if report.is_empty():
		return
	title.text = tr("Run debrief")
	course_label.text = tr(course_title)
	close_button.text = tr("Close report")
	retry_button.text = tr("Run again")
	close_button.tooltip_text = tr("Return to the course without starting another run.")
	retry_button.tooltip_text = tr("Reset the course and begin a new countdown.")
	for child in columns.get_children():
		columns.remove_child(child)
		child.queue_free()
	var summary := _stack(10)
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.size_flags_stretch_ratio = 0.91
	columns.add_child(summary)
	_add_summary(summary)
	var splits := _card(columns, FIELD, LINE, 13)
	splits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_splits(splits.get_child(0))

func _add_summary(to: VBoxContainer) -> void:
	var timing: VBoxContainer = _card(to, FIELD, Color("3a665f"), 14).get_child(0)
	var ribbon := HBoxContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.add_theme_constant_override("separation", 12)
	timing.add_child(ribbon)
	var caption := _label(tr("Official time"), 18, WHITE)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ribbon.add_child(caption)
	var medal: String = report.medal
	var accent := GOLD if medal == "GOLD" else (SILVER if medal == "SILVER" else MINT)
	var medal_tag := _surface(Color("263c42"), accent.darkened(0.50), 5, 5)
	medal_tag.custom_minimum_size.x = 98.0
	var award := _label(tr(medal), 16, accent)
	award.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	medal_tag.add_child(award)
	ribbon.add_child(medal_tag)

	total_label = _label(_seconds(report.total_ms), 45, MINT)
	total_label.name = "OfficialTime"
	timing.add_child(total_label)
	timing.add_child(_label(tr("Drive %s  +  penalties %s") % [_seconds(report.elapsed_ms), _seconds(report.penalty_ms)], 17))
	var penalty_line := tr("No penalties.") if report.penalty_count == 0 else tr("Contacts: %d (+%s)  ·  Recoveries: %d (+%s)") % [report.contacts, _seconds(report.contact_penalty_ms), report.recoveries, _seconds(report.recovery_penalty_ms)]
	timing.add_child(_label(penalty_line, 16, MUTED if report.penalty_count == 0 else AMBER))

	var result: VBoxContainer = _card(to, FIELD, LINE, 14).get_child(0)
	result.add_child(_label(tr("Medal targets"), 19, WHITE))
	result.add_child(_label(tr("Gold ≤ %s  ·  Silver ≤ %s") % [_seconds(report.gold_limit_ms), _seconds(report.silver_limit_ms)], 16))
	var rationale := tr("Gold target met. %s under the limit.") % _seconds(report.medal_gap_ms)
	if medal == "GOLD" and report.medal_gap_ms == 0:
		rationale = tr("Gold target matched exactly.")
	elif medal != "GOLD":
		rationale = tr("%s over the %s target.") % [_seconds(report.medal_gap_ms), tr(report.medal_target)]
	result.add_child(_label(rationale, 16, accent))

	var record_card: VBoxContainer = _card(to, FIELD, LINE, 14).get_child(0)
	record_card.add_child(_label(tr("Personal best"), 19, WHITE))
	if report.previous_best_ms >= 0:
		record_card.add_child(_label(tr("Before this run: %s") % _seconds(report.previous_best_ms), 16))
	var record_copy := ""
	match report.record_status:
		"FIRST": record_copy = tr("First recorded time on this course.")
		"IMPROVED": record_copy = tr("%s faster than your previous best.") % _seconds(-report.best_delta_ms)
		"TIED": record_copy = tr("Matched your previous best.")
		"NOT_IMPROVED": record_copy = tr("%s slower than your previous best.") % _seconds(report.best_delta_ms)
		_: record_copy = tr("This run did not qualify for a record.")
	if report.save_status == "FAILED":
		if report.record_status == "FIRST":
			record_copy = tr("No previous best. This time could not be saved.")
		else:
			record_copy += "\n" + tr("New best not saved. Your previous record is unchanged.")
	elif report.save_status == "SUPERSEDED":
		var kept := tr("An equal or faster time was saved during this run.")
		record_copy = kept if report.record_status == "FIRST" else record_copy + "\n" + kept
	record_label = _label(record_copy, 16, AMBER if report.save_status == "FAILED" else (MINT if report.personal_best else MUTED))
	record_label.name = "RecordStatus"
	record_card.add_child(record_label)

func _add_splits(to: VBoxContainer) -> void:
	to.add_child(_label(tr("Checkpoint splits"), 21, WHITE))
	var has_reference := false
	for row: Dictionary in report.split_rows:
		has_reference = has_reference or row.has("previous_best_ms")
	splits_label = _label(tr("Cumulative times include penalties already incurred."), 16)
	if not has_reference:
		splits_label.text += "\n" + tr("No earlier checkpoint times for this course.")
	splits_label.name = "SplitExplanation"
	to.add_child(splits_label)
	split_rows = _stack(4)
	split_rows.name = "CheckpointRows"
	to.add_child(split_rows)
	var header := _split_cells(split_rows, false, LINE)
	_cells(header, [tr("Gate"), tr("This run"), tr("Prior best"), tr("Difference")], [MUTED, MUTED, MUTED, MUTED])
	for row: Dictionary in report.split_rows:
		var has_split := row.has("previous_best_ms") and row.has("delta_ms")
		var change: int = row.get("delta_ms", 0)
		var difference := "—"
		var tone := MUTED
		if has_split:
			if change == 0:
				difference = tr("Tied")
			else:
				difference = (tr("%s ahead") if change < 0 else tr("%s behind")) % _seconds(absi(change))
				tone = MINT if change < 0 else AMBER
		var value := _seconds(row.previous_best_ms) if has_split else "—"
		var line := _split_cells(split_rows, true, Color("142a38") if row.gate % 2 == 0 else Color("193441"))
		line.get_parent().name = "Checkpoint%02d" % row.gate
		_cells(line, ["%02d" % row.gate, _seconds(row.elapsed_ms), value, difference], [MINT, WHITE, MUTED, tone])

func _split_cells(parent: Control, show_border: bool, tint: Color) -> HBoxContainer:
	var bar := _surface(tint, LINE if show_border else tint, 5, 7, 5)
	parent.add_child(bar)
	var cells := HBoxContainer.new()
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cells.add_theme_constant_override("separation", 7)
	bar.add_child(cells)
	return cells

func _cells(to: HBoxContainer, labels: Array, colors: Array) -> void:
	for i in labels.size():
		var label := _label(labels[i], 16, colors[i])
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if i == 0:
			label.custom_minimum_size.x = 42
		else:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.size_flags_stretch_ratio = 1.32 if i == 3 else 1.0
		to.add_child(label)

func _seconds(ms: int) -> String:
	return Score.seconds_text(ms)

func _action(node_name: String, callback: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.custom_minimum_size.y = 48
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	return button

func _label(copy: String, size_px: int, tint: Color = MUTED) -> Label:
	var label := Label.new()
	label.text = copy
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", tint)
	return label

func _stack(gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", gap)
	return box

func _card(parent: Control, bg: Color, rule: Color, padding: float) -> PanelContainer:
	var card := _surface(bg, rule, 9, padding)
	parent.add_child(card)
	card.add_child(_stack(6))
	return card

func _surface(bg: Color, rule: Color, radius: int, inset_x: float, inset_y: float = -1.0) -> PanelContainer:
	var surface := PanelContainer.new()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_theme_stylebox_override("panel", _style(bg, rule, radius, inset_x, inset_y))
	return surface

func _style(bg: Color, rule: Color, radius: int, inset_x: float, inset_y: float = -1.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = rule
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = inset_x
	style.content_margin_right = inset_x
	style.content_margin_top = inset_x if inset_y < 0.0 else inset_y
	style.content_margin_bottom = style.content_margin_top
	return style
