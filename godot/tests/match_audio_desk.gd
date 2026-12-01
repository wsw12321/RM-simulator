extends SceneTree
## Exercises the shipped settings page, raw touch, retained camera edits and
## packaged sound resources with a distinct test-only save file.
const Prefs := preload("res://audio/match_audio_preferences.gd")
const CameraPrefs := preload("res://settings/camera_preferences.gd")
const Language := preload("res://ui/interface_language.gd")
var _captures := OS.get_environment("RM_AUDIO_CAPTURES")
var _measure_audio := OS.get_environment("RM_AUDIO_MIX_CHECK") == "1" and DisplayServer.get_name() != "headless"
var _profile := "user://audio-desk-%d.cfg" % OS.get_process_id()
var _locale := "user://audio-desk-locale-%d.cfg" % OS.get_process_id()
var _checks := 0
var _failures := 0
var _heard: Array[StringName] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	Language.prefs_path = _locale
	Language.select(true)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1440, 900)
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await _frames(5)
	var hud: CanvasLayer = game.hud
	var desk: PanelContainer = hud.control_desk
	var page: VBoxContainer = desk.audio_page
	var player: Node = game.match_audio
	if DisplayServer.get_name() == "headless":
		player.enable_headless_test_playback()
	var emitter: AudioStreamPlayer = player.get_node("CuePlayer")
	player.cue_played.connect(func(kind: StringName): _heard.append(kind))
	page.prefs_path = _profile
	page.bind(player)
	game.camera_rig.apply_view_preferences(CameraPrefs.defaults())

	_check(not FileAccess.file_exists(_profile) and not player.muted and player.volume_percent == 25, "fresh profile gently defaults without disk write")
	await _tap(hud.control_desk_button)
	await _tap(desk.audio_tab)
	_check(page.visible and not desk.view_page.visible and not desk.help_page.visible and not game.running, "audio tab is a stopped settings surface")
	_check(page.amount.text == "25%" and desk.apply_button.disabled and page.volume.size.y >= 48, "wide English context shows native volume and safe target")
	await _capture("match-audio-wide-en")
	await _tap(page.preview_button)
	_check(_heard == [&"preview"] and emitter.stream is AudioStreamWAV, "real preview uses bundled original stream")
	_check(is_equal_approx(emitter.volume_db, linear_to_db(0.25)) and not FileAccess.file_exists(_profile), "preview follows draft gain and never writes")
	await _tap(desk.camera_tab)
	_check(player.current_cue == &"", "changing tabs stops the preview")
	await _tap(desk.faster)
	await _tap(desk.audio_tab)
	_check(desk.draft.sensitivity_percent == 125 and desk.apply_button.disabled and desk.feedback.text == "Another tab has unsaved changes.", "audio does not apply or discard pending camera edits")

	var slider: HSlider = page.volume
	var pos := _point(slider, 0.45)
	await _finger(pos, true)
	await _finger(pos, false, true)
	_check(page.draft.volume_percent == 25, "canceled raw touch does not alter volume")
	await _tap_at(_point(slider, 0.70))
	var draft_level: int = page.draft.volume_percent
	_check(draft_level >= 68 and draft_level <= 73 and player.volume_percent == 25 and not FileAccess.file_exists(_profile), "raw slider changes only the volume draft")
	slider.grab_focus()
	await _key(KEY_LEFT)
	_check(page.draft.volume_percent == draft_level - 1, "keyboard arrow adjusts a focused native slider")
	pos = _point(slider, 0.61)
	await _finger(pos, true)
	await _drag(pos + Vector2(70, 0), Vector2(70, 0))
	await _finger(pos + Vector2(70, 0), false, true)
	_check(page.draft.volume_percent == draft_level - 1, "canceled horizontal drag restores the previous draft")
	await _tap(page.mute)
	_check(page.draft.muted and page.preview_button.disabled and not player.muted, "staged mute disables only the sample until Apply")
	page.prefs_path = "user://audio-desk-absent-%d/profile.cfg" % OS.get_process_id()
	await _tap(desk.apply_button)
	_check(not player.muted and player.volume_percent == 25 and desk.feedback.text.begins_with("Not saved"), "failed write is explicit and leaves runtime levels untouched")
	page.prefs_path = _profile
	await _tap(desk.apply_button)
	var snapshot := Prefs.read(_profile)
	_check(player.muted and player.volume_percent == draft_level - 1 and snapshot == page.saved and snapshot == page.draft, "Apply stores and activates the exact cue settings")
	_check(game.camera_rig.view_preferences() == CameraPrefs.defaults() and desk.draft.sensitivity_percent == 125, "audio Apply leaves the other tab's runtime and draft independent")
	var persisted := FileAccess.get_file_as_bytes(_profile)
	await _tap(page.mute)
	await _tap(page.preview_button)
	_check(player.muted and player.current_cue == &"preview" and _heard.size() == 2, "unmuted draft can preview with committed playback still muted")
	await _key(KEY_ESCAPE)
	_check(not hud.control_desk_open and hud.menu.visible and player.current_cue == &"" and not game.match_started, "Escape discards only the draft and stops the sample")
	_check(FileAccess.get_file_as_bytes(_profile) == persisted and Prefs.read(_profile).muted, "Escape never writes")
	page.bind(player)
	_check(page.draft == snapshot and player.muted, "stored preferences load back into the player")

	await _tap(hud.control_desk_button)
	root.size = Vector2i(640, 360)
	await _frames(5)
	await _tap(desk.audio_tab)
	_check(desk.scroll.get_global_rect().encloses(slider.get_global_rect()) and desk.scroll.get_global_rect().encloses(page.mute.get_global_rect()) and desk.scroll.get_global_rect().encloses(page.preview_button.get_global_rect()), "640x360 English initially exposes slider, mute and sample")
	await _capture("match-audio-compact-en")
	await _tap(desk.back_button)
	root.size = Vector2i(1440, 900)
	await _frames(5)
	hud.scroll.ensure_control_visible(hud.language)
	await _frames()
	await _tap(hud.language)
	hud.scroll.ensure_control_visible(hud.control_desk_button)
	await _frames()
	await _tap(hud.control_desk_button)
	root.size = Vector2i(640, 360)
	await _frames(5)
	await _tap(desk.audio_tab)
	_check(desk.audio_tab.text == "比赛音效" and page.mute.text.begins_with("静音"), "compact Chinese sound settings are translated")
	_check(root.get_visible_rect().encloses(desk.apply_button.get_global_rect()) and root.get_visible_rect().encloses(desk.back_button.get_global_rect()), "compact sticky actions remain fully visible")
	_check(desk.scroll.get_global_rect().encloses(slider.get_global_rect()) and desk.scroll.get_global_rect().encloses(page.mute.get_global_rect()) and desk.scroll.get_global_rect().encloses(page.preview_button.get_global_rect()), "640x360 Chinese initially exposes slider, mute and sample")
	await _capture("match-audio-compact-cn")
	var before := page.draft.volume_percent as int
	pos = _point(slider, 0.4)
	await _finger(pos, true)
	await _drag(pos - Vector2(0, 45), Vector2(0, -45))
	await _finger(pos - Vector2(0, 45), false)
	_check(desk.scroll.scroll_vertical > 0 and page.draft.volume_percent == before, "vertical drag over the slider scrolls without editing volume")
	_check(await _reveal(desk.scroll, page.restore), "scroll reaches both compact action targets")
	await _tap(page.restore)
	await _tap(desk.apply_button)
	_check(Prefs.read(_profile) == Prefs.defaults() and not player.muted and player.volume_percent == 25, "compact defaults restore the gentle output")

	if _measure_audio:
		await _mix_probe(page, player)

	await _tap(desk.back_button)
	hud.scroll.ensure_control_visible(hud.resume)
	await _frames()
	await _tap(hud.resume)
	_check(game.running and _heard.has(&"start"), "normal gameplay starts once and emits its independently configured cue")
	var keep := FileAccess.get_file_as_bytes(_profile)
	game.free()
	await _frames()
	OS.delay_msec(160) # Dummy/output mixer drains independently of accelerated physics.
	await _frames()
	_check(FileAccess.get_file_as_bytes(_profile) == keep, "teardown never modifies a saved profile")
	for path in [_profile, _locale]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("GODOT_MATCH_AUDIO_DESK_%s checks=%d failures=%d" % ["OK" if _failures == 0 else "FAIL", _checks, _failures])
	quit(0 if _failures == 0 else 1)

