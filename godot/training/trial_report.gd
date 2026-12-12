extends RefCounted
## Pure, in-memory snapshot of one completed timed trial. Not a second score store.
const State := preload("res://training/trial_state.gd")
const Records := preload("res://training/trial_records.gd")

static func empty() -> Dictionary:
	var result: Dictionary = {}
	result.make_read_only()
	return result

static func build(course: Dictionary, state: State, previous: float, previous_splits: PackedFloat64Array, save_result: Dictionary, ghost_ready: bool) -> Dictionary:
	if state.phase != State.Phase.FINISHED:
		return empty()
	var total := state.total()
	var elapsed_ms := Records.score_ms(state.elapsed)
	var penalty_ms := Records.score_ms(state.penalty)
	var total_ms := elapsed_ms + penalty_ms
	var gold_limit_ms := Records.score_ms(course.gold)
	var silver_limit_ms := Records.score_ms(course.silver)
	var medal := "GOLD" if total_ms <= gold_limit_ms else ("SILVER" if total_ms <= silver_limit_ms else "COMPLETE")
	var target := "" if medal == "GOLD" else ("GOLD" if medal == "SILVER" else "SILVER")
	var gap_ms := gold_limit_ms - total_ms if medal == "GOLD" else total_ms - (gold_limit_ms if medal == "SILVER" else silver_limit_ms)
	var valid_previous := Records.qualifies(previous)
	var previous_ms := Records.score_ms(previous) if valid_previous else -1
	var status := "INVALID"
	if Records.qualifies(total):
		if not valid_previous:
			status = "FIRST"
		elif total_ms < previous_ms:
			status = "IMPROVED"
		elif total_ms == previous_ms:
			status = "TIED"
		else:
			status = "NOT_IMPROVED"
	var save_status := "NONE"
	if save_result.get("improved", false):
		save_status = "SAVED" if save_result.get("saved", false) else "FAILED"
	# A legacy PB can have a valid total without timing any gate. Keep those distinct.
	var history := Records.validated_splits(previous_splits, state.gate_count, previous) if valid_previous else PackedFloat64Array()
	var rows: Array[Dictionary] = []
	for i in range(state.splits.size()):
		var at_ms := Records.score_ms(state.splits[i])
		var row := {"gate": i + 1, "elapsed_ms": at_ms}
		if i < history.size():
			var best_ms := Records.score_ms(history[i])
			row["previous_best_ms"] = best_ms
			row["delta_ms"] = at_ms - best_ms
		row.make_read_only()
		rows.append(row)
	rows.make_read_only()
	var report := {
		"course_id": course.id, "elapsed_ms": elapsed_ms, "penalty_ms": penalty_ms, "total_ms": total_ms,
		"contacts": state.contacts, "recoveries": state.recoveries, "penalty_count": state.contacts + state.recoveries,
		"contact_penalty_ms": Records.score_ms(State.CONTACT_PENALTY) * state.contacts,
		"recovery_penalty_ms": Records.score_ms(State.RECOVERY_PENALTY) * state.recoveries,
		"medal": medal, "gold_limit_ms": gold_limit_ms, "silver_limit_ms": silver_limit_ms,
		"medal_target": target, "medal_gap_ms": maxi(0, gap_ms),
		"previous_best_ms": previous_ms, "personal_best": status == "FIRST" or status == "IMPROVED",
		"record_status": status, "save_status": save_status, "ghost_ready": save_status == "SAVED" and ghost_ready,
		"split_rows": rows,
	}
	if valid_previous:
		report["best_delta_ms"] = total_ms - previous_ms
	report.make_read_only()
	return report
