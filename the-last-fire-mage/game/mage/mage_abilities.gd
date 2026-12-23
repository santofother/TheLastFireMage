## Server-validated knife, Ignite and Fire Wave; owner input and replicated feedback.
## Owner: S09. API: power_multiplier, tuning, cooldown_left(), is_ignited().
## S21 Mage extras (keys 1-5, `PlayerInput.extra_pressed`): `EXTRAS` (id -> [key, min tier shown on the HUD, setting]),
## `extra_state(id) -> String` (HUD), `ears_left` / `broadcast_left` (every peer). Server checks setting, tier,
## cooldown and charges. Built so far: I05 ember_ears (owner hears further via VoiceManager.set_listener_range_mult),
## I25 creepy_broadcast (owner's voice group SpectatorManager.GROUP_BROADCAST = heard everywhere, one charge),
## I23 disguise (`disguise_left`, villager model on every peer, knife/ignite/wave end it), I14 fire_rune (`MageRune`
## nodes, server triggers them: `request_slow` + burn), I15 flare (`last_flare_ids`; `FlareGlow` on the Mage's own
## screen), I24 ember mark (passive, `EmberTrail` on a hit villager, setting `ember_mark`).
class_name MageAbilities
extends Node3D

## Fire effectiveness from GameEvents.power_changed; base is 1.0.
var power_multiplier := 1.0
## S24: longest rewind (s) when checking a hit against what the attacker saw on their screen.
const MAX_REWIND := 0.3 # TUNE: higher forgives more lag, but victims get hit further behind cover
var _history := PositionHistory.new() # server: recent positions of players and chickens
## Private tuning copy; mage_combat CLI overrides are supported.
var tuning: MageCombatTuning
var _player: Player
var _cooldowns := {&"knife": 0.0, &"ignite": 0.0, &"fire_wave": 0.0, &"locate": 0.0,
	&"ember_ears": 0.0, &"disguise": 0.0, &"fire_rune": 0.0, &"flare": 0.0, &"creepy_broadcast": 0.0}
## S21: id -> [key 1-5, minimum power tier (as the HUD counts, 1 = start), host setting id].
const EXTRAS := {
	&"ember_ears": [1, 1, &"ember_ears"],
	&"disguise": [2, 1, &"mage_disguise"],
	&"fire_rune": [3, 2, &"fire_rune"],
	&"flare": [4, 3, &"flare"],
	&"creepy_broadcast": [5, 1, &"creepy_broadcast"],
}
## Extras that exist in this build (the rest show as "soon" and are refused).
const BUILT_EXTRAS: Array[StringName] = [&"ember_ears", &"disguise", &"fire_rune", &"flare", &"creepy_broadcast"]
## Seconds of disguise left. Every peer.
var disguise_left := 0.0
## Peer ids the last flare lit up. Every peer.
var last_flare_ids: Array = []
var _runes: Array[String] = [] # every peer: ids of this Mage's runes, oldest first
var _rune_seq := 0 # server
## Seconds of Ember Ears left. Every peer.
var ears_left := 0.0
## Seconds of creepy broadcast left. Every peer.
var broadcast_left := 0.0
var _charges := {&"creepy_broadcast": 1} # server + every peer (mirrored by _rpc_charges)
var _ignite_left := 0.0
var _power_tier := 0
var _flame: MeshInstance3D
## I12 (S21): tier visuals (sparks, footprints, trail, shimmer).
var power_look: MagePowerLook
## Positions from the latest Locate this owner received (tests and debug read it).
var last_locator_points := PackedVector3Array()

func _ready() -> void:
	_player = get_parent().get_parent() as Player
	tuning = Tuning.load_tuning("res://game/mage/tuning_mage_combat.tres", "mage_combat") as MageCombatTuning
	GameEvents.power_changed.connect(_on_power_changed)
	_flame = $Flame
	# I12 (S21): power tier look, on every peer (headless too, so tests can read it).
	power_look = MagePowerLook.new()
	power_look.name = "PowerLook"
	add_child(power_look)
	_request_snapshot.call_deferred()

