extends Control
## Read-only view of local, validated timed results. Selecting resets to READY.
signal dismissed
signal course_chosen(index: int)

const Language := preload("res://ui/interface_language.gd")
const Score := preload("res://training/trial_score.gd")
const Records := preload("res://training/trial_records.gd")
const PAPER := Color("e3eee9")
const MUTED := Color("9ab1b3")
const MINT := Color("82dfb7")
const GOLD := Color("ffd489")
const SILVER := Color("baddf1")

var card: PanelContainer
var margin: MarginContainer
var kicker: Label
var heading: Label
var count_label: Label
var explanation: Label
var close_button: Button
var rows: VBoxContainer
var route_buttons: Array[Button] = []
var time_labels: Array[Label] = []
var status_labels: Array[Label] = []
var route_labels: Array[Label] = []
var goal_labels: Array[Label] = []

func _ready() -> void:
	name = "TrainingLogbook"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color("09161eea")
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = _panel(Color("122b34"),Color("638982"),9,0)
	add_child(card)
	margin = MarginContainer.new()
	card.add_child(margin)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",4)
	margin.add_child(stack)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation",14)
	stack.add_child(head)
	var title := VBoxContainer.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_constant_override("separation",0)
	head.add_child(title)
	kicker = _label(title,13,MINT)
	heading = _label(title,23,PAPER)
	count_label = _label(head,15,MINT)
	close_button = _button("CloseLogbook")
	close_button.pressed.connect(dismissed.emit)
	head.add_child(close_button)
	rows = VBoxContainer.new()
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",4)
	stack.add_child(rows)
	explanation = _label(stack,13,MUTED)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	resized.connect(_fit)
	card.minimum_size_changed.connect(func(): _fit.call_deferred())
	hide()

func open_sheet(courses: Array[Dictionary], active: int, best_for_course: Callable) -> void:
	if courses.is_empty() or not best_for_course.is_valid():
		return
	for node in rows.get_children():
		rows.remove_child(node)
		node.queue_free()
	route_buttons.clear()
	time_labels.clear()
	status_labels.clear()
	route_labels.clear()
	goal_labels.clear()
	kicker.text = _copy("LOGBOOK  /  ON THIS DEVICE", "驾驶档案  /  仅此设备")
	heading.text = _copy("Training progress","训练进度")
	close_button.text = _copy("Close","关闭")
	explanation.text = _copy("Best times come from timed trials. Free practice does not save a time.","最佳成绩来自计时试炼；自由练习不保存成绩。")
	var saved := 0
	for i in courses.size():
		var course := courses[i]
		var best := float(best_for_course.call(course.id))
		var valid := Records.qualifies(best)
		if valid:
			saved += 1
		_course_row(course,i,i==active,Score.milliseconds(best) if valid else 0)
	count_label.text = (_copy("%d / %d recorded","%d / %d 已有记录")) % [saved,courses.size()]
	var loop: Array[Button] = [close_button]
	loop.append_array(route_buttons)
	for i in loop.size():
		var next := loop[(i+1)%loop.size()]
		var prev := loop[posmod(i-1,loop.size())]
		loop[i].focus_next = loop[i].get_path_to(next)
		loop[i].focus_previous = loop[i].get_path_to(prev)
		loop[i].focus_neighbor_bottom = loop[i].focus_next
		loop[i].focus_neighbor_top = loop[i].focus_previous
	show()
	_fit()
	route_buttons[clampi(active,0,route_buttons.size()-1)].grab_focus()

func _course_row(data: Dictionary, index: int, active: bool, best_ms: int) -> void:
	var sheet := _panel(Color("1c3b40") if active else Color("162f39"),Color("77b3a6") if active else Color("2b4650"),6,5)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows.add_child(sheet)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",9)
	sheet.add_child(line)
	var fact := VBoxContainer.new()
	fact.add_theme_constant_override("separation",0)
	fact.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(fact)
	var title := _label(fact,16,PAPER)
	title.text = tr(data.title)
	route_labels.append(title)
	var details := HBoxContainer.new()
	details.add_theme_constant_override("separation", 8)
	fact.add_child(details)
	var secondary := _label(details,12,MINT if active else MUTED)
	secondary.text = (_copy("%d gates","%d 道门") % data.gates.size())
	if active:
		secondary.text += _copy("  ·  Current","  ·  当前赛道")
	var gold_ms := Score.milliseconds(data.gold)
	var silver_ms := Score.milliseconds(data.silver)
	var has_record := best_ms > 0
	var progress := Score.medal_result(best_ms, gold_ms, silver_ms) if has_record else {}
	var goal := _label(details, 12, MUTED)
	goal.text = tr("Silver ≤ %s") % Score.seconds_text(silver_ms)
	if has_record:
		if progress.medal == "GOLD":
			goal.text = tr("Gold ≤ %s") % Score.seconds_text(gold_ms)
		else:
			var goal_template := tr("%s faster for Gold") if progress.target == "GOLD" else tr("%s faster for Silver")
			goal.text = goal_template % Score.seconds_text(progress.gap_ms)
	goal_labels.append(goal)
	var tempo := VBoxContainer.new()
	tempo.add_theme_constant_override("separation",0)
	tempo.custom_minimum_size.x = 96
	line.add_child(tempo)
	var caption_color := MUTED
	if has_record:
		caption_color = GOLD if progress.medal == "GOLD" else (SILVER if progress.medal == "SILVER" else MINT)
	var best_caption := _label(tempo,12,caption_color)
	best_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	best_caption.text = _copy("No timed record","暂无成绩")
	if has_record:
		best_caption.text = "%s · %s" % [_copy("Local best","本机最佳"), tr(progress.medal)]
	status_labels.append(best_caption)
	var best_value := _label(tempo,17,PAPER if has_record else MUTED)
	best_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	best_value.text = Score.clock(best_ms) if has_record else "—"
	time_labels.append(best_value)
	var choose := _button("ChooseCourse%02d" % (index+1))
	choose.text = _copy("Keep" if active else "Choose","保留" if active else "选择")
	choose.tooltip_text = "%s · %s %s · %s" % [title.text,best_caption.text,best_value.text,goal.text]
	choose.pressed.connect(func(): course_chosen.emit(index))
	line.add_child(choose)
	route_buttons.append(choose)

func _fit() -> void:
	if not visible:
		return
	var compact := size.y < 470 or size.x < 780
	var gutter := 8.0 if compact else 22.0
	var pad := 8 if compact else 16
	for side in ["top","left","bottom","right"]:
		var key: String = "margin_" + side
		if margin.get_theme_constant(key) != pad:
			margin.add_theme_constant_override(key,pad)
	card.size = Vector2(minf(760,size.x-gutter*2),minf(440,size.y-gutter*2))
	card.position = ((size-card.size)/2.0).round()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var code: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if code == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			dismissed.emit()

func _label(parent: Node, pixels: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size",pixels)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _button(key: String) -> Button:
	var control := Button.new()
	control.name = key
	control.custom_minimum_size = Vector2(58,44)
	control.focus_mode = Control.FOCUS_ALL
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return control

func _panel(color: Color, border: Color, radius: int, inset: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	for side in [SIDE_TOP,SIDE_BOTTOM,SIDE_LEFT,SIDE_RIGHT]:
		style.set_content_margin(side,inset)
	panel.add_theme_stylebox_override("panel",style)
	return panel

func _copy(en: String, zh: String) -> String:
	return en if Language.english else zh
