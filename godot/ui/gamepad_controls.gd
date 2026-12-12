extends Node
## Scene-local, opt-in input for standard desktop gamepads. Raw events stay
## scoped to their device and to the current gameplay or menu context.
signal availability_changed
const STICK_AXES := [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]
const DEADZONE := 0.22
# A tighter center latch prevents diagonal drift from resuming after a menu.
const CENTER_LATCH := 0.14
const FIRE_PRESS := 0.55
const FIRE_RELEASE := 0.35
const ORBIT_MODIFIER := JOY_BUTTON_LEFT_SHOULDER
const SHORTCUT := JOY_BUTTON_Y
const ZOOM_STEP := 1.2
const ACTIONS := {
	JOY_BUTTON_A: &"ui_accept", JOY_BUTTON_B: &"cancel", JOY_BUTTON_START: &"pause",
	JOY_BUTTON_DPAD_UP: &"ui_up", JOY_BUTTON_DPAD_DOWN: &"ui_down",
	JOY_BUTTON_DPAD_LEFT: &"ui_left", JOY_BUTTON_DPAD_RIGHT: &"ui_right",
	ORBIT_MODIFIER: &"orbit_modifier", SHORTCUT: &"reset_view",
}

class PadState:
	var raw := Vector4.ZERO
	var armed_axes := 0
	var blocked_buttons := 0
	var pressed_buttons := 0
	var accept_focus_id := 0
	var trigger_value := 0.0
	var trigger_armed := false
	var trigger_down := false

var game: Node3D
var enabled := false
var _owner := -1
var _epoch := 0
var _focused := true
var _pads: Dictionary = {}
var _disconnected: Dictionary = {}
var _connected: Dictionary = {}
var _shortcut_held: Dictionary = {}
var _shortcut_device := -1
var _aim_direction := Vector3.ZERO

func _ready() -> void:
	Input.joy_connection_changed.connect(_on_connection)
	for device in Input.get_connected_joypads():
		_on_connection(device, true)

func has_controller() -> bool:
	return not OS.has_feature("mobile") and not _connected.is_empty()

func set_enabled(value: bool) -> void:
	var effective := value and not OS.has_feature("mobile")
	if effective == enabled:
		return
	enabled = effective
	clear_context()
	_owner = -1
	_pads.clear()
	if enabled:
		for device: int in _connected:
			_register(device)
	else:
		for device: int in _connected:
			_shortcut_held[device] = Input.is_joy_button_pressed(device, SHORTCUT)
	availability_changed.emit()

func clear_context() -> void:
	# Held inputs cannot cross mode or window-focus changes. Deflected axes
	# stay quarantined until an actual return to neutral is observed.
	_epoch += 1
	_shortcut_device = -1
	yield_aim()
	for state: PadState in _pads.values():
		_quarantine_axes(state, 0)
		state.blocked_buttons |= state.pressed_buttons
		state.pressed_buttons = 0
		state.accept_focus_id = 0

func movement() -> Vector2:
	return _stick(0, 1) if _on_field() else Vector2.ZERO

func aim_direction() -> Vector3:
	return _aim_direction if _on_field() else Vector3.ZERO

func firing() -> bool:
	var state: PadState = _pads.get(_owner)
	return _on_field() and state != null and state.trigger_down

func yield_aim() -> void:
	# Pointer input takes over aim. A held trigger needs its own fresh press.
	_aim_direction = Vector3.ZERO
	for state: PadState in _pads.values():
		if state.trigger_value > FIRE_RELEASE:
			state.trigger_armed = false
		state.trigger_down = false
		_quarantine_axes(state, 2)

func advance_view(delta: float) -> void:
	if not _on_field():
		return
	var state: PadState = _pads.get(_owner)
	if state == null:
		return
	var stick := _stick(2, 3)
	var rig: Node3D = game.camera_rig
	if _orbit_held(state):
		if not stick.is_zero_approx():
			rig.orbit_from_controller(stick, delta)
	elif not stick.is_zero_approx():
		var world: Vector2 = rig.movement_to_world(stick)
		_aim_direction = Vector3(world.x, 0.0, world.y).normalized()
	if state.trigger_down and _aim_direction.is_zero_approx():
		# Before the player points the stick, fire along the visible camera's
		# forward direction. This uses no opponent state or aim assistance.
		var ahead: Vector2 = rig.movement_to_world(Vector2.UP)
		_aim_direction = Vector3(ahead.x, 0.0, ahead.y)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		clear_context()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		clear_context()
		_focused = true

