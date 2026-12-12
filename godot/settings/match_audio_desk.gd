extends VBoxContainer
## Device-local controls for cues only; changing a draft never changes the
## live game output. An explicit short preview plays with the draft.
signal changed
const UI := preload("res://visual/pitwall_ui.gd")
const Prefs := preload("res://audio/match_audio_preferences.gd")
const TouchVolume := preload("res://ui/touch_volume_slider.gd")
const Sounds := {
	&"start": preload("res://audio/match_start.wav"),
	&"zone_enter": preload("res://audio/zone_enter.wav"),
	&"zone_exit": preload("res://audio/zone_exit.wav"),
	&"result": preload("res://audio/match_result.wav"),
	&"preview": preload("res://audio/preview.wav"),
}

var player: Node
var prefs_path := Prefs.FILE_PATH
var saved: Dictionary = Prefs.defaults()
var draft: Dictionary = Prefs.defaults()
var volume: HSlider
var amount: Label
var mute: Button
var preview_button: Button
var restore: Button
var _copy: Array = []

func _ready() -> void:
	name = "MatchAudioPage"
	var panel := UI.panel("MatchAudioLevel", 9, 8)
	panel.add_theme_stylebox_override("panel", UI.style(UI.SURFACE, Color("#385263"), 9, 8, 8))
	add_child(panel)
	var box := UI.vbox(7)
	panel.add_child(box)
	_label(box, "Sound cue volume", 18, UI.WHITE, true)
	var row := UI.hbox(12)
	box.add_child(row)
	volume = TouchVolume.new()
	volume.name = "MatchCueVolume"
	volume.min_value = 0
	volume.max_value = 100
	volume.step = 1
	volume.custom_minimum_size.y = 48
	volume.size_flags_horizontal = SIZE_EXPAND_FILL
	volume.focus_mode = FOCUS_ALL
	volume.add_theme_stylebox_override("slider", UI.style(Color("#0f2029"), Color("#4b6570"), 4, 3, 3))
	volume.add_theme_stylebox_override("grabber_area", UI.style(Color("#4da48d"), Color("#68c7ae"), 4, 3, 3))
	volume.add_theme_stylebox_override("grabber_area_highlight", UI.style(UI.MINT, UI.MINT, 4, 3, 3))
	row.add_child(volume)
	volume.value_changed.connect(_volume_changed)
	amount = UI.label("25%", 20, UI.MINT, true)
	amount.name = "MatchCueVolumeValue"
	amount.custom_minimum_size.x = 58
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(amount)
	var actions := UI.hbox(7)
	box.add_child(actions)
	mute = UI.button("", _flip_mute)
	mute.name = "MuteMatchCues"
	mute.toggle_mode = true
	mute.size_flags_horizontal = SIZE_EXPAND_FILL
	mute.add_theme_stylebox_override("pressed", UI.style(Color("#25443f"), UI.MINT, 9, 6))
	actions.add_child(mute)
	preview_button = UI.button("", _try_sound)
	preview_button.name = "PreviewMatchCue"
	preview_button.size_flags_horizontal = SIZE_EXPAND_FILL
	actions.add_child(preview_button)
	_copy.append([preview_button, "Play sample"])

	restore = UI.button("", _restore_defaults)
	restore.name = "RestoreMatchCueDefaults"
	restore.size_flags_horizontal = SIZE_SHRINK_END
	add_child(restore)
	_copy.append([restore, "Reset audio"])
	_label(self, "Hear match start, your scoring zone and the result. On-screen cues always stay visible.", 15, UI.SOFT)
	_label(self, "These audio settings stay on this device.", 14, UI.DIM)
	refresh_language()

func bind(audio: Node) -> void:
	player = audio
	if is_instance_valid(player):
		player.configure_sounds(Sounds)
	saved = Prefs.read(prefs_path)
	draft = saved.duplicate()
	if is_instance_valid(player):
		player.set_preferences(saved.muted, saved.volume_percent)
	_sync()

func dirty() -> bool:
	return draft != saved

func discard() -> void:
	stop_preview()
	draft = saved.duplicate()
	_sync()

func save_and_apply() -> Error:
	if not is_instance_valid(player):
		return ERR_UNAVAILABLE
	if not dirty():
		return OK
	var result := Prefs.save(draft, prefs_path)
	if result == OK:
		stop_preview()
		player.set_preferences(draft.muted, draft.volume_percent)
		saved = draft.duplicate()
		_sync()
	return result

func stop_preview() -> void:
	if is_instance_valid(player):
		player.stop_preview()

func refresh_language() -> void:
	for item in _copy:
		item[0].text = tr(item[1])
	volume.tooltip_text = tr("Sound cue volume")
	_sync()

func _label(to: Control, key: String, points: int, color: Color, strong := false) -> Label:
	var label := UI.label(tr(key), points, color, strong)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	to.add_child(label)
	_copy.append([label, key])
	return label

func _volume_changed(value: float) -> void:
	draft.volume_percent = roundi(value)
	_update()

func _flip_mute() -> void:
	draft.muted = not draft.muted
	_update()

func _restore_defaults() -> void:
	draft = Prefs.defaults()
	_update()

func _try_sound() -> void:
	if is_instance_valid(player) and not draft.muted and draft.volume_percent > 0:
		player.preview(draft.muted, draft.volume_percent)

func _update() -> void:
	stop_preview()
	_sync()
	changed.emit()

func _sync() -> void:
	volume.set_value_no_signal(draft.volume_percent)
	amount.text = "%d%%" % draft.volume_percent
	mute.set_pressed_no_signal(draft.muted)
	mute.text = "%s  ·  %s" % [tr("Mute sound cues"), tr("On") if draft.muted else tr("Off")]
	preview_button.disabled = not is_instance_valid(player) or draft.muted or draft.volume_percent == 0
	restore.disabled = draft == Prefs.defaults()
