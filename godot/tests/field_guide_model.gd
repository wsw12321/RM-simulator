extends SceneTree
## The guide samples the shipped native game, fixed court boxes and actual view.
const Main := preload("res://scenes/main.tscn")
const Model := preload("res://visual/field_guide_model.gd")
const Catalog := preload("res://scripts/arena_catalog.gd")

class Sampler extends Node:
	var game: Node3D
	var model: RefCounted

	func _physics_process(_delta: float) -> void:
		model.sample(game)

var game: Node3D
var model := Model.new()
var sampler := Sampler.new()
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, reason: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FIELD_GUIDE_MODEL: " + reason)

func _frames(count := 3) -> void:
	for _i in count:
		await physics_frame
	await process_frame

func _marker(team: int) -> Vector2:
	for unit in model.units:
		if unit.team == team:
			return unit.position
	return Vector2.INF

func _no_live_state() -> bool:
	return model.units.is_empty() and model.heading == Vector2.ZERO and model.player_heading == Vector2.ZERO

func _geometry(id: StringName) -> void:
	var layout := Catalog.find(id)
	_check(model.arena_id == id and model.field_size == Vector2(22, 14), "active layout identity and physical bounds: " + str(id))
	_check(model.cover.size() == layout.cover.size() and model.zones.size() == game.arena.zones.size(), "all authored boxes and real objective Areas: " + str(id))
	_check(model.zone_radius_uv.is_equal_approx(Vector2(2.25 / 22.0, 2.25 / 14.0)), "normalized objective radius preserves a world-space circle")
	for side in model.zones.size():
		var area: Area3D = game.arena.zones[side]
		_check(model.zones[side].is_equal_approx(Model.project_local(game.arena.to_local(area.global_position), model.field_size)), "objective marker agrees with its native Area")
	for i in model.cover.size():
		var rect: Rect2 = model.cover[i]
		var authored: Array = layout.cover[i]
		var raw_center: Vector3 = authored[0]
		var raw_size: Vector3 = authored[1]
		_check(rect.get_center().is_equal_approx(Model.project_local(raw_center, model.field_size)) and rect.size.is_equal_approx(Vector2(raw_size.x, raw_size.z) / model.field_size), "cover footprint equals the authored solid box")
		_check(rect.position.x >= 0.0 and rect.position.y >= 0.0 and rect.end.x <= 1.0 and rect.end.y <= 1.0, "cover footprint never leaves normalized board")

func _park() -> void:
	for actor in game.robots:
		actor.set_physics_process(false)
		actor.velocity = Vector3.ZERO

