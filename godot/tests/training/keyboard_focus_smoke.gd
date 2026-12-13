extends SceneTree
## Godot GUI uses Enter release to activate a focused CheckButton.
const Scene := preload("res://scenes/driving_trials.tscn")
const State := preload("res://training/trial_state.gd")
const RecordFixture := preload("res://tests/training/record_fixture.gd")
var checks := 0
var failures := 0
var toggles := 0
var starts := 0
var path := "user://trial-focus-test-%d.cfg" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("DRIVING_FOCUS: " + reason)

func _run() -> void:
	var game: Node3D = Scene.instantiate()
	game.record_file = path
	root.add_child(game)
	current_scene = game
	await process_frame
	game.hud.ghost_toggled.connect(func(_value: bool): toggles += 1)
	game.hud.start_requested.connect(func(): starts += 1)
	game.hud.map_button.grab_focus()
	await _enter()
	check(game.hud.atlas_open() and game.hud.atlas.leg == 0 and starts == 0, "focused map opens without starting")
	await _press(KEY_RIGHT)
	check(game.hud.atlas.leg == 1 and game.state.phase == State.Phase.READY, "keyboard previews a leg while stopped")
	await _press(KEY_ESCAPE)
	check(not game.hud.atlas_open() and game.hud.map_button.has_focus() and game == current_scene, "Escape closes only the map and returns focus")
	game.hud.logbook_button.grab_focus()
	await _enter()
	check(game.hud.logbook_open() and game.hud.logbook.route_buttons.size() == 4 and starts == 0, "focused Progress opens all four courses without starting")
	await _press(KEY_DOWN)
	await _enter()
	check(not game.hud.logbook_open() and game.course_index == 1 and game.state.phase == State.Phase.READY and starts == 0, "keyboard course selection stays READY")
	check(game.hud.logbook_button.has_focus() and not FileAccess.file_exists(path), "select restores focus without writing records")
	game.hud.ghost_button.grab_focus()
	await _enter()
	check(toggles == 1 and game.ghost_enabled, "Enter activates focused ghost switch exactly once")
	check(game.state.phase == State.Phase.READY and starts == 0, "focused ghost activation does not start run")
	game.hud.start_button.grab_focus()
	await _enter()
	check(starts == 1 and game.state.phase == State.Phase.COUNTDOWN, "focused Start works with Enter without double restart")
	game.select_course(0)
	var focused := root.gui_get_focus_owner()
	if focused:
		focused.release_focus()
	await _enter()
	check(game.state.phase == State.Phase.COUNTDOWN, "unfocused Enter still starts trial")
	RecordFixture.remove(path)
	print("DRIVING_KEYBOARD_FOCUS_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)

func _enter() -> void:
	await _press(KEY_ENTER)

func _press(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		await process_frame
