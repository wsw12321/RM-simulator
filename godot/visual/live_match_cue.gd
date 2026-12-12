extends PanelContainer
## One steady, click-through cue; transitions change text, never motion/alpha.
const UI := preload("res://visual/pitwall_ui.gd")
var caption: Label
var glyph: CueGlyph
var kind: StringName = &"none"
var styles: Dictionary = {}

class CueGlyph extends Control:
	var mode: StringName = &"none"
	var tint := Color.WHITE

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(17, 17)
		size_flags_vertical = SIZE_SHRINK_CENTER

	func show_mode(value: StringName, color: Color) -> void:
		mode = value
		tint = color
		queue_redraw()

	func _draw() -> void:
		match mode:
			&"start":
				draw_colored_polygon(PackedVector2Array([Vector2(4, 2), Vector2(15, 8.5), Vector2(4, 15)]), tint)
			&"wind_up":
				draw_polyline(PackedVector2Array([Vector2(8.5, 1.5), Vector2(15.5, 8.5), Vector2(8.5, 15.5), Vector2(1.5, 8.5), Vector2(8.5, 1.5)]), tint, 2.0, true)
				draw_circle(Vector2(8.5, 8.5), 1.6, tint, true, -1.0, true)
			&"hp":
				draw_rect(Rect2(2.5, 2.5, 12, 12), tint, false, 2.0)
				draw_line(Vector2(5.5, 8.5), Vector2(11.5, 8.5), tint, 2.0, true)

func _ready() -> void:
	name = "LiveMatchCue"
	mouse_filter = MOUSE_FILTER_IGNORE
	var row := UI.hbox(7)
	add_child(row)
	glyph = CueGlyph.new()
	row.add_child(glyph)
	caption = UI.label("", 14, UI.WHITE, true)
	row.add_child(caption)
	for id in [&"start", &"wind_up", &"hp"]:
		styles[id] = UI.style(Color("#142431"), _tint(id).darkened(0.23), 9, 3, 7)
	hide()

func present(next: StringName, copy: String) -> void:
	if next == &"none":
		kind = next
		hide()
		return
	if kind != next:
		kind = next
		add_theme_stylebox_override("panel", styles[next])
		glyph.show_mode(next, _tint(next))
	if caption.text != copy:
		caption.text = copy
	show()

func _tint(value: StringName) -> Color:
	if value == &"start":
		return UI.MINT
	return UI.GOLD if value == &"wind_up" else Color("#ffaf9e")