func _run() -> void:
	var field := Vector2(22, 14)
	_check(Model.project_local(Vector3.ZERO, field) == Vector2(0.5, 0.5), "origin is board center")
	_check(Model.project_local(Vector3(-11, 900, -7), field) == Vector2.ZERO and Model.project_local(Vector3(11, -900, 7), field) == Vector2.ONE, "X-right and Z-down, altitude ignored")
	_check(Model.project_local(Vector3(-1024, 0, 4096), field) == Vector2(0, 1), "clamps extreme edges without extrapolation")
	model.set_layout({})
	_check(model.field_size == Vector2.ZERO and model.cover.is_empty(), "empty authored layout is a blank court")
	game = Main.instantiate()
	root.add_child(game)
	current_scene = game
	sampler.game = game
	sampler.model = model
	game.add_child(sampler)
	await _frames(5)
	_geometry(&"pitwall")
	_check(_no_live_state(), "ready court contains static geometry only")
	game.set_running(true)
	await _frames()
	_check(_no_live_state(), "Resume cannot reveal a ready court")
	_park()
	game.start_match()
	await _frames(4)
	var red: CharacterBody3D = game.robots[0]
	var blue: CharacterBody3D = game.robots[1]
	var rig: Node3D = game.camera_rig
	var camera := root.get_camera_3d()
	var initial_cover := model.cover.duplicate()
	var initial_heading: Vector2 = model.heading
	_check(_marker(0).is_equal_approx(Model.project_local(red.position, field)) and _marker(1).is_equal_approx(Model.project_local(blue.position, field)), "actual native open-court units map to their arena-local positions")
	_check(initial_heading.length() > 0.99 and model.player_heading.is_equal_approx(Vector2.UP), "both arrows are actual independent normalized headings")
	rig.set_process(false)
	rig.orbit_step(90)
	await _frames()
	_check(model.heading.is_equal_approx(initial_heading), "unsmoothed target orbit does not change the shown compass prematurely")
	rig._snap_view()
	await _frames()
	var true_forward := -camera.global_basis.z
	_check(model.heading.is_equal_approx(Vector2(true_forward.x, true_forward.z).normalized()) and not model.heading.is_equal_approx(initial_heading), "camera heading follows the real rendered orbit")
	_check(model.cover == initial_cover, "rotating the camera does not rotate the board")
	red.rotation.y = PI * 0.5
	await _frames()
	_check(model.player_heading.is_equal_approx(Vector2.LEFT), "local chassis rotation changes only its own heading")
	var old_pos := _marker(0)
	game.position = Vector3(25, 0, -9)
	await _frames()
	_check(_marker(0).is_equal_approx(old_pos), "translated world root does not shift local board coordinates")
	game.position = Vector3.ZERO
	await _frames()

	# A real shallow camera sees the point in its frustum, but the actual
	# Pitwall box blocks the center ray. No last-seen coordinate is retained.
	camera.global_position = Vector3(-3.5, 1.0, -5.0)
	camera.look_at(Vector3(-3.5, 0.55, 0.5))
	red.global_position = Vector3(-5.5, 0, 3.0)
	blue.global_position = Vector3(-3.5, 0, 0.5)
	await _frames(5)
	_check(camera.is_position_in_frustum(blue.to_global(Vector3.UP * 0.55)) and _marker(1) == Vector2.INF, "native solid cover suppresses an otherwise in-frustum opponent")
	blue.global_position = Vector3(0.2, 0, 0.5)
	camera.look_at(blue.to_global(Vector3.UP * 0.55))
	await _frames()
	_check(_marker(1).is_finite(), "visible genuine opposing marker returns after clearing cover")
	blue.visible = false
	await _frames()
	_check(_marker(1) == Vector2.INF, "a scene-hidden unit never leaves a last-known marker")
	blue.visible = true
	blue.global_position = Vector3(-0.8, 0, -6.0)
	await _frames()
	_check(not camera.is_position_in_frustum(blue.to_global(Vector3.UP * 0.55)) and _marker(1) == Vector2.INF, "behind-camera actors cannot be exposed")
	red.global_position = Vector3(-3.5, 0, 0.5)
	camera.look_at(red.to_global(Vector3.UP * 0.55))
	await _frames()
	_check(camera.is_position_in_frustum(red.to_global(Vector3.UP * 0.55)) and _marker(0) == Vector2.INF and model.player_heading == Vector2.ZERO, "same native visibility rule suppresses own hidden marker/heading")
	model.sample(game)
	_check(model.units.is_empty(), "non-physics sampling safely provides no world-query markers")

	game.set_running(false)
	await _frames()
	_check(_no_live_state() and model.cover == initial_cover, "pause clears all live state but retains the court")
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	rig.reset_view()
	rig._snap_view()
	game.reset_match()
	await _frames(4)
	_check(game.set_arena(&"tide_lock"), "second arena selected through the real ready menu API")
	await _frames(5)
	_geometry(&"tide_lock")
	_check(_no_live_state() and model.cover != initial_cover, "field switch discards previous court geometry and actors")
	_park()
	game.start_match()
	await _frames(4)
	_check(_marker(0).is_finite() and _marker(1).is_finite(), "both actual Tide Lock spawns are shown from its normal camera")
	blue = game.robots[1]
	blue.disabled_state = true
	await _frames()
	_check(_marker(0).is_finite() and _marker(1) == Vector2.INF, "disabled units never yield markers even before a phase change")
	blue.disabled_state = false
	blue.take_damage(100, blue.global_position)
	await _frames()
	_check(game.get_match_phase() == &"finished" and _no_live_state(), "real match result clears every marker and heading")
	model.clear_live()
	_check(model.cover.size() == 4 and _no_live_state(), "collapse discards dynamic state without rebuilding geometry")
	game.free()
	model.sample(null)
	_check(model.cover.is_empty() and model.zones.is_empty() and model.arena_id == &"" and _no_live_state(), "scene teardown cannot keep an old map or marker")
	await process_frame
	print("GODOT_FIELD_GUIDE_MODEL_%s checks=%d failures=%d" % ["OK" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
