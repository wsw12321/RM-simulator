extends RefCounted
## Advisory presentation only. Reads the shipped match clock, actor HP and
## scoring Areas; never changes gameplay or invents a separate timer or rule.
const START_SECONDS := 1.3
const HP_SECONDS := 0.9

var zone_status: Array[StringName] = [&"quiet", &"quiet"]
var notice_kind: StringName = &"none"
var notice_team := -1
var notice_hp := -1

var _previous_phase: StringName = &""
var _previous_elapsed := -1.0
var _actor_ids := PackedInt64Array([0, 0])
var _actor_hp := PackedInt32Array([0, 0])
var _show_start := false
var _hp_team := -1
var _hp_until := -1.0

func update(game: Node3D) -> void:
	notice_kind = &"none"
	notice_team = -1
	notice_hp = -1
	var phase: StringName = game.get_match_phase()
	var elapsed: float = game.elapsed
	var active := phase == &"active"
	var clock_continues := elapsed >= _previous_elapsed
	var same_pair := true
	var first_hp_drop := -1
	var zones: Array = game.arena.zones
	for team in 2:
		zone_status[team] = &"quiet"
		var actor := game.robots[team] as CharacterBody3D if team < game.robots.size() else null
		if not is_instance_valid(actor) or not actor.is_inside_tree():
			_actor_ids[team] = 0
			_actor_hp[team] = 0
			same_pair = false
			continue
		var id := actor.get_instance_id()
		var hp: int = actor.hp
		var same_actor := _actor_ids[team] == id
		same_pair = same_pair and same_actor
		if active:
			if actor.disabled_state:
				zone_status[team] = &"disabled"
			elif team < zones.size() and is_instance_valid(zones[team]):
				zone_status[team] = &"scoring" if zones[team].overlaps_body(actor) else &"outside"
			if same_actor and clock_continues and _previous_phase == &"active" and hp < _actor_hp[team] and first_hp_drop < 0:
				# Array iteration is team order: when both changed between samples,
				# keep the player's own hit instead of swapping the message twice.
				first_hp_drop = team
		_actor_ids[team] = id
		_actor_hp[team] = hp

	if not active:
		_show_start = false
		_hp_team = -1
	else:
		if not same_pair or not clock_continues or _previous_phase != &"active":
			_hp_team = -1
			# Binding during a running round, returning from pause or replacing
			# an actor cannot synthesize a fresh Start. The first regular HUD
			# refresh after genuine Start is either synchronous or one tick in.
			var at_start := elapsed <= 1.0 / Engine.physics_ticks_per_second + 0.000001
			_show_start = elapsed < START_SECONDS and ((_previous_phase == &"ready" and same_pair) or (_previous_phase == &"" and at_start))
		elif first_hp_drop >= 0:
			_hp_team = first_hp_drop
			_hp_until = elapsed + HP_SECONDS
		if elapsed >= _hp_until:
			_hp_team = -1
		if elapsed >= START_SECONDS:
			_show_start = false
		if game.opponent_winding_up:
			notice_kind = &"wind_up"
			notice_team = 1
		elif _hp_team >= 0:
			notice_kind = &"hp"
			notice_team = _hp_team
			notice_hp = _actor_hp[_hp_team]
		elif _show_start:
			notice_kind = &"start"

	_previous_phase = phase
	_previous_elapsed = elapsed