func _mix_probe(page: VBoxContainer, player: Node) -> void:
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(0, capture)
	var effect_index := AudioServer.get_bus_effect_count(0) - 1
	var quiet := await _measure(capture, player, true, 25)
	var soft := await _measure(capture, player, false, 25)
	var louder := await _measure(capture, player, false, 50)
	AudioServer.remove_bus_effect(0, effect_index)
	_check(quiet < 0.0001 and soft > 0.015 and soft < 0.08, "actual native mixer sends no mute signal and a quiet default sample")
	_check(louder > soft * 1.7 and louder < soft * 2.3, "decoded native output follows linear volume on the real mixer")
	print("AUDIO_MIX_CAPTURE muted=%.1f dBFS default=%.1f dBFS half=%.1f dBFS rate=%d" % [linear_to_db(maxf(0.000001, quiet)), linear_to_db(soft), linear_to_db(louder), AudioServer.get_mix_rate()])
	page.stop_preview()

func _measure(capture: AudioEffectCapture, player: Node, mute: bool, level: int) -> float:
	player.stop_preview()
	await create_timer(0.07).timeout
	capture.clear_buffer()
	player.preview(mute, level)
	await create_timer(0.53).timeout
	var frames := capture.get_buffer(capture.get_frames_available())
	var sum := 0.0
	for f in frames:
		sum += (f.x * f.x + f.y * f.y) * 0.5
	return sqrt(sum / maxf(1.0, float(frames.size())))

