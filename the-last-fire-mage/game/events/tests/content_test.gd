extends Node
## S21 Phase 6 regression on the town map: lobby games (I28), world events (I10) and chicken rebirth (I08). Owner: S21.
## Run by tools/tests/content_test.sh: host + 2 idle bots, storm off. `--content-off`: lobby_games and world_event off,
## no modifier; each check expects nothing to happen. The host plays a villager, bot 0 is the Mage.
## NET: host = server.

var _fails := 0
var _off := false
var _match: MatchManager
var _events: EventManager
var _me: Player
var _bots: Array[Player] = []
var _started: Array = []


class Idle extends RefCounted:
	func fill_input(_player: Player, input: PlayerInput, _delta: float) -> void:
		input.clear()


func _ready() -> void:
	_off = NetworkManager.args.has("content-off")
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	GameEvents.world_event.connect(func(id: StringName, _s: float) -> void: _started.append(id))
	_run.call_deferred()


func _run() -> void:
	await _until(func() -> bool: return Players.all().size() >= 3 and GameEvents.system(&"events") != null, 40.0)
	_match = GameEvents.system(&"match") as MatchManager
	_events = GameEvents.system(&"events") as EventManager
	_me = Players.local_player() as Player
	for p in Players.all():
		if p != _me:
			_bots.append(p)
			p.input_driver = Idle.new()
	await _seconds(0.5)
	await _lobby_games()
	_match.start_round(_bots[0].peer_id)
	_check(await _until(func() -> bool: return _match.phase == Enums.Phase.HUNT, 20.0), "hunt started")
	_me.health.invulnerable = true
	await _world_events()
	await _rebirth()
	print("[TEST] CONTENT %s (%d failures)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _lobby_games() -> void:
	var games := (GameEvents.system(&"lobby") as Node).get_node(^"Games") as LobbyGames
	var bot := _bots[0]
	bot.teleport(LobbyWorld.TRAMPOLINE_POS + Vector3(0.0, 5.0, 0.0))
	await _seconds(0.3)
	_expect(float(games.heights.get(bot.display_name, 0.0)) > 2.0, games.heights.is_empty(),
		"trampoline height recorded (%s)" % [games.heights])
	_me.teleport(LobbyGames.RING_CENTER + Vector3.UP * 0.3)
	await _seconds(0.3)
	var fwd := -_me.global_basis.z
	fwd.y = 0.0
	bot.teleport(LobbyGames.RING_CENTER + fwd.normalized() * 1.0 + Vector3.UP * 0.3)
	await _seconds(0.3)
	var slapped := games.server_slap(_me)
	_expect(slapped, not slapped, "fish slap lands in the ring")
	await _seconds(0.2)
	bot.teleport(LobbyGames.RING_CENTER + Vector3(6.0, 0.3, 0.0))
	await _seconds(1.0)
	var outs := int(games.ring_outs.get(_me.display_name, 0))
	_expect(outs == 1 and games.board_text.contains(_me.display_name), outs == 0, "ring-out counted on the board")


func _world_events() -> void:
	_check(await _until(func() -> bool: return _events.warning == &"high_tide" or _events.active == &"high_tide", 8.0) != _off,
		"high tide announced")
	var low := _bots[1]
	low.health.invulnerable = true
	low.teleport(Vector3(4.0, 0.3, 36.0)) # quay, ~0 m: under the flood
	await _until(func() -> bool: return _events.active == &"high_tide", 8.0)
	await _seconds(5.0)
	_expect(_events.active == &"high_tide" and low.speed_multiplier() < 1.0 and _events.tide_level() > 0.0,
		_events.active == &"" and low.speed_multiplier() >= 0.99, "high tide floods the quay and slows (x%.2f, level %.2f)" % [
		low.speed_multiplier(), _events.tide_level()])
	_events.server_start(&"fog_bank")
	await _seconds(0.3)
	_check(_events.active == &"fog_bank" and low.speed_multiplier() >= 0.99, "fog bank replaces the tide (slow lifted)")
	_events.server_start(&"festival_firework")
	await _seconds(0.3)
	_check(_events.active == &"festival_firework" and _me.has_node(^"FlareGlow") and low.has_node(^"FlareGlow"),
		"fireworks light up every villager")
	_check(_started.has(&"fog_bank") and _started.has(&"festival_firework"), "GameEvents.world_event fired (%s)" % [_started])
	await _seconds(2.5)
	_check(_events.active == &"", "fireworks end after their time")


func _rebirth() -> void:
	var power := GameEvents.system(&"power") as PowerManager
	var v := _bots[1]
	v.health.invulnerable = false
	v.health.apply_damage(1000.0, _bots[0].peer_id, &"knife")
	await _seconds(ChickenRebirth.REBIRTH_DELAY + 0.6)
	var hatched := v.is_alive and ChickenRebirth.is_chicken(v)
	_expect(hatched and v.has_node(^"ChickenLook") and not v.get_node(^"VillagerVisual").visible, not v.is_alive,
		"a fallen villager hatches as a chicken")
	var living: Dictionary = _match.get(&"_living_villagers")
	_check(not living.has(v.peer_id), "the chicken isn't a living villager")
	if hatched:
		var interact := GameEvents.system(&"interact") as InteractManager
		_check(not interact.may_carry(v), "chickens can't carry")
		var before := power.current_power()
		v.health.apply_damage(1000.0, _bots[0].peer_id, &"knife")
		await _seconds(0.3)
		var gain := power.current_power() - before
		_check(not v.is_alive and gain > 0.0 and gain < power.tuning.per_villager, "killing the chicken gives chicken power (+%.2f)" % gain)
		await _seconds(ChickenRebirth.REBIRTH_DELAY + 0.5)
		_check(not v.is_alive, "the second death is final")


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
