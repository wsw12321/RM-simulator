extends SceneTree
## Trigger the same root-window close signal as the native close button.
## The process log must stay clean even with a native WAV still in the mixer.
var phase := OS.get_environment("RM_AUDIO_CLOSE_PHASE")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless" or phase not in ["active", "paused", "training"]:
		push_error("MATCH_AUDIO_CLOSE: requires a display and active, paused or training phase")
		quit(1)
		return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for i in 5:
		await process_frame
	var game: Node3D = current_scene
	var audio: Node = game.match_audio
	var player: AudioStreamPlayer = audio.get_node("CuePlayer")
	audio.set_preferences(false, 25)
	game.start_match()
	audio.observe_state(&"scoring")
	if audio.current_cue != &"start" or not player.playing or not player.stream is AudioStreamWAV:
		push_error("MATCH_AUDIO_CLOSE: start cue did not enter the native mixer")
		quit(1)
		return
	if phase == "training":
		# Exercise a root-window close after the audio scene has been removed.
		# The shutdown watcher must retain only weak refs across the transition.
		var trials := "res://scenes/driving_trials.tscn"
		if change_scene_to_file(trials) != OK:
			push_error("MATCH_AUDIO_CLOSE: could not open driving trials")
			quit(1)
			return
		for i in 6:
			if current_scene != null and current_scene.scene_file_path == trials:
				break
			await process_frame
		if current_scene == null or current_scene.scene_file_path != trials:
			push_error("MATCH_AUDIO_CLOSE: driving trials did not enter the scene tree")
			quit(1)
			return
	elif phase == "paused":
		game.set_running(false)
		audio.observe_state(&"scoring")
		if player.playing or player.stream != null:
			push_error("MATCH_AUDIO_CLOSE: pause did not stop the player")
			quit(1)
			return
	print("GODOT_MATCH_AUDIO_CLOSE_REQUESTED phase=" + phase)
	root.close_requested.emit()
