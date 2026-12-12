extends SceneTree

## This probe never writes the real profile. To exercise a non-default livery,
## launch it with an isolated user data directory seeded with a fixture profile.
const Profile := preload("res://garage/livery_profile.gd")
const Materials := preload("res://visual/rmuc_materials.gd")
var failures: Array[String] = []
var checks := 0

func _init() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		push_error("LIVERY_MATCH: " + message)

func _frames(count: int) -> void:
	for _i in count:
		await process_frame

func _capsule(actor: CharacterBody3D) -> CapsuleShape3D:
	for child in actor.get_children():
		if child is CollisionShape3D and child.shape is CapsuleShape3D:
			return child.shape
	return null

func _check_actors(game: Node3D, expected: String, stage: String) -> void:
	_check(game.robots.size() == 2, stage + ": exactly two native gameplay actors")
	if game.robots.size() != 2:
		return
	var red := game.robots[0] as CharacterBody3D
	var blue := game.robots[1] as CharacterBody3D
	_check(is_instance_valid(red) and is_instance_valid(blue), stage + ": both actors remain physics bodies")
	if red == null or blue == null:
		return
	var red_skin := red.get_node_or_null("UnitSkin")
	var blue_skin := blue.get_node_or_null("UnitSkin")
	_check(red_skin != null and blue_skin != null, stage + ": both skins attach to the actual actors")
	if red_skin == null or blue_skin == null:
		return
	_check(red_skin.get("livery_id") == expected and red_skin.get("team") == "red", stage + ": saved livery applies only to the red player")
	_check(blue_skin.get("livery_id") == Profile.DEFAULT_ID and blue_skin.get("team") == "blue", stage + ": opponent retains its factory skin and team")
	_check(red.get("robot_id") == 0 and blue.get("robot_id") == 1 and red.get("team") == 0 and blue.get("team") == 1, stage + ": gameplay IDs and teams are unchanged")
	_check(red_skin.get("team_color") == Materials.RED and blue_skin.get("team_color") == Materials.BLUE, stage + ": team signal colors remain red and blue")
	_check(red_skin.get("callsign") == "RED-01" and blue_skin.get("callsign") == "BLUE-01", stage + ": visible identities are unchanged")
	_check(red.get("hp") == 100 and blue.get("hp") == 100 and red.get("max_hp") == 100 and blue.get("max_hp") == 100, stage + ": livery never modifies durability")
	_check(red.collision_layer == 2 and red.collision_mask == 3 and blue.collision_layer == 2 and blue.collision_mask == 3, stage + ": livery never modifies collision layers")
	for actor in [red, blue]:
		var capsule := _capsule(actor)
		_check(capsule != null and is_equal_approx(capsule.radius, 0.5) and is_equal_approx(capsule.height, 1.1), stage + ": %s native hit volume is unchanged" % actor.get("display_name"))
	_check(is_equal_approx(float(red.get("speed")), 4.2) and is_equal_approx(float(blue.get("speed")), 4.2), stage + ": livery never modifies speed")

func _run() -> void:
	var path: String = Profile.FILE_PATH
	var file_existed := FileAccess.file_exists(path)
	var bytes_before := FileAccess.get_file_as_bytes(path) if file_existed else PackedByteArray()
	var expected := Profile.load_id()
	if OS.has_environment("RM_EXPECT_LIVERY"):
		_check(OS.get_environment("RM_EXPECT_LIVERY") == expected, "pre-seeded user data resolves to the expected fixture livery")
	var game: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(4)
	_check_actors(game, expected, "initial entry")
	_check(not game.running and game.elapsed == 0.0, "skin binding never starts the match")
	var old_red: Node = game.robots[0]
	var old_blue: Node = game.robots[1]
	var red_skin := old_red.get_node_or_null("UnitSkin")
	if red_skin != null:
		old_red.call("take_damage", 13, old_red.get("global_position"))
		_check(red_skin.get("_last_hp") == 87 and old_blue.get("hp") == 100, "recolored skin follows live red actor HP without affecting blue")
	game.reset_match()
	await _frames(4)
	_check(not is_instance_valid(old_red) and not is_instance_valid(old_blue), "reset replaces old actors and their skins")
	_check_actors(game, expected, "respawn")
	_check(FileAccess.file_exists(path) == file_existed and (not file_existed or FileAccess.get_file_as_bytes(path) == bytes_before), "match entry and respawn never persist settings")
	game.free()
	await process_frame
	if failures.is_empty():
		print("GODOT_LIVERY_MATCH_OK checks=%d livery=%s" % [checks, expected])
		quit(0)
	else:
		print("GODOT_LIVERY_MATCH_FAIL checks=%d failures=%d" % [checks, failures.size()])
		quit(1)
