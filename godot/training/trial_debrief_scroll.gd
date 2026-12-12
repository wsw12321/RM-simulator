extends "res://ui/touch_scroll.gd"
## Trials enable scene-local touch-to-mouse emulation for standard Buttons.
## The result scroll owns raw gestures that start inside its own viewport.
## Swallow only the corresponding emulated mouse stream; footer taps remain native.
var _emulated_scroll := false

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_emulated_scroll = _inside(event.position)
			var owned := _emulated_scroll
			if not event.pressed:
				_emulated_scroll = false
			if owned:
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseMotion and _emulated_scroll:
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			if _inside(event.position):
				touch_begin(event.index, event.position)
				get_viewport().set_input_as_handled()
		elif event.index == _pointer:
			touch_end(event.index)
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == _pointer:
		touch_drag(event.index, event.position)
		get_viewport().set_input_as_handled()

func _inside(point: Vector2) -> bool:
	var local := get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, size).has_point(local)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_emulated_scroll = false
		touch_end(_pointer)
