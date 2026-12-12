extends Control
## Optional, fixed-plan field guide: one touch target and a click-through map.
## The scene owns no camera or SubViewport. Only sample a live expanded panel.
const UI := preload("res://visual/pitwall_ui.gd")
const MapModel := preload("res://visual/field_guide_model.gd")
const BUTTON_HEIGHT := 48.0
const MIN_WIDTH := 76.0
var model := MapModel.new()
var trigger: Button
var diagram: Diagram
var expanded := false
var _live := false
var _fits := false
var _english := true
var _game: Node3D

func _ready() -> void:
	name = "FieldGuide"
	mouse_filter = MOUSE_FILTER_IGNORE
	trigger = UI.button("", toggle)
	trigger.name = "ToggleFieldGuide"
	# A focused map control must never swallow the game's Space input.
	trigger.focus_mode = FOCUS_NONE
	trigger.add_theme_font_size_override("font_size", 14)
	add_child(trigger)
	diagram = Diagram.new()
	diagram.name = "FieldPlan"
	diagram.model = model
	add_child(diagram)
	refresh_language(true)
	_presence()

func bind(game: Node3D) -> void:
	_game = game
	_game.arena.layout_changed.connect(_rebuild_layout)
	_rebuild_layout()

func _rebuild_layout() -> void:
	if not is_instance_valid(_game):
		return
	model.set_layout(_game.arena.layout)
	expanded = false
	model.clear_live()
	_presence()

func set_live(value: bool) -> void:
	if _live == value:
		return
	_live = value
	if not _live:
		expanded = false
		model.clear_live()
	_presence()

func fit(at: Vector2, width: float, safe_bottom: float) -> void:
	position = at
	var w := minf(width, 188.0)
	var height := floorf((w - 14.0) * 14.0 / 22.0) + 29.0
	_fits = w >= MIN_WIDTH and at.y + BUTTON_HEIGHT + 5.0 + height <= safe_bottom
	if _fits:
		size = Vector2(w, BUTTON_HEIGHT + 5.0 + height)
		trigger.size = Vector2(w, BUTTON_HEIGHT)
		diagram.position = Vector2(0.0, BUTTON_HEIGHT + 5.0)
		diagram.size = Vector2(w, height)
	elif expanded:
		expanded = false
		model.clear_live()
	_presence()

func toggle() -> void:
	if not _live or not _fits:
		return
	expanded = not expanded
	model.clear_live()
	_presence()

func refresh_language(wants_english: bool) -> void:
	_english = wants_english
	diagram.heading_text = "View" if _english else "视角"
	diagram.queue_redraw()
	_caption()

func _caption() -> void:
	var label := "Map" if _english else "小地图"
	trigger.text = "%s %s" % [label, "−" if expanded else "+"]
	trigger.tooltip_text = "M · Fixed field map. The arrow shows view direction; square is you, diamond is CPU. Only visible units appear." if _english else "M 键：固定方位的小地图。箭头表示镜头朝向，方形为玩家，菱形为电脑。只显示可见机体。"

func _presence() -> void:
	visible = _live and _fits
	diagram.visible = visible and expanded
	set_physics_process(diagram.visible)
	_caption()

func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_game) or _game.get_match_phase() != &"active":
		set_live(false)
		return
	model.sample(_game)
	diagram.queue_redraw()

class Diagram extends Control:
	const INK := Color("#101d29")
	const EDGE := Color("#526879")
	const FLOOR := Color("#192b39")
	const GRID := Color("#2a4050")
	const BADGE := Color("#e5e1ce")
	const RED := Color("#ffa998")
	const BLUE := Color("#98d9ff")
	const MINT := Color("#a5ede1")
	var model: MapModel
	var heading_text := "View"
	var _shell: StyleBoxFlat

	func _ready() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		clip_contents = true
		_shell = UI.style(INK, EDGE, 0, 0, 8)
		resized.connect(queue_redraw)

	func _draw() -> void:
		if model == null or size.x < 20.0:
			return
		draw_style_box(_shell, Rect2(Vector2.ZERO, size))
		var field_box := Rect2(Vector2(7.0, 7.0), Vector2(size.x - 14.0, size.y - 29.0))
		draw_rect(field_box, FLOOR)
		for i in [0.25, 0.5, 0.75]:
			var x := field_box.position.x + field_box.size.x * float(i)
			var y := field_box.position.y + field_box.size.y * float(i)
			draw_line(Vector2(x, field_box.position.y), Vector2(x, field_box.end.y), GRID)
			draw_line(Vector2(field_box.position.x, y), Vector2(field_box.end.x, y), GRID)
		draw_rect(field_box, EDGE, false, 1.0)
		for i in model.zones.size():
			var color := RED if i == 0 else BLUE
			var dots := PackedVector2Array()
			for tick in 33:
				var spin := Vector2.from_angle(TAU * tick / 32.0) * model.zone_radius_uv
				dots.append(_point(field_box, model.zones[i] + spin))
			draw_polyline(dots, color.darkened(0.34), 1.2, true)
		for shape in model.cover:
			var limits := Rect2(_point(field_box, shape.position), shape.size * field_box.size)
			draw_rect(limits, Color("#607687"))
			draw_rect(limits, Color("#91a3a8"), false, 0.8)
		for item in model.units:
			_unit(_point(field_box, item.position), item.team, 5.0)
		var footer_y := size.y - 12.0
		_unit(Vector2(13.0, footer_y), 0, 3.0)
		_unit(Vector2(25.0, footer_y), 1, 3.0)
		var text_size := 11 if size.x < 112.0 else 12
		var font := get_theme_default_font()
		var measure := font.get_string_size(heading_text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size)
		var x := size.x - 22.0 - measure.x
		draw_string(font, Vector2(x, footer_y + font.get_ascent(text_size) - measure.y * 0.5), heading_text, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, MINT)
		var view := model.heading.normalized()
		if not view.is_zero_approx():
			_heading(Vector2(size.x - 12.0, footer_y), view)

	func _point(bounds: Rect2, uv: Vector2) -> Vector2:
		return bounds.position + bounds.size * uv

	func _unit(p: Vector2, team: int, radius: float) -> void:
		var tint := RED if team == 0 else BLUE
		var pts := PackedVector2Array()
		if team == 0:
			pts = PackedVector2Array([p + Vector2(-radius,-radius), p + Vector2(radius,-radius),
				p + Vector2(radius,radius),p + Vector2(-radius,radius)])
		else:
			pts = PackedVector2Array([p + Vector2(0,-radius-1.0),p + Vector2(radius+1.0,0),
				p + Vector2(0,radius+1.0),p + Vector2(-radius-1.0,0)])
		draw_colored_polygon(pts, tint)
		pts.append(pts[0])
		draw_polyline(pts, INK, 1.1, true)
		if radius > 4.0:
			draw_circle(p, 1.2, BADGE, true, -1.0, true)

	func _heading(p: Vector2, direction: Vector2) -> void:
		var side := direction.orthogonal()
		var tip := p + direction * 7.0
		var a := p - direction * 5.0 + side * 4.0
		var b := p - direction * 5.0 - side * 4.0
		draw_colored_polygon(PackedVector2Array([tip, a, p - direction, b]), MINT)
