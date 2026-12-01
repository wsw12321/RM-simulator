extends ScrollContainer

## Godot 4.3's native ScrollContainer handles emulated mouse drags, not raw
## ScreenDrag. Keep indexed vertical swipes local to this UI instead.
const SCROLL_SLOP := 12.0
var _pointer := -1
var _press_y := 0.0
var _last_y := 0.0
var _scroll_value := 0.0
var _dragging := false

func _gui_input(event: InputEvent) -> void:
	if Input.emulate_mouse_from_touch or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled:
			touch_begin(event.index, get_global_transform_with_canvas() * event.position)
		else:
			touch_end(event.index)
		accept_event()
	elif event is InputEventScreenDrag:
		touch_drag(event.index, get_global_transform_with_canvas() * event.position)
		accept_event()

func touch_begin(index: int, viewport_point: Vector2) -> bool:
	if _pointer != -1:
		return false
	_pointer = index
	_press_y = _local_y(viewport_point)
	_last_y = _press_y
	_scroll_value = scroll_vertical
	_dragging = false
	return true

func touch_drag(index: int, viewport_point: Vector2) -> void:
	if index != _pointer:
		return
	var y := _local_y(viewport_point)
	if not _dragging:
		if absf(y - _press_y) <= SCROLL_SLOP:
			return
		_dragging = true
	var bar := get_v_scroll_bar()
	_scroll_value = clampf(_scroll_value + _last_y - y, bar.min_value, maxf(bar.min_value, bar.max_value - bar.page))
	_last_y = y
	scroll_vertical = roundi(_scroll_value)

func touch_end(index: int) -> void:
	if index == _pointer:
		_pointer = -1
		_dragging = false

func _local_y(viewport_point: Vector2) -> float:
	return (get_global_transform_with_canvas().affine_inverse() * viewport_point).y

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		touch_end(_pointer)
