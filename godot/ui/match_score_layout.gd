extends RefCounted
## Passive scoreboard only. All labels still read the real match snapshot.
const UI := preload("res://visual/pitwall_ui.gd")
const Language := preload("res://ui/interface_language.gd")

var _font_theme: Theme
var _oversampling := 0
var _card: PanelContainer
var _row: HBoxContainer
var _clock: VBoxContainer
var _frame: Control
var _notice: Control
var _left: HBoxContainer
var _right: HBoxContainer
var _columns: Array[VBoxContainer]
var _footers: Array[BoxContainer]
var _roles: Array[Label]
var _hp: Array[Label]
var _zones: Array[Label]
var _compact_panel := UI.style(UI.INK, UI.STROKE, 9, 5)
var _wide_panel := UI.style(UI.INK, UI.STROKE, 15, 8)

func bind(frame: Control, notice: Control, card: PanelContainer, row: HBoxContainer,
		clock: VBoxContainer, left: HBoxContainer, right: HBoxContainer,
		columns: Array[VBoxContainer], footers: Array[BoxContainer],
		roles: Array[Label], hp: Array[Label], zones: Array[Label]) -> void:
	_frame = frame
	_notice = notice
	_card = card
	_row = row
	_clock = clock
	_left = left
	_right = right
	_columns = columns
	_footers = footers
	_roles = roles
	_hp = hp
	_zones = zones

func fit(compact: bool, compact_score: bool, width: float, physical_scale: float) -> void:
	var narrow := width < 510.0
	var stacked_status := width < 440.0
	var side := 175 if not compact else (80 if compact_score and not narrow else 0)
	_left.visible = side > 0
	_left.custom_minimum_size.x = side
	_right.custom_minimum_size.x = side
	_card.add_theme_stylebox_override("panel", _compact_panel if compact_score else _wide_panel)
	_row.add_theme_constant_override("separation", (6 if narrow else 10) if compact_score else 17)
	_clock.custom_minimum_size.x = (64 if narrow else 73) if compact_score else 79
	for i in _columns.size():
		var column := _columns[i]
		var footer := _footers[i]
		var role := _roles[i]
		var hp := _hp[i]
		var zone := _zones[i]
		column.custom_minimum_size.x = (82 if narrow else 108) if compact_score else 105
		role.visible = not compact_score
		footer.vertical = stacked_status
		footer.add_theme_constant_override("separation", 1 if stacked_status else 6)
		footer.visible = compact_score
		if compact_score:
			if hp.get_parent() != footer:
				hp.reparent(footer, false)
				zone.reparent(footer, false)
			zone.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not stacked_status else Control.SIZE_FILL
			zone.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if stacked_status else HORIZONTAL_ALIGNMENT_RIGHT
		elif not compact_score and hp.get_parent() != column:
			hp.reparent(column, false)
			column.move_child(hp, role.get_index())
			zone.reparent(column, false)
			zone.size_flags_horizontal = Control.SIZE_FILL
			zone.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hp.add_theme_font_size_override("font_size", 12 if compact_score else 13)
		# At the narrowest width the status remains labeled and can grow rather
		# than being ellipsized, while wide compact views have stable columns.
		zone.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING if compact_score else TextServer.OVERRUN_TRIM_ELLIPSIS
	_set_font(compact_score, physical_scale)

func _set_font(compact: bool, physical_scale: float) -> void:
	# The shortened canvas is scaled down before the HUD compensates. Use
	# private fonts sampled at the visible size, without changing other scenes.
	var sample := clampi(ceili(physical_scale), 1, 4)
	var global_sample := TextServerManager.get_primary_interface().font_get_global_oversampling()
	if not compact or global_sample >= sample:
		_frame.theme = null
		_notice.theme = null
		return
	if _font_theme == null or _oversampling != sample:
		var latin := ThemeDB.fallback_font.duplicate() as FontFile
		if latin == null:
			return
		latin.oversampling = sample
		var han := Language.HAN.duplicate() as FontFile
		han.oversampling = sample
		var family := FontVariation.new()
		family.base_font = latin
		family.fallbacks = [han]
		_font_theme = Theme.new()
		_font_theme.default_font = family
		_oversampling = sample
	_frame.theme = _font_theme
	_notice.theme = _font_theme
