extends PanelContainer
## Camera edits are staged in a paused panel and applied only after a local save.
signal close_requested
const UI := preload("res://visual/pitwall_ui.gd")
const TouchScroll := preload("res://ui/touch_scroll.gd")
const Preferences := preload("res://settings/camera_preferences.gd")

var game: Node3D
var camera: Node3D
var scroll: ScrollContainer
var view_page: VBoxContainer
var help_page: VBoxContainer
var camera_tab: Button
var help_tab: Button
var slower: Button
var faster: Button
var speed: Label
var invert_x: Button
var invert_y: Button
var motion: Button
var defaults_button: Button
var apply_button: Button
var back_button: Button
var feedback: Label
var headline: HBoxContainer
var gamepad_card: PanelContainer
var gamepad_toggle: Button
var prefs_path := Preferences.FILE_PATH
var draft: Dictionary = Preferences.defaults()
var saved: Dictionary = Preferences.defaults()
var showing_help := false
var feedback_key := ""
var _copy: Array = []

func _ready() -> void:
	name = "ControlDesk"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UI.style(UI.INK, Color("#557184"), 14, 11, 10))
	var body := UI.vbox(8)
	add_child(body)
	headline = UI.hbox(9)
	body.add_child(headline)
	var badge := UI.panel("ControlDeskTag", 7, 4)
	badge.add_theme_stylebox_override("panel", UI.style(Color("#263c43"), Color("#407779"), 7, 4, 5))
	headline.add_child(badge)
	badge.add_child(UI.label("RM", 15, UI.MINT, true))
	var title := _label(headline, "Controls & camera", 23, UI.WHITE, true)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	var tabs := UI.hbox(7)
	body.add_child(tabs)
	camera_tab = _tab(tabs, "Camera settings", false, "CameraTab")
	help_tab = _tab(tabs, "Input guide", true, "InputGuideTab")
	body.add_child(UI.rule(UI.STROKE))
	scroll = TouchScroll.new()
	scroll.name = "ControlDeskScroll"
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var contents := UI.vbox(8)
	contents.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(contents)
	view_page = UI.vbox(7)
	contents.add_child(view_page)
	_build_camera()
	help_page = UI.vbox(8)
	contents.add_child(help_page)
	_build_help()

	feedback = UI.label("", 14, UI.SOFT)
	feedback.name = "CameraSaveFeedback"
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	feedback.custom_minimum_size.y = 21
	body.add_child(feedback)
	var footer := UI.hbox(7)
	body.add_child(footer)
	back_button = _button(footer, "", close_requested.emit, "BackFromControls")
	apply_button = _button(footer, "Apply", _apply, "ApplyCamera", true)
	apply_button.tooltip_text = tr("Apply camera changes")
	back_button.size_flags_horizontal = SIZE_EXPAND_FILL
	apply_button.size_flags_horizontal = SIZE_EXPAND_FILL
	hide()
	_show_page(false)

func bind(owner_node: Node3D) -> void:
	game = owner_node
	camera = game.get("camera_rig") as Node3D
	_sync()

func fit(available: Vector2) -> void:
	custom_minimum_size.x = minf(560.0, available.x - 22.0)
	headline.visible = available.y >= 300.0
	var chrome := 226.0 if headline.visible else 190.0
	scroll.custom_minimum_size.y = clampf(available.y - chrome, 44.0, 365.0)

func open() -> void:
	if not is_instance_valid(camera):
		return
	saved = camera.view_preferences()
	draft = saved.duplicate()
	feedback_key = ""
	_show_page(false)
	show()
	_focus_back.call_deferred()

func _focus_back() -> void:
	if back_button.is_visible_in_tree():
		back_button.grab_focus()

func discard_and_hide() -> void:
	hide()
	draft = saved.duplicate()
	feedback_key = ""

func refresh_language() -> void:
	for item in _copy:
		item[0].text = tr(item[1])
	apply_button.tooltip_text = tr("Apply camera changes")
	_sync()

