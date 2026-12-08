extends Node
## S21 backlog features regression (one host + bots on the town map). Owner: S21. Run by tools/tests/features_test.sh.
## Phase 1: awards (I11), power look (I12), last stand (I13), muffle (I06), juice (I17), coop + chicken throw (I03),
## last words (I26), crown (I27), storm compass (I30). With `--features-off` the runner turns every toggle off
## and each check expects the feature to do nothing. Later phases add their checks here.
## NET: host = server; bots are idle (this test drives them).

var _fails := 0
var _off := false
var _match: MatchManager
var _me: Player
var _mage: Player
var _bots: Array[Player] = []


class Idle extends RefCounted:
	var crouch := false

	func fill_input(_player: Player, input: PlayerInput, _delta: float) -> void:
		input.clear()
		input.crouch = crouch


func _ready() -> void:
	_off = NetworkManager.args.has("features-off")
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(150.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_run.call_deferred()


## ok_on is what must hold with the feature on; with --features-off, ok_off must hold instead.
func _expect(ok_on: bool, ok_off: bool, label: String) -> void:
	_check(ok_off if _off else ok_on, ("[off] " if _off else "") + label)


func _run() -> void:
	await _until(func() -> bool: return Players.all().size() >= 4 and GameEvents.system(&"match") != null, 1800)
	_match = GameEvents.system(&"match") as MatchManager
	_me = Players.local_player() as Player
	for p in Players.all():
		if p != _me:
			_bots.append(p)
			p.input_driver = Idle.new()
	_units()
	var scoring := GameEvents.system(&"scoring") as ScoringManager
	scoring.award_points(_me.peer_id, 50, "test lead")
	_mage = _bots[0]
	_match.start_round(_mage.peer_id)
	_check(await _until(func() -> bool: return _match.phase == Enums.Phase.HUNT, 600), "round reached HUNT")
	(GameEvents.system(&"power") as PowerManager).add_power(10000.0, &"test")
	await _ticks(10)
	await _phase1()
	print("[TEST] FEATURES %s (%d failures)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _units() -> void:
	var a := Awards.new()
	a.on_fall(5, 30.0)
	a.on_chicken(6)
	a.on_chicken(6)
	a.on_villager_death(7, true)
	a.on_villager_death(8, true)
	var list := a.pick({5: "Ann", 6: "Bo", 7: "Cy"}, {6: 4.0})
	var titles := list.map(func(x: Dictionary) -> String: return x["title"])
	_check(titles == ["Mage's Favourite Victim", "Longest Fall", "Chicken Hoarder", "Closest Escape"]
		and list[0]["name"] == "Cy", "awards pick: %s" % [titles])
	_check(ChampionCrown.leader_of([{"peer_id": 3, "total": 9}, {"peer_id": 4, "total": 2}]) == 3
		and ChampionCrown.leader_of([{"peer_id": 3, "total": 9}, {"peer_id": 4, "total": 9}]) == 0
		and ChampionCrown.leader_of([{"peer_id": 3, "total": 0}]) == 0, "crown leader rule")
	var bus := VoiceManager.VoiceFx.ensure_bus(424242)
	VoiceManager.VoiceFx.apply(bus, &"muffle", 1.0)
	var idx := AudioServer.get_bus_index(bus)
	var lp := AudioServer.get_bus_effect(idx, VoiceManager.VoiceFx.LOWPASS_IDX) as AudioEffectLowPassFilter
	var on := AudioServer.is_bus_effect_enabled(idx, VoiceManager.VoiceFx.LOWPASS_IDX) and is_equal_approx(lp.cutoff_hz, 700.0)
	VoiceManager.VoiceFx.apply(bus, &"none", 0.0)
	_check(on and not AudioServer.is_bus_effect_enabled(idx, VoiceManager.VoiceFx.LOWPASS_IDX), "muffle preset low-passes")
	VoiceManager.VoiceFx.free_bus(bus)


func _phase1() -> void:
	var scoring := GameEvents.system(&"scoring") as ScoringManager
	var hud := GameEvents.system(&"hud") as Hud
	# I27 crown on the party leader (the host got 50 points before the round).
	_expect(scoring.crown.wearer_id == _me.peer_id and _me.find_child("ChampionCrown", true, false) != null,
		scoring.crown.wearer_id == 0 and _me.find_child("ChampionCrown", true, false) == null, "crown on the leader")
	# I17 juice: damage pulse, knife kick, stun ragdoll.
	_me.health.apply_damage(5.0, _mage.peer_id, &"test")
	await _ticks(2)
	_expect(hud.juice.pulse_alpha > 0.0, hud.juice.pulse_alpha == 0.0, "damage pulse")
	_bots[1].health.apply_damage(1.0, _me.peer_id, &"knife")
	await _ticks(2)
	_expect(hud.juice.kicks == 1, hud.juice.kicks == 0, "knife hit kick")
	var counter := GameEvents.system(&"counterplay") as CounterplayManager
	counter.request_stun(_mage, 1.0, 0)
	await _ticks(6)
	_expect(_mage.is_flopping, not _mage.is_flopping, "stunned mage goes limp")
	await _until(func() -> bool: return not _mage.is_flopping and _mage.stun_time_left() <= 0.0, 400)
	# I06 muffle: a crouched villager with a roof right above the head.
	var v := _bots[1]
	var lid := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2, 0.2, 2)
	shape.shape = box
	lid.add_child(shape)
	add_child(lid)
	lid.global_position = v.global_position + Vector3.UP * 1.3
	(v.input_driver as Idle).crouch = true
	await _ticks(40)
	var muffle := GameEvents.system(&"interact").get_node("HideMuffle") as HideMuffle
	_expect(muffle.muffled.has(v.peer_id), not muffle.muffled.has(v.peer_id), "crouched under cover = muffled voice")
	(v.input_driver as Idle).crouch = false
	lid.queue_free()
	# I03 coop: lock a carried chicken in.
	var coop := get_tree().get_first_node_in_group("chicken_coop") as ChickenCoop
	var interact := GameEvents.system(&"interact") as InteractManager
	var chickens := get_tree().get_nodes_in_group("chickens").filter(func(c: Node) -> bool: return c is Chicken and c.health.is_alive)
	_check(coop != null and chickens.size() >= 2, "coop and chickens exist")
	if coop and chickens.size() >= 2:
		var before := scoring.get_total(_me.peer_id)
		interact.call(&"_begin_carry", _me, chickens[0])
		await _ticks(2)
		var area := coop.get_node("Interactable") as Interactable
		var usable := bool(area.condition.call(_me))
		coop.call(&"_on_interacted", _me)
		await _ticks(4)
		var c0 := chickens[0] as Chicken
		_expect(usable and c0.is_hidden and c0.health.invulnerable and coop.cooped == 1
			and scoring.get_total(_me.peer_id) == before + scoring.tuning.coop_points,
			not usable and coop.cooped == 0 and scoring.get_total(_me.peer_id) == before, "chicken locked in the coop scores")
		interact.force_release(_me.peer_id)
		# Thrown chicken stuns the Mage.
		var c1 := chickens[1] as Chicken
		var to_mage := (_mage.global_position - _me.global_position)
		to_mage.y = 0.0
		var dir := to_mage.normalized() if to_mage.length() > 0.1 else Vector3.FORWARD
		c1.carrier_id = _me.peer_id
		c1.on_dropped(_mage.global_position - dir * 0.6 + Vector3.UP * 0.8, dir * 6.0)
		await _ticks(20)
		_expect(_mage.stun_time_left() > 0.0, _mage.stun_time_left() <= 0.0, "thrown chicken stuns the Mage")
	# I12 power look: tier 2 drops footprints while the mage walks.
	var look := (_mage.get_ability(&"MageAbilities") as MageAbilities).power_look
	look.set_tier(2)
	for i in 6:
		_mage.teleport(_mage.global_position + Vector3(0.9, 0, 0))
		await _ticks(6)
	_expect(look.footprint_count() > 0, look.footprint_count() == 0, "tier 2 mage leaves footprints (%d)" % look.footprint_count())
	# I30 storm compass: wait for ring 1, stand outside the ring it closes to.
	var storm := GameEvents.system(&"firestorm") as FirestormManager
	await _until(func() -> bool: return storm.stage >= 1, 600)
	var ring := storm.next_ring()
	var away: Vector3 = ring["center"] + Vector3(float(ring["radius"]) + 8.0, 0, 0)
	_me.teleport(Vector3(away.x, _me.global_position.y + 4.0, away.z))
	await _ticks(30)
	hud.compass.refresh()
	_expect(hud.compass.active and hud.compass.text.contains("m to safety"), not hud.compass.active,
		"storm compass outside the next ring: '%s'" % hud.compass.text)
	_check(storm.seconds_until_fire(storm.zone_center) == INF, "zone centre never burns this stage")
	# I13 last stand: two villagers die, the host is the last one.
	var villagers := Players.alive_with_role(Enums.Role.VILLAGER).filter(func(p: Player) -> bool: return p != _me)
	for p in villagers:
		p.health.apply_damage(500.0, _mage.peer_id, &"knife")
	await _ticks(6)
	_expect(_match.last_stand_id == _me.peer_id and is_equal_approx(float(_me.get(&"_speed_mods").get(&"last_stand", 1.0)), 1.15)
		and VoiceManager.get_voice_group(_me.peer_id) == &"last_stand",
		_match.last_stand_id == 0 and not _me.get(&"_speed_mods").has(&"last_stand"), "last stand for the host")
	# I26 last words, then I11 awards when the round ends.
	_me.health.apply_damage(500.0, _mage.peer_id, &"knife")
	await _ticks(4)
	_expect(VoiceManager.get_voice_group(_me.peer_id) == &"last_words", VoiceManager.get_voice_group(_me.peer_id) == &"dead",
		"last words right after dying")
	await get_tree().create_timer(SpectatorManager.LAST_WORDS_TIME + 0.4).timeout
	_check(VoiceManager.get_voice_group(_me.peer_id) == &"dead", "dead voice group after the last words")
	await _until(func() -> bool: return not scoring.last_awards.is_empty(), 200)
	var titles := scoring.last_awards.map(func(x: Dictionary) -> String: return x["title"])
	_expect(titles.has("Mage's Favourite Victim") and hud.awards_text().contains("AWARDS"), titles.is_empty(),
		"awards after the round: %s" % [titles])


func _until(cond: Callable, frames: int) -> bool:
	for i in frames:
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