func _physics_process(delta: float) -> void:
	for key in _cooldowns:
		_cooldowns[key] = maxf(0.0, float(_cooldowns[key]) - delta)
	_ignite_left = maxf(0.0, _ignite_left - delta)
	_tick_extras(delta)
	if Net.is_server(self):
		_record_positions()
	_flame.visible = is_ignited()
	$Knife.visible = false
	if _flame.visible: # FIX(mage model): burn on the held blade instead of in front of the capsule.
		_flame.global_position = (_player.get_node("MageVisual") as MageVisual).hand_position() + Vector3.UP * 0.1
	if not _player.is_multiplayer_authority() or not _player.can_control():
		return
	var aim := -_player.camera_rig.global_basis.z
	if _player.input.ability_1_pressed:
		_request(&"ignite", aim)
	# FIX(funky-physics, claude): LMB throws a held villager (Interactor) instead of swinging the knife.
	var interact := GameEvents.system(&"interact") as InteractManager
	if _player.input.primary_pressed and (interact == null or interact.carried_kind(_player.peer_id) == &""):
		_request(&"knife", aim)
	if _player.input.ability_2_pressed:
		_request(&"fire_wave", aim)
	if _player.input.ability_3_pressed:
		_request(&"locate", aim)
	if _player.input.extra_pressed != 0:
		var extra := extra_for_key(_player.input.extra_pressed)
		if extra != &"":
			_request(extra, aim)

func _request(ability: StringName, aim: Vector3) -> void:
	if cooldown_left(ability) > 0.0:
		return
	if Net.is_server(self):
		_rpc_request(ability, aim)
	else:
		_rpc_request.rpc_id(1, ability, aim)

# NET: requests carry intent only. Position, targets, damage and cooldowns come from the server.
@rpc("any_peer", "call_local", "reliable")
func _rpc_request(ability: StringName, aim: Vector3) -> void:
	if not Net.is_server(self) or Net.sender_id(self) != _player.get_multiplayer_authority():
		return
	if not _player.can_control() or _player.role != Enums.Role.MAGE:
		return
	if not _cooldowns.has(ability) or cooldown_left(ability) > 0.0:
		return
	if not aim.is_finite() or aim.length_squared() < 0.9 or aim.length_squared() > 1.1:
		return
	aim = aim.normalized()
	# WHY: pitch is not replicated by Player; allow pitch but reject backwards forged aim.
	if aim.dot(_player.net_forward()) < cos(deg_to_rad(80.0)):
		return
	if EXTRAS.has(ability):
		_server_extra(ability, aim)
		return
	if disguise_left > 0.0 and ability != &"locate":
		Net.broadcast(self, &"_rpc_end_disguise", []) # I23: attacking ends it
	var cooldown := tuning.knife_cooldown
	if ability == &"ignite":
		cooldown = tuning.ignite_cooldown
	elif ability == &"fire_wave":
		# FIX(S14, Codex): Use the server's unlocked tier at the time of the cast.
		cooldown = tuning.wave_cooldown * pow(tuning.wave_cooldown_per_tier, _power_tier)
	elif ability == &"locate":
		cooldown = tuning.locator_cooldown
	Net.broadcast(self, &"_rpc_cast", [ability, cooldown, tuning.ignite_duration])
	if ability == &"locate":
		_send_locator()
	elif ability != &"ignite":
		_attack(ability, aim)

@rpc("any_peer", "call_local", "reliable")
func _rpc_cast(ability: StringName, cooldown: float, duration: float) -> void:
	if not Net.from_server(self):
		return
	_cooldowns[ability] = cooldown
	if ability == &"ignite":
		_ignite_left = duration
	elif ability == &"ember_ears":
		ears_left = duration
		_apply_ears(true)
	elif ability == &"disguise":
		disguise_left = duration
		_apply_disguise(true)
		Sfx.play_3d(&"disguise_puff", _player.global_position + Vector3.UP, &"SFX", 15.0)
	elif ability == &"creepy_broadcast":
		broadcast_left = duration
		_apply_broadcast(true)
		Sfx.play_2d(&"mage_broadcast", &"SFX")
	# FIX(mage model): the model plays confirmed casts on every peer; the placeholder knife box is hidden.
	_player.get_node("MageVisual").play_cast(ability)

