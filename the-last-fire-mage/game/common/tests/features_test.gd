extends Node
## S21 backlog features regression (one host + bots on the town map). Owner: S21. Run by tools/tests/features_test.sh.
## Phase 1: awards (I11), power look (I12), last stand (I13), muffle (I06), juice (I17), coop + chicken throw (I03),
## last words (I26), crown (I27), storm compass (I30). Phase 2: modifier overlay + low gravity (I09), launch a
## friend (I16), harbour cannon (I20), day to night (I21), chicken hat (I22), waves (I19), edge walls.
## With `--features-off` the runner turns every toggle off and each check expects the feature to do nothing.
## The "on" run also picks `--setting=modifier=low_gravity`. Phase 3: voice reach + listener mult units, Mage extras
## Ember Ears (I05) and creepy broadcast (I25) before the villagers die, seagull view (I07) after the host dies.
## Phase 4: disguise (I23), ember mark (I24), fire rune (I14), flare (I15). S21b: death ragdoll (I17).
## Later phases add their checks here.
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
	await _tiny_radius()
	await _phase2()
	await _phase3_mage()
	await _phase4()
	await _phase1()
	await _phase3_dead()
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
	var ft := Tuning.load_tuning("res://game/funky/tuning_funky.tres", "funky") as FunkyTuning
	var base := ft.launch_up
	GameSettings.set_overlay({"funky.launch_up": 2.0, "nope.x": 3.0})
	var doubled := is_equal_approx(ft.launch_up, base * 2.0)
	GameSettings.set_overlay({})
	_check(doubled and is_equal_approx(ft.launch_up, base), "modifier overlay patches tuning and undoes it")
	VoiceManager.set_listener_range_mult(2.5)
	var mult_ok := is_equal_approx(VoiceManager.listener_range_mult, 2.5)
	VoiceManager.set_listener_range_mult(1.0)
	_check(mult_ok and VoiceManager.REACH_SCALE == [1.0, 0.2, 1.6] and MageAbilities.extra_for_key(1) == &"ember_ears"
		and MageAbilities.extra_for_key(5) == &"creepy_broadcast", "voice reach scales, listener mult, extra keys")


## S21b I09: a modifier that shrinks the mage's radius mid-session reaches the live capsule (not only on load).
func _tiny_radius() -> void:
	var keep := GameSettings.overlay.duplicate()
	var base := _mage.tuning.radius
	var shape := (_mage.get(&"_collision") as CollisionShape3D).shape as CapsuleShape3D
	GameSettings.set_overlay(keep.merged({"mage.radius": 0.8}, true))
	await _ticks(3)
	var shrunk := shape.radius
	GameSettings.set_overlay(keep)
	await _ticks(3)
	_check(is_equal_approx(shrunk, base * 0.8) and is_equal_approx(shape.radius, base),
		"live capsule follows a radius modifier (%.3f -> %.3f -> %.3f)" % [base, shrunk, shape.radius])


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
	# S21b I17 death ragdoll: a dead villager's body goes limp (checked again below: it settles where it fell).
	var corpse := villagers[0] as Player
	_expect(corpse.funk.death_ragdoll_on(), not corpse.funk.death_ragdoll_on(), "dead body is a ragdoll")
	# I26 last words, then I11 awards when the round ends.
	_me.health.apply_damage(500.0, _mage.peer_id, &"knife")
	await _ticks(4)
	_expect(VoiceManager.get_voice_group(_me.peer_id) == &"last_words", VoiceManager.get_voice_group(_me.peer_id) == &"dead",
		"last words right after dying")
	await get_tree().create_timer(SpectatorManager.LAST_WORDS_TIME + 0.4).timeout
	_check(VoiceManager.get_voice_group(_me.peer_id) == &"dead", "dead voice group after the last words")
	if not _off:
		var rig := corpse.funk.ragdoll()
		var settled := await _until(func() -> bool: return rig.is_settled(), 240)
		_check(settled and rig.max_spread() < 2.0 and rig.hips_position().distance_to(corpse.global_position) < 1.5,
			"corpse freezes where it fell (spread %.2f m, %.2f m from the body)" % [rig.max_spread(),
			rig.hips_position().distance_to(corpse.global_position)])
	await _until(func() -> bool: return not scoring.last_awards.is_empty(), 200)
	var titles := scoring.last_awards.map(func(x: Dictionary) -> String: return x["title"])
	_expect(titles.has("Mage's Favourite Victim") and hud.awards_text().contains("AWARDS"), titles.is_empty(),
		"awards after the round: %s" % [titles])


