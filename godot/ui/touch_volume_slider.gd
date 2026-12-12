extends HSlider
## Native mouse/keyboard slider. Raw touch keeps the first horizontal or
## vertical gesture; a vertical drag scrolls the enclosing settings page.
const TouchScroll := preload("res://ui/touch_scroll.gd")
const SLOP := 12.0
const TRACK_INSET := 12.0
var _scroll: TouchScroll
var _finger := -1
var _at := Vector2.ZERO
var _at_value := 0.0
var _mode := 0

func _ready() -> void:
	var parent := get_parent()
	while parent is Control:
		if parent is TouchScroll:
			_scroll = parent
			break
		parent = parent.get_parent()

func _gui_input(event: InputEvent) -> void:
	if Input.emulate_mouse_from_touch or event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		var point: Vector2 = get_global_transform_with_canvas() * event.position
		if event.pressed and not event.canceled:
			if editable and _finger < 0 and _contains(event.position, point) and (not is_instance_valid(_scroll) or _scroll.touch_begin(event.index, point)):
				_finger = event.index
				_at = event.position
				_at_value = value
				_mode = 0
		elif event.index == _finger:
			var adjust: bool = not event.canceled and (_mode == 1 or (_mode == 0 and (event.position - _at).length() <= SLOP and _contains(event.position, point)))
			# Accept only a completed raw touch. A canceled gesture restores the
			# previous draft, and a scroll never moves the volume.
			if adjust:
				_adjust(event.position.x)
				grab_focus()
			_end(event.canceled)
		accept_event()
	elif event is InputEventScreenDrag:
		if event.index == _finger:
			var moved: Vector2 = event.position - _at
			if _mode == 0 and moved.length() > SLOP:
				_mode = 1 if absf(moved.x) > absf(moved.y) else 2
			if _mode == 1:
				_adjust(event.position.x)
			elif _mode == 2 and is_instance_valid(_scroll):
				_scroll.touch_drag(_finger, get_global_transform_with_canvas() * event.position)
		accept_event()

func _contains(local: Vector2, viewport: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, size).has_point(local):
		return false
	if not is_instance_valid(_scroll):
		return true
	var point := _scroll.get_global_transform_with_canvas().affine_inverse() * viewport
	return Rect2(Vector2.ZERO, _scroll.size).has_point(point)

func _adjust(x: float) -> void:
	var t := clampf((x - TRACK_INSET) / maxf(1.0, size.x - TRACK_INSET * 2.0), 0.0, 1.0)
	value = lerpf(min_value, max_value, t)

func _end(undo: bool) -> void:
	if _finger < 0:
		return
	if is_instance_valid(_scroll):
		_scroll.touch_end(_finger)
	_finger = -1
	if undo and _mode == 1:
		value = _at_value
	_mode = 0

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_end(true)
