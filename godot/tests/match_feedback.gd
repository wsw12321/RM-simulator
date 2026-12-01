extends SceneTree
## Observe the shipped scene via the collector, including actual Area3D scoring,
## ShapeCast3D projectile contacts and opponent timing from the live rule loop.
const Main := preload("res://scenes/main.tscn")
const Feedback := preload("res://visual/match_feedback.gd")
var game: Node3D
var reading := Feedback.new()
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MATCH_FEEDBACK: " + reason)

func _sample(count: int = 1) -> void:
	for _i in count:
		await physics_frame
		await process_frame
		reading.update(game)

func _until(elapsed: float) -> void:
	for _i in 600:
		if game.elapsed >= elapsed or not game.running:
			break
		await _sample()

func _quiet() -> bool:
	return reading.zone_status == [&"quiet", &"quiet"] and reading.notice_kind == &"none" and reading.notice_team == -1 and reading.notice_hp == -1

func _park() -> void:
	# Only freeze actor movement and automatic firing for fixture control. Godot
	# still owns physics collisions/overlap, and the match updates score & wind-up.
	for actor in game.robots:
		actor.set_physics_process(false)
		actor.velocity = Vector3.ZERO
	game.robots[0].global_position = Vector3(-4.75, 0, -5.85)
	game.robots[1].global_position = Vector3(4.75, 0, -5.85)