func _build_camera() -> void:
	var speed_card := _card(view_page, "Look speed")
	_label(speed_card, "Changes look speed, not zoom.", 15, UI.SOFT)
	var row := UI.hbox(7)
	speed_card.add_child(row)
	slower = _button(row, "Slower", func(): _adjust_speed(-25), "SlowerCamera")
	speed = UI.label("100%", 19, UI.MINT, true)
	speed.name = "LookSpeedValue"
	speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	speed.custom_minimum_size.x = 64
	row.add_child(speed)
	faster = _button(row, "Faster", func(): _adjust_speed(25), "FasterCamera")
	for b in [slower, faster]:
		b.size_flags_horizontal = SIZE_EXPAND_FILL

	var orientation := _card(view_page, "Camera direction")
	invert_x = _toggle(orientation, "invert_x", "InvertCameraX")
	invert_y = _toggle(orientation, "invert_y", "InvertCameraY")
	motion = _toggle(orientation, "reduced_motion", "ReduceCameraMotion")
	_label(orientation, "Reduce easing to stop the camera from gliding after a view change.", 15, UI.SOFT)
	defaults_button = _button(view_page, "Restore camera defaults", _restore_defaults, "CameraDefaults")
	_label(view_page, "Camera settings apply only in the arena and stay on this device.", 14, UI.DIM)

func _build_help() -> void:
	var desktop := _card(help_page, "Mouse & keyboard")
	_help(desktop, "Drive", "WASD or arrow keys")
	_help(desktop, "Aim / fire", "Point the mouse; left click or Space fires.")
	_help(desktop, "View", "Right or middle drag; Q/E turns. Wheel zooms. Home resets.")
	_help(desktop, "Pause", "Esc, P or Menu")
	var touch := _card(help_page, "Touch")
	_help(touch, "Drive", "Move the left stick.")
	_help(touch, "Aim / fire", "Move the right stick to aim and fire.")
	_help(touch, "View", "Drag the open field; pinch with two fingers to zoom.")
	_help(touch, "Pause", "Tap Menu.")
	# Compact devices should see actual touch instructions before scrolling;
	# all input modes remain available on the same guide page.
	if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available():
		help_page.move_child(touch.get_parent(), 0)
	var roles := _card(help_page, "Know your team")
	_label(roles, "RED-01 is your unit. BLUE-01 is the computer opponent.", 15, UI.SOFT)
	var pad := _card(help_page, "Desktop controller")
	gamepad_card = pad.get_parent() as PanelContainer
	_help(pad, "Drive / view", "Left stick drives; right stick turns the camera.")
	_label(pad, "Fire still uses the mouse or Space. Controller play is opt-in for this session only.", 15, UI.SOFT)
	_label(pad, "Menus: D-pad to move focus, A to choose, B to go back, Start to pause.", 15, UI.SOFT)
	gamepad_toggle = _button(pad, "", _toggle_gamepad, "ToggleSessionController")
	gamepad_toggle.toggle_mode = true

func _help(to: VBoxContainer, title: String, hint: String) -> void:
	var row := UI.hbox(9)
	to.add_child(row)
	var key := _label(row, title, 14, UI.MINT, true)
	key.custom_minimum_size.x = 87
	var detail := _label(row, hint, 15, UI.WHITE)
	detail.size_flags_horizontal = SIZE_EXPAND_FILL

func _card(to: VBoxContainer, title: String) -> VBoxContainer:
	var panel := UI.panel("ControlGroup", 9, 8)
	panel.add_theme_stylebox_override("panel", UI.style(UI.SURFACE, Color("#385263"), 9, 8, 8))
	to.add_child(panel)
	var box := UI.vbox(7)
	panel.add_child(box)
	_label(box, title, 18, UI.WHITE, true)
	return box

func _label(to: Control, key: String, points: int, tint: Color = UI.WHITE, strong := false) -> Label:
	var label := UI.label(tr(key), points, tint, strong)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	to.add_child(label)
	_copy.append([label, key])
	return label

