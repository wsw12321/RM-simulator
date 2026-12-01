extends SceneTree
## Verifies native scene-local playback intent/stream routing in Dummy audio.
## The test never accesses the user's settings or asserts hardware output.
const Main := preload("res://scenes/main.tscn")
const Prefs := preload("res://audio/match_audio_preferences.gd")
const Feedback := preload("res://visual/match_feedback.gd")
var game: Node3D
var audio: Node
var player: AudioStreamPlayer
var visual := Feedback.new()
var clips: Dictionary = {}
var cues: Array[StringName] = []
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("MATCH_AUDIO: " + reason)

func _sample() -> void:
	visual.update(game)
	audio.observe_state(visual.zone_status[0])

func _frames(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame
		_sample()

func _stop_actor_physics() -> void:
	for actor in game.robots:
		actor.set_physics_process(false)

func _mixer() -> Array:
	var result: Array = []
	for bus in AudioServer.bus_count:
		result.append([AudioServer.get_bus_name(bus), AudioServer.is_bus_mute(bus), AudioServer.get_bus_volume_db(bus), AudioServer.get_bus_effect_count(bus)])
	return result

func _record(kind: StringName) -> void:
	cues.append(kind)
	_check(player.stream == clips[kind] and player.playing, "native player schedules expected stream for " + str(kind))

func _test_preferences() -> void:
	var path := "user://probe-match-audio-%d.cfg" % OS.get_process_id()
	_check(Prefs.read(path) == {"muted": false, "volume_percent": 25} and not FileAccess.file_exists(path), "missing profile stays absent and uses gentle default")
	_check(Prefs.save({"muted": true}, path) == ERR_INVALID_PARAMETER and not FileAccess.file_exists(path), "partial draft never writes a profile")
	_check(Prefs.save({"muted": 1, "volume_percent": 35}, path) == ERR_INVALID_PARAMETER and Prefs.save({"muted": false, "volume_percent": 101}, path) == ERR_INVALID_PARAMETER, "reject out-of-range or wrong-typed draft")
	var foreign := ConfigFile.new()
	foreign.set_value("separate", "keep", "unrelated")
	foreign.set_value(Prefs.SECTION, "muted", true)
	foreign.set_value(Prefs.SECTION, "volume_percent", "24")
	_check(foreign.save(path) == OK, "can seed a disposable type fixture")
	var bytes_before := FileAccess.get_file_as_bytes(path)
	_check(Prefs.read(path) == {"muted": true, "volume_percent": 25} and FileAccess.get_file_as_bytes(path) == bytes_before, "read falls back by field without rewriting typed preferences")
	var applied := {"muted": false, "volume_percent": 40}
	_check(Prefs.save(applied, path) == OK and Prefs.read(path) == applied, "Apply saves exact known choices")
	_check(foreign.load(path) == OK and foreign.get_value("separate", "keep") == "unrelated", "atomic write preserves unrelated config")
	var saved := FileAccess.get_file_as_bytes(path)
	_check(Prefs.save(applied, path) == OK and FileAccess.get_file_as_bytes(path) == saved, "reapplying already saved choice is idempotent")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _run() -> void:
	_test_preferences()
	var system_before := _mixer()
	game = Main.instantiate()
	root.add_child(game)
	current_scene = game
	audio = game.match_audio
	if DisplayServer.get_name() == "headless":
		_check(audio.get_node_or_null("CuePlayer") == null, "ordinary display-less sessions do not create a native audio player")
		audio.enable_headless_test_playback()
		audio.enable_headless_test_playback()
	player = audio.get_node("CuePlayer")
	_check(player is AudioStreamPlayer and audio.get_child_count() == 1 and player.get_parent() == audio and audio.get_parent() == game, "native one-shot player belongs to this scene only")
	_check(player.bus == &"Master" and AudioServer.get_bus_index(player.bus) >= 0 and player.max_polyphony == 1, "routes to the existing native bus, one non-stacking voice")
	for kind in audio.CUE_NAMES:
		var stream := AudioStreamWAV.new()
		stream.format = AudioStreamWAV.FORMAT_16_BITS
		stream.mix_rate = 22050
		var pcm := PackedByteArray()
		pcm.resize(44100)
		stream.data = pcm
		clips[kind] = stream
	audio.configure_sounds(clips)
	audio.set_preferences(false, 25)
	audio.cue_played.connect(_record)
	await _frames(5)
	_check(cues.is_empty() and not player.playing and game.get_match_phase() == &"ready", "scene entry, preferences load and occupied ready spawn are silent")
	audio.preview(true, 80)
	audio.preview(false, 0)
	_check(cues.is_empty(), "muted or zero draft preview stays silent")
	audio.preview(false, 50)
	_check(cues == [&"preview"] and is_equal_approx(player.volume_db, linear_to_db(0.5)), "stopped desk previews the proposed level through native stream")
	_check(not audio.muted and audio.volume_percent == 25, "preview leaves committed volume/mute unchanged")
	audio.stop_preview()
	_check(not player.playing and player.stream == null, "closing desk stops only its preview and releases stream")
	audio.preview(false, 60)
	game.reset_match()
	_sample()
	_check(cues.count(&"preview") == 2 and not player.playing, "same-phase ready rematch also stops preview instantly")

	_stop_actor_physics()
	await _frames(4)
	game.start_match()
	_sample()
	_check(cues.back() == &"start" and cues.count(&"start") == 1 and is_equal_approx(player.volume_db, linear_to_db(0.25)), "actual Start plays once at gentle committed level")
	audio.preview(false, 90)
	_check(cues.count(&"preview") == 2 and player.stream == clips[&"start"], "active game cannot preview over a live cue")
	game.start_match()
	await _frames(15)
	_check(game.score[0] > 0 and game.arena.zones[0].overlaps_body(game.robots[0]) and cues.count(&"zone_enter") == 0, "existing native scoring spawn establishes baseline without doubled sound")
	var red: CharacterBody3D = game.robots[0]
	var blue: CharacterBody3D = game.robots[1]
	var red_home: Vector3 = red.global_position
	var blue_home: Vector3 = blue.global_position
	var outside := Vector3(-4.0, 0, 4.0)
	blue.global_position = Vector3(4.0, 0, 4.0)
	await _frames(18)
	blue.global_position = blue_home
	await _frames(15)
	_check(cues.count(&"zone_enter") == 0 and cues.count(&"zone_exit") == 0, "opponent exiting/re-entering its real zone is silent")
	red.global_position = outside
	await _frames(5)
	_check(visual.zone_status[0] == &"outside" and cues.count(&"zone_exit") == 0, "real exit shorter than debounce is not announced")
	red.global_position = red_home
	await _frames(14)
	_check(visual.zone_status[0] == &"scoring" and cues.count(&"zone_enter") == 0 and cues.count(&"zone_exit") == 0, "transient bounce never re-arms its original zone")
	red.global_position = outside
	await _frames(15)
	var boundary_score: int = game.score[0]
	_check(cues.count(&"zone_exit") == 1 and cues.back() == &"zone_exit", "stable true local zone exit plays one distinct earcon")
	await _frames(14)
	_check(cues.count(&"zone_exit") == 1 and game.score[0] == boundary_score, "holding outside never repeats cue or changes true score")
	red.global_position = red_home
	await _frames(15)
	_check(cues.count(&"zone_enter") == 1 and cues.back() == &"zone_enter" and game.score[0] > boundary_score, "stable native re-entry actually scores and emits once")

	audio.set_preferences(true, 25)
	_check(not player.playing and player.stream == null, "committed mute stops a currently scheduled real stream")
	red.global_position = outside
	await _frames(17)
	audio.set_preferences(false, 25)
	await _frames(10)
	_check(cues.count(&"zone_exit") == 1, "muted transitions are consumed, never queued for unmute")
	red.global_position = red_home
	await _frames(5)
	game.set_running(false)
	_sample()
	var paused_at: float = game.elapsed
	await _frames(16)
	_check(game.elapsed == paused_at and not player.playing and cues.count(&"zone_enter") == 1, "pause stops playback and cancels an unfinished zone settle")
	game.set_running(true)
	_sample()
	await _frames(20)
	_check(cues.count(&"start") == 1 and cues.count(&"zone_enter") == 1, "resume never replays Start or the paused baseline")
	audio.set_preferences(false, 0)
	red.global_position = outside
	await _frames(17)
	_check(cues.count(&"zone_exit") == 1 and not player.playing, "zero committed volume is silent without a global mute")
	audio.set_preferences(false, 40)

	game.elapsed = game.MATCH_DURATION - 0.005
	await _frames(3)
	_check(game.match_result.reason == &"time_limit" and cues.count(&"result") == 1 and cues.back() == &"result", "real timeout publishes one generic official completion cue")
	game.match_result_changed.emit()
	_sample()
	_check(cues.count(&"result") == 1, "viewing or duplicate terminal refresh never replays result")
	audio.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not player.playing and player.stream == null, "focus loss cuts result tail even after match is finished")
	audio.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(cues.count(&"result") == 1 and not player.playing, "focus regain does not replay the old result")
	game.reset_match()
	_sample()
	await _frames(3)
	audio.notification(NOTIFICATION_APPLICATION_PAUSED)
	audio.preview(false, 30)
	_check(cues.count(&"preview") == 2 and not player.playing, "backgrounded app cannot preview")
	audio.notification(NOTIFICATION_APPLICATION_RESUMED)
	_check(not player.playing, "background resume does not replay suppressed preview")

	game.start_match()
	_sample()
	_check(cues.count(&"start") == 2 and is_equal_approx(player.volume_db, linear_to_db(0.4)), "actual rematch plays a fresh start at newly applied local level")
	game._finish_match(-1, "Test completion")
	_sample()
	_check(cues.count(&"result") == 1 and not player.playing and game.match_result.reason == &"completed", "legacy descriptive finish has no false official chime")
	game.reset_match()
	_sample()
	await _frames(3)
	game.start_match()
	_sample()
	game.robots[1].take_damage(100, game.robots[1].global_position)
	_sample()
	_check(game.match_result.reason == &"disabled" and cues.count(&"result") == 2 and cues.back() == &"result", "actual disabled terminal rule uses same neutral result cue")
	_check(_mixer() == system_before, "no cue, preview, level or mute changes the global AudioServer bus")
	game.free()
	await process_frame
	_check(not is_instance_valid(audio) and not is_instance_valid(player) and _mixer() == system_before, "scene teardown frees local player without leaking state into other modes")
	# In accelerated headless probes the mixer is still on wall time. Let the
	# native audio thread consume stopped streams before ending the entire engine.
	var drain_until := Time.get_ticks_msec() + 160
	while Time.get_ticks_msec() < drain_until:
		await process_frame
	print("GODOT_MATCH_AUDIO_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
