extends Node
## S21 (I29): a player who leaves and joins again with the same name keeps their party points; with the host
## setting `late_join` off, a newcomer during a round is refused. Host = test logic; clients just run the game.
## Run by tools/tests/rejoin_test.sh.

var _fails := 0


func _ready() -> void:
	add_child(load("res://game/main.tscn").instantiate())
	if not NetworkManager.args.has("host"):
		return
	get_tree().create_timer(90.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_host.call_deferred()


func _host() -> void:
	var scoring := GameEvents.system(&"scoring") as ScoringManager
	var match_system := GameEvents.system(&"match") as MatchManager
	var ann := await _wait_named("Ann", 0)
	scoring.award_points(ann, 30, "test")
	print("[TEST] ann scored")
	await _until(func() -> bool: return not multiplayer.get_peers().has(ann), 40.0)
	print("[TEST] ann left")
	var ann2 := await _wait_named("Ann", ann)
	await get_tree().create_timer(1.0).timeout
	_check(ann2 != 0 and scoring.get_total(ann2) == 30 and not scoring.totals.has(ann),
		"Ann came back with her 30 points (%d -> %d: %d)" % [ann, ann2, scoring.get_total(ann2)])
	GameSettings.set_value(&"late_join", false)
	var bot := 0
	for p in Players.all():
		if Players.is_bot_id(p.peer_id):
			bot = p.peer_id
	match_system.start_round(bot)
	await _until(func() -> bool: return match_system.phase == Enums.Phase.HUNT, 30.0)
	print("[TEST] round running")
	# FIX(S24, Claude): refused before registering now, so watch the raw connection and check nobody saw him.
	var bob_known := [false]
	NetworkManager.player_registered.connect(func(_id: int, who: String) -> void:
		if who == "Bob":
			bob_known[0] = true)
	var came := await _until(func() -> bool: return multiplayer.get_peers().size() == 2, 40.0) # Ann + Bob
	_check(came and await _until(func() -> bool: return multiplayer.get_peers().size() == 1, 10.0),
		"late joiner refused while the round runs")
	_check(not bob_known[0] and not NetworkManager.player_names.values().has("Bob"), "refused joiner was never registered")
	print("[TEST] REJOIN %s (%d)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


## Peer id registered as `who` (not `not_id`), or 0 after 40 s.
func _wait_named(who: String, not_id: int) -> int:
	var deadline := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < deadline:
		for id in NetworkManager.player_names:
			if int(id) != not_id and String(NetworkManager.player_names[id]) == who and multiplayer.get_peers().has(int(id)):
				return int(id)
		await get_tree().process_frame
	return 0


func _until(cond: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()


func _check(ok: bool, label: String) -> void:
	print("[TEST] ", "ok   " if ok else "FAIL ", label)
	if not ok:
		_fails += 1