func _run() -> void:
	game = Main.instantiate()
	root.add_child(game)
	current_scene = game
	_check(game.set_arena(&"tide_lock"), "actual ready arena selection")
	await _sample(4)
	_check(_quiet(), "ready court has no active markings or fabricated countdown")
	_check(game.arena.zones[0].overlaps_body(game.robots[0]) and game.arena.zones[1].overlaps_body(game.robots[1]), "ready players genuinely overlap their Areas despite quiet display")
	game.set_running(true)
	reading.update(game)
	_check(_quiet() and game.elapsed == 0.0, "Resume cannot produce Start in a ready match")
	_park()
	await _sample(3)
	game.start_match()
	reading.update(game)
	_check(reading.notice_kind == &"start" and reading.notice_team == -1 and reading.notice_hp == -1, "actual start publishes one non-countdown notice")
	var direct := Feedback.new()
	direct.update(game)
	_check(direct.notice_kind == &"start", "first exact zero sample of an actual active session supports Start")
	_check(reading.zone_status == [&"outside", &"outside"] and game.score == [0, 0], "both genuine unoccupied Areas read outside without score")
	await _sample(8)
	_check(reading.notice_kind == &"start", "Start stays stable briefly as match clock advances")
	game.set_running(false)
	reading.update(game)
	var paused_at: float = game.elapsed
	await _sample(18)
	_check(_quiet() and game.elapsed == paused_at, "pause clears Start and visuals while the actual clock freezes")
	game.set_running(true)
	reading.update(game)
	_check(reading.notice_kind == &"none", "resume during the initial interval never replays Start")

	# Physical occupancy drives score and visuals in the same current Area.
	var red: CharacterBody3D = game.robots[0]
	var blue: CharacterBody3D = game.robots[1]
	red.global_position = game.arena.zones[0].global_position
	await _sample(12)
	_check(reading.zone_status == [&"scoring", &"outside"] and game.score[0] > 0 and game.score[1] == 0, "actual Red Area raises Red score and marks only Red scoring")
	var on_score: int = game.score[0]
	red.disabled_state = true # Isolate the rule's skipped occupant without firing terminal signal.
	await _sample(10)
	_check(reading.zone_status[0] == &"disabled" and game.score[0] == on_score and game.arena.zones[0].overlaps_body(red), "disabled overlapping actor is not scored")
	red.disabled_state = false
	_park()
	await _sample(4)
	_check(reading.zone_status == [&"outside", &"outside"], "native overlap exit clears its scoring marker")
	var outside_score: int = game.score[0]
	await _sample(9)
	_check(game.score[0] == outside_score, "real score also stops outside the Area")

	# Simultaneous ordinary scene projectiles are detected by native sweeps.
	game.spawn_projectile(red, blue.global_position)
	game.spawn_projectile(blue, red.global_position)
	var contact_at := -1.0
	for _i in 45:
		await _sample()
		if red.hp < 100 and blue.hp < 100:
			contact_at = game.elapsed
			break
	_check(contact_at >= 0.0 and red.hp == 92 and blue.hp == 72, "both real swept contacts apply the pre-existing virtual actor HP values")
	_check(reading.notice_kind == &"hp" and reading.notice_team == 0 and reading.notice_hp == 92, "simultaneous observed HP drops prefer the actual player's hit")
	var after_hit := Feedback.new()
	after_hit.update(game)
	_check(after_hit.notice_kind == &"none", "first observation mid-round does not invent an earlier hit or start")
	await _until(contact_at + 0.55)
	_check(reading.notice_kind == &"hp" and reading.notice_hp == 92, "same collision remains legible briefly without rearming on refresh")
	await _until(contact_at + Feedback.HP_SECONDS + 0.08)
	_check(reading.notice_kind == &"none" and reading.notice_team == -1 and reading.notice_hp == -1, "HP notice expires on the active clock and resets its fields")

	game.spawn_projectile(red, blue.global_position)
	for _i in 45:
		await _sample()
		if blue.hp < 72:
			break
	_check(blue.hp == 44 and reading.notice_kind == &"hp" and reading.notice_team == 1 and reading.notice_hp == 44, "a later isolated actual Blue hit has the correct team and remaining HP")
	game.set_running(false)
	reading.update(game)
	_check(_quiet(), "paused match hides an already visible damage notice")
	red.take_damage(1, red.global_position) # An inactive sample must not become a live hit later.
	await _sample(5)
	_check(_quiet(), "changing real HP while inactive does not announce a live hit")
	game.set_running(true)
	await _sample(2)
	_check(reading.notice_kind == &"none", "resume does not restore old damage or synthesize a hit from inactive samples")

	# No manual change to opponent wind-up: its real timer and distance start it.
	for _i in 150:
		await _sample()
		if game.opponent_winding_up:
			break
	_check(game.opponent_winding_up and game.opponent_shot_in > 0.0, "fixture reached the shipped native wind-up window")
	_check(reading.notice_kind == &"wind_up" and reading.notice_team == 1 and reading.notice_hp == -1, "warning reads the actual opponent flag without inventing an HP value")
	blue.take_damage(2, blue.global_position)
	reading.update(game)
	_check(reading.notice_kind == &"wind_up", "actual warning outranks a concurrent HP drop")
	game.set_running(false)
	reading.update(game)
	_check(_quiet() and game.opponent_winding_up, "pause hides the warning even if underlying command state persists")
	game.set_running(true)
	reading.update(game)
	_check(reading.notice_kind == &"wind_up", "resume shows still-genuine warning, never a replayed start or old HP")
	for _i in 90:
		await _sample()
		if not game.opponent_winding_up:
			break
	_check(not game.opponent_winding_up and reading.notice_kind == &"none", "end of actual warning clears it without a delayed stale HP notice")

	game.elapsed = game.MATCH_DURATION - 0.005
	await _sample(3)
	_check(game.match_finished and game.match_result.reason == &"time_limit" and _quiet(), "existing terminal timer suppresses all active feedback")
	var old_result: Dictionary = game.match_result
	reading.update(game)
	_check(game.match_result == old_result and game.elapsed == game.MATCH_DURATION, "sampling never changes result or clock")
	game.reset_match()
	await _sample(4)
	_check(_quiet() and game.match_result.is_empty() and game.robots[0].hp == 100 and game.robots[1].hp == 100, "replacement actors do not inherit prior warning, hit or zone flash")
	_park()
	await _sample(4)
	game.start_match()
	reading.update(game)
	_check(reading.notice_kind == &"start", "genuinely starting a new round gives one fresh Start")
	await _until(Feedback.START_SECONDS + 0.05)
	_check(reading.notice_kind == &"none", "ordinary uninterrupted Start expires on the gameplay clock")
	blue = game.robots[1]
	blue.take_damage(100, blue.global_position)
	reading.update(game)
	_check(game.match_result.reason == &"disabled" and _quiet(), "disabled terminal outcome does not compete with live hit/warning notices")
	game.free()
	await process_frame
	print("GODOT_MATCH_FEEDBACK_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
