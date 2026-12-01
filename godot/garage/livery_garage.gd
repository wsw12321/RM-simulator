extends Control
## Standalone, local appearance studio. Selecting a swatch changes only the
## preview; applying is the only operation which writes a cosmetic preference.
const UI := preload("res://visual/pitwall_ui.gd")
const Mark := preload("res://visual/pitwall_mark.gd")
const Language := preload("res://ui/interface_language.gd")
const Profile := preload("res://garage/livery_profile.gd")
const Preview := preload("res://garage/workshop_preview.gd")
const TouchScroll := preload("res://ui/touch_scroll.gd")
const Orbit := preload("res://garage/turntable_surface.gd")
const Swatch := preload("res://garage/livery_swatch.gd")
const MATCH := "res://scenes/main.tscn"
const IDS := ["factory","ivory","graphite"]
const NAMES_EN := ["Factory steel", "Ivory line", "Graphite three"]
const NAMES_ZH := ["原厂钢灰", "象牙白线", "石墨三线"]
const DETAILS_EN := ["Brushed steel panels, double deck bars.", "Warm ivory panels, one wide identity bar.", "Dark graphite panels, three amber deck bars."]
const DETAILS_ZH := ["拉丝钢灰面板，双线标记。", "暖象牙白面板，单线标记。", "深石墨色面板，三道琥珀色标记。"]
var profile_path := Profile.FILE_PATH
var applied := Profile.DEFAULT_ID
var selected := Profile.DEFAULT_ID
var save_failed := false
var canvas: Control
var margin: MarginContainer
var split: BoxContainer
var side: PanelContainer
var scroll: ScrollContainer
var preview_wrap: Control
var preview: SubViewportContainer
var orbit: Control
var header_title: Label
var heading: Label
var code: Label
var description: Label
var descriptor_tag: Label
var descriptor_value: Label
var status: Label
var view_hint: Label
var line: Label
var samples: Array[Button] = []
var lang: Button
var back: Button
var apply: Button
var factory: Button
var left: Button
var right: Button
var home_view: Button
var zoom_in: Button
var zoom_out: Button

func _ready() -> void:
	Language.initialize()
	applied = Profile.load_id(profile_path)
	selected = applied
	var theme_data := Theme.new()
	theme_data.default_font = Language.font()
	theme = theme_data
	var ground := ColorRect.new()
	ground.color = Color("#101b20")
	ground.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(ground)
	ground.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	canvas = Control.new()
	canvas.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(canvas)
	margin = MarginContainer.new()
	canvas.add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var stack := UI.vbox(10)
	margin.add_child(stack)
	var header := UI.hbox(12)
	stack.add_child(header)
	header.add_child(Mark.new())
	header_title = UI.label("", 22, UI.WHITE, true)
	header_title.size_flags_horizontal = SIZE_EXPAND_FILL
	header_title.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(header_title)
	lang = UI.button("", _toggle_language)
	lang.name = "Language"
	header.add_child(lang)
	back = UI.button("", _leave)
	back.name = "BackToBrief"
	header.add_child(back)
	stack.add_child(UI.rule(UI.STROKE))
	split = BoxContainer.new()
	split.size_flags_vertical = SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	stack.add_child(split)
	_build_preview()
	_build_catalog()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()
	samples[IDS.find(selected)].grab_focus()

