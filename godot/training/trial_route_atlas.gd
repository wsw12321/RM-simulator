extends Control
## Track notes used only in READY. Inspect a leg or stage untimed practice there.
signal dismissed
signal practice_requested(leg: int)
const Language := preload("res://ui/interface_language.gd")
const Chart := preload("res://training/trial_route_chart.gd")
var course: Dictionary = {}
var leg := 0
var chart: Chart
var title: Label
var kicker: Label
var note: Label
var detail: Label
var serial: Label
var close_button: Button
var practice_button: Button
var prev_button: Button
var next_button: Button
var card: PanelContainer
var margin: MarginContainer

func _ready() -> void:
	name = "CourseRouteAtlas"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color("08151deb")
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = PanelContainer.new()
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("132b37")
	paper.border_color = Color("71958f")
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(8)
	card.add_theme_stylebox_override("panel",paper)
	add_child(card)
	margin = MarginContainer.new()
	card.add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",5)
	margin.add_child(page)
	var header := HBoxContainer.new()
	page.add_child(header)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation",0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(names)
	kicker = _label(names,13,Color("91dfc4"))
	title = _label(names,19,Color("f1efdf"))
	practice_button = _button(header,"PracticeFromLeg",func(): practice_requested.emit(leg))
	close_button = _button(header,"CloseAtlas",func(): dismissed.emit())
	chart = Chart.new()
	chart.clip_contents = true
	chart.mouse_filter = Control.MOUSE_FILTER_STOP
	chart.gate_chosen.connect(_inspect_leg)
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(chart)
	note = _label(page,13,Color("bfd0cd"))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var controls := HBoxContainer.new()
	page.add_child(controls)
	prev_button = _button(controls,"PreviousLeg",func(): turn_page(-1))
	var readout := VBoxContainer.new()
	readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	readout.add_theme_constant_override("separation",0)
	controls.add_child(readout)
	serial = _label(readout,12,Color("91dfc4"))
	detail = _label(readout,17,Color("f1efdf"))
	for field in [detail,serial]:
		field.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	next_button = _button(controls,"NextLeg",func(): turn_page(1))
	var loop := [close_button,prev_button,next_button,practice_button]
	for i in loop.size():
		loop[i].focus_next = loop[i].get_path_to(loop[(i+1)%loop.size()])
		loop[i].focus_previous = loop[i].get_path_to(loop[posmod(i-1,loop.size())])
	resized.connect(_fit)
	# Wrapping a newly populated note can give Container one interim minimum
	# at width zero. Recenter once its final layout metrics settle.
	card.minimum_size_changed.connect(func(): _fit.call_deferred())
	hide()

func _label(parent: Node, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _button(parent: Node, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.custom_minimum_size = Vector2(44,44)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func open_sheet(data: Dictionary, initial_leg: int = 0) -> void:
	if data.is_empty() or data.gates.is_empty():
		return
	course = data
	leg = clampi(initial_leg, 0, course.gates.size() - 1)
	_update()
	show()
	_fit()
	next_button.grab_focus()

func _inspect_leg(number: int) -> void:
	if visible and not course.is_empty():
		leg = clampi(number, 0, course.gates.size()-1)
		_update()

func turn_page(step: int) -> void:
	if not visible or course.is_empty():
		return
	leg = posmod(leg+step,course.gates.size())
	_update()

func _copy(en: String, zh: String) -> String:
	return en if Language.english else zh

func _update() -> void:
	kicker.text = _copy("TRACK NOTES    /    ROUTE ATLAS","驾驶路书    /    路线预览")
	title.text = tr(course.title)
	close_button.text = _copy("Close","关闭")
	practice_button.text = tr("Practice from here")
	practice_button.tooltip_text = tr("Return to the course and start this section when ready.")
	prev_button.text = _copy("‹ Previous","‹ 上一段")
	next_button.text = _copy("Next ›","下一段 ›")
	note.text = _copy("Tap a gate   ·   Diamond: start   ·   Square: finish   ·   Schematic, not a racing line","点选关卡  ·  菱形起点  ·  方形终点  ·  固定俯视示意，非行车轨迹")
	var count: int = course.gates.size()
	serial.text = _copy("LEG %02d / %02d","路段 %02d / %02d") % [leg+1,count]
	var source := _copy("Start","起点") if leg == 0 else "%02d" % leg
	var dest := "%02d" % (leg+1)
	if leg == count-1:
		dest += _copy("  finish","  终点")
	detail.text = "%s  →  %s" % [source,dest]
	chart.set_sheet(course,leg)

func _fit() -> void:
	if not visible:
		return
	var compact := size.y < 505 or size.x < 780
	var gutter := 8.0 if compact else 22.0
	var viewport_size := Vector2(minf(840.0,size.x-2*gutter),minf(560.0,size.y-2*gutter))
	for side in ["top","left","bottom","right"]:
		var key: String = "margin_" + side
		var target := 8 if compact else 15
		if margin.get_theme_constant(key) != target:
			margin.add_theme_constant_override(key,target)
	card.size = viewport_size
	card.position = ((size-card.size)/2).round()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code not in [KEY_LEFT,KEY_RIGHT,KEY_ESCAPE]:
		return
	get_viewport().set_input_as_handled()
	if event.pressed and not event.echo:
		if code == KEY_ESCAPE:
			dismissed.emit()
		else:
			turn_page(1 if code==KEY_RIGHT else -1)
