extends RefCounted
## Pure run rules. Gates are triggered by Godot Area3D, never distance polling.
signal changed
signal finished

enum Phase { READY, COUNTDOWN, RUNNING, PAUSED, FINISHED }
const COUNTDOWN_SECONDS := 3.0
const RECOVERY_PENALTY := 3.0
const CONTACT_PENALTY := 1.0

var timed := true
var phase: Phase = Phase.READY
var resume_phase: Phase = Phase.READY
var gate_count := 0
var next_gate := 0
var elapsed := 0.0
var penalty := 0.0
var countdown := COUNTDOWN_SECONDS
var contacts := 0
var recoveries := 0
var splits: Array[float] = []

func reset(count: int, is_timed: bool = true, first_gate: int = 0) -> void:
	timed = is_timed
	gate_count = maxi(count, 1)
	next_gate = 0 if timed else clampi(first_gate, 0, gate_count - 1)
	elapsed = 0.0
	penalty = 0.0
	countdown = COUNTDOWN_SECONDS
	contacts = 0
	recoveries = 0
	splits.clear()
	phase = Phase.READY
	resume_phase = Phase.READY
	changed.emit()

func start() -> void:
	if phase == Phase.READY:
		phase = Phase.COUNTDOWN if timed else Phase.RUNNING
		changed.emit()

func tick(delta: float) -> void:
	if delta <= 0.0 or not is_finite(delta):
		return
	if phase == Phase.COUNTDOWN:
		countdown = maxf(0.0, countdown - delta)
		if countdown <= 0.0:
			phase = Phase.RUNNING
			changed.emit()
	elif phase == Phase.RUNNING and timed:
		elapsed += delta

func accept_gate(index: int) -> bool:
	if phase != Phase.RUNNING or index != next_gate:
		return false
	next_gate += 1
	if timed:
		splits.append(total())
	if next_gate == gate_count:
		phase = Phase.FINISHED
		finished.emit()
	changed.emit()
	return true

func add_contact() -> void:
	if phase == Phase.RUNNING:
		contacts += 1
		if timed:
			penalty += CONTACT_PENALTY
		changed.emit()

func recover() -> bool:
	if phase != Phase.RUNNING:
		return false
	recoveries += 1
	if timed:
		penalty += RECOVERY_PENALTY
	changed.emit()
	return true

func toggle_pause() -> void:
	if phase == Phase.RUNNING or phase == Phase.COUNTDOWN:
		resume_phase = phase
		phase = Phase.PAUSED
	elif phase == Phase.PAUSED:
		phase = resume_phase
	changed.emit()

func total() -> float:
	return elapsed + penalty

static func format_time(seconds: float) -> String:
	var hundredths := maxi(0, int(round(seconds * 100.0)))
	return "%02d:%02d.%02d" % [hundredths / 6000, (hundredths / 100) % 60, hundredths % 100]