func _build_preview() -> void:
	var field := UI.vbox(6)
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.size_flags_vertical = SIZE_EXPAND_FILL
	split.add_child(field)
	preview_wrap = Control.new()
	preview_wrap.size_flags_vertical = SIZE_EXPAND_FILL
	preview_wrap.mouse_filter = MOUSE_FILTER_IGNORE
	field.add_child(preview_wrap)
	preview = Preview.new()
	preview.name = "Studio"
	preview_wrap.add_child(preview)
	preview.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	orbit = Orbit.new()
	orbit.name = "OrbitSurface"
	preview_wrap.add_child(orbit)
	orbit.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	orbit.turn_requested.connect(preview.turn)
	orbit.zoom_requested.connect(preview.zoom_step)
	var chip := UI.panel("ModelTag", 9, 5)
	preview_wrap.add_child(chip)
	chip.position = Vector2(12, 10)
	code = UI.label("RED-01    /    SERIES A", 13, UI.MINT, true)
	chip.add_child(code)
	var tools := UI.hbox(6)
	field.add_child(tools)
	left = _view_button("OrbitLeft", func(): preview.orbit_step(-1))
	right = _view_button("OrbitRight", func(): preview.orbit_step(1))
	zoom_in = _view_button("ZoomIn",func(): preview.zoom_step(-1))
	zoom_out = _view_button("ZoomOut",func(): preview.zoom_step(1))
	home_view = _view_button("ResetView", preview.reset_view)
	for btn in [left, right, zoom_in, zoom_out, home_view]:
		tools.add_child(btn)
	view_hint = UI.label("", 14, UI.SOFT)
	view_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	field.add_child(view_hint)

func _view_button(id: String, callback: Callable) -> Button:
	var btn := UI.button("", callback)
	btn.name = id
	btn.custom_minimum_size = Vector2(45,43)
	btn.add_theme_font_size_override("font_size", 15)
	return btn

func _build_catalog() -> void:
	side = UI.panel("FinishCatalogue", 17, 14)
	side.size_flags_vertical = SIZE_EXPAND_FILL
	split.add_child(side)
	scroll = TouchScroll.new()
	scroll.name = "CatalogueScroll"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	var column := UI.vbox(8)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(column)
	line = UI.label("", 13, UI.GOLD, true)
	column.add_child(line)
	heading = UI.label("", 26, UI.WHITE, true)
	column.add_child(heading)
	description = UI.label("", 16, UI.SOFT)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(description)
	column.add_child(UI.rule(UI.STROKE))
	for i in IDS.size():
		var id: String = IDS[i]
		var btn := UI.button("", _select.bind(id))
		btn.name = "Finish" + id.capitalize()
		btn.toggle_mode = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		btn.add_theme_stylebox_override("pressed", UI.style(Color("#25423f"), UI.MINT, 14, 6))
		for state_name in ["normal","hover","pressed"]:
			var style := btn.get_theme_stylebox(state_name).duplicate() as StyleBoxFlat
			style.content_margin_left = 52
			style.content_margin_right = 5
			btn.add_theme_stylebox_override(state_name,style)
		btn.add_theme_font_size_override("font_size", 17)
		column.add_child(btn)
		samples.append(btn)
		var chip := Swatch.new()
		chip.id = id
		btn.add_child(chip)
		chip.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
		chip.offset_left = 10
		chip.offset_right = 47
		chip.offset_top = -13
		chip.offset_bottom = 14
	status = UI.label("", 15, UI.MINT)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status)
	apply = UI.button("", _save, true)
	apply.name = "ApplyFinish"
	column.add_child(apply)
	factory = UI.button("", _select.bind("factory"))
	factory.name = "FactoryPreview"
	column.add_child(factory)
	column.add_child(UI.rule(UI.STROKE))
	descriptor_tag = UI.label("", 13, UI.GOLD, true)
	column.add_child(descriptor_tag)
	descriptor_value = UI.label("", 15, UI.SOFT)
	descriptor_value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(descriptor_value)