func _phase2() -> void:
	var hud := GameEvents.system(&"hud") as Hud
	var interact := GameEvents.system(&"interact") as InteractManager
	# I09 modifier (the on run picked low_gravity).
	var mods := GameEvents.system(&"modifiers") as ModifierManager
	_expect(mods.active == &"low_gravity" and is_equal_approx(_me.tuning.gravity_scale, 0.45)
		and hud.modifier_line("").contains("LOW GRAVITY"),
		mods.active == &"" and is_equal_approx(_me.tuning.gravity_scale, 1.0) and hud.modifier_line("") == "",
		"round modifier patched tuning + banner (%s, gravity %.2f)" % [mods.active, _me.tuning.gravity_scale])
	# I21 day to night / I19 waves (headless: shader swap only, no scenery).
	var world := GameEvents.system(&"world") as WorldManager
	_expect(world.hour >= 8.4 and world.hour < 22.0, world.hour < 0.0, "time of day runs (%.2f)" % world.hour)
	_expect(world.waves_on(), not world.waves_on(), "wave shader on the sea")
	# Edge walls (always on).
	var q := PhysicsRayQueryParameters3D.create(Vector3(40, 6, 0), Vector3(80, 6, 0), 1)
	var hit := _me.get_world_3d().direct_space_state.intersect_ray(q)
	_check(not hit.is_empty() and (hit.collider as Node).name == &"EdgeWalls", "invisible wall at the east edge")
	# I16 launch a friend.
	var funky := GameEvents.system(&"funky") as FunkyManager
	var friend := _bots[1]
	_me.teleport(Vector3(4, 0.3, 36)) # open sky on the quay (spawns can be under a roof)
	await _ticks(10)
	interact.call(&"_begin_carry", _me, friend)
	await _ticks(3)
	var hp := friend.health.hp
	var y0 := friend.global_position.y
	var launched := funky.server_launch(_me)
	var peak := y0
	for i in 90:
		await _ticks(1)
		peak = maxf(peak, friend.global_position.y)
	_expect(launched and peak > y0 + 4.0, not launched and friend.carried_by_id == _me.peer_id,
		"launch a friend (rose %.1f m)" % (peak - y0))
	interact.force_release(_me.peer_id)
	await _until(func() -> bool: return not friend.is_flopping and friend.is_on_floor(), 600)
	_check(is_equal_approx(friend.health.hp, hp), "launched friend lands without fall damage (%.0f -> %.0f)" % [hp, friend.health.hp])
	# I20 harbour cannon: a bot climbs in, the host fires.
	var cannon := get_tree().get_first_node_in_group("harbor_cannon") as HarborCannon
	var ball := _bots[2]
	_check(cannon != null, "harbour cannon on the map")
	if cannon:
		cannon.call(&"_on_interacted", ball)
		await _ticks(4)
		_expect(cannon.loaded_id == ball.peer_id and not ball.can_control(), cannon.loaded_id == 0, "villager climbs into the cannon")
		# FIX(S22, Claude): the passenger can climb back out (it used to be stuck until the 15 s timeout).
		cannon.server_climb_out(ball.peer_id)
		await _ticks(4)
		_check(cannon.loaded_id == 0 and ball.can_control() and cannon.cooldown_left <= HarborCannon.REENTRY_DELAY,
			"villager climbs out of the cannon")
		await _ticks(40) # REENTRY_DELAY
		cannon.call(&"_on_interacted", ball)
		await _ticks(4)
		_me.rotation.y = 0.0
		var hp2 := ball.health.hp
		cannon.call(&"_on_interacted", _me)
		var start := ball.global_position
		var far := 0.0
		for i in 120:
			await _ticks(1)
			far = maxf(far, Vector2(ball.global_position.x - start.x, ball.global_position.z - start.z).length())
		_expect(cannon.loaded_id == 0 and cannon.cooldown_left > 20.0 and far > 12.0, far < 3.0,
			"cannon fires the villager (%.1f m)" % far)
		await _until(func() -> bool: return not ball.is_flopping and ball.is_on_floor(), 600)
		_check(is_equal_approx(ball.health.hp, hp2) and ball.can_control(), "cannonball lands safe and can move")
	# I22 chicken hat.
	var mgr := GameEvents.system(&"chickens") as ChickenManager
	var free := get_tree().get_nodes_in_group("chickens").filter(func(c: Node) -> bool:
		return c is Chicken and c.health.is_alive and not c.is_hidden and c.carrier_id == 0)
	if not free.is_empty():
		var hen := free[0] as Chicken
		interact.call(&"_begin_carry", _me, hen)
		await _ticks(2)
		mgr.request_hat(_me)
		await _ticks(3)
		var on_top := absf(hen.global_position.y - (_me.global_position.y + _me.tuning.height)) < 0.25
		_expect(hen.on_head and on_top, not hen.on_head, "chicken hat on the head")
		interact.force_release(_me.peer_id)
		await _ticks(2)
		_check(not hen.on_head, "dropping the chicken takes the hat off")


