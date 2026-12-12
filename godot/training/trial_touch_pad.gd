extends Control
## One captured finger; dragging outside stays clamped, release/focus loss always clears.
signal moved(value: Vector2)
var value := Vector2.ZERO
var finger := -1
var mouse_down := false

func _ready() -> void:
	custom_minimum_size = Vector2(150, 150)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tree_exiting.connect(clear)
	resized.connect(queue_redraw)

func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION or not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		if event.pressed and finger < 0 and get_global_rect().has_point(event.position):
			finger = event.index
			_update_from(event.position)
			get_viewport().set_input_as_handled()
		elif not event.pressed and event.index == finger:
			clear()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == finger:
		_update_from(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and get_global_rect().has_point(event.position) and finger < 0:
			mouse_down = true
			_update_from(event.position)
			get_viewport().set_input_as_handled()
		elif not event.pressed and mouse_down:
			clear()
	elif event is InputEventMouseMotion and mouse_down:
		_update_from(event.position)
		get_viewport().set_input_as_handled()

func _update_from(screen_position: Vector2) -> void:
	var local := get_global_transform_with_canvas().affine_inverse() * screen_position - size * 0.5
	value = (local / (54.0 * _scale_factor())).limit_length(1.0)
	if value.length() < 0.12:
		value = Vector2.ZERO
	moved.emit(value)
	queue_redraw()

func clear() -> void:
	finger = -1
	mouse_down = false
	value = Vector2.ZERO
	moved.emit(value)
	queue_redraw()

func _scale_factor() -> float:
	return maxf(0.25, minf(size.x, size.y) / 150.0)

func _draw() -> void:
	var center := size * 0.5
	var scale_factor := _scale_factor()
	draw_circle(center, 68 * scale_factor, Color("102b3a"))
	draw_arc(center, 68 * scale_factor, 0, TAU, 64, Color("416175"), 2, true)
	draw_line(center + Vector2(-48, 0) * scale_factor, center + Vector2(48, 0) * scale_factor, Color("25495c"), 1, true)
	draw_line(center + Vector2(0, -48) * scale_factor, center + Vector2(0, 48) * scale_factor, Color("25495c"), 1, true)
	draw_circle(center + value * 45.0 * scale_factor, 23 * scale_factor, Color("42e4ca") if not value.is_zero_approx() else Color("7596a9"))
