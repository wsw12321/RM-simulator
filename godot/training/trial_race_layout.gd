extends RefCounted
## Mirrors a trackside timing tower: one course toolbar, one telemetry strip,
## one action row. The same Buttons, focus, native signal and raw touch path
## are retained at every size. All styles and font copies are scene-local.
const Language := preload("res://ui/interface_language.gd")
const SHORT := {
	"Start run": ["Start", "开始"], "Start lesson": ["Start", "开始"],
	"Pause [P]": ["Pause", "暂停"], "Resume [P]": ["Resume", "继续"],
	"Recover +3s [R]": ["Reset +3s", "回点 +3秒"], "Recover [R]": ["Reset", "回点"],
	"Restart [Enter]": ["Retry", "重开"], "Review run": ["Review", "复盘"],
	"Ghost": ["Ghost", "影迹"], "Ghost (none)": ["Ghost", "影迹"],
	"Orbit <": ["View ‹", "左转"], "Orbit >": ["View ›", "右转"],
	"Zoom +": ["＋", "＋"], "Zoom -": ["−", "−"],
}
var hud
var heading: HBoxContainer
var row: HFlowContainer
var actions: HFlowContainer
var rail: PanelContainer
var metrics: HBoxContainer
var spring: Control
var compact := false
var _font: FontVariation
var _button_widths := {}
var _original: Array[Array] = []

func bind(owner, head: HBoxContainer, line: HFlowContainer, buttons: HFlowContainer) -> void:
	hud = owner
	heading = head
	row = line
	actions = buttons
	for group in [heading,row]:
		for node in group.get_children():
			_original.append([node, group, node.get_index()])
	for button in buttons.get_children() + [hud.back,hud.tutorial_button,hud.language_button,hud.course_picker.previous,hud.course_picker.next]:
		if button is Button:
			_button_widths[button] = button.custom_minimum_size.x
	spring = Control.new()
	spring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spring.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(spring)
	spring.hide()
	rail = PanelContainer.new()
	rail.name = "Telemetry"
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color("122a37")
	strip.border_color = Color("64e4c7")
	strip.border_width_left = 3
	strip.content_margin_left = 9
	strip.content_margin_right = 7
	strip.content_margin_top = 1
	strip.content_margin_bottom = 1
	strip.set_corner_radius_all(3)
	rail.add_theme_stylebox_override("panel", strip)
	row.get_parent().add_child(rail)
	metrics = HBoxContainer.new()
	metrics.mouse_filter = Control.MOUSE_FILTER_IGNORE
	metrics.add_theme_constant_override("separation", 10)
	rail.add_child(metrics)
	rail.hide()