func _phase3_mage() -> void:
	var hud := GameEvents.system(&"hud") as Hud
	var ab := _mage.get_ability(&"MageAbilities") as MageAbilities
	var aim := -_mage.global_basis.z
	ab.call(&"_rpc_request", &"ember_ears", aim)
	await _ticks(3)
	_expect(ab.ears_left > 0.0 and ab.cooldown_left(&"ember_ears") > 20.0, ab.ears_left <= 0.0 and ab.extra_state(&"ember_ears") == "OFF",
		"Ember Ears (%.1fs, %s)" % [ab.ears_left, ab.extra_state(&"ember_ears")])
	ab.call(&"_rpc_request", &"creepy_broadcast", aim)
	await _ticks(4)
	_expect(ab.broadcast_left > 0.0 and ab.extra_state(&"creepy_broadcast") == "USED" and hud.voice_reach.broadcast_text != "",
		ab.broadcast_left <= 0.0 and hud.voice_reach.broadcast_text == "", "creepy broadcast (%s)" % hud.voice_reach.broadcast_text)
	_check(ab.extra_state(&"disguise") in ["READY", "OFF"], "disguise shows on the HUD: %s" % ab.extra_state(&"disguise"))


func _phase4() -> void:
	var ab := _mage.get_ability(&"MageAbilities") as MageAbilities
	var cds: Dictionary = ab.get(&"_cooldowns")
	var aim := -_mage.global_basis.z
	var mv := _mage.get_node("MageVisual") as Node3D
	var vv := _mage.get_node("VillagerVisual") as Node3D
	# I23 disguise, ended by a knife swing.
	ab.call(&"_rpc_request", &"disguise", aim)
	await _ticks(3)
	_expect(ab.disguise_left > 0.0 and not mv.visible and vv.visible, ab.disguise_left <= 0.0 and mv.visible and not vv.visible,
		"disguise shows the villager model")
	cds[&"knife"] = 0.0
	ab.call(&"_rpc_request", &"knife", aim)
	await _ticks(3)
	_check(ab.disguise_left <= 0.0 and mv.visible and not vv.visible, "attacking ends the disguise")
	# I24 ember mark: knife a villager standing right in front.
	var v := _bots[2]
	v.teleport(_mage.global_position + Vector3(aim.x, 0, aim.z).normalized() * 0.9)
	await _ticks(8)
	cds[&"knife"] = 0.0
	ab.call(&"_rpc_request", &"knife", aim)
	await _ticks(4)
	_expect(v.has_node(^"EmberTrail"), not v.has_node(^"EmberTrail"), "ember mark on a hit villager (hp %.0f)" % v.health.hp)
	v.health.hp = v.health.max_hp
	v.teleport(_mage.global_position - Vector3(aim.x, 0, aim.z).normalized() * 8.0) # clear of the runes below
	await _ticks(6)
	# I14 fire rune: three placed, two stay; a villager stepping on one is slowed and burned.
	var live_runes := func() -> Array:
		return get_tree().get_nodes_in_group("mage_runes").filter(func(r: Node) -> bool: return not r.is_queued_for_deletion())
	cds[&"fire_rune"] = 0.0
	ab.call(&"_rpc_request", &"fire_rune", aim)
	await _ticks(2)
	cds[&"fire_rune"] = 0.0
	ab.call(&"_rpc_request", &"fire_rune", aim)
	await _ticks(2)
	_expect(live_runes.call().size() == 1, live_runes.call().is_empty(), "a rune on the same spot replaces the old one")
	for side in [Vector3(3, 0, 0), Vector3(-3, 0, 0)]:
		_mage.teleport(_mage.global_position + side)
		await _ticks(4)
		cds[&"fire_rune"] = 0.0
		ab.call(&"_rpc_request", &"fire_rune", aim)
		await _ticks(2)
	var runes: Array = live_runes.call()
	_expect(runes.size() == 2, runes.is_empty(), "runes placed, max 2 (%d)" % runes.size())
	if not runes.is_empty():
		var hp := v.health.hp
		v.teleport((runes[-1] as Node3D).global_position + Vector3.UP * 0.1)
		await _ticks(10)
		_check(v.health.hp < hp and v.speed_multiplier() < 1.0, "rune burns and slows (%.0f -> %.0f, x%.2f)" % [hp, v.health.hp, v.speed_multiplier()])
	# I15 flare: a villager 6 m ahead glows on the Mage's screen.
	v.teleport(_mage.global_position + Vector3(aim.x, 0, aim.z).normalized() * 6.0)
	await _ticks(6)
	ab.call(&"_rpc_request", &"flare", aim)
	await _ticks(3)
	_expect(ab.last_flare_ids.has(v.peer_id) and v.has_node(^"FlareGlow"), ab.last_flare_ids.is_empty(), "flare lights up villagers")
	v.health.hp = v.health.max_hp


