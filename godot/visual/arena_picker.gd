extends VBoxContainer
## Ready-only field selection with touch-safe buttons and a live schematic.
signal requested(id: StringName)
const UI := preload("res://visual/pitwall_ui.gd")
const Diagram := preload("res://visual/arena_diagram.gd")

var choices: Array[Dictionary] = []
var buttons: Array[Button] = []
var diagram: Diagram
var title: Label
var subtitle: Label
var option_row: HBoxContainer
var selected: StringName
var _selected_layout: Dictionary = {}

func _ready() -> void:
	name = "ArenaPicker"
	mouse_filter = MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 7)
	var card := UI.panel("ArenaPreview", 7, 5)
	add_child(card)
	var row := UI.hbox(10)
	card.add_child(row)
	diagram = Diagram.new()
	diagram.name = "ArenaDiagram"
	row.add_child(diagram)
	var copy := UI.vbox(3)
	copy.size_flags_horizontal = SIZE_EXPAND_FILL
	copy.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(copy)
	title = UI.label("", 17, UI.WHITE, true)
	title.name = "ArenaTitle"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(title)
	subtitle = UI.label("", 15, UI.SOFT)
	subtitle.name = "ArenaDescription"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(subtitle)
	option_row = UI.hbox(7)
	add_child(option_row)
	hide()

func set_choices(items: Array[Dictionary]) -> void:
	if not choices.is_empty():
		return
	choices = items
	for i in choices.size():
		var route_id: StringName = choices[i].id
		var button := UI.button("", func(): requested.emit(route_id))
		button.name = "SelectTideLock" if route_id == &"tide_lock" else "SelectPitwall"
		button.custom_minimum_size.y = 48
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_stylebox_override("normal", UI.style(UI.SURFACE, UI.STROKE, 9, 6))
		button.add_theme_stylebox_override("hover", UI.style(UI.SURFACE.lightened(0.10), UI.MINT, 9, 6))
		button.add_theme_stylebox_override("pressed", UI.style(Color("#28443d"), UI.MINT, 9, 6))
		option_row.add_child(button)
		buttons.append(button)
	_render_labels()

func select(id: StringName) -> void:
	if selected == id:
		# Toggle-mode Buttons can unpress themselves; restore the sole active option.
		_update_pressed()
		return
	for choice in choices:
		if choice.id == id:
			selected = id
			_selected_layout = choice
			diagram.show_layout(choice)
			_render_labels()
			break
	_update_pressed()

func refresh_language() -> void:
	_render_labels()

func _render_labels() -> void:
	for i in choices.size():
		var key: String = choices[i].title
		buttons[i].text = "%02d  %s" % [i + 1, tr("Pitwall") if i == 0 else tr(key)]
		buttons[i].tooltip_text = tr(choices[i].subtitle)
	if not _selected_layout.is_empty():
		title.text = tr("Arena") + "  /  " + tr(_selected_layout.title)
		subtitle.text = tr(_selected_layout.subtitle)

func _update_pressed() -> void:
	for i in choices.size():
		buttons[i].set_pressed_no_signal(choices[i].id == selected)
