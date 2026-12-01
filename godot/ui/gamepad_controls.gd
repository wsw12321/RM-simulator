extends Node
## Scene-local, opt-in input for standard desktop gamepads. No project action
## remapping, hardware configuration, or controller firing.
const STICK_AXES := [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]
const DEADZONE := 0.22
# A tighter center latch prevents diagonal drift from resuming after a menu.
const CENTER_LATCH := 0.14
const BASE_ORBIT_RATE := 95.0
const ACTIONS := {
	JOY_BUTTON_A: &"ui_accept", JOY_BUTTON_B: &"cancel", JOY_BUTTON_START: &"pause",
	JOY_BUTTON_DPAD_UP: &"ui_up", JOY_BUTTON_DPAD_DOWN: &"ui_down",
	JOY_BUTTON_DPAD_LEFT: &"ui_left", JOY_BUTTON_DPAD_RIGHT: &"ui_right",
}

class PadState:
	var raw := Vector4.ZERO
	var armed_axes := 0
	var blocked_buttons := 0
	var pressed_buttons := 0
	var accept_focus_id := 0

var game: Node3D
var enabled := false
var _owner := -1
var _epoch := 0
var _focused := true
var _pads: Dictionary = {}
var _disconnected: Dictionary = {}

func _ready() -> void:
	Input.joy_connection_changed.connect(_on_connection)

func set_enabled(value: bool) -> void:
	var effective := value and not OS.has_feature("mobile")
	if effective == enabled:
		return
	enabled = effective
	clear_context()
	_owner = -1
	_pads.clear()
	if enabled:
		for device in Input.get_connected_joypads():
			_register(device)

func clear_context() -> void:
	# Held inputs cannot cross mode or window-focus changes. Deflected axes
	# stay quarantined until an actual return to neutral is observed.
	_epoch += 1
	for state: PadState in _pads.values():
		for slot in STICK_AXES.size():
			if absf(state.raw[slot]) > CENTER_LATCH:
				state.armed_axes &= ~(1 << slot)
		state.blocked_buttons |= state.pressed_buttons
		state.pressed_buttons = 0
		state.accept_focus_id = 0

func movement() -> Vector2:
	return _stick(0, 1) if _on_field() else Vector2.ZERO