func _input(event: InputEvent) -> void:
	if not enabled:
		if event is InputEventJoypadButton and event.button_index == SHORTCUT:
			_enable_button(event)
		return
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	# With opt-in off, leave Godot's original D-pad/stick UI actions alone.
	# Opt-in delivers its own one-shot actions, so consume raw joy events here.
	get_viewport().set_input_as_handled()
	var state: PadState = _pads.get(event.device)
	if state == null:
		return
	var active_device := _focused and (_owner < 0 or event.device == _owner)
	if event is InputEventJoypadMotion:
		if event.axis == JOY_AXIS_TRIGGER_RIGHT:
			_trigger(event, state, active_device)
		else:
			_motion(event, state, active_device)
	else:
		_button(event, state, active_device)

func _enable_button(event: InputEventJoypadButton) -> void:
	if OS.has_feature("mobile") or not _connected.has(event.device):
		return
	var was_held := bool(_shortcut_held.get(event.device, false))
	_shortcut_held[event.device] = event.pressed
	var available: bool = _focused and is_instance_valid(game) and game.hud.controller_shortcut_available()
	if event.pressed:
		if available and not was_held and _shortcut_device < 0:
			_shortcut_device = event.device
			get_viewport().set_input_as_handled()
	elif event.device == _shortcut_device:
		_shortcut_device = -1
		if available:
			get_viewport().set_input_as_handled()
			set_enabled(true)
			_owner = event.device
			game.hud.focus_match_start()

func _on_connection(device: int, connected: bool) -> void:
	if device < 0:
		return
	if connected:
		_connected[device] = true
		_shortcut_held[device] = Input.is_joy_button_pressed(device, SHORTCUT)
		if enabled:
			_register(device)
	else:
		_connected.erase(device)
		_shortcut_held.erase(device)
		if device == _shortcut_device:
			_shortcut_device = -1
		_disconnected[device] = true
		_pads.erase(device)
		if device == _owner:
			clear_context()
			_owner = -1
	availability_changed.emit()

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
	state.trigger_value = clampf(Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT), 0.0, 1.0)
	state.trigger_armed = not is_reconnection and state.trigger_value <= FIRE_RELEASE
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

func _trigger(event: InputEventJoypadMotion, state: PadState, active_device: bool) -> void:
	if not is_finite(event.axis_value):
		return
	state.trigger_value = clampf(event.axis_value, 0.0, 1.0)
	if state.trigger_value <= FIRE_RELEASE:
		state.trigger_armed = true
		state.trigger_down = false
	elif state.trigger_value >= FIRE_PRESS:
		if not active_device or not _on_field():
			state.trigger_armed = false
		elif state.trigger_armed:
			_owner = event.device
			state.trigger_down = true

func _quarantine_axes(state: PadState, first: int) -> void:
	for slot in range(first, STICK_AXES.size()):
		if absf(state.raw[slot]) > CENTER_LATCH:
			state.armed_axes &= ~(1 << slot)

func _orbit_held(state: PadState) -> bool:
	return (state.pressed_buttons & (1 << ORBIT_MODIFIER)) != 0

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
			if action == &"orbit_modifier":
				_quarantine_axes(state, 2)
			else:
				_dispatch.call_deferred(action, _epoch, event.device, state.accept_focus_id)
		return
	if ((state.blocked_buttons | state.pressed_buttons) & bit) != 0:
		return
	if not active_device or not _action_in_context(action):
		state.blocked_buttons |= bit
		return
	_owner = event.device
	state.pressed_buttons |= bit
	if action == &"orbit_modifier":
		_quarantine_axes(state, 2)
	elif action == &"ui_accept":
		var focused := get_viewport().gui_get_focus_owner()
		state.accept_focus_id = focused.get_instance_id() if focused != null else 0

func _action_in_context(action: StringName) -> bool:
	if action in [&"pause", &"ui_up", &"ui_down"]:
		return true
	var field_only := action in [&"orbit_modifier", &"reset_view"]
	return _on_field() == field_only

func _dispatch(action: StringName, epoch: int, device: int, focus_id: int) -> void:
	if not is_inside_tree() or not enabled or not _focused or epoch != _epoch or device != _owner or not is_instance_valid(game):
		return
	if action == &"pause":
		# START opens the pause desk, never starts a freshly briefed match.
		if game.get_match_phase() in [&"active", &"paused"]:
			game.hud.toggle_menu()
		return
	if _on_field():
		match action:
			&"ui_up": game.camera_rig.zoom_step(-ZOOM_STEP)
			&"ui_down": game.camera_rig.zoom_step(ZOOM_STEP)
			&"reset_view": game.camera_rig.reset_view()
		return
	if action == &"reset_view":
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