func fit(value: bool, visible_scale: float) -> bool:
	_set_font(value, visible_scale)
	if value == compact:
		return false
	compact = value
	var focus: Control = hud.get_viewport().gui_get_focus_owner()
	if compact:
		hud.course_picker.reparent(heading, false)
		hud.tutorial_button.reparent(heading, false)
		var order: Array = [heading.get_child(0), hud.title, hud.course_picker, spring, hud.tutorial_button, hud.language_button, hud.back]
		for i in order.size():
			heading.move_child(order[i], i)
		for label in [hud.timer_label,hud.detail_label,hud.best_label,hud.split_label]:
			label.reparent(metrics, false)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		for entry in _original:
			var node: Control = entry[0]
			var group: Container = entry[1]
			if node.get_parent() != group:
				node.reparent(group, false)
			group.move_child(node, entry[2])
		for label in [hud.timer_label,hud.detail_label,hud.best_label,hud.split_label]:
			label.size_flags_horizontal = Control.SIZE_FILL
	hud.title.visible = not compact or hud.lesson_mode
	hud.hint.visible = not compact
	row.visible = not compact
	rail.visible = compact
	spring.visible = compact
	hud.top_margin.add_theme_constant_override("margin_top", 4 if compact else 14)
	hud.footer.add_theme_constant_override("margin_bottom", 4 if compact else 14)
	for edge in ["margin_left", "margin_right"]:
		hud.top_margin.add_theme_constant_override(edge, 6 if compact else 18)
		hud.footer.add_theme_constant_override(edge, 6 if compact else 18)
	hud.touch_row.offset_left = 6 if compact else 18
	hud.touch_row.offset_right = -6 if compact else -18
	row.get_parent().add_theme_constant_override("separation", 3 if compact else 8)
	hud.status_label.get_parent().add_theme_constant_override("separation", 2 if compact else 10)
	actions.add_theme_constant_override("h_separation", 4 if compact else 8)
	heading.add_theme_constant_override("separation", 4)
	hud.timer_label.custom_minimum_size.x = 0 if compact else 160
	hud.split_label.custom_minimum_size.x = 0 if compact else 154
	hud.course_picker.name_label.custom_minimum_size.x = 0 if compact else 144
	hud.course_picker.name_label.add_theme_font_size_override("font_size", 16)
	hud.course_picker.add_theme_constant_override("separation", 4 if compact else 6)
	hud.ghost_button.custom_minimum_size = Vector2(70 if compact else 146, 44)
	hud.status_label.custom_minimum_size.y = 0 if compact else 30
	hud.status_label.max_lines_visible = 2 if compact else -1
	hud.status_label.add_theme_font_size_override("font_size", 14 if compact else 19)
	hud.timer_label.add_theme_font_size_override("font_size", 22 if compact else 30)
	hud.detail_label.add_theme_font_size_override("font_size", 14 if compact else 17)
	hud.best_label.add_theme_font_size_override("font_size", 14 if compact else 16)
	hud.split_label.add_theme_font_size_override("font_size", 14 if compact else 15)
	for button in actions.get_children() + [hud.back,hud.tutorial_button,hud.language_button,hud.course_picker.previous,hud.course_picker.next]:
		if button is Button:
			if button != hud.ghost_button:
				button.custom_minimum_size.x = maxf(_button_widths[button], 44.0) if compact else _button_widths[button]
			if button.get_parent() == actions:
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if compact else Control.SIZE_FILL
			var selector_arrow: bool = button in [hud.course_picker.previous,hud.course_picker.next]
			button.add_theme_font_size_override("font_size", (23 if selector_arrow else 15) if compact else 16)
			_style_button(button)
	# Restoring a size must retain the full-width and bottom anchors.
	hud.top_margin.offset_left = 0
	hud.top_margin.offset_right = 0
	hud.top_margin.offset_bottom = 0
	hud.footer.offset_left = 0
	hud.footer.offset_right = 0
	hud.footer.offset_top = 0
	hud.footer.offset_bottom = 0
	if focus != null and focus.is_visible_in_tree():
		focus.grab_focus()
	return true

func caption(key: String) -> String:
	if key in SHORT:
		return SHORT[key][0 if Language.english else 1]
	return tr(key)

func localize() -> void:
	if not compact:
		return
	hud.title.visible = hud.lesson_mode
	hud.course_picker.previous.text = "‹"
	hud.course_picker.next.text = "›"
	hud.course_picker.previous.tooltip_text = tr("Previous course")
	hud.course_picker.next.tooltip_text = tr("Next course")
	hud.language_button.text = "中文" if Language.english else "EN"
	for pair in hud._captions:
		var key: String = pair[1]
		if key in SHORT:
			pair[0].text = caption(key)
			pair[0].tooltip_text = tr(key)
	hud.back.text = "Back" if Language.english else "返回"
	hud.back.tooltip_text = tr("Back to match")
	hud.tutorial_button.text = ("Trials" if Language.english else "试炼") if hud.lesson_mode else ("Lesson" if Language.english else "教学")
	hud.brake_button.text = "Brake" if Language.english else "制动"

func _style_button(button: Button) -> void:
	if button is CheckButton:
		return
	for side in ["normal", "hover", "pressed", "focus", "disabled"]:
		if not compact:
			button.remove_theme_stylebox_override(side)
			continue
		var style := hud.screen_root.theme.get_stylebox(side, "Button").duplicate() as StyleBoxFlat
		style.content_margin_left = 6
		style.content_margin_right = 6
		style.content_margin_top = 2
		style.content_margin_bottom = 2
		if button in [hud.start_button, hud.pause_button, hud.review_button] and side == "normal":
			style.bg_color = Color("175144")
			style.border_color = Color("65ddbf")
		button.add_theme_stylebox_override(side, style)

func _set_font(active: bool, physical: float) -> void:
	var inherited_sample := TextServerManager.get_primary_interface().font_get_global_oversampling()
	var family := Language.font()
	if active and inherited_sample < physical:
		if _font == null:
			var primary := ThemeDB.fallback_font.duplicate() as FontFile
			if primary == null:
				return
			var han := Language.HAN.duplicate() as FontFile
			primary.oversampling = 1
			han.oversampling = 1
			_font = FontVariation.new()
			_font.base_font = primary
			_font.fallbacks = [han]
		family = _font
	if hud.screen_root.theme.default_font != family:
		hud.screen_root.theme.default_font = family
