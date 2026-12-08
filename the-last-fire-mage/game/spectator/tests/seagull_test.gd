extends Node
## S21 (I07 + I04): two real peers. Host + 1 bot (the Mage) + 1 client. The host kills the client; the client's
## seagull must spawn with the client as authority and its movement must reach the host. The client also sends
## voice with `--voice-reach=2` (shout); the host must see reach 2 on its packets. Run by tools/tests/seagull_test.sh.

var _fails := 0


func _ready() -> void:
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_run.call_deferred()


func _run() -> void:
	if NetworkManager.args.has("host"):
		await _host()
	else:
		await _client()
	print("[TEST] SEAGULL %s (%d)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _host() -> void:
	await _until(func() -> bool: return Players.all().size() >= 3 and GameEvents.system(&"match") != null, 1200)
	var match_system := GameEvents.system(&"match") as MatchManager
	var bot: Player = null
	var client: Player = null
	for p in Players.all():
		if Players.is_bot_id(p.peer_id):
			bot = p
		elif p.peer_id != 1:
			client = p
	_check(bot != null and client != null, "host sees the bot and the client")
	if bot == null or client == null:
		return
	(Players.local_player() as Player).health.invulnerable = true # keep the round going (the bot mage hunts)
	match_system.start_round(bot.peer_id)
	await _until(func() -> bool: return match_system.phase == Enums.Phase.HUNT, 900)
	client.health.apply_damage(500.0, bot.peer_id, &"knife")
	var sm := GameEvents.system(&"spectator") as SpectatorManager
	_check(await _until(func() -> bool: return sm.seagull_of(client.peer_id) != null, 600), "client's seagull spawned on the host")
	var gull := sm.seagull_of(client.peer_id)
	if gull:
		_check(gull.get_multiplayer_authority() == client.peer_id, "client owns its seagull")
		var y0 := gull.global_position.y
		_check(await _until(func() -> bool: return is_instance_valid(gull) and gull.global_position.y > y0 + 5.0, 600),
			"client's seagull flight reaches the host")
	_check(await _until(func() -> bool: return VoiceManager.speaker_reach(client.peer_id) == 2, 600), "client's shout reach arrives")
	print("[TEST] host done")


func _client() -> void:
	var sm := GameEvents.system(&"spectator") as SpectatorManager # WHY: lambdas capture locals by value
	await _until(func() -> bool: return sm.is_spectating, 3000)
	_check(sm != null and sm.is_spectating, "client spectates after dying")
	if sm == null:
		return
	await _until(func() -> bool: return sm.seagull_of(multiplayer.get_unique_id()) != null, 600)
	var gull := sm.seagull_of(multiplayer.get_unique_id())
	_check(gull != null and gull.is_multiplayer_authority(), "client has its own seagull")
	if gull == null:
		print("[TEST] seagulls here: ", sm.get_node("Seagulls").get_children(), " mode ", sm.view_mode)
	if gull:
		await _ticks(10)
		gull.global_position += Vector3.UP * 8.0
		print("[TEST] client gull up")
	await get_tree().create_timer(4.0).timeout


## Waits until `cond` holds or `frames` / 60 seconds pass (headless process frames run far faster than 60 fps).
func _until(cond: Callable, frames: int) -> bool:
	var deadline := Time.get_ticks_msec() + frames * 1000 / 60
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> void:
	print("[TEST] ", "ok   " if ok else "FAIL ", label)
	if not ok:
		_fails += 1
