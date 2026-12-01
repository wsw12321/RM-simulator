extends HBoxContainer
## Compact in-scene alternative to an embedded Window: focus survives touch cancel.
signal item_selected(index: int)
var selected := -1
var labels: Array[String] = []
var previous: Button
var next: Button
var name_label: Label

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	previous = _make_button(func(): _cycle(-1))
	previous.name = "PreviousCourse"
	name_label = Label.new()
	name_label.custom_minimum_size.x = 144
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(name_label)
	next = _make_button(func(): _cycle(1))
	next.name = "NextCourse"
	_refresh()

func set_actions(previous_text: String, next_text: String) -> void:
	previous.text = previous_text
	next.text = next_text

func clear() -> void:
	labels.clear()
	selected = -1
	_refresh()

func add_item(name_text: String) -> void:
	labels.append(name_text)
	if selected < 0:
		selected = 0
	_refresh()

func select(index: int) -> void:
	if index >= 0 and index < labels.size():
		selected = index
		_refresh()

func get_item_text(index: int) -> String:
	return labels[index] if index >= 0 and index < labels.size() else ""

func _cycle(direction: int) -> void:
	if labels.size() > 1:
		select(posmod(selected + direction, labels.size()))
		item_selected.emit(selected)

func _refresh() -> void:
	if not is_instance_valid(name_label):
		return
	name_label.text = get_item_text(selected)
	previous.disabled = labels.size() < 2
	next.disabled = previous.disabled

func _make_button(action: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(48, 44)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	button.pressed.connect(action)
	add_child(button)
	return button
