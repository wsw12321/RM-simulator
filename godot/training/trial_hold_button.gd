extends Button
## Independent touch capture so brake can be held while a different finger steers.
signal held_changed(value: bool)
var held := false
var finger := -1

func _ready() -> void:
	button_down.connect(func(): _set_held(true))
	button_up.connect(func(): _set_held(false))
	focus_mode = Control.FOCUS_NONE

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed and finger < 0 and get_global_rect().has_point(event.position):
			finger = event.index
			_set_held(true)
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == finger:
			clear()
			get_viewport().set_input_as_handled()

func _set_held(value: bool) -> void:
	held = value
	set_pressed_no_signal(value)
	held_changed.emit(value)

func clear() -> void:
	finger = -1
	_set_held(false)
