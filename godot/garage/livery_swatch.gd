extends Control
var id := "factory"
func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE

func _draw() -> void:
	var ink := Color("#8d9da2")
	var accent := Color("#e57361")
	var count := 2
	if id == "ivory":
		ink = Color("#e7dabc")
		accent = Color("#9a4b38")
		count = 1
	elif id == "graphite":
		ink = Color("#434c53")
		accent = Color("#f3be66")
		count = 3
	draw_rect(Rect2(0, 2, 35, 23), ink)
	for n in count:
		var x := 5.0 + n*7
		draw_colored_polygon(PackedVector2Array([Vector2(x,21),Vector2(x+6,6),Vector2(x+10,6),Vector2(x+4,21)]),accent)
