extends Node
## Let the 4.3 mixer retire stopped match cues before the main loop exits.
signal closing

const MAX_DRAIN_MSEC := 350
var _pending_audio: Array[WeakRef] = []
var _closing := false

func _ready() -> void:
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(_on_close_requested)

func watch_audio(playback: AudioStreamPlayback) -> void:
	_prune_released_audio()
	_pending_audio.append(weakref(playback))

func _on_close_requested() -> void:
	if _closing:
		return
	_closing = true
	closing.emit()
	get_tree().paused = true
	_drain_audio_and_quit.call_deferred()

func _drain_audio_and_quit() -> void:
	var deadline := Time.get_ticks_msec() + MAX_DRAIN_MSEC
	_prune_released_audio()
	# stop() schedules mixer cleanup. Weak refs also cover a cue stopped
	# just before close or in a scene that has already been removed.
	while not _pending_audio.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		_prune_released_audio()
	get_tree().quit()

func _prune_released_audio() -> void:
	for i in range(_pending_audio.size() - 1, -1, -1):
		if _pending_audio[i].get_ref() == null:
			_pending_audio.remove_at(i)
