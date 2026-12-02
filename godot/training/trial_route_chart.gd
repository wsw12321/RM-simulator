extends Control
## Read-only orthographic plot. The selected course owns every world coordinate.
signal gate_chosen(leg: int)
const PAPER := Color("f1eddf")
const GRID := Color("dad8ca")
const INK := Color("18323c")
const MUTED := Color("69848a")
const ORANGE := Color("a74629")
const PINE := Color("23604e")
var course: Dictionary = {}
var leg := 0
var _pressed_leg := -1
var _press_at := Vector2.ZERO

func set_sheet(data: Dictionary, active: int) -> void:
	course = data
	leg = active
	queue_redraw()

func _xz(value: Vector3) -> Vector2:
	return Vector2(value.x, value.z)

func _all_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	if course.is_empty():
		return points
	points.append(_xz(course.spawn))
	for gate in course.gates:
		points.append(_xz(gate))
	return points

func _plot_rect() -> Rect2:
	# Leave room for start/finish labels at both extremes, at either aspect.
	return Rect2(Vector2(21, 19), (size - Vector2(42,38)).max(Vector2.ONE))

func _bounds(points: PackedVector2Array) -> Rect2:
	var bounds := Rect2(points[0], Vector2.ZERO)
	for p in points:
		bounds = bounds.expand(p)
	for obstacle in course.obstacles:
		var center := _xz(obstacle[0])
		var radius := _xz(obstacle[1]) / 2.0
		bounds = bounds.expand(center-radius).expand(center+radius)
	return bounds.grow(0.45)

func _to_paper(p: Vector2, bounds: Rect2, rect: Rect2, scale_factor: float) -> Vector2:
	return rect.get_center() + (p - bounds.get_center()) * scale_factor

## Transform the actual X/Z coordinate into sheet-local space. Rendering and
## hit testing share this transform, never a second hand-authored route.
func field_to_sheet(world_point: Vector3) -> Vector2:
	var points := _all_points()
	if points.size() < 2:
		return Vector2.ZERO
	var bounds := _bounds(points)
	var rect := _plot_rect()
	return _to_paper(_xz(world_point), bounds, rect, minf(rect.size.x/bounds.size.x, rect.size.y/bounds.size.y))

func _hit_leg(at: Vector2) -> int:
	# Adjacent start/finish can be close: always take the nearest actual mark.
	if course.is_empty():
		return -1
	var best := 22.0
	var result := -1
	for i in course.gates.size()+1:
		var point: Vector3 = course.spawn if i == 0 else course.gates[i-1]
		var distance := field_to_sheet(point).distance_to(at)
		if distance < best:
			best = distance
			result = maxi(0,i-1)
	return result

func _gui_input(event: InputEvent) -> void:
	# This training scene already emulates the primary touch as a mouse.
	# Handle exactly one event family; a dragged/cancelled press does not select.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_leg = _hit_leg(event.position)
			_press_at = event.position
		else:
			var match_press: bool = not event.canceled and _pressed_leg >= 0 and _hit_leg(event.position) == _pressed_leg and event.position.distance_to(_press_at) < 12.0
			if match_press:
				gate_chosen.emit(_pressed_leg)
			_pressed_leg = -1
		accept_event()
	elif event is InputEventMouseMotion and _pressed_leg >= 0 and event.position.distance_to(_press_at) >= 12.0:
		_pressed_leg = -1

func _draw() -> void:
	if size.x < 4 or size.y < 4:
		return
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	for x in range(14, int(size.x), 18):
		draw_line(Vector2(x, 0), Vector2(x, size.y), GRID)
	for y in range(14, int(size.y), 18):
		draw_line(Vector2(0, y), Vector2(size.x, y), GRID)
	var points := _all_points()
	if points.size() < 2:
		return
	var rect := _plot_rect()
	var bounds := _bounds(points)
	var k := minf(rect.size.x / bounds.size.x, rect.size.y / bounds.size.y)
	for obstacle in course.obstacles:
		var extent := _xz(obstacle[1])*k
		var pos := _to_paper(_xz(obstacle[0]), bounds, rect, k) - extent/2.0
		var area := Rect2(pos, extent)
		draw_rect(area, Color("bec4b9"))
		draw_rect(area, Color("83938b"), false, 1.0)
		# A hatch also distinguishes islands if the palette is flattened.
		for offset in range(6, int(extent.x + extent.y), 8):
			var a := Vector2(maxf(0, offset-extent.y), minf(offset, extent.y))
			var b := Vector2(minf(offset, extent.x), maxf(0, offset-extent.x))
			draw_line(pos+a, pos+b, Color("a0aba0"), 1, true)
	var screen_points := PackedVector2Array()
	for point in points:
		screen_points.append(_to_paper(point, bounds, rect, k))
	draw_polyline(screen_points, MUTED, 2.5, true)
	var index := clampi(leg, 0, screen_points.size()-2)
	var a := screen_points[index]
	var b := screen_points[index+1]
	# The paper halo breaks the other line where two legs cross.
	draw_line(a, b, PAPER, 9, true)
	draw_line(a, b, ORANGE, 4, true)
	var direction := (b-a).normalized()
	var middle := a.lerp(b, 0.53)
	var normal := direction.orthogonal()
	# A high-contrast arrow medallion is readable where the paths intersect;
	# shrink it on short legs so it never obscures an endpoint.
	var badge := clampf(a.distance_to(b)*0.22, 5.0, 11.0)
	draw_circle(middle,badge+1.4,PAPER)
	draw_circle(middle,badge,ORANGE)
	var tip := middle + direction*badge*0.58
	var tail := middle - direction*badge*0.52
	draw_line(tail,tip,Color.WHITE,2.0,true)
	draw_polyline(PackedVector2Array([middle-direction*badge*0.05+normal*badge*0.47,tip,middle-direction*badge*0.05-normal*badge*0.47]), Color.WHITE,2.0,true)
	var radius := clampf(k*0.7, 8.5, 13.0)
	var font := get_theme_default_font()
	var fs := clampi(roundi(radius*1.26), 12, 16)
	for i in screen_points.size():
		var pt := screen_points[i]
		var destination := i == index+1
		var fill := ORANGE if destination else (PINE if i==0 else PAPER)
		var stroke := ORANGE if destination else INK
		if i==0:
			var d := radius+1
			var diamond := PackedVector2Array([pt+Vector2(0,-d),pt+Vector2(d,0),pt+Vector2(0,d),pt+Vector2(-d,0)])
			draw_colored_polygon(diamond, PINE)
		elif i == screen_points.size()-1:
			var box := Rect2(pt-Vector2.ONE*radius, Vector2.ONE*radius*2)
			draw_rect(box,fill)
			draw_rect(box,stroke,false,2.0)
		else:
			draw_circle(pt,radius,stroke)
			draw_circle(pt,radius-1.8,fill)
		var label := "S" if i==0 else "%02d" % i
		var w := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		var base := (font.get_ascent(fs)-font.get_descent(fs))*0.5
		draw_string(font, (pt+Vector2(-w*0.5,base)).round(),label,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,Color.WHITE if i==0 or destination else INK)