# NET: server. Newest known positions, so `_seen_position` can look back in time.
func _record_positions() -> void:
	for node in Players.all():
		var p := node as Player
		if p:
			_history.record(p, p.net_position())
	for c in get_tree().get_nodes_in_group(&"chickens"):
		_history.record(c, (c as Node3D).global_position)
	_history.prune()


## NET: server. How far back (s) this attacker's screen was: their round trip plus the smoothing delay that every
## client draws others with. 0 for the host and bots, who aim at what this machine shows.
func rewind_seconds() -> float:
	if _player.is_multiplayer_authority():
		return 0.0
	var rtt := NetworkManager.peer_ping_ms(_player.get_multiplayer_authority()) / 1000.0
	return clampf(rtt + Player.NET_INTERP_DELAY, 0.0, MAX_REWIND)


# NET: server. Where the attacker saw `target` when they pressed the button.
func _seen_position(target: Node3D) -> Vector3:
	var back := rewind_seconds()
	return target.global_position if back <= 0.0 else _history.position_ago(target, back, target.global_position)


func _attack(ability: StringName, aim: Vector3) -> void:
	var wave := ability == &"fire_wave"
	var power := clampf(power_multiplier, 0.1, 10.0)
	var reach := (tuning.wave_range if wave else tuning.knife_range) * power
	var angle := minf(170.0, (tuning.wave_angle_deg if wave else tuning.knife_angle_deg) * power)
	var damage := (tuning.wave_damage if wave else (tuning.ignite_damage if is_ignited() else tuning.knife_damage)) * power
	var origin := _player.net_position() + Vector3.UP * 0.65 # S24: where the attacker really is, not the smoothed copy
	var sphere := SphereShape3D.new()
	sphere.radius = reach + 3.0 # WHY: targets may have run on since the attacker saw them; range is checked below
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.collision_mask = 2 | 4 | 32
	query.exclude = [_player.get_rid()]
	var seen: Array[Health] = []
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 128):
		var health := Health.find_on(hit.collider)
		if not health or health in seen or not health.is_alive or health.invulnerable:
			continue
		seen.append(health)
		var target := health.get_parent() as Node3D
		if not target or target == _player:
			continue
		# CONTRACT: mages on the same side never damage each other.
		if target is Player and target.role == Enums.Role.MAGE:
			continue
		var point := _seen_position(target) + Vector3.UP * (0.4 if target is Player else 0.25)
		var offset := point - origin
		if offset.length() > reach or (offset.length() > 0.01 and aim.dot(offset.normalized()) < cos(deg_to_rad(angle * 0.5))):
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, point, 1 | 16, [_player.get_rid()])
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		# FIX(S14, Codex): Boost player hits and keep chicken damage on the shared path.
		var hit_damage := tuning.wave_player_damage * power if wave and target is Player else damage
		health.apply_damage(hit_damage, _player.peer_id, ability)
		# I24 (S21): from tier 3 a hit villager trails embers.
		if target is Player and target.role == Enums.Role.VILLAGER and GameSettings.enabled(&"ember_mark") \
				and _power_tier + 1 >= tuning.ember_mark_tier:
			Net.broadcast(self, &"_rpc_ember", [target.get_path(), tuning.ember_mark_time])
		if wave and target is Player:
			target.apply_knockback((aim + Vector3.UP * 0.25).normalized() * tuning.wave_knockback * power)
		Net.broadcast(self, &"_rpc_hit", [target.get_path(), point])
	# Fire Wave and ignited swings splinter wooden furniture; a plain knife does not.
	var breakables := GameEvents.system(&"breakables") as BreakableManager
	if breakables and (wave or is_ignited()):
		breakables.burn_cone(origin, aim, reach, angle)
	if wave:
		Net.broadcast(self, &"_rpc_wave", [origin, aim, reach, angle])

@rpc("any_peer", "call_local", "reliable")
func _rpc_hit(target_path: NodePath, point: Vector3) -> void:
	if not Net.from_server(self) or DisplayServer.get_name() == "headless":
		return
	var target := get_node_or_null(target_path) as Player
	var effect := preload("res://game/mage/mage_feedback.gd").new()
	get_tree().current_scene.add_child(effect)
	effect.hit(point, target)

