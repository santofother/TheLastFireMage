extends Node
## Storm integration over the real Main, Match, Power and Health. Owner: S14.
## NET: host, an early client, and a client joining during the first storm warning for stage 2.

const _BOT_ID := Players.BOT_ID_BASE + 30
const _CAUSE := &"firestorm"
const _MOORING := Vector3(6.0, 0.0, 0.0) # S21: host adds one boat_mooring marker; the final ring must hold it

var _storm: FirestormManager
var _match: MatchManager
var _power: PowerManager
var _stages: Array[int] = []
var _warnings: Array[int] = []
var _failed := false
var _damaged := false
var _mage_died := false
var _round_won := false
var _finished := false
var _closed := false
var _saw_inactive := false
var _late := false
var _hosting := false
var _previous_radius := INF
var _previous_center := Vector3.ZERO
var _ring_center := Vector3.INF
var _ring_radius := INF


func _ready() -> void:
	_late = NetworkManager.args.has("late-client")
	_hosting = NetworkManager.args.has("host")
	GameEvents.firestorm_stage.connect(_on_stage)
	GameEvents.firestorm_warning.connect(_on_warning)
	GameEvents.player_damaged.connect(_on_damage)
	GameEvents.player_died.connect(_on_death)
	GameEvents.round_ended.connect(_on_result)
	GameEvents.phase_changed.connect(_on_phase)
	add_child(load("res://game/main.tscn").instantiate())
	_storm = GameEvents.system(&"firestorm") as FirestormManager
	_match = GameEvents.system(&"match") as MatchManager
	_power = GameEvents.system(&"power") as PowerManager
	if _hosting:
		NetworkManager.player_registered.connect(_start_when_ready)
	get_tree().create_timer(18.0).timeout.connect(func() -> void:
		_check(false, "watchdog timeout")
		get_tree().quit(1))


func _start_when_ready(id: int, _pname: String) -> void:
	if id != 1 and _match.phase == Enums.Phase.LOBBY:
		_start_round.call_deferred()


func _start_round() -> void:
	var mooring := Marker3D.new()
	mooring.add_to_group(&"boat_mooring")
	add_child(mooring)
	mooring.global_position = _MOORING
	GameEvents.system(&"main").spawn_player(_BOT_ID, "Storm Bot", true)
	_match.start_round(1)


func _process(_delta: float) -> void:
	if not _storm:
		return
	if _storm.stage == 0:
		_previous_radius = INF
		return
	var radius := _storm.zone_radius
	var center := _storm.zone_center
	_check(center.distance_to(_previous_center) + radius <= _previous_radius + 0.001,
		"each shrinking disk stays inside the last one")
	_previous_radius = radius
	_previous_center = center
	_closed = _closed or is_equal_approx(radius, _storm.final_zone_radius)


func _on_phase(phase: int, _duration: float) -> void:
	if phase == Enums.Phase.HUNT and not _late:
		_check(_storm.stage == 0 and _storm.final_zone_radius == 0.0,
			"hunt starts without a storm boundary or final target")
	if phase == Enums.Phase.HUNT and _hosting:
		var bot := Players.get_player(_BOT_ID) as Player
		bot.set_physics_process(false)
		bot.global_position = Vector3(30.0, 1.0, 0.0)
	elif phase == Enums.Phase.LOBBY and _round_won and not _finished:
		_finish.call_deferred()