func _layout() -> void:
	var logical := get_viewport().get_visible_rect().size
	var actual := get_window().size
	var factor := 1.0
	if actual.x > 239 and actual.y > 179 and (actual.x < 940 or OS.has_feature("mobile")):
		var density := maxf(1.0, DisplayServer.screen_get_dpi()/160.0) if OS.has_feature("mobile") else 1.0
		factor = clampf(0.9*density*logical.x/actual.x, 1.0, maxf(1.0,minf(logical.x/440.0,logical.y/270.0)))
	canvas.scale = Vector2.ONE * factor
	canvas.size = logical / factor
	var s := canvas.size
	var narrow := s.x < 820 or s.y < 500
	var portrait := s.y > s.x * 1.04
	var gutter := 8 if narrow else 22
	for edge in ["margin_left","margin_top","margin_right","margin_bottom"]:
		margin.add_theme_constant_override(edge, gutter)
	split.vertical = portrait
	split.add_theme_constant_override("separation", 7 if narrow else 14)
	side.custom_minimum_size = Vector2(0, minf(284,s.y*0.42)) if portrait else Vector2(clampf(s.x * 0.32, 218, 400),0)
	view_hint.visible = not narrow
	zoom_in.visible = not narrow
	zoom_out.visible = not narrow
	line.visible = s.y >= 360
	preview_wrap.custom_minimum_size = Vector2(50, 75 if narrow else 160)

func _select(id: String) -> void:
	if not IDS.has(id):
		return
	selected = id
	save_failed = false
	_refresh()

func _save() -> void:
	if Profile.save_id(selected, profile_path) != OK:
		save_failed = true
		_refresh()
		return
	applied = selected
	save_failed = false
	_refresh()

func _toggle_language() -> void:
	var err := Language.select(not Language.english)
	_refresh()
	if err != OK:
		lang.tooltip_text = tr("Language was not saved on this device.")

func _t(en: String, zh: String) -> String:
	return en if Language.english else zh

func _refresh() -> void:
	var i := IDS.find(selected)
	preview.set_livery(selected)
	header_title.text = _t("Livery garage", "涂装车库")
	back.text = _t("Discard & return", "放弃预览并返回") if selected != applied else _t("Back to brief", "返回简报")
	lang.text = "简体中文" if Language.english else "English"
	line.text = _t("FINISH LIBRARY    /    %02d OF 03", "涂装样本    /    %02d · 03") % (i+1)
	heading.text = NAMES_EN[i] if Language.english else NAMES_ZH[i]
	description.text = DETAILS_EN[i] if Language.english else DETAILS_ZH[i]
	for j in IDS.size():
		samples[j].text = NAMES_EN[j] if Language.english else NAMES_ZH[j]
		samples[j].set_pressed_no_signal(i == j)
	apply.text = _t("Applied to RED-01", "已应用到红方 01 号") if selected == applied else _t("Apply to RED-01", "应用到红方 01 号")
	apply.disabled = selected == applied and not save_failed
	factory.text = _t("Preview factory finish", "预览原厂涂装")
	status.text = _t("Applied on the red unit. Appearance only.", "已应用于红方机器人，仅更改外观。") if selected == applied else _t("Preview only. Apply to keep this finish.", "当前仅为预览，应用后才会保存。")
	if save_failed:
		status.text = _t("Could not save this finish. Your previous livery was kept.", "未能保存涂装，之前的选择已保留。")
	descriptor_tag.text = _t("FIXED IDENTIFICATION", "固定队伍标识")
	descriptor_value.text = _t("Red side plates and race number 01 stay with the pilot. Handling and match rules do not change.", "红色侧板和车号 01 始终保留。涂装不会改变操控或比赛规则。")
	status.modulate = UI.GOLD if save_failed else Color.WHITE
	left.text = _t("Left", "左转")
	right.text = _t("Right", "右转")
	home_view.text = _t("Reset view", "复位视角")
	zoom_in.text = "+"
	zoom_out.text = "−"
	zoom_in.tooltip_text = _t("Zoom in", "拉近")
	zoom_out.tooltip_text = _t("Zoom out", "拉远")
	view_hint.text = _t("Drag the model to inspect   ·   Q / E to turn   ·   Home to reset", "拖动模型查看细节   ·   Q / E 旋转   ·   Home 复位视角")

func _leave() -> void:
	get_tree().change_scene_to_file(MATCH)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_ESCAPE: _leave()
			KEY_Q: preview.orbit_step(-1)
			KEY_E: preview.orbit_step(1)
			KEY_HOME: preview.reset_view()
			_: return
		get_viewport().set_input_as_handled()
