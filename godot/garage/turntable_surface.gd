extends Control
## Own only gestures which began on the showroom, not buttons or scrollbars.
signal turn_requested(delta: Vector2)
signal zoom_requested(step: float)
var pointer := -1
var mouse_drag := false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG

func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and pointer < 0:
		pointer = event.index
		accept_event()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			mouse_drag = true
			accept_event()
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_requested.emit(-1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0)
			accept_event()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and not event.pressed and event.index == pointer:
		pointer = -1
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == pointer:
		turn_requested.emit(event.relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and not event.pressed and mouse_drag and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		mouse_drag = false
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and mouse_drag:
		turn_requested.emit(event.relative)
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		pointer = -1
		mouse_drag = false
