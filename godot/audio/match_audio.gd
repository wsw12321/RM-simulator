extends Node
## Scene-local, optional audio rendering of existing match facts. This is not
## a second scoreboard, source of gameplay state, or global audio preference.
signal cue_played(kind: StringName)

const Preferences := preload("res://audio/match_audio_preferences.gd")
const Shutdown := preload("res://scripts/app_shutdown.gd")
const CUE_NAMES := [&"start", &"zone_enter", &"zone_exit", &"result", &"preview"]
const ZONE_SETTLE_SECONDS := 0.16

var _muted := false
var muted: bool:
	get:
		return _muted
var _volume_percent := 25
var volume_percent: int:
	get:
		return _volume_percent
var current_cue: StringName:
	get:
		return _current_cue
var _game: Node3D
var _shutdown: Shutdown
var _player: AudioStreamPlayer
var _streams: Dictionary = {}
var _phase: StringName = &""
var _current_cue: StringName = &""
var _start_seen := false
var _result_seen := false
var _focused := true
var _foreground := true
var _zone: StringName = &""
var _candidate_zone: StringName = &""
var _candidate_at := 0.0
var _baseline_at := 0.0

func _ready() -> void:
	# Custom SceneTree probes can load this script before named autoloads
	# enter scope. Resolve the already-attached autoload through the tree.
	_shutdown = get_tree().root.get_node("AppShutdown") as Shutdown
	_shutdown.closing.connect(_prepare_window_close)
	# Display-less sessions have no player-facing audio. In particular, ordinary
	# headless smoke tests need not enqueue samples on Dummy's wall-time mixer.
	if DisplayServer.get_name() != "headless":
		_create_player()

func enable_headless_test_playback() -> void:
	# Explicit, per-instance opt-in for the dedicated native audio probes only.
	# This is not a CLI setting or saved preference.
	if is_node_ready() and DisplayServer.get_name() == "headless" and not is_instance_valid(_player):
		_create_player()

func _create_player() -> void:
	_player = AudioStreamPlayer.new()
	_player.name = "CuePlayer"
	_player.bus = &"Master"
	_player.max_polyphony = 1
	_player.finished.connect(_clear_playback)
	# Stop before Godot internally pauses the departing player's streams.
	_player.tree_exiting.connect(_stop)
	add_child(_player)

func bind(game: Node3D) -> void:
	_game = game
	_start_seen = game.match_started
	game.match_result_changed.connect(_on_match_result_changed)
	var prefs := Preferences.read()
	set_preferences(prefs.muted, prefs.volume_percent)

func configure_sounds(streams: Dictionary) -> void:
	_stop()
	_streams.clear()
	for kind in CUE_NAMES:
		var clip: Variant = streams.get(kind)
		if clip is AudioStream:
			_streams[kind] = clip

func set_preferences(is_muted: bool, level_percent: int) -> void:
	_muted = is_muted
	_volume_percent = clampi(level_percent, 0, 100)
	if muted or volume_percent == 0:
		_stop()
	elif _current_cue != &"preview" and is_instance_valid(_player):
		_player.volume_db = _level_db(volume_percent)

func preview(is_muted: bool, level_percent: int) -> void:
	stop_preview()
	if not is_instance_valid(_game) or _game.get_match_phase() == &"active":
		return
	if not is_muted:
		_play(&"preview", clampi(level_percent, 0, 100))

func stop_preview() -> void:
	if _current_cue == &"preview":
		_stop()

func reset_round() -> void:
	_stop()
	_start_seen = false
	_result_seen = false
	_phase = &""
	_reset_zone(0.0)

func observe_state(zone_status: StringName) -> void:
	if not is_instance_valid(_game):
		return
	var phase: StringName = _game.get_match_phase()
	var elapsed: float = _game.elapsed
	if phase != _phase:
		_phase = phase
		_reset_zone(elapsed)
		if phase == &"active":
			_stop() # A preview never survives resuming or starting the match.
			if not _start_seen:
				_start_seen = true
				_play_live(&"start")
		elif phase != &"finished":
			_stop()
	if phase == &"ready":
		_start_seen = false
		_result_seen = false
	if phase != &"active":
		return
	if not _focused or not _foreground or (zone_status != &"scoring" and zone_status != &"outside"):
		_reset_zone(elapsed)
		return
	# Take a fresh baseline after a start/resume, not the spawn's unsynchronized
	# first physics query or a movement made while the field was inactive.
	if _zone == &"":
		if elapsed >= _baseline_at:
			_zone = zone_status
		return
	if zone_status == _zone:
		_candidate_zone = &""
		return
	if zone_status != _candidate_zone:
		_candidate_zone = zone_status
		_candidate_at = elapsed
		return
	if elapsed - _candidate_at >= ZONE_SETTLE_SECONDS:
		_zone = zone_status
		_candidate_zone = &""
		_play_live(&"zone_enter" if _zone == &"scoring" else &"zone_exit")

func _reset_zone(elapsed: float) -> void:
	_zone = &""
	_candidate_zone = &""
	_baseline_at = elapsed + ZONE_SETTLE_SECONDS

func _on_match_result_changed() -> void:
	var result: Dictionary = _game.match_result
	if result.is_empty():
		_result_seen = false
		_stop()
		return
	if _result_seen or _game.get_match_phase() != &"finished":
		return
	_result_seen = true
	_stop()
	# A two-argument legacy completion is not evidence of a real terminal rule.
	if result.reason == &"time_limit" or result.reason == &"disabled":
		_play_live(&"result")

func _play_live(kind: StringName) -> void:
	if not muted:
		_play(kind, volume_percent)

func _play(kind: StringName, level: int) -> void:
	if not _focused or not _foreground or level <= 0 or not _streams.has(kind) or not is_instance_valid(_player):
		return
	_stop()
	_player.stream = _streams[kind]
	_player.volume_db = _level_db(level)
	_player.play()
	if _player.has_stream_playback():
		_shutdown.watch_audio(_player.get_stream_playback())
	_current_cue = kind
	cue_played.emit(kind)

func _stop() -> void:
	if is_instance_valid(_player):
		_player.stop()
		_player.stream = null
	_clear_playback()

func _prepare_window_close() -> void:
	_foreground = false
	_stop()

func _clear_playback() -> void:
	_current_cue = &""

func _level_db(level: int) -> float:
	return linear_to_db(maxf(0.0001, level / 100.0))

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focused = false
			_stop()
			_reset_zone(_game.elapsed if is_instance_valid(_game) else 0.0)
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focused = true
		NOTIFICATION_APPLICATION_PAUSED:
			_foreground = false
			_stop()
			_reset_zone(_game.elapsed if is_instance_valid(_game) else 0.0)
		NOTIFICATION_APPLICATION_RESUMED:
			_foreground = true
