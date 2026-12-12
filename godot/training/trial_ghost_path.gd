extends RefCounted
## Visual poses only: [run seconds, x, z, yaw]. Never feeds the live driver or physics.
const VERSION := 1
const SAMPLE_HZ := 10
const MAX_DURATION := 180.0
const MAX_SAMPLES := 1802
const STRIDE := 4
const TIME_EPSILON := 0.002
const EFFECTIVE_INTERVAL := 1.0 / SAMPLE_HZ
const MAX_SAMPLE_GAP := 0.4
const MAX_VISUAL_SPEED := 8.0

var samples := PackedFloat32Array()
var next_time := 0.0
var valid_capture := true

func capture(seconds: float, position: Vector3, yaw: float, forced: bool = false) -> void:
	if not valid_capture:
		return
	if not _valid_pose(seconds, position.x, position.z, yaw):
		invalidate()
		return
	if not forced and seconds + 0.0001 < next_time:
		return
	if not samples.is_empty():
		var last := samples.size() - STRIDE
		var dt := seconds - samples[last]
		if dt < -TIME_EPSILON or dt > MAX_SAMPLE_GAP:
			invalidate()
			return
		if dt < TIME_EPSILON:
			if forced and last > 0:
				samples[last] = seconds
				samples[last + 1] = position.x
				samples[last + 2] = position.z
				samples[last + 3] = yaw
			return
	if samples.size() >= MAX_SAMPLES * STRIDE:
		invalidate()
		return
	samples.append_array(PackedFloat32Array([seconds, position.x, position.z, yaw]))
	next_time = (floorf((seconds + 0.0001) * SAMPLE_HZ) + 1.0) * EFFECTIVE_INTERVAL

func invalidate() -> void:
	valid_capture = false
	samples = PackedFloat32Array()

static func validated(raw: Variant, best_seconds: float) -> PackedFloat32Array:
	if not raw is PackedFloat32Array or not is_finite(best_seconds) or best_seconds <= 0.0 or best_seconds > MAX_DURATION:
		return PackedFloat32Array()
	var track: PackedFloat32Array = raw
	if track.size() < STRIDE * 2 or track.size() > STRIDE * MAX_SAMPLES or track.size() % STRIDE != 0:
		return PackedFloat32Array()
	if absf(track[0]) > TIME_EPSILON or absf(track[track.size() - STRIDE] - best_seconds) > TIME_EPSILON:
		return PackedFloat32Array()
	var last_seconds := -1.0
	var last_position := Vector2.ZERO
	for index in range(0, track.size(), STRIDE):
		var seconds := track[index]
		if not _valid_pose(seconds, track[index + 1], track[index + 2], track[index + 3]):
			return PackedFloat32Array()
		var position := Vector2(track[index + 1], track[index + 2])
		if index > 0:
			var delta := seconds - last_seconds
			if delta < TIME_EPSILON * 0.8 or delta > MAX_SAMPLE_GAP:
				return PackedFloat32Array()
			if position.distance_to(last_position) > delta * MAX_VISUAL_SPEED + 0.08:
				return PackedFloat32Array()
		last_seconds = seconds
		last_position = position
	return track

static func pose_at(track: PackedFloat32Array, seconds: float) -> Vector3:
	# Input is validated once at load, not every display frame.
	var low := 0
	var high := int(track.size() / STRIDE) - 1
	if high < 0:
		return Vector3.ZERO
	while high - low > 1:
		var mid := int((low + high) / 2)
		if track[mid * STRIDE] <= seconds:
			low = mid
		else:
			high = mid
	low *= STRIDE
	high *= STRIDE
	var blend := clampf((seconds - track[low]) / maxf(TIME_EPSILON, track[high] - track[low]), 0.0, 1.0)
	return Vector3(
		lerpf(track[low + 1], track[high + 1], blend),
		lerpf(track[low + 2], track[high + 2], blend),
		lerp_angle(track[low + 3], track[high + 3], blend)
	)

static func _valid_pose(seconds: float, x: float, z: float, yaw: float) -> bool:
	return is_finite(seconds) and seconds >= 0.0 and seconds <= MAX_DURATION + TIME_EPSILON \
		and is_finite(x) and absf(x) <= 12.5 and is_finite(z) and absf(z) <= 8.5 \
		and is_finite(yaw) and absf(yaw) <= PI + TIME_EPSILON
