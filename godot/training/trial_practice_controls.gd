extends RefCounted
## A small mode adapter: does not own or duplicate the HUD layout or record store.
const Language := preload("res://ui/interface_language.gd")
const State := preload("res://training/trial_state.gd")
var button: Button

static func copy(english: String, chinese: String) -> String:
	return english if Language.english else chinese

func install(hud: CanvasLayer, action: Callable) -> void:
	button = Button.new()
	button.name = "FreePracticeMode"
	button.custom_minimum_size = Vector2(0, 44)
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	var row: Node = hud.language_button.get_parent()
	row.add_child(button)
	row.move_child(button, hud.language_button.get_index())

func present(hud: CanvasLayer, state: RefCounted, free: bool, tutorial: bool, first_gate: int = 0) -> void:
	button.visible = not tutorial
	button.disabled = state.phase not in [State.Phase.READY, State.Phase.FINISHED]
	button.text = copy("Timed trials", "计时试炼") if free else copy("Free practice", "自由练习")
	button.tooltip_text = copy("Change mode before starting or after finishing. This does not start a run.", "开始前或结束后可切换模式，切换不会自动发车。")
	if tutorial:
		return
	hud.timer_label.visible = not free
	hud.best_label.visible = not free
	hud.split_label.visible = not free
	hud.ghost_button.visible = not free
	hud.title.text = copy("Free practice", "自由练习") if free else hud.tr("Driving trials")
	if free:
		var caption := tr("SECTION  %02d / %02d") if first_gate > 0 else copy("PRACTICE  %02d / %02d", "自由练习  %02d / %02d")
		hud.detail_label.text = caption % [state.next_gate - first_gate, state.gate_count - first_gate]
		hud.start_button.text = copy("Start practice", "开始练习")
		hud.recover_button.text = copy("Recover [R]", "复位 [R]")