@rpc("any_peer", "call_local", "reliable")
func _rpc_wave(origin: Vector3, aim: Vector3, reach: float, angle: float) -> void:
	if not Net.from_server(self) or DisplayServer.get_name() == "headless":
		return
	var effect := preload("res://game/mage/mage_feedback.gd").new()
	get_tree().current_scene.add_child(effect)
	effect.wave(origin, aim, reach, angle)

func _on_power_changed(mage_id: int, _power: float, tier: int, multiplier: float) -> void:
	if _player.peer_id == mage_id and is_finite(multiplier):
		power_multiplier = multiplier
		_power_tier = tier

# NET: server only. Only the mage who pressed Locate is told where the villagers are.
func _send_locator() -> void:
	var points := _nearby_villager_positions()
	print("[Mage] Locate by %d found %d villagers" % [_player.peer_id, points.size()])
	if _player.is_local():
		_rpc_locator(points)
	elif not _player.is_bot and Net.is_online(self):
		_rpc_locator.rpc_id(_player.get_multiplayer_authority(), points)


func _nearby_villager_positions() -> PackedVector3Array:
	var points := PackedVector3Array()
	var range_squared := tuning.locator_range * tuning.locator_range
	for villager in Players.alive_with_role(Enums.Role.VILLAGER):
		var position_in_world: Vector3 = villager.net_position()
		if not villager.health.is_downed and _player.net_position().distance_squared_to(position_in_world) <= range_squared:
			points.append(position_in_world + Vector3.UP * 1.3)
	return points


# WHY reliable: the cooldown is spent either way, so a lost answer wasted the whole Locate.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_locator(points: PackedVector3Array) -> void:
	if not Net.from_server(self) or not _player.is_local():
		return
	last_locator_points = points
	if DisplayServer.get_name() == "headless":
		return
	var effect := preload("res://game/mage/mage_feedback.gd").new()
	effect.top_level = true
	add_child(effect)
	effect.locator(points, _player.global_position, tuning.locator_range, tuning.locator_show_time)


## FIX(S15, Claude): NET: server only. Puts out Ignite (water bucket hit). Fires on every peer.
func extinguish() -> void:
	if Net.is_server(self):
		Net.broadcast(self, &"_rpc_extinguish")

@rpc("any_peer", "call_local", "reliable")
func _rpc_extinguish() -> void:
	if Net.from_server(self):
		_ignite_left = 0.0

## True while the knife burns, on every peer.
func is_ignited() -> bool:
	return _ignite_left > 0.0

# ------------------------------------------------------------------ S21 Mage extras

## Extra bound to key `n` (1-5), or &"".
static func extra_for_key(n: int) -> StringName:
	for id in EXTRAS:
		if int(EXTRAS[id][0]) == n:
			return id
	return &""


## HUD text for an extra: "OFF", "SOON", "TIER n", "USED", "12s" or "READY". Every peer.
func extra_state(id: StringName) -> String:
	var def: Array = EXTRAS[id]
	if not GameSettings.enabled(def[2]):
		return "OFF"
	if id not in BUILT_EXTRAS:
		return "SOON"
	if _power_tier + 1 < int(def[1]):
		return "TIER %d" % int(def[1])
	if int(_charges.get(id, 1)) <= 0:
		return "USED"
	var left := cooldown_left(id)
	return "READY" if left <= 0.0 else "%.0fs" % ceilf(left)


