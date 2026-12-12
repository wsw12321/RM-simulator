extends RefCounted
## Small reusable components for the live sports-broadcast HUD.
const TouchButton := preload("res://ui/touch_button.gd")
const INK := Color("#101a21")
const SURFACE := Color("#182830")
const STROKE := Color("#42555c")
const WHITE := Color("#f5f4e9")
const SOFT := Color("#b3c6ca")
const DIM := Color("#8da6ad")
const GOLD := Color("#ffc178")
const RED := Color("#ff907c")
const BLUE := Color("#83cfff")
const MINT := Color("#83e2cc")

static func label(value: String, points: int, ink: Color = WHITE, bold := false) -> Label:
	var n := Label.new()
	n.text = value
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_font_size_override("font_size", points)
	n.add_theme_color_override("font_color", ink)
	if bold:
		n.add_theme_constant_override("outline_size", 1)
		n.add_theme_color_override("font_outline_color", ink)
	return n

static func style(fill: Color, edge: Color, pad_x: int, pad_y: int, radius := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s

static func panel(node_name: String, pad_x := 15, pad_y := 8) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", style(INK, STROKE, pad_x, pad_y))
	return p

static func hbox(gap := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", gap)
	return h

static func vbox(gap := 2) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", gap)
	return v

static func rule(ink: Color, h := 1) -> ColorRect:
	var r := ColorRect.new()
	r.color = ink
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size.y = h
	return r

static func button(value: String, callback: Callable, primary := false) -> Button:
	var b := TouchButton.new()
	b.text = value
	b.custom_minimum_size = Vector2(0, 48)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 18)
	var fg := INK if primary else WHITE
	var bg := GOLD if primary else SURFACE
	var edge := GOLD if primary else STROKE
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, fg)
	b.add_theme_stylebox_override("normal", style(bg, edge, 14, 6))
	b.add_theme_stylebox_override("hover", style(bg.lightened(0.10), GOLD, 14, 6))
	b.add_theme_stylebox_override("pressed", style(bg.darkened(0.13), GOLD, 14, 6))
	var focus := style(Color.TRANSPARENT, WHITE, 0, 0)
	focus.set_border_width_all(3)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(callback)
	return b
