extends Node
## S24: host + 2 clients on the test arena. Carried things stay in the carrier's hands on clients, loose chickens and
## seagull-style motion are smoothed, voice audio stops out of range while "is talking" still shows, stance and look
## reach a late joiner, and Mage hits are checked against what the attacker saw.
## Host = steps and server checks; `Walker` (client) watches; `Late` joins at the end. Run by net_sync_test.sh.

## Runs in circles (or stands crouched), through the normal input path.
class CircleDriver extends RefCounted:
	var crouch := false
	func fill_input(_player: Node, input: PlayerInput, delta: float) -> void:
		input.clear()
		input.crouch = crouch
		if not crouch:
			input.move = Vector2(0, -1)
			input.look_delta = Vector2(1.5 * delta, 0)

const SKIN := 3
var _fails := 0
var _carry := {} # client: item name -> [ticks seen, ticks away from the hands, worst distance]
var _carry_since := {} # client: item name -> ticks since the pick-up arrived
var _steps := {} # client: chicken name -> last position
var _walk_ticks := 0 # client: ticks a chicken was walking
var _walk_moved := 0 # client: ... and moved on screen (20 Hz steps would be about a third)


func _ready() -> void:
	process_physics_priority = 1000 # look at the world after everything moved
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(45.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_run.call_deferred()


func _run() -> void:
	match NetworkManager.local_name:
		"Host":
			_units()
			await _host()
		"Walker":
			await _walker()
		_:
			await _late()
	print("[TEST] NETSYNC %s (%d)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _units() -> void:
	var n := Node.new()
	var h := PositionHistory.new()
	for i in 10:
		h.record(n, Vector3(i * 0.1, 0, 0), 100.0 + i * 0.1) # 1 m/s
	_check(absf(h.position_ago(n, 0.25, Vector3.INF, 100.9).x - 0.65) < 0.001, "history blends between ticks")
	_check(absf(h.position_ago(n, 0.0, Vector3.INF, 100.9).x - 0.9) < 0.001, "history: no rewind = now")
	h.record(n, Vector3(50, 0, 0), 101.0)
	_check(h.position_ago(n, 0.3, Vector3.INF, 101.0).x == 50.0, "history never looks behind a teleport")
	h.prune(110.0)
	_check(h.position_ago(n, 0.1, Vector3.ONE, 110.0) == Vector3.ONE, "history forgets old nodes")
	n.free()
	var b := ChickenManager.pack_move(513, Vector3(-56.42, 2.5, 98.07), 1.0)
	_check(b.size() == ChickenManager.ENTRY_BYTES and b.decode_u16(0) == 513 and b.decode_s16(2) == -5642
		and b.decode_s16(6) == 9807 and absf(b.decode_u8(8) / 256.0 * TAU - 1.0) < 0.02, "chicken entry packs to 1 cm")
	var silent: float = VoiceManager.silent_distance
	_check(VoiceManager.ear_mask(silent + 5.0, 0) == 5 and VoiceManager.ear_mask(silent * 1.6 + 30.0, 0) == 0
		and VoiceManager.ear_mask(2.0, 0) == 7, "hearing range: normal, whisper and shout")
	_check(VoiceManager.ear_mask(silent + VoiceManager.EAR_MARGIN + 3.0, 1) & 1 == 1
		and VoiceManager.ear_mask(silent + VoiceManager.EAR_MARGIN + 3.0, 0) & 1 == 0, "hearing range does not flicker at the edge")
	VoiceManager._ears[77] = [&"alive", 4]
	VoiceManager._ears[78] = [&"dead", 0]
	_check(not VoiceManager.can_peer_hear(77, &"alive", 0) and VoiceManager.can_peer_hear(77, &"alive", 2), "out of range unless shouting")
	_check(VoiceManager.can_peer_hear(78, &"dead", 0) and not VoiceManager.can_peer_hear(78, &"alive", 0), "the dead hear the dead anywhere")
	_check(VoiceManager.can_peer_hear(77, SpectatorManager.GROUP_BROADCAST, 0) and VoiceManager.can_peer_hear(77, SpectatorManager.GROUP_LAST_WORDS, 0)
		and VoiceManager.can_peer_hear(99, &"alive", 0), "broadcasts, last words and unknown listeners are always sent")
	VoiceManager._ears.erase(77)
	VoiceManager._ears.erase(78)
	_check(SteamManager.build_mismatch("1", "2") != "" and SteamManager.build_mismatch("1", "1") == "" and SteamManager.build_mismatch("", "1") == "",
		"lobby build check")


func _host() -> void:
	_check(await _until(func() -> bool: return _named("Walker") != null, 15.0), "Walker joined")
	var me := Players.local_player() as Player
	var interact := GameEvents.system(&"interact") as InteractManager
	var chickens := GameEvents.system(&"chickens") as ChickenManager
	me.input_driver = CircleDriver.new()
	await _wait(1.0)
	var bucket := (GameEvents.system(&"counterplay") as CounterplayManager).spawn_item(&"bucket", me.global_position)
	await _wait(0.3)
	var chicken := chickens.get_chickens()[0] as Chicken
	for item: Node3D in [chicken, bucket]:
		interact._begin_carry(me, item)
		await _wait(2.5)
		interact.force_release(me.peer_id)
		await _wait(1.0)
	# Walker talks the whole time. A listener that hears nothing beyond "minus 20 m" is out of range everywhere.
	var walker := _named("Walker") as Player
	_check(VoiceManager.packets_received > 50, "voice audio arrives in range")
	var normal: float = VoiceManager.silent_distance
	VoiceManager.silent_distance = -60.0
	await _wait(0.8)
	var before := VoiceManager.packets_received
	await _wait(1.0)
	_check(VoiceManager.packets_received - before == 0, "no audio sent out of range (%d packets)" % (VoiceManager.packets_received - before))
	_check(VoiceManager.is_speaking(walker.peer_id), "still shown as talking out of range")
	VoiceManager.silent_distance = normal
	await _wait(1.0)
	_check(VoiceManager.packets_received - before > 20, "audio comes back in range")
	await _check_rewind(walker)
	_prop().global_position = Vector3(2, 1, 2) # comes to rest long before Late connects
	await _wait(2.0)
	print("[TEST] ready for late")
	_check(await _until(func() -> bool: return _named("Late") != null, 20.0), "Late joined")
	await _wait(4.0)


# The Walker as Mage on the server; a bot-like victim that this peer can place.
func _check_rewind(walker: Player) -> void:
	var main := GameEvents.system(&"main")
	var victim := main.call(&"spawn_player", Players.BOT_ID_BASE + 50, "Victim", true) as Player
	victim.set_physics_process(false)
	walker.set_role(Enums.Role.MAGE)
	victim.set_role(Enums.Role.VILLAGER)
	await _wait(0.5)
	var abilities := walker.get_ability(&"MageAbilities") as MageAbilities
	_check(abilities != null, "walker has mage abilities on the server")
	if abilities == null:
		return
	_check(abilities.rewind_seconds() >= Player.NET_INTERP_DELAY and abilities.rewind_seconds() <= MageAbilities.MAX_REWIND,
		"rewind is capped (%.2f s)" % abilities.rewind_seconds())
	var aim := walker.net_forward()
	var near := walker.net_position() + aim * 1.1
	victim.global_position = near
	await _wait(0.6)
	victim.global_position = near + aim * 1.5 # stepped out of reach this instant; the attacker still sees them close
	abilities._attack(&"knife", aim)
	_check(victim.health.hp < victim.health.max_hp, "a hit on what the attacker saw counts")
	var hp := victim.health.hp
	await _wait(0.6)
	abilities._attack(&"knife", aim)
	_check(victim.health.hp == hp, "out of reach for longer than the rewind = miss")


func _walker() -> void:
	_check(await _until(func() -> bool: return Players.local_player() != null, 15.0), "Walker spawned")
	var me := Players.local_player() as Player
	await _wait(0.5)
	me.villager_skin = SKIN
	var driver := CircleDriver.new()
	driver.crouch = true
	me.input_driver = driver
	await _until(func() -> bool: return _named("Late") != null, 40.0)
	await _wait(3.0) # stay until Late has looked at us
	for item: String in ["Chicken", "Item"]:
		var c: Array = _carry.get(item, [0, 0, 9.9])
		_check(int(c[0]) > 60 and int(c[1]) == 0, "%s stays in the hands (%d of %d ticks off, worst %.2f m)" % [item, c[1], c[0], c[2]])
	_check(_walk_ticks > 100 and _walk_moved > _walk_ticks * 0.7, "walking chickens glide (moved in %d of %d ticks)" % [_walk_moved, _walk_ticks])


func _physics_process(_delta: float) -> void:
	if NetworkManager.local_name != "Walker" or not NetworkManager.is_in_session():
		return
	for node in get_tree().get_nodes_in_group(&"chickens") + get_tree().get_nodes_in_group(&"counter_items"):
		var item := node as Node3D
		var holder := Players.get_player(int(item.get(&"carrier_id"))) as Player if int(item.get(&"carrier_id")) != 0 else null
		if holder == null:
			_carry_since.erase(item.name)
			if item is Chicken and _steps.has(item.name) and (item as Chicken).state in [Chicken.State.WANDER, Chicken.State.FLEE]:
				_walk_ticks += 1
				_walk_moved += 1 if item.global_position.distance_to(_steps[item.name]) > 0.0001 else 0
			_steps[item.name] = item.global_position
			continue
		_steps.erase(item.name)
		_carry_since[item.name] = int(_carry_since.get(item.name, 0)) + 1
		if int(_carry_since[item.name]) < 3:
			continue
		var c: Array = _carry.get_or_add(String(item.name).rstrip("0123456789"), [0, 0, 0.0])
		var off := item.global_position.distance_to(holder.carry_socket.global_position)
		c[0] += 1
		c[1] += 1 if off > 0.1 else 0
		c[2] = maxf(c[2], off)


func _late() -> void:
	_check(await _until(func() -> bool: return _named("Walker") != null, 20.0), "Late sees Walker")
	await _wait(1.5)
	var w := _named("Walker") as Player
	_check(w != null and w.villager_skin == SKIN, "late joiner gets the chosen villager")
	_check(w != null and w.is_crouching, "late joiner sees them crouching")
	var chickens := (GameEvents.system(&"chickens") as ChickenManager).get_chickens()
	_check(chickens.size() > 0, "late joiner has chickens")
	_check(_prop().global_position.distance_to(Vector3(2, 0.3, 2)) < 2.0, "late joiner sees a moved crate where it lies")


func _prop() -> PhysicsProp:
	return get_tree().get_nodes_in_group(&"funky_prop")[0] as PhysicsProp


func _named(who: String) -> Node:
	for p in Players.all():
		if p.display_name == who:
			return p
	return null


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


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