## NET: server only, after `_rpc_request` validated sender, control, cooldown and aim.
func _server_extra(id: StringName, aim: Vector3) -> void:
	var def: Array = EXTRAS[id]
	if id not in BUILT_EXTRAS or not GameSettings.enabled(def[2]) or _power_tier + 1 < int(def[1]):
		return
	if int(_charges.get(id, 1)) <= 0:
		return
	if _charges.has(id):
		Net.broadcast(self, &"_rpc_charges", [id, int(_charges[id]) - 1])
	match id:
		&"ember_ears":
			Net.broadcast(self, &"_rpc_cast", [id, tuning.ember_ears_cooldown, tuning.ember_ears_time])
		&"creepy_broadcast":
			Net.broadcast(self, &"_rpc_cast", [id, 1.0, tuning.broadcast_time])
		&"disguise":
			Net.broadcast(self, &"_rpc_cast", [id, tuning.disguise_cooldown, tuning.disguise_time])
		&"fire_rune":
			_rune_seq += 1
			var rid := "Rune%d_%d" % [_player.peer_id, _rune_seq]
			var spot := _ground_point(_flat_ahead(aim, tuning.rune_place_distance))
			for old_id in _runes.duplicate(): # WHY: runes don't stack; a new one replaces any of ours too close to it
				var near := _rune_node(old_id)
				if near and near.global_position.distance_to(spot) < tuning.rune_radius * 2.0:
					Net.broadcast(self, &"_rpc_rune_gone", [old_id, false])
			if _runes.size() >= tuning.rune_max:
				Net.broadcast(self, &"_rpc_rune_gone", [_runes[0], false])
			Net.broadcast(self, &"_rpc_rune", [rid, spot])
			Net.broadcast(self, &"_rpc_cast", [id, tuning.rune_cooldown, 0.0])
		&"flare":
			var center := _flat_ahead(aim, tuning.flare_distance)
			var ids: Array = []
			for node in Players.alive_with_role(Enums.Role.VILLAGER):
				if (node as Node3D).global_position.distance_to(center) <= tuning.flare_radius:
					ids.append(node.peer_id)
			Net.broadcast(self, &"_rpc_cast", [id, tuning.flare_cooldown, tuning.flare_time])
			Net.broadcast(self, &"_rpc_flare", [center, ids, tuning.flare_time])
	print("[Mage] extra %s by %d" % [id, _player.peer_id])


@rpc("any_peer", "call_local", "reliable")
func _rpc_charges(id: StringName, left: int) -> void:
	if Net.from_server(self):
		_charges[id] = left


func _tick_extras(delta: float) -> void:
	if ears_left > 0.0:
		ears_left -= delta
		if ears_left <= 0.0:
			_apply_ears(false)
	if broadcast_left > 0.0:
		broadcast_left -= delta
		if broadcast_left <= 0.0:
			_apply_broadcast(false)
	if disguise_left > 0.0:
		disguise_left -= delta
		if disguise_left <= 0.0:
			_apply_disguise(false)
	if Net.is_server(self) and not _runes.is_empty():
		_check_runes()


## True on the peer whose human plays this mage (bots and other peers: false).
func _is_human_owner() -> bool:
	return _player.is_multiplayer_authority() and _player == Players.local_player()


func _apply_ears(on: bool) -> void:
	if _is_human_owner():
		VoiceManager.set_listener_range_mult(tuning.ember_ears_mult if on else 1.0)
		if on:
			Sfx.play_2d(&"ember_ears", &"SFX")


func _apply_broadcast(on: bool) -> void:
	if _is_human_owner():
		VoiceManager.set_voice_group(_player.peer_id, SpectatorManager.GROUP_BROADCAST if on else &"alive")


func _exit_tree() -> void:
	if ears_left > 0.0:
		_apply_ears(false)
	if broadcast_left > 0.0:
		_apply_broadcast(false)
	if disguise_left > 0.0:
		_apply_disguise(false)
	for rid in _runes:
		var r := _rune_node(rid)
		if r:
			r.queue_free()
	_runes.clear()


## I23: every peer swaps the Mage's look for the (scaled-up) villager model.
func _apply_disguise(on: bool) -> void:
	var mv := _player.get_node_or_null(^"MageVisual") as Node3D
	var vv := _player.get_node_or_null(^"VillagerVisual") as Node3D
	if mv:
		mv.visible = not on
	if vv:
		vv.visible = on
		vv.scale = Vector3.ONE * (tuning.disguise_scale if on else 1.0)
	if power_look:
		power_look.hidden_by_disguise = on
		power_look.refresh()


@rpc("any_peer", "call_local", "reliable")
func _rpc_end_disguise() -> void:
	if Net.from_server(self) and disguise_left > 0.0:
		disguise_left = 0.0
		_apply_disguise(false)


func _flat_ahead(aim: Vector3, distance: float) -> Vector3:
	var flat := Vector3(aim.x, 0.0, aim.z)
	flat = flat.normalized() if flat.length() > 0.01 else -_player.global_basis.z
	return _player.net_position() + flat * distance


