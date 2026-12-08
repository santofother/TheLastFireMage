extends Node
## S21 Phase 5 regression on the town map: planned storm rings (final ring holds a mooring, rings nested),
## bucket brigade (I02: fill at a mooring, throw at the storm edge, per-stage delay cap) and the escape boat (I01:
## parts, call at ring 2, villagers-only landing spot, boarding, escape, win reason "escaped"). Owner: S21.
## S21b: three wells (water sources) and a tub at each; a full tub is slow alone, fast with a helper alongside, and
## splashes for two buckets.
## Run by tools/tests/objectives_test.sh: host + 3 idle bots. `--objectives-off`: escape_boat and bucket_brigade
## are off and each check expects nothing to happen.
## NET: host = server; the host plays a villager, bot 0 is the Mage.

var _fails := 0
var _off := false
var _match: MatchManager
var _obj: ObjectiveManager
var _storm: FirestormManager
var _interact: InteractManager
var _me: Player
var _bots: Array[Player] = []
var _result := ""
var _totals := {}


class Idle extends RefCounted:
	func fill_input(_player: Player, input: PlayerInput, _delta: float) -> void:
		input.clear()


func _ready() -> void:
	_off = NetworkManager.args.has("objectives-off")
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	GameEvents.round_ended.connect(func(winner: int, reason: String) -> void: _result = "%d %s" % [winner, reason])
	GameEvents.score_changed.connect(func(id: int, total: int) -> void: _totals[id] = total)
	_run.call_deferred()


func _run() -> void:
	await _until(func() -> bool: return Players.all().size() >= 4 and GameEvents.system(&"objectives") != null, 40.0)
	_match = GameEvents.system(&"match") as MatchManager
	_obj = GameEvents.system(&"objectives") as ObjectiveManager
	_storm = GameEvents.system(&"firestorm") as FirestormManager
	_interact = GameEvents.system(&"interact") as InteractManager
	_me = Players.local_player() as Player
	for p in Players.all():
		if p != _me:
			_bots.append(p)
			p.input_driver = Idle.new()
	_check(_obj.moorings().size() == 5, "five boat moorings on the town map (%d)" % _obj.moorings().size())
	_match.start_round(_bots[0].peer_id)
	_check(await _until(func() -> bool: return _match.phase == Enums.Phase.HUNT and _storm.stage >= 1, 30.0),
		"hunt and storm ring 1 started")
	for p: Player in [_me, _bots[1], _bots[2]]:
		p.health.invulnerable = true # the storm must not end the round while we teleport about
	var parts := get_tree().get_nodes_in_group(&"boat_parts")
	_expect(parts.size() == 3 and _obj.parts_needed == 3, parts.is_empty(), "boat parts spawned (%d)" % parts.size())
	var plan := _storm.planned_rings()
	_check(plan.size() == _storm.ring_count() and _holds_mooring(plan[-1]) and _nested(plan),
		"planned rings nest and the final ring holds a mooring")
	await _bucket()
	if _off:
		_check(_obj.status_text(_me) == "", "[off] no boat line on the HUD")
		_finish()
		return
	await _boat(parts)
	_finish()


func _bucket() -> void:
	var buckets := get_tree().get_nodes_in_group(&"counter_items").filter(func(i: Node) -> bool:
		return i is CounterItem and i.kind == &"bucket" and i.carrier_id == 0 and i.state == CounterItem.State.IDLE \
			and not i.in_dead_layer())
	_check(not buckets.is_empty(), "a bucket to test with")
	if buckets.is_empty():
		return
	var bucket := buckets[0] as CounterItem
	await _carry(bucket)
	_check(_interact.carried_by(_me.peer_id) == bucket, "host carries the bucket")
	var mooring := _obj.moorings()[0]
	_me.teleport(mooring.global_position + Vector3.UP * 0.2)
	await _seconds(0.3)
	_expect(bucket.filled, not bucket.filled, "bucket fills at a mooring")
	# Walk to the storm edge (just inside) and drop it: it lands at our feet.
	var dir := Vector3(_me.global_position.x - _storm.zone_center.x, 0.0, _me.global_position.z - _storm.zone_center.z)
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD
	var edge := _storm.zone_center + dir * maxf(0.0, _storm.zone_radius - 1.0)
	_me.teleport(Vector3(edge.x, 30.0, edge.z))
	await _seconds(0.1)
	_me.teleport(_ground(Vector3(edge.x, 30.0, edge.z)) + Vector3.UP * 0.1)
	await _seconds(0.2)
	_interact.force_release(_me.peer_id)
	await _until(func() -> bool: return bucket.state == CounterItem.State.IDLE or not is_instance_valid(bucket), 4.0)
	var used := float(_storm.get(&"_delay_used"))
	_expect(is_equal_approx(used, _obj.tuning.bucket_delay) and float(_storm.get(&"_pause_left")) > 0.0, used == 0.0,
		"full bucket at the storm edge holds the fire back (%.1f s)" % used)
	await _tub()
	used = float(_storm.get(&"_delay_used"))
	var room := _storm.tuning.max_delay_per_stage - used
	_check(is_equal_approx(_storm.request_delay(100.0, 1), room) and _storm.request_delay(5.0, 1) == 0.0,
		"storm delay capped at %.0f s per stage" % _storm.tuning.max_delay_per_stage)


