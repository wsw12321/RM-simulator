extends Control
## Three offset racing chevrons form the Pitwall identifier. Vector, scales on mobile.
func _ready() -> void:
	custom_minimum_size = Vector2(38, 36)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	for i in range(3):
		var x := 2.0 + i * 9.0
		var y := size.y * 0.5 - 9.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(x, y + 17), Vector2(x + 10, y), Vector2(x + 16, y), Vector2(x + 6, y + 17)
		]), Color("#ffb66c") if i == 2 else Color("#cad7dc"))
