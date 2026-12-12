extends Control
## Flat briefing diagram from the same world-space shapes as live collision.
const UI := preload("res://visual/pitwall_ui.gd")
const ArenaWorld := preload("res://scripts/arena_world.gd")
const DARK := Color("#0a151c")
const DIVIDER := Color("#36535d")
const GUIDE := Color("#83adb3")

var layout: Dictionary = {}

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(104, 68)
	size_flags_horizontal = SIZE_SHRINK_BEGIN
	size_flags_vertical = SIZE_SHRINK_CENTER
	resized.connect(queue_redraw)

func show_layout(data: Dictionary) -> void:
	layout = data
	queue_redraw()

func _draw() -> void:
	if layout.is_empty():
		return
	var margin := 3.0
	var field: Vector2 = layout.field_size
	var scale_to_fit := minf((size.x - margin * 2) / field.x, (size.y - margin * 2) / field.y)
	var field_pixels := field * scale_to_fit
	var origin := size * 0.5
	var board := Rect2(origin - field_pixels * 0.5, field_pixels)
	draw_rect(board, DARK)
	if layout.id == &"tide_lock":
		var strip_depth := 2.0 * scale_to_fit
		draw_rect(Rect2(board.position, Vector2(field_pixels.x, strip_depth)), Color("#312c25"))
		draw_rect(Rect2(Vector2(board.position.x, board.end.y - strip_depth), Vector2(field_pixels.x, strip_depth)), Color("#163e40"))
		for side in [-1, 1]:
			var y := origin.y + float(side) * (field.y * 0.5 - 1.25) * scale_to_fit
			var tint := UI.GOLD if side < 0 else UI.MINT
			for dash in range(-3, 4):
				var from := Vector2(origin.x + dash * 10.0 - 2.5, y)
				draw_line(from, from + Vector2(5.0, 0), tint, 0.95, true)
	else:
		draw_line(Vector2(origin.x, board.position.y + 4.0), Vector2(origin.x, board.end.y - 4.0), Color("#233b47"), 1.0, true)
	for obstacle: Array in layout.cover:
		var at: Vector3 = obstacle[0]
		var dims: Vector3 = obstacle[1]
		var half_size := Vector2(dims.x, dims.z) * scale_to_fit * 0.5
		draw_rect(Rect2(origin + Vector2(at.x, at.z) * scale_to_fit - half_size, half_size * 2.0), GUIDE)
	for side in range(layout.zones.size()):
		var at: Vector3 = layout.zones[side]
		var pos := origin + Vector2(at.x, at.z) * scale_to_fit
		var tint := UI.RED if side == 0 else UI.BLUE
		var radius := ArenaWorld.ZONE_RADIUS * scale_to_fit
		draw_circle(pos, radius - 0.6, Color(tint, 0.16), true, -1.0, true)
		draw_arc(pos, radius, 0.0, TAU, 24, tint, 0.95, true)
		draw_string(get_theme_default_font(), pos + Vector2(-3.2, 3.4), "R" if side == 0 else "B", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, tint)
	draw_rect(board, DIVIDER, false, 1.6)