## S21b: wells and the two-person tub. Leaves the host at the storm edge with the tub splashed.
func _tub() -> void:
	var wells := get_tree().get_nodes_in_group(&"well")
	_check(wells.size() == 3, "three wells in the town (%d)" % wells.size())
	var spot := func(w: Node3D) -> Vector3:
		return w.global_transform * Vector3(w.get_meta(&"tub_offset", Vector3(1.5, 0, 0)))
	var fills := wells.all(func(w: Node3D) -> bool: return _obj.server_bucket_fill(spot.call(w)))
	_expect(fills, not fills, "every well fills buckets")
	var tubs := _obj.tubs()
	_expect(tubs.size() == wells.size(), tubs.is_empty(), "a tub next to every well (%d)" % tubs.size())
	if _off or tubs.is_empty():
		return
	var tub := tubs[0] as CounterItem
	var home: Node3D = wells[0]
	for w: Node3D in wells:
		if _flat(tub.global_position, spot.call(w)) < _flat(tub.global_position, spot.call(home)):
			home = w
	_check(_flat(tub.global_position, spot.call(home)) < 0.5 and absf(tub.global_position.y - home.global_position.y) < 0.6,
		"tub sits on the ground by its well (%s at %s)" % [home.name, tub.global_position])
	_check(is_equal_approx(tub.carry_speed_multiplier(), _obj.tuning.tub_empty_speed), "empty tub carry speed")
	await _carry(tub)
	_check(_interact.carried_by(_me.peer_id) == tub, "host carries the tub")
	var mods: Dictionary = _me.get(&"_speed_mods")
	await _seconds(0.2)
	_check(tub.filled, "the tub fills at its well")
	_check(is_equal_approx(float(mods.get(&"carry", 1.0)), _obj.tuning.tub_alone_speed) and tub.helper_id == 0
		and _obj.status_text(_me).contains("GET A FRIEND"), "a full tub is heavy alone: '%s'" % _obj.status_text(_me))
	var helper := _bots[1]
	helper.teleport(_me.global_position + Vector3(0, 0.3, 0)) # WHY: same spot is free ground; capsules push apart
	_check(await _until(func() -> bool: return tub.helper_id == helper.peer_id, 2.0)
		and is_equal_approx(float(mods.get(&"carry", 1.0)), _obj.tuning.tub_team_speed)
		and _obj.status_text(_me).contains("TWO OF YOU") and _obj.status_text(helper).begins_with("HELPING"),
		"a villager alongside makes it fast (helper %d, speed %.2f)" % [tub.helper_id, float(mods.get(&"carry", 1.0))])
	var away: Node3D = wells[1] if home == wells[0] else wells[0]
	helper.teleport(_ground(spot.call(away) + Vector3.UP * 3.0) + Vector3.UP * 0.1)
	_check(await _until(func() -> bool: return tub.helper_id == 0, 2.0)
		and is_equal_approx(float(mods.get(&"carry", 1.0)), _obj.tuning.tub_alone_speed), "the helper walks off: heavy again")
	var before := float(_storm.get(&"_delay_used"))
	var dir := Vector3(_me.global_position.x - _storm.zone_center.x, 0.0, _me.global_position.z - _storm.zone_center.z)
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD
	var edge := _storm.zone_center + dir * maxf(0.0, _storm.zone_radius - 1.0)
	_me.teleport(Vector3(edge.x, 30.0, edge.z))
	await _seconds(0.1)
	_me.teleport(_ground(Vector3(edge.x, 30.0, edge.z)) + Vector3.UP * 0.1)
	await _seconds(0.2)
	_interact.force_release(_me.peer_id)
	await _until(func() -> bool: return tub.state == CounterItem.State.IDLE, 4.0)
	var want := minf(_obj.tuning.bucket_delay * _obj.tuning.tub_delay_mult, _storm.tuning.max_delay_per_stage - before)
	var got := float(_storm.get(&"_delay_used")) - before
	_check(is_equal_approx(got, want) and not tub.filled and is_instance_valid(tub),
		"a full tub splashes for two buckets (%.1f s of %.1f) and doesn't break" % [got, want])