func _button(to: Control, key: String, action: Callable, node_name: String, primary := false) -> Button:
	var button := UI.button(tr(key) if not key.is_empty() else "", action, primary)
	button.name = node_name
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_stylebox_override("normal", UI.style(UI.GOLD if primary else UI.SURFACE, UI.GOLD if primary else UI.STROKE, 9, 6))
	button.add_theme_stylebox_override("disabled", UI.style(Color("#14222a"), Color("#374d59"), 9, 6))
	button.add_theme_color_override("font_disabled_color", Color("#8da3ac"))
	to.add_child(button)
	if not key.is_empty():
		_copy.append([button, key])
	return button

func _tab(to: HBoxContainer, key: String, help: bool, node_name: String) -> Button:
	var button := _button(to, key, func(): _show_page(help), node_name)
	button.toggle_mode = true
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.add_theme_stylebox_override("pressed", UI.style(Color("#25443f"), UI.MINT, 8, 6))
	return button

func _toggle(to: Control, key: String, node_name: String) -> Button:
	var button := _button(to, "", func(): _flip(key), node_name)
	button.toggle_mode = true
	button.add_theme_stylebox_override("pressed", UI.style(Color("#25443f"), UI.MINT, 9, 6))
	return button

func _show_page(help: bool) -> void:
	showing_help = help
	view_page.visible = not help
	help_page.visible = help
	camera_tab.set_pressed_no_signal(not help)
	help_tab.set_pressed_no_signal(help)
	scroll.scroll_vertical = 0
	scroll.set_deferred("scroll_vertical", 0)
	_sync()

func _adjust_speed(amount: int) -> void:
	draft.sensitivity_percent = clampi(draft.sensitivity_percent + amount, 50, 200)
	feedback_key = ""
	_sync()

func _flip(key: String) -> void:
	draft[key] = not bool(draft[key])
	feedback_key = ""
	_sync()

func _restore_defaults() -> void:
	draft = Preferences.defaults()
	feedback_key = ""
	_sync()

func _apply() -> void:
	if not is_instance_valid(camera) or draft == saved:
		return
	if Preferences.save(draft, prefs_path) != OK:
		feedback_key = "Not saved. Current camera settings are unchanged."
		_sync()
		return
	camera.apply_view_preferences(draft)
	saved = draft.duplicate()
	feedback_key = "Saved on this device."
	_sync()

func _toggle_gamepad() -> void:
	if is_instance_valid(game) and game.has_method("set_gamepad_enabled"):
		game.set_gamepad_enabled(not bool(game.get("gamepad_enabled")))
	_sync()

func _sync() -> void:
	if not is_instance_valid(feedback):
		return
	var dirty := saved != draft
	speed.text = "%d%%" % draft.sensitivity_percent
	slower.disabled = draft.sensitivity_percent <= 50
	faster.disabled = draft.sensitivity_percent >= 200
	defaults_button.disabled = draft == Preferences.defaults()
	apply_button.disabled = not dirty
	back_button.text = tr("Discard changes") if dirty else tr("Back")
	_toggle_copy(invert_x, "Invert horizontal", draft.invert_x)
	_toggle_copy(invert_y, "Invert vertical", draft.invert_y)
	_toggle_copy(motion, "Reduce camera easing", draft.reduced_motion)
	var message := feedback_key if not feedback_key.is_empty() else ("Camera changes are not saved yet." if dirty else "")
	feedback.text = tr(message) if not message.is_empty() else ""
	feedback.modulate = UI.MINT if feedback_key.begins_with("Saved") else UI.GOLD
	var available := is_instance_valid(game) and game.has_method("set_gamepad_enabled") and not OS.has_feature("mobile")
	gamepad_card.visible = available
	if available:
		_toggle_copy(gamepad_toggle, "Controller this session", bool(game.get("gamepad_enabled")))

func _toggle_copy(to: Button, key: String, checked: bool) -> void:
	to.set_pressed_no_signal(checked)
	to.text = "%s  ·  %s" % [tr(key), tr("On") if checked else tr("Off")]