## Floor under `p` (or `p` itself if nothing is below within 3 m).
func _ground_point(p: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.5, p + Vector3.DOWN * 3.0, 1 | 16, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.position if not hit.is_empty() else p


func _rune_node(rid: String) -> MageRune:
	for r in get_tree().get_nodes_in_group(&"mage_runes"):
		if (r as MageRune).rune_id == rid and not r.is_queued_for_deletion():
			return r
	return null


@rpc("any_peer", "call_local", "reliable")
func _rpc_rune(rid: String, pos: Vector3) -> void:
	if not Net.from_server(self):
		return
	var r := MageRune.new()
	r.name = rid
	r.rune_id = rid
	r.owner_id = _player.peer_id
	var main := GameEvents.system(&"main") as Node
	(main if main else get_tree().current_scene).add_child(r)
	r.global_position = pos
	_runes.append(rid)


@rpc("any_peer", "call_local", "reliable")
func _rpc_rune_gone(rid: String, triggered: bool) -> void:
	if not Net.from_server(self):
		return
	var r := _rune_node(rid)
	if r:
		if triggered:
			Sfx.play_3d(&"rune_trigger", r.global_position + Vector3.UP * 0.3, &"SFX", 25.0)
		r.queue_free()
	_runes.erase(rid)


## NET: server. A living villager on a rune: slow + burn, rune gone.
func _check_runes() -> void:
	for rid in _runes.duplicate():
		var r := _rune_node(rid)
		if r == null:
			continue
		for node in Players.alive_with_role(Enums.Role.VILLAGER):
			var v := node as Player
			var d := v.net_position() - r.global_position
			if Vector2(d.x, d.z).length() <= tuning.rune_radius and absf(d.y) < 1.2:
				var counter := GameEvents.system(&"counterplay") as CounterplayManager
				if counter:
					counter.request_slow(v, tuning.rune_slow, tuning.rune_slow_time)
				v.health.apply_damage(tuning.rune_damage * clampf(power_multiplier, 0.1, 10.0), _player.peer_id, &"rune")
				print("[Mage] rune %s caught %d" % [rid, v.peer_id])
				Net.broadcast(self, &"_rpc_rune_gone", [rid, true])
				break


@rpc("any_peer", "call_local", "reliable")
func _rpc_flare(center: Vector3, ids: Array, seconds: float) -> void:
	if not Net.from_server(self):
		return
	last_flare_ids = ids
	Sfx.play_3d(&"flare_pop", center + Vector3.UP * 2.0, &"SFX", 50.0)
	if DisplayServer.get_name() != "headless":
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.2)
		light.light_energy = 6.0
		light.omni_range = tuning.flare_radius
		get_tree().current_scene.add_child(light)
		light.global_position = center + Vector3.UP * 2.5
		get_tree().create_timer(0.6).timeout.connect(light.queue_free)
	if not _player.is_multiplayer_authority():
		return # only the Mage's own screen shows them through walls
	for id in ids:
		var v := Players.get_player(int(id)) as Player
		if v:
			FlareGlow.show_on(v, seconds, v.tuning.height if v.tuning else 1.0)


@rpc("any_peer", "call_local", "reliable")
func _rpc_ember(target_path: NodePath, seconds: float) -> void:
	if Net.from_server(self):
		var target := get_node_or_null(target_path) as Node3D
		if target:
			EmberTrail.show_on(target, seconds)


## Seconds until an ability is ready; HUD countdown mirrors server-approved casts.
func cooldown_left(ability: StringName) -> float:
	return float(_cooldowns.get(ability, 0.0))

func _request_snapshot() -> void:
	if Net.is_online(self) and not Net.is_server(self):
		_rpc_snapshot_request.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_snapshot_request() -> void:
	if Net.is_server(self):
		_rpc_snapshot.rpc_id(Net.sender_id(self), _cooldowns, _ignite_left, power_multiplier)

@rpc("any_peer", "call_remote", "reliable")
func _rpc_snapshot(cooldowns: Dictionary, ignite_left: float, power: float) -> void:
	if Net.from_server(self):
		_cooldowns = cooldowns
		_ignite_left = ignite_left
		power_multiplier = power