func _boat(parts: Array) -> void:
	var list := _obj.moorings()
	for i in parts.size():
		var part := parts[i] as BoatPart
		await _carry(part)
		_check(_interact.carried_by(_me.peer_id) == part, "host carries part %d" % (i + 1))
		_me.teleport(list[(i + 1) % list.size()].global_position + Vector3.UP * 0.2)
		_check(await _until(func() -> bool: return _obj.parts_delivered == i + 1, 3.0), "part %d delivered" % (i + 1))
	_check(_obj.status_text(_me).contains("BOAT PARTS 3/3") and _obj.status_text(_bots[0]) == "",
		"villager HUD counts parts, the Mage's doesn't: '%s'" % _obj.status_text(_me))
	_check(await _until(func() -> bool: return _obj.boat_state == ObjectiveManager.BOAT_COMING, 40.0),
		"boat called once every part is in and ring 2 started")
	_check(_storm.stage >= 2, "boat waits for ring 2 (stage %d)" % _storm.stage)
	var spot := list[_obj.boat_mooring].global_position
	var ring := _storm.next_ring()
	_check(_flat(spot, ring["center"]) <= float(ring["radius"]), "boat lands at a mooring inside the safe ring")
	_check(_obj.status_text(_me).begins_with("BOAT COMING") and _obj.status_text(_bots[0]) == "",
		"villagers see the landing spot first")
	_check(await _until(func() -> bool: return _obj.boat_state == ObjectiveManager.BOAT_DOCKED, 10.0), "boat moors")
	_check(_obj.status_text(_bots[0]).begins_with("A BOAT IS AT"), "the Mage hears about it once moored")
	var before := int(_totals.get(_me.peer_id, 0))
	# WHY: one teleport point for both capsules pushed one off the Dryers slipway into the sea.
	var inland := (_storm.zone_center - spot) * Vector3(1, 0, 1)
	inland = inland.normalized() if inland.length() > 0.1 else Vector3.FORWARD
	var across := inland.cross(Vector3.UP)
	_me.teleport(_ground(spot + inland * 1.0 + across * 0.7 + Vector3.UP * 3.0) + Vector3.UP * 0.1)
	_bots[1].teleport(_ground(spot + inland * 1.0 - across * 0.7 + Vector3.UP * 3.0) + Vector3.UP * 0.1)
	_bots[2].teleport(spot + Vector3(0, 0.2, 0) + (_storm.zone_center - spot).normalized() * 12.0)
	_check(await _until(func() -> bool: return _obj.aboard.size() == 2, 3.0), "two villagers aboard (%s)" % [_obj.aboard])
	_check(await _until(func() -> bool: return _obj.boat_state == ObjectiveManager.BOAT_GONE, 10.0), "boat sails")
	await _seconds(0.3)
	_check(_match.escaped_ids.has(_me.peer_id) and _match.escaped_ids.has(_bots[1].peer_id)
		and not _match.escaped_ids.has(_bots[2].peer_id), "the two aboard escaped")
	var spectator := GameEvents.system(&"spectator") as SpectatorManager
	_check(_me.role == Enums.Role.SPECTATOR and spectator.is_spectating and not _me.visible, "escaped host spectates")
	_check(_match.get_role(_me.peer_id) == Enums.Role.VILLAGER, "escaped player still counts as a villager for scoring")
	_check(int(_totals.get(_me.peer_id, 0)) - before >= _obj.tuning.escape_points, "escape bonus scored")
	_check(_match.phase == Enums.Phase.HUNT and _result == "", "round goes on for the villager left behind")
	_bots[2].health.invulnerable = false
	_bots[2].health.apply_damage(1000.0, _bots[0].peer_id, &"test")
	_check(await _until(func() -> bool: return _result != "", 5.0), "round ends")
	_check(_result == "%d escaped" % Enums.Winner.VILLAGERS, "villagers win by escaping (%s)" % _result)


func _carry(obj: Node3D) -> void:
	_me.teleport(obj.global_position + Vector3(0.6, 0.2, 0.0))
	await _seconds(0.25)
	_interact.server_interact(_me, obj.get_node(^"Interactable") as Interactable)
	await _seconds(0.1)


func _holds_mooring(ring: Dictionary) -> bool:
	for m in _obj.moorings():
		if _flat(m.global_position, ring["center"]) <= float(ring["radius"]):
			return true
	return false


func _nested(plan: Array[Dictionary]) -> bool:
	for k in range(1, plan.size()):
		if _flat(plan[k]["center"], plan[k - 1]["center"]) + float(plan[k]["radius"]) > float(plan[k - 1]["radius"]) + 0.01:
			return false
	return true


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _ground(pos: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(pos, pos + Vector3.DOWN * 60.0, 1)
	var hit := get_viewport().get_world_3d().direct_space_state.intersect_ray(ray)
	return (hit.position as Vector3) if not hit.is_empty() else pos


func _finish() -> void:
	print("[TEST] OBJECTIVES %s (%d failures)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _expect(ok_on: bool, ok_off: bool, label: String) -> void:
	_check(ok_off if _off else ok_on, ("[off] " if _off else "") + label)


func _until(cond: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _check(ok: bool, label: String) -> void:
	print("[TEST] ", "ok   " if ok else "FAIL ", label)
	if not ok:
		_fails += 1
