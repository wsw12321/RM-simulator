extends CanvasLayer

## Touch-only twin sticks. The controls consume only their own two input regions.
## Each pointer keeps its owner until released, including outside its original rect.
const LayoutPreferences := preload("res://settings/touch_layout_preferences.gd")

var game: Node3D
var move_stick: VirtualStick
var aim_stick: VirtualStick
var enabled_on_device := false
var _was_available := false
var _left_handed := false

class VirtualStick extends Control:
    const Language := preload("res://ui/interface_language.gd")
    signal changed(value: Vector2)
    var pointer := -1
    var vector := Vector2.ZERO
    var caption := "MOVE"
    var tint := Color("67d9d4")
    var mouse_active := false

    func _ready() -> void:
        mouse_filter = Control.MOUSE_FILTER_STOP
        focus_mode = Control.FOCUS_NONE
        set_process_input(true)

    func _draw() -> void:
        var center := size * 0.5
        var radius := size.x * 0.38
        draw_circle(center, radius, Color(0.035, 0.075, 0.11, 0.76))
        draw_arc(center, radius, 0, TAU, 48, Color(tint, 0.65), 2.0, true)
        draw_line(center - Vector2(13, 0), center + Vector2(13, 0), Color(tint, 0.35), 1.0)
        draw_line(center - Vector2(0, 13), center + Vector2(0, 13), Color(tint, 0.35), 1.0)
        draw_circle(center + vector * radius * 0.62, radius * 0.32, Color(tint, 0.65 if pointer >= 0 or mouse_active else 0.3))
        var font := Language.font()
        var localized := tr(caption)
        var text_size := font.get_string_size(localized, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
        draw_string(font, Vector2(center.x - text_size.x * 0.5, size.y - 1), localized, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)

    func _gui_input(event: InputEvent) -> void:
        if event is InputEventScreenTouch and event.pressed and not event.canceled and pointer < 0:
            pointer = event.index
            _set_pointer(event.position)
            accept_event()
        elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
            mouse_active = true
            _set_pointer(event.position)
            accept_event()

    func _input(event: InputEvent) -> void:
        if not is_visible_in_tree():
            return
        if event is InputEventScreenTouch and event.index == pointer and (not event.pressed or event.canceled):
            release()
            get_viewport().set_input_as_handled()
        elif event is InputEventScreenDrag and event.index == pointer:
            _set_pointer(get_global_transform_with_canvas().affine_inverse() * event.position)
            get_viewport().set_input_as_handled()
        elif mouse_active and event is InputEventMouseMotion:
            _set_pointer(get_global_transform_with_canvas().affine_inverse() * event.position)
            get_viewport().set_input_as_handled()
        elif mouse_active and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
            release()
            get_viewport().set_input_as_handled()

    func _set_pointer(local_position: Vector2) -> void:
        vector = ((local_position - size * 0.5) / (size.x * 0.38)).limit_length(1.0)
        if vector.length() < 0.16:
            vector = Vector2.ZERO
        changed.emit(vector)
        queue_redraw()

    func release() -> void:
        pointer = -1
        mouse_active = false
        vector = Vector2.ZERO
        changed.emit(vector)
        queue_redraw()

func _ready() -> void:
    layer = 8
    _left_handed = LayoutPreferences.read().left_handed
    enabled_on_device = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or OS.get_environment("RM_FORCE_TOUCH") == "1"
    move_stick = VirtualStick.new()
    move_stick.caption = "MOVE"
    add_child(move_stick)
    aim_stick = VirtualStick.new()
    aim_stick.caption = "AIM + FIRE"
    aim_stick.tint = Color("ff8f9f")
    add_child(aim_stick)
    move_stick.changed.connect(_move_changed)
    aim_stick.changed.connect(_aim_changed)
    get_viewport().size_changed.connect(_layout)
    tree_exiting.connect(release_all)
    _layout()
    visible = false

func bind_game(owner: Node3D) -> void:
    game = owner

func is_left_handed() -> bool:
    return _left_handed

func apply_left_handed(value: bool) -> void:
    if value == _left_handed:
        return
    _left_handed = value
    if is_node_ready():
        _layout()

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
        release_all()

func _layout() -> void:
    release_all()
    var viewport_size := get_viewport().get_visible_rect().size
    var extent := clampf(minf(viewport_size.x * 0.22, viewport_size.y * 0.33), 150.0, 220.0)
    move_stick.size = Vector2.ONE * extent
    aim_stick.size = Vector2.ONE * extent
    var left := Vector2(20.0, viewport_size.y - extent - 22.0)
    var right := Vector2(viewport_size.x - extent - 20.0, left.y)
    # Switch placement, never the actions, logical axes, or stick identity.
    move_stick.position = right if _left_handed else left
    aim_stick.position = left if _left_handed else right

func _process(_delta: float) -> void:
    var available := enabled_on_device and is_instance_valid(game) and bool(game.get("running")) and not bool(game.get("match_finished"))
    if _was_available and not available:
        release_all()
    visible = available
    _was_available = available
    if available and aim_stick.vector != Vector2.ZERO:
        _aim_changed(aim_stick.vector)

func _move_changed(value: Vector2) -> void:
    if is_instance_valid(game):
        game.call("set_virtual_move", value)

func _aim_changed(value: Vector2) -> void:
    if not is_instance_valid(game):
        return
    game.call("set_virtual_fire", value.length() >= 0.2)
    var actors: Array = game.get("robots")
    var camera := get_viewport().get_camera_3d()
    if value == Vector2.ZERO or actors.is_empty() or camera == null:
        return
    var rig: Node = game.get("camera_rig")
    var direction: Vector2 = rig.call("movement_to_world", value.normalized())
    var target: Vector3 = actors[0].global_position + Vector3(direction.x, 0.0, direction.y) * 8.0 + Vector3.UP * 0.7
    game.call("set_virtual_aim", camera.unproject_position(target))

func release_all() -> void:
    if is_instance_valid(move_stick):
        move_stick.release()
    if is_instance_valid(aim_stick):
        aim_stick.release()
    if is_instance_valid(game):
        game.call("clear_virtual_input")
