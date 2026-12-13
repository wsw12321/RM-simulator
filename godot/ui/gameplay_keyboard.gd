extends RefCounted
## A scene can leave native GUI input alone and require a fresh driving press.
const ACTIONS := [&"move_left", &"move_right", &"move_forward", &"move_back"]

var _blocked_moves := 0
var _brake_blocked := false

func block_held() -> void:
	_blocked_moves = 0
	for i in ACTIONS.size():
		if Input.is_action_pressed(ACTIONS[i]):
			_blocked_moves |= 1 << i
	_brake_blocked = Input.is_physical_key_pressed(KEY_SPACE)

func observe_release(event: InputEvent) -> void:
	# Observe this before GUI routing so even a release followed by a fresh
	# press in the same frame can re-arm the action.
	if not event is InputEventKey or event.pressed:
		return
	if event.physical_keycode == KEY_SPACE and not Input.is_physical_key_pressed(KEY_SPACE):
		_brake_blocked = false
	if _blocked_moves != 0:
		for i in ACTIONS.size():
			var action: StringName = ACTIONS[i]
			if event.is_action_released(action) and not Input.is_action_pressed(action):
				_blocked_moves &= ~(1 << i)

func read_movement() -> Vector2:
	if _blocked_moves == 0:
		return Input.get_vector(ACTIONS[0], ACTIONS[1], ACTIONS[2], ACTIONS[3])
	var axes := Vector4.ZERO
	for i in ACTIONS.size():
		var strength := Input.get_action_strength(ACTIONS[i])
		if is_zero_approx(strength):
			# Also re-arm if the OS cleared key state without a release event.
			_blocked_moves &= ~(1 << i)
		elif (_blocked_moves & (1 << i)) == 0:
			axes[i] = strength
	return Vector2(axes.y - axes.x, axes.w - axes.z).limit_length()

func read_brake() -> bool:
	var pressed := Input.is_physical_key_pressed(KEY_SPACE)
	if not pressed:
		_brake_blocked = false
	return pressed and not _brake_blocked