func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("MATCH_AUDIO_DESK: " + label)

func _capture(name: String) -> void:
	if _captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(_captures.path_join(name + ".png")) == OK, "render " + name)

func _reveal(scroller: ScrollContainer, target: Control) -> bool:
	for i in 6:
		var visible := scroller.get_global_rect()
		var card := target.get_global_rect()
		if visible.encloses(card):
			return true
		var motion := card.end.y - visible.end.y + 10.0 if card.end.y > visible.end.y else card.position.y - visible.position.y - 10.0
		var delta := Vector2(0, -signf(motion) * clampf(absf(motion), 16.0, visible.size.y - 22.0))
		var point := Vector2(visible.get_center().x, visible.end.y - 10 if motion > 0 else visible.position.y + 10)
		await _finger(point, true)
		await _drag(point + delta, delta)
		await _finger(point + delta, false)
		await _frames()
	return scroller.get_global_rect().encloses(target.get_global_rect())

func _point(node: Control, fraction := 0.5) -> Vector2:
	return node.get_global_transform_with_canvas() * (node.size * Vector2(fraction, 0.5))

func _tap(node: Control) -> void:
	await _tap_at(_point(node))

func _tap_at(point: Vector2) -> void:
	await _finger(point, true)
	await _finger(point, false)
	await _frames()

func _finger(point: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 6
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	await _send(event)

func _drag(point: Vector2, delta: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 6
	event.position = point
	event.relative = delta
	await _send(event)

func _key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		await _send(event)

func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame

func _frames(count := 2) -> void:
	for i in count:
		await process_frame
