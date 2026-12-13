extends Control
## Marks the player's held aim direction. The marker is purely visual, so it
## never participates in picking or suggests whether the simulated shot will hit.
const OUTLINE := Color("#12202b")
const INK := Color("#fff7d4")

var game: Node3D

func _ready() -> void:
	name = "ControllerAim"
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()

func _process(_delta: float) -> void:
	if not is_instance_valid(game):
		hide()
		return
	var direction: Vector3 = game.controller_aim_direction()
	var camera := get_viewport().get_camera_3d()
	if direction.is_zero_approx() or game.robots.is_empty() or camera == null:
		hide()
		return
	var target: Vector3 = game.robots[0].global_position + direction * 2.3 + Vector3.UP * 0.7
	if camera.is_position_behind(target):
		hide()
		return
	var pixel := camera.unproject_position(target)
	if not get_viewport().get_visible_rect().grow(-10.0).has_point(pixel):
		hide()
		return
	# The scoreboard may scale its parent on narrow windows.
	position = get_parent().get_global_transform_with_canvas().affine_inverse() * pixel
	show()

func _draw() -> void:
	var diamond := PackedVector2Array([
		Vector2(0, -7), Vector2(7, 0), Vector2(0, 7),
		Vector2(-7, 0), Vector2(0, -7),
	])
	draw_polyline(diamond, OUTLINE, 4.0, true)
	draw_polyline(diamond, INK, 1.6, true)
	draw_circle(Vector2.ZERO, 1.5, INK, true, -1.0, true)
