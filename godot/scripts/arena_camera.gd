extends Node3D

## A single, camera-relative view controller shared by desktop and touch play.
## LMB belongs to gameplay. Gestures are only captured when they start off UI.
@export var target_path: NodePath
@export var distance := 26.0
@export var min_distance := 12.0
@export var max_distance := 36.0
@export var pitch := -56.0
@export var yaw := 25.0
@export var orbit_sensitivity := 0.32
@export var zoom_sensitivity := 1.2
@export var smoothing_speed := 14.0

var target := Vector3.ZERO
var dragging := false
var drag_button := 0
var touch_points: Dictionary = {}
var last_pinch := 0.0
var _shown_target := Vector3.ZERO
var _shown_distance := 26.0
var _shown_pitch := -56.0
var _shown_yaw := 25.0

func _ready() -> void:
    _snap_view()

func _process(delta: float) -> void:
    if not target_path.is_empty():
        var follow := get_node_or_null(target_path) as Node3D
        if follow != null:
            target = follow.global_position
    var weight := 1.0 - exp(-smoothing_speed * delta)
    _shown_target = _shown_target.lerp(target, weight)
    _shown_distance = lerpf(_shown_distance, distance, weight)
    _shown_pitch = lerpf(_shown_pitch, pitch, weight)
    _shown_yaw = rad_to_deg(lerp_angle(deg_to_rad(_shown_yaw), deg_to_rad(yaw), weight))
    _apply_transform()

func _snap_view() -> void:
    _shown_target = target
    _shown_distance = distance
    _shown_pitch = pitch
    _shown_yaw = yaw
    _apply_transform()

func _apply_transform() -> void:
    var pitch_rad := deg_to_rad(_shown_pitch)
    var yaw_rad := deg_to_rad(_shown_yaw)
    var offset := Vector3(sin(yaw_rad) * cos(pitch_rad), -sin(pitch_rad), cos(yaw_rad) * cos(pitch_rad)) * _shown_distance
    global_position = _shown_target + offset
    look_at(_shown_target + Vector3.UP * 0.2, Vector3.UP)

func focus(world_target: Vector3) -> void:
    target = world_target

func reset_view() -> void:
    target = Vector3.ZERO
    yaw = 25.0
    pitch = -56.0
    distance = 26.0
    cancel_gesture()

func orbit_step(degrees: float) -> void:
    yaw = wrapf(yaw + degrees, -180.0, 180.0)

func zoom_step(amount: float) -> void:
    distance = clampf(distance + amount, min_distance, max_distance)

func movement_to_world(movement: Vector2) -> Vector2:
    # Use the rendered view, not the destination, while an orbit eases out.
    var view_yaw := deg_to_rad(_shown_yaw)
    var world := Vector3(movement.x, 0.0, movement.y).rotated(Vector3.UP, view_yaw)
    return Vector2(world.x, world.z).limit_length(1.0)

func cancel_gesture() -> void:
    dragging = false
    drag_button = 0
    touch_points.clear()
    last_pinch = 0.0

func _notification(what: int) -> void:
    if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
        cancel_gesture()

func _input(event: InputEvent) -> void:
    # Releases must be observed even when a gesture finishes over a UI panel.
    if event is InputEventMouseButton and not event.pressed and event.button_index == drag_button:
        dragging = false
        drag_button = 0
    elif event is InputEventScreenTouch and not event.pressed:
        touch_points.erase(event.index)
        _prime_pinch()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseButton:
        if event.button_index in [MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE] and event.pressed:
            dragging = true
            drag_button = event.button_index
            get_viewport().set_input_as_handled()
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
            zoom_step(-zoom_sensitivity)
            get_viewport().set_input_as_handled()
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            zoom_step(zoom_sensitivity)
            get_viewport().set_input_as_handled()
    elif event is InputEventMouseMotion and dragging:
        orbit_step(-event.relative.x * orbit_sensitivity)
        pitch = clampf(pitch - event.relative.y * orbit_sensitivity, -78.0, -28.0)
        get_viewport().set_input_as_handled()
    elif event is InputEventScreenTouch and event.pressed:
        touch_points[event.index] = event.position
        _prime_pinch()
    elif event is InputEventScreenDrag and touch_points.has(event.index):
        touch_points[event.index] = event.position
        if touch_points.size() == 1:
            orbit_step(-event.relative.x * orbit_sensitivity)
            pitch = clampf(pitch - event.relative.y * orbit_sensitivity, -78.0, -28.0)
        elif touch_points.size() >= 2:
            var pinch := _pinch_distance()
            if last_pinch > 0.0:
                zoom_step(-(pinch - last_pinch) * 0.025)
            last_pinch = pinch
        get_viewport().set_input_as_handled()
    elif event is InputEventKey and event.pressed and not event.echo:
        match event.physical_keycode:
            KEY_Q:
                orbit_step(-15.0)
            KEY_E:
                orbit_step(15.0)
            KEY_HOME:
                reset_view()
            _:
                return
        get_viewport().set_input_as_handled()

func _pinch_distance() -> float:
    if touch_points.size() < 2:
        return 0.0
    var points := touch_points.values()
    return Vector2(points[0]).distance_to(Vector2(points[1]))

func _prime_pinch() -> void:
    last_pinch = _pinch_distance()