func _on_stage(number: int, target: Vector3, radius: float, required: float, time_to_next: float) -> void:
	_stages.append(number)
	_check(required == [0.0, 3.0, 6.0][number - 1] and _storm.required_power() == required,
		"stage %d matches S13 power tier" % number)
	_check(_storm.is_inside(_storm.zone_center + Vector3.UP * 100.0), "safe zone is horizontal")
	_check((_storm.zone_radius + 0.001 >= radius) and (time_to_next > 0.0) == (number < 3),
		"stage reports target radius and next-stage time")
	_check(absf(PI * radius * radius / _storm.tuning.map_area - [0.8, 0.489898, 0.3][number - 1]) < 0.001,
		"ring %d covers its fraction of map area (geometric 80%% -> 30%%)" % number)
	_check(_storm.ring_count() == 3, "ring count reaches every peer")
	if _ring_radius != INF and not _late:
		var offset := Vector2(target.x - _ring_center.x, target.z - _ring_center.z).length()
		_check(offset + radius <= _ring_radius + 0.001, "ring %d lies inside the previous ring" % number)
	_ring_center = target
	_ring_radius = radius
	if _hosting:
		var plan := _storm.planned_rings()
		_check(plan.size() == 3 and (plan[number - 1]["center"] as Vector3).is_equal_approx(target)
			and is_equal_approx(float(plan[number - 1]["radius"]), radius), "ring %d follows the plan" % number)
		if number == 3:
			_check(Vector2(_MOORING.x - target.x, _MOORING.z - target.z).length() <= radius,
				"final ring holds the boat mooring (%.1f m from its centre, r %.1f)" % [
				Vector2(_MOORING.x - target.x, _MOORING.z - target.z).length(), radius])
	if number == 3:
		_check(target.is_equal_approx(_storm.final_zone_center) and radius == _storm.final_zone_radius,
			"final target is revealed when its shrink starts")
	else:
		_check(_storm.final_zone_radius == 0.0, "early rings do not reveal the final target")
	if _hosting and number == 2:
		# Let the mage recover from a brief deficit, then fail the final threshold.
		get_tree().create_timer(0.45).timeout.connect(func() -> void: _power.add_power(3.0, &"test"))


func _on_warning(number: int, seconds: float) -> void:
	_warnings.append(number)
	_check(number == _storm.stage + 1 and seconds > 0.0 and seconds <= _storm.tuning.warning_time,
		"warning precedes its stage")
	_check(_storm.final_zone_radius == 0.0, "warnings do not reveal the final target")
	if number == 1:
		_saw_inactive = true
		_check(_storm.stage == 0 and _storm.is_inside(Vector3(100.0, 0.0, 100.0)),
			"no damage boundary before activation")
	if _hosting and number == 2:
		print("[TEST] FIRESTORM JOIN WINDOW")


func _on_damage(id: int, amount: float, source: int, cause: StringName) -> void:
	if id == _BOT_ID and cause == _CAUSE:
		_damaged = true
		_check(source == 0 and amount > 0.0, "environment damages the outside bot")


func _on_death(id: int, killer: int, cause: StringName) -> void:
	if id == 1:
		_mage_died = true
		_check(killer == 0 and cause == _CAUSE and _stages.back() == 3 and _closed,
			"mage survives earlier deficit and dies to final-stage firestorm")


func _on_result(winner: int, reason: String) -> void:
	_round_won = true
	_check(winner == Enums.Winner.VILLAGERS and reason == "mage_died", "Match awards villagers the round")


func _finish() -> void:
	_finished = true
	_check(_stages == [1, 2, 3], "all stages delivered including current stage for late client")
	_check(_warnings == ([2, 3] if _late else [1, 2, 3]), "all applicable warnings delivered")
	_check((_late or _saw_inactive) and _damaged and _mage_died, "warning and health events reached this peer")
	_check(_storm.stage == 0 and _storm.required_power() == 0.0 and _storm.final_zone_radius == 0.0,
		"storm state cleared on return to lobby")
	print("[TEST] FIRESTORM PASSED" if not _failed else "[TEST] FAIL FIRESTORM")
	# Close the host first, after the clients have consumed the lobby reset.
	await get_tree().create_timer(0.3 if _hosting else 0.6).timeout
	if _hosting:
		NetworkManager.leave("Firestorm test complete")
	get_tree().quit(1 if _failed else 0)


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		print("[TEST] FAIL ", message)
