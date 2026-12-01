extends Button

## Scoped raw touch for the styled menu Buttons. The viewport already tracks
## the owning Control for each touch ID. Never synthesize mouse/UI events.
const TouchScroll := preload("res://ui/touch_scroll.gd")
const TAP_SLOP := 12.0
var _pointer := -1
var _press_at := Vector2.ZERO
var _moved := false
var _scroll: TouchScroll

func _ready() -> void:
	var ancestor := get_parent()
	while ancestor is Control:
		if ancestor is TouchScroll:
			_scroll = ancestor
			break
		ancestor = ancestor.get_parent()

func _gui_input(event: InputEvent) -> void:
	# If another project enables emulation, let the native mouse path be the
	# only activation. Ignore raw touch events synthesized from mouse as well.
	if Input.emulate_mouse_from_touch or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		var point: Vector2 = get_global_transform_with_canvas() * event.position
		if event.pressed and not event.canceled:
			if _pointer == -1 and (not disabled or is_instance_valid(_scroll)) and _contains(event.position, point):
				if not is_instance_valid(_scroll) or _scroll.touch_begin(event.index, point):
					_pointer = event.index
					_press_at = point
					_moved = disabled
		elif event.index == _pointer:
			var activate: bool = not disabled and not event.canceled and not _moved and _contains(event.position, point) and not _too_far(point)
			_release()
			accept_event()
			if activate:
				if toggle_mode:
					button_pressed = not button_pressed or (button_group != null and not button_group.allow_unpress)
				pressed.emit()
			return
		accept_event()
	elif event is InputEventScreenDrag:
		if event.index == _pointer:
			var point: Vector2 = get_global_transform_with_canvas() * event.position
			_moved = _moved or _too_far(point)
			if is_instance_valid(_scroll):
				_scroll.touch_drag(event.index, point)
		accept_event()

func _too_far(point: Vector2) -> bool:
	# Use the same logical scale as the control, including compact HUD scaling.
	return (get_global_transform_with_canvas().affine_inverse().basis_xform(point - _press_at)).length_squared() > TAP_SLOP * TAP_SLOP

func _contains(local_point: Vector2, viewport_point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(local_point):
		return false
	if not is_instance_valid(_scroll):
		return true
	var scroll_point: Vector2 = _scroll.get_global_transform_with_canvas().affine_inverse() * viewport_point
	return Rect2(Vector2.ZERO, _scroll.size).has_point(scroll_point)

func _release() -> void:
	if _pointer >= 0 and is_instance_valid(_scroll):
		_scroll.touch_end(_pointer)
	_pointer = -1
	_moved = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_release()