func _phase3_dead() -> void:
	var sm := GameEvents.system(&"spectator") as SpectatorManager
	_check(sm.is_spectating, "host spectates after dying")
	_expect(sm.view_mode == &"seagull", sm.view_mode == &"overhead", "dead view starts as %s" % sm.view_mode)
	await _until(func() -> bool: return sm.seagull_of(_me.peer_id) != null, 120)
	var gull := sm.seagull_of(_me.peer_id)
	_expect(gull != null and gull.is_multiplayer_authority(), gull == null, "own seagull spawned")
	if gull == null:
		return
	# Poop on the Mage from 5 m up.
	var counter := GameEvents.system(&"counterplay") as CounterplayManager
	counter.set(&"_last_stun_by_source", {}) # the host's chicken throw earlier would block a second stun
	gull.global_position = _mage.global_position + Vector3.UP * 5.0
	await _ticks(2)
	var hud := GameEvents.system(&"hud") as Hud
	var hit := gull.server_poop()
	await _ticks(3)
	_check(hit and _mage.stun_time_left() > 0.0 and hud.splat_fx.left > 0.0, "seagull poop stuns + splats the Mage")
	_check(not gull.server_poop(), "poop has a cooldown")
	# Grab a chicken and drop it.
	var free := get_tree().get_nodes_in_group("chickens").filter(func(c: Node) -> bool:
		return c is Chicken and c.health.is_alive and not c.is_hidden and c.carrier_id == 0 and c.gull_id == 0)
	if not free.is_empty():
		var hen := free[0] as Chicken
		gull.global_position = hen.global_position + Vector3.UP * 1.0
		await _ticks(2)
		gull.server_grab()
		gull.global_position += Vector3.UP * 4.0
		await _ticks(6)
		_check(hen.gull_id == _me.peer_id and gull.carrying == hen.name and hen.global_position.y > gull.global_position.y - 1.0,
			"seagull carries a chicken")
		gull.server_grab()
		await _ticks(2)
		_check(hen.gull_id == 0 and gull.carrying == &"", "seagull drops it")
	sm.set_view_mode(&"overhead")
	await _until(func() -> bool: return sm.seagull_of(_me.peer_id) == null, 60)
	_check(sm.view_mode == &"overhead" and sm.seagull_of(_me.peer_id) == null, "H: back to overhead, seagull gone")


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
