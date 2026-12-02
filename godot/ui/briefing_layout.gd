extends RefCounted
## Compact first launch only. The same native controls and callbacks serve every
## size; the pause menu keeps its original scrolling and recovery order.
const Language := preload("res://ui/interface_language.gd")
var _box: VBoxContainer
var _menu: PanelContainer
var _title: Label
var _picker: Control
var _actions: Array[Button] = []
var _normal_order: Array[Node] = []
var _dock: GridContainer
var _compact := false
var _font_theme: Theme
var _sample_size := 0

func bind(menu: PanelContainer, box: VBoxContainer, title: Label, picker: Control, actions: Array[Button]) -> void:
	_menu = menu
	_box = box
	_title = title
	_picker = picker
	_actions = actions
	_normal_order = box.get_children()
	_dock = GridContainer.new()
	_dock.name = "LaunchActions"
	_dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock.add_theme_constant_override("h_separation", 8)
	_dock.add_theme_constant_override("v_separation", 8)
	_dock.hide()
	box.add_child(_dock)

func fit(compact: bool, width: float, physical_scale: float) -> void:
	if not is_instance_valid(_dock):
		return
	# In the compact layout the narrow select row still fits English without
	# clipping its text. Smaller displays use one column rather than shrinking.
	_dock.columns = 2 if width >= 366 else 1
	if compact != _compact:
		var focused := _menu.get_viewport().gui_get_focus_owner()
		var restore_focus := focused is Button and focused in _actions
		_compact = compact
		if compact:
			for action in _actions:
				action.reparent(_dock, false)
				action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_box.move_child(_dock, _title.get_index() + 1)
			# Follow the launch actions with the expandable field details, not
			# another wall of text. Ordinary scroll/Tab still reaches every item.
			_box.move_child(_picker, _dock.get_index() + 1)
		else:
			for action in _actions:
				action.reparent(_box, false)
				action.size_flags_horizontal = Control.SIZE_FILL
			for i in _normal_order.size():
				_box.move_child(_normal_order[i], i)
		_dock.visible = compact
		if restore_focus and focused.is_visible_in_tree():
			focused.grab_focus()
	_set_font(compact, physical_scale)

func _set_font(compact: bool, physical_scale: float) -> void:
	# The project stretches its 1440x900 canvas down before this compact HUD
	# scales its controls back up. Default font rasterization follows the first
	# transform (0.4 at 640x360), not the final visible glyph size. Use local
	# font copies; never mutate the editor/global font, other scenes or assets.
	var raster := clampi(ceili(physical_scale), 1, 4)
	var global_sample := TextServerManager.get_primary_interface().font_get_global_oversampling()
	if not compact or global_sample >= raster:
		if _menu.theme != null:
			_menu.theme = null
		return
	if _font_theme == null or _sample_size != raster:
		var primary := ThemeDB.fallback_font.duplicate() as FontFile
		if primary == null:
			return
		primary.oversampling = raster
		var han := Language.HAN.duplicate() as FontFile
		han.oversampling = raster
		var family := FontVariation.new()
		family.base_font = primary
		family.fallbacks = [han]
		_font_theme = Theme.new()
		_font_theme.default_font = family
		_sample_size = raster
	if _menu.theme != _font_theme:
		_menu.theme = _font_theme
