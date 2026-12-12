extends SceneTree
## Godot 4.3: --headless --path godot --fixed-fps 60 --script res://tests/training/debrief_smoke.gd
const Scene := preload("res://scenes/driving_trials.tscn")
const State := preload("res://training/trial_state.gd")
const Courses := preload("res://training/trial_courses.gd")
const Report := preload("res://training/trial_report.gd")
const Records := preload("res://training/trial_records.gd")
const Score := preload("res://training/trial_score.gd")
var checks := 0
var failures := 0
var notifications := 0
var path := "user://trial-debrief-test-%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("DEBRIEF_TEST: " + description)

func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	_rules()
	await _entry_and_native_courses()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("DRIVING_DEBRIEF_%s checks=%d failures=%d courses=4" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _rules() -> void:
	var course := Courses.all()[0]
	var unfinished := Report.build(course, State.new(), 0.0, PackedFloat64Array(), {}, false)
	_check(unfinished.is_empty() and unfinished.is_read_only(), "no mutable report before finish")
	var first_state := _run_at(7.5)
	var first := Report.build(course, first_state, 0.0, PackedFloat64Array(), {"improved": true, "saved": true}, true)
	_check(first.medal == "GOLD" and first.gold_limit_ms == 7500 and first.medal_target.is_empty() and first.medal_gap_ms == 0, "gold threshold inclusive")
	_check(first.record_status == "FIRST" and first.personal_best and first.previous_best_ms == -1 and not first.has("best_delta_ms"), "first time may be a PB without a fabricated reference")
	_check(first.save_status == "SAVED" and first.ghost_ready, "show only confirmed saving and capture")
	_check(first.is_read_only() and first.split_rows.is_read_only() and first.split_rows[0].is_read_only(), "deeply frozen report and gate rows")
	first_state.reset(5)
	_check(first.total_ms == 7500 and first.split_rows.size() == 5 and first.split_rows[-1].elapsed_ms == 7500, "snapshot unchanged after the run state resets")
	var tie := Report.build(course, _run_at(11.0), 11.0, PackedFloat64Array([2.0, 4.0, 6.0, 8.0, 11.0]), {}, true)
	_check(tie.medal == "SILVER" and tie.silver_limit_ms == 11000 and tie.medal_target == "GOLD" and tie.medal_gap_ms == 3500, "silver threshold inclusive and gold gap uses actual official total")
	_check(tie.record_status == "TIED" and not tie.personal_best and tie.best_delta_ms == 0 and tie.save_status == "NONE" and not tie.ghost_ready, "ties never supersede the existing best or claim its ghost")
	var complete := Report.build(course, _run_at(11.001), 12.0, PackedFloat64Array(), {"improved": true, "saved": false}, true)
	_check(complete.medal == "COMPLETE" and complete.medal_target == "SILVER" and complete.medal_gap_ms == 1, "not awarded silver beyond its threshold")
	_check(complete.record_status == "IMPROVED" and complete.personal_best and complete.save_status == "FAILED" and not complete.ghost_ready, "improvement does not pretend the disk write succeeded")
	for invalid in [NAN, INF, -1.0, Records.MAX_RECORD_SECONDS + 1.0]:
		var missing := Report.build(course, _run_at(9.0), invalid, PackedFloat64Array([1, 2, 3, 5, 6]), {}, false)
		_check(missing.record_status == "FIRST" and missing.previous_best_ms == -1 and not missing.split_rows[0].has("delta_ms"), "bad previous total cannot generate deltas")
	for bad_splits in [[1, 2, 3, 4], [1, 2, 2, 4, 10], [1, 2, INF, 4, 10], [1, 2, 3, 4, NAN], [1, 2, 3, 4, 9]]:
		var bad := Report.build(course, _run_at(9.0), 10.0, PackedFloat64Array(bad_splits), {}, false)
		_check(bad.previous_best_ms == 10000 and bad.split_rows.size() == 5, "invalid gate history does not discard a good total or live splits")
		for row in bad.split_rows:
			_check(not row.has("previous_best_ms") and not row.has("delta_ms"), "invalid gate history cannot imply any gates were recorded")
	var stepped := State.new()
	stepped.reset(5)
	stepped.start()
	stepped.tick(State.COUNTDOWN_SECONDS)
	for tick in 660:
		stepped.tick(1.0 / 60.0)
		if (tick + 1) % 132 == 0:
			stepped.accept_gate(stepped.next_gate)
	var at_boundary := Report.build(course, stepped, 11.0, PackedFloat64Array(), {}, false)
	_check(at_boundary.total_ms == 11000 and at_boundary.medal == "SILVER", "repeated physics ticks do not misclassify the inclusive silver boundary")
	_check(at_boundary.record_status == "TIED", "negligible physics drift is not an improvement or slowdown")
	_check(Score.clock(59999) == "00:59.999" and Score.clock(60000) == "01:00.000", "ranked clock carries across the minute at its own precision")
	_check(not Records.qualifies(0.0004), "a time that rounds to zero cannot become a record")
	for layout in Courses.all():
		var gold := Score.milliseconds(layout.gold)
		var silver := Score.milliseconds(layout.silver)
		var first_below_gold := Score.medal_result(gold + 1, gold, silver)
		var first_below_silver := Score.medal_result(silver + 1, gold, silver)
		_check(Score.medal_result(gold, gold, silver).medal == "GOLD" and first_below_gold == {"medal": "SILVER", "target": "GOLD", "gap_ms": 1}, layout.id + " uses its inclusive gold limit")
		_check(Score.medal_result(silver, gold, silver).medal == "SILVER" and first_below_silver == {"medal": "COMPLETE", "target": "SILVER", "gap_ms": 1}, layout.id + " uses its inclusive silver limit")
	var durable := Records.new(path)
	_check(durable.consider("flow-v1", stepped.total(), stepped.splits).saved, "fixed-step best can be stored")
	var reloaded := Records.new(path)
	_check(not reloaded.consider("flow-v1", 10.9999999999).improved, "round-trip near-equal run never rewrites a best")
	_check(reloaded.consider("flow-v1", 10.999).improved, "a real millisecond improvement remains eligible")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var overlong := Report.build(course, _run_at(Records.MAX_RECORD_SECONDS + 1.0), 0.0, PackedFloat64Array(), {}, false)
	_check(overlong.record_status == "INVALID" and not overlong.personal_best and overlong.total_ms == 86401000, "an unrankable length can still have a debrief")

func _run_at(seconds: float) -> State:
	var state := State.new()
	state.reset(5)
	state.start()
	state.tick(State.COUNTDOWN_SECONDS)
	for gate in 5:
		state.tick(1.0 if gate < 4 else seconds - 4.0)
		state.accept_gate(gate)
	return state

func _entry_and_native_courses() -> void:
	var file := ConfigFile.new()
	file.set_value("switchback-v1", "best_seconds", 28.0)
	file.set_value("switchback-v1", "split_seconds", PackedFloat64Array([6, 9, 13, 16, 20, 23, 28]))
	file.set_value("precision-v1", "best_seconds", 4.0)
	file.set_value("precision-v1", "split_seconds", "obsolete data")
	_check(file.save(path) == OK, "isolated prior-record fixture")
	var game: Node3D = Scene.instantiate()
	game.record_file = path
	root.add_child(game)
	current_scene = game
	game.finish_report_changed.connect(func(): notifications += 1)
	game.test_input_enabled = true
	await process_frame
	_check(game.finish_report.is_empty() and notifications == 0, "new timed trial has no report")
	await _click(game.hud.start_button)
	_check(game.state.phase == State.Phase.COUNTDOWN and game.finish_report.is_empty(), "real viewport Start enters countdown without a report")
	await _ready_to_drive(game)
	await _drive_native(game)
	var first: Dictionary = game.finish_report
	_compare_with_native(game, first, "first Flow run")
	_check(first.get("record_status") == "FIRST" and first.get("save_status") == "SAVED" and first.get("previous_best_ms") == -1 and notifications == 1, "first prize matches first run and emits once")

	game.restart_run()
	_check(game.finish_report.is_empty() and notifications == 2, "retry clears only current report")
	await _ready_to_drive(game)
	# Strike the track's native wall, not a synthetic call to the contact signal.
	game.test_movement = Vector3.LEFT
	for frame in 180:
		await physics_frame
		if game.state.contacts > 0:
			break
	_check(game.state.contacts > 0, "native collision was measured")
	game.test_movement = Vector3.ZERO
	_key(KEY_R)
	_check(game.state.recoveries == 1, "real keyboard Recovery applied")
	await _drive_native(game)
	var penalized: Dictionary = game.finish_report
	_compare_with_native(game, penalized, "penalized Flow run")
	_check(penalized.get("contact_penalty_ms", 0) >= 1000 and penalized.get("recovery_penalty_ms") == 3000, "contact and recovery costs are distinct")
	_check(penalized.get("penalty_count") == game.state.contacts + game.state.recoveries and penalized.get("total_ms") == penalized.get("elapsed_ms") + penalized.get("penalty_ms"), "penalty arithmetic matches the real drive")
	_check(penalized.get("previous_best_ms") == first.get("total_ms") and penalized.get("best_delta_ms", 0) > 0, "slower run sees its previous Flow time")
	if penalized.has("split_rows") and first.has("split_rows"):
		for i in range(penalized.split_rows.size()):
			var row: Dictionary = penalized.split_rows[i]
			_check(row.get("previous_best_ms") == first.split_rows[i].elapsed_ms and row.get("delta_ms") == row.elapsed_ms - first.split_rows[i].elapsed_ms, "real previous and penalized cumulative gates aligned (%d)" % i)
	_check(penalized.get("record_status") == "NOT_IMPROVED" and penalized.get("save_status") == "NONE" and not penalized.get("ghost_ready", true), "penalized slow run does not replace best or advertise the prior ghost")
	_check(roundi(Records.new(path).best("flow-v1") * 1000.0) == first.get("total_ms") and first.get("penalty_ms") == 0, "slow attempt leaves saved and immutable first time intact")

	game.select_course(1)
	game.start_run()
	await _ready_to_drive(game)
	var newer_splits := PackedFloat64Array([5, 8, 12, 15, 19, 22, 26])
	_check(game.records.consider("switchback-v1", 26.0, newer_splits).saved, "simulate updated store after countdown snapshot")
	await _drive_native(game)
	var improved: Dictionary = game.finish_report
	_compare_with_native(game, improved, "Switchback with a changed in-memory record")
	_check(improved.get("previous_best_ms") == 28000 and improved.get("record_status") == "IMPROVED" and improved.get("save_status") == "SAVED", "finished faster run reports start snapshot, not newer store or itself")
	_check(improved.has("split_rows") and improved.split_rows[0].get("previous_best_ms") == 6000 and improved.split_rows[-1].get("previous_best_ms") == 28000, "pre-run split snapshot survives a mid-run store replacement")
	_check(game.records.best("switchback-v1") < 26.0, "faster time actually written")

	game.select_course(2)
	game.start_run()
	await _ready_to_drive(game)
	await _drive_native(game)
	var legacy: Dictionary = game.finish_report
	_compare_with_native(game, legacy, "Precision with legacy total only")
	_check(legacy.get("previous_best_ms") == 4000 and legacy.get("record_status") == "NOT_IMPROVED", "valid older total retained despite malformed split data")
	for row in legacy.get("split_rows", []):
		_check(not row.has("previous_best_ms") and not row.has("delta_ms"), "no invented gate comparisons for legacy record")
	_check(game.hud.debrief_open(), "modal shows validated result")
	var focus := root.gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	for key in [KEY_P, KEY_R, KEY_ENTER]:
		_key(key)
	_check(game.hud.debrief_open() and game.state.phase == State.Phase.FINISHED, "unhandled modal keys cannot operate the finished background")
	_key(KEY_ESCAPE)
	await process_frame
	_check(not game.hud.debrief_open() and current_scene == game and game.finish_report == legacy, "first Escape dismisses only the modal, retaining the immutable result")
	game.select_course(3)
	game.start_run()
	await _ready_to_drive(game)
	await _drive_native(game)
	var crossover: Dictionary = game.finish_report
	_compare_with_native(game, crossover, "Crossover with ten native checkpoint times")
	_check(crossover.get("gold_limit_ms") == 15000 and crossover.get("silver_limit_ms") == 21000, "new route reports its own medal thresholds")
	_check(crossover.get("record_status") == "FIRST" and crossover.get("save_status") == "SAVED", "new route has independent first-record provenance")
	_key(KEY_ESCAPE)
	await process_frame
	var before := FileAccess.get_file_as_bytes(path)
	await _click(game.hud.tutorial_button)
	_check(game.tutorial and game.finish_report.is_empty(), "entering practice dismisses old debrief")
	await _click(game.hud.start_button)
	_check(game.state.phase == State.Phase.RUNNING and game.finish_report.is_empty() and FileAccess.get_file_as_bytes(path) == before, "untimed lesson start cannot mutate report or record store")
	game.queue_free()
	await process_frame

func _compare_with_native(game: Node3D, report: Dictionary, description: String) -> void:
	var available: bool = game.state.phase == State.Phase.FINISHED and not report.is_empty()
	_check(available, description + " produced a report through playable physics")
	if not available:
		return
	_check(report.course_id == game.course.id and report.total_ms == roundi(game.state.total() * 1000.0), description + " matches real total and course")
	_check(game.hud.timer_label.text == Score.clock(report.total_ms), description + " freezes the exact ranked time on the track HUD")
	_check(report.split_rows.size() == game.state.next_gate, description + " has exactly the real gate attempts")
	for i in range(report.split_rows.size()):
		_check(report.split_rows[i].gate == i + 1 and report.split_rows[i].elapsed_ms == roundi(game.state.splits[i] * 1000.0), description + " uses the actual native gate timestamp")

func _ready_to_drive(game: Node3D) -> void:
	for frame in 240:
		if game.state.phase == State.Phase.RUNNING:
			break
		await physics_frame
	_check(game.state.phase == State.Phase.RUNNING and game.finish_report.is_empty(), "running attempt has not published provisional results")

func _drive_native(game: Node3D) -> void:
	for frame in 3600:
		if game.state.phase != State.Phase.RUNNING:
			break
		var target: Vector3 = game.course.gates[game.state.next_gate]
		var direction: Vector3 = target - game.driver.global_position
		direction.y = 0.0
		game.test_movement = (direction * 1.5).limit_length(1.0)
		await physics_frame
	game.test_movement = Vector3.ZERO
	await process_frame

func _click(button: Control) -> void:
	await process_frame
	var point := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(event, true)
		await process_frame

func _key(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = down
		root.push_input(event)
