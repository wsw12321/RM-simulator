extends Node
## Exported only in the disposable internal QA project, not the game.
## Attach the exact original SceneTree probe to the already active tree.
const FocusProbe := preload("res://tests/training/keyboard_focus_smoke.gd")
const PracticeProbe := preload("res://tests/training/free_practice_smoke.gd")

func _ready() -> void:
	_launch.call_deferred()

func _reject(reason: String) -> void:
	push_error("INTERNAL_FIXTURE: " + reason)
	get_tree().quit(64)

func _launch() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not OS.has_environment("RM_HEADLESS_SMOKE") or OS.get_environment("RM_HEADLESS_SMOKE") != "1" or DisplayServer.get_name() != "headless":
		_reject("fixture is headless QA only")
		return
	if arguments.size() != 1 or not (arguments[0] in ["focus", "free-practice"]):
		_reject("pass exactly one named fixture: focus or free-practice")
		return
	var tree := get_tree()
	if tree.current_scene != self or tree.get_script() != null:
		_reject("expected untouched default SceneTree and this fixture as its main scene")
		return
	var probe: GDScript = FocusProbe if arguments[0] == "focus" else PracticeProbe
	tree.set_script(probe)
	if tree.get_script() != probe or not tree.has_method("_initialize"):
		_reject("could not attach the exact packaged SceneTree probe")
		return
	print("RM_WINDOWS_INTERNAL_FIXTURE %s" % arguments[0])
	# Drop the dispatcher from the scene: the untouched probe installs and
	# switches the app scenes exactly as it did under Godot 4.3 --script.
	tree.current_scene = null
	tree.root.remove_child(self)
	queue_free()
	tree.call("_initialize")