func _physics_process(delta: float) -> void:
	if not _on_field():
		return
	var look := _stick(2, 3)
	if look.is_zero_approx():
		return
	var rig: Node3D = game.camera_rig
	if rig.has_method("orbit_from_controller"):
		rig.orbit_from_controller(look, delta)
	else:
		rig.orbit_step(-look.x * BASE_ORBIT_RATE * delta)
		rig.pitch = clampf(rig.pitch - look.y * BASE_ORBIT_RATE * delta, -78.0, -28.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		clear_context()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		clear_context()
		_focused = true

func _input(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	# Godot already maps D-pad and left stick to UI directions. Consume raw
	# gamepad events locally so the selected device delivers one native action.
	get_viewport().set_input_as_handled()
	if not enabled:
		return
	var state: PadState = _pads.get(event.device)
	if state == null:
		return
	var active_device := _focused and (_owner < 0 or event.device == _owner)
	if event is InputEventJoypadMotion:
		_motion(event, state, active_device)
	else:
		_button(event, state, active_device)

func _on_connection(device: int, connected: bool) -> void:
	if device < 0:
		return
	if not connected:
		_disconnected[device] = true
		_pads.erase(device)
		if device == _owner:
			clear_context()
			_owner = -1
	elif enabled:
		_register(device)

func _register(device: int) -> void:
	if device < 0 or _pads.has(device):
		return
	var state := PadState.new()
	var is_reconnection := _disconnected.has(device)
	for slot in STICK_AXES.size():
		var amount := Input.get_joy_axis(device, STICK_AXES[slot])
		state.raw[slot] = amount
		if not is_reconnection and absf(amount) <= CENTER_LATCH:
			state.armed_axes |= 1 << slot
	for button: int in ACTIONS:
		# A driver can deliver prior held inputs when the same ID reconnects.
		if is_reconnection or Input.is_joy_button_pressed(device, button):
			state.blocked_buttons |= 1 << button
	_pads[device] = state

func _motion(event: InputEventJoypadMotion, state: PadState, active_device: bool) -> void:
	var slot := STICK_AXES.find(event.axis)
	if slot < 0 or not is_finite(event.axis_value):
		return
	var amount := clampf(event.axis_value, -1.0, 1.0)
	state.raw[slot] = amount
	if absf(amount) <= CENTER_LATCH:
		state.armed_axes |= 1 << slot
	elif active_device and _on_field() and (state.armed_axes & (1 << slot)) != 0:
		var pair := 2 if slot >= 2 else 0
		if _armed_stick(state, pair, pair + 1).length() > DEADZONE:
			_owner = event.device

func _button(event: InputEventJoypadButton, state: PadState, active_device: bool) -> void:
	var action: StringName = ACTIONS.get(event.button_index, &"")
	if action.is_empty():
		return
	var bit := 1 << event.button_index
	if not event.pressed:
		if (state.blocked_buttons & bit) != 0:
			state.blocked_buttons &= ~bit
			state.pressed_buttons &= ~bit
			return
		if (state.pressed_buttons & bit) != 0:
			state.pressed_buttons &= ~bit
			_dispatch.call_deferred(action, _epoch, event.device, state.accept_focus_id)
		return
	if ((state.blocked_buttons | state.pressed_buttons) & bit) != 0:
		return
	if not active_device or (action != &"pause" and _on_field()):
		state.blocked_buttons |= bit
		return
	_owner = event.device
	state.pressed_buttons |= bit
	if action == &"ui_accept":
		var focused := get_viewport().gui_get_focus_owner()
		state.accept_focus_id = focused.get_instance_id() if focused != null else 0

func _dispatch(action: StringName, epoch: int, device: int, focus_id: int) -> void:
	if not is_inside_tree() or not enabled or not _focused or epoch != _epoch or device != _owner or not is_instance_valid(game):
		return
	if action == &"pause":
		# START opens the pause desk, never starts a freshly briefed match.
		if game.get_match_phase() in [&"active", &"paused"]:
			game.hud.toggle_menu()
		return
	if _on_field():
		return
	if action == &"cancel":
		if game.hud.has_method("gamepad_cancel"):
			game.hud.gamepad_cancel()
		else:
			game.hud.toggle_menu()
		return
	if action == &"ui_accept":
		var focused := get_viewport().gui_get_focus_owner()
		if focused == null or focus_id != focused.get_instance_id() or not focused.is_visible_in_tree():
			return
	# Native focus / Button accepts these actions without bypassing disabled or
	# toggle semantics, and deferred delivery cannot reenter the raw event.
	for down in [true, false]:
		var ui_event := InputEventAction.new()
		ui_event.action = action
		ui_event.pressed = down
		ui_event.strength = 1.0 if down else 0.0
		get_viewport().push_input(ui_event)

func _on_field() -> bool:
	return enabled and _focused and is_instance_valid(game) and game.running and not game.match_finished

func _stick(x: int, y: int) -> Vector2:
	var state: PadState = _pads.get(_owner)
	if state == null:
		return Vector2.ZERO
	var raw := _armed_stick(state, x, y)
	var strength := raw.length()
	if strength <= DEADZONE:
		return Vector2.ZERO
	return raw / strength * clampf((strength - DEADZONE) / (1.0 - DEADZONE), 0.0, 1.0)

func _armed_stick(state: PadState, x: int, y: int) -> Vector2:
	return Vector2(
		state.raw[x] if (state.armed_axes & (1 << x)) != 0 else 0.0,
		state.raw[y] if (state.armed_axes & (1 << y)) != 0 else 0.0,
	)
