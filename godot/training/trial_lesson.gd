extends RefCounted
## Read-only observer of native driving, camera, and brake output. No scoring or movement writes.
enum Step { MOVE, ORBIT, BRAKE, GATES, DONE }
const COUNT := 4
const MOVE_DISTANCE := 1.5
const ORBIT_RADIANS := 0.35
const BRAKE_ENTRY_SPEED := 2.7
const BRAKE_EXIT_SPEED := 2.2

var step: Step = Step.MOVE
var origin := Vector2.ZERO
var initial_yaw := 0.0
var brake_armed := false
var brake_was_held := false

func reset(position: Vector3, yaw: float) -> void:
	step = Step.MOVE
	origin = Vector2(position.x, position.z)
	initial_yaw = yaw
	brake_armed = false
	brake_was_held = false

func observe(position: Vector3, velocity: Vector3, yaw: float, braking: bool) -> bool:
	var before := step
	match step:
		Step.MOVE:
			if origin.distance_to(Vector2(position.x, position.z)) >= MOVE_DISTANCE:
				initial_yaw = yaw
				step = Step.ORBIT
		Step.ORBIT:
			if absf(angle_difference(initial_yaw, yaw)) >= ORBIT_RADIANS:
				step = Step.BRAKE
		Step.BRAKE:
			var speed := Vector2(velocity.x, velocity.z).length()
			if not braking:
				brake_armed = false
			elif not brake_was_held and speed >= BRAKE_ENTRY_SPEED:
				brake_armed = true
			if braking and brake_armed and speed <= BRAKE_EXIT_SPEED:
				step = Step.GATES
	brake_was_held = braking
	return step != before

static func layout() -> Dictionary:
	return {
		"id": "driving-basics", "title": "Driving basics",
		"spawn": Vector3(-6, 0, 4.5),
		"gates": [Vector3(-6, 0, -3.5), Vector3(4.5, 0, -3.5)],
		"obstacles": [[Vector3(-0.5, 0, 1.6), Vector3(2.1, 1, 4.0)]],
	}
