class_name FunkyManager
extends Node
## Rules and server decisions for the funky physics: who may grab whom, slaps, flying bodies knocking
## people over, kicks on physics props and prop "bowling". Owner: funky-physics.
## Node `Systems/Funky`, system `&"funky"`. Per-player state lives in `PlayerFunk` (child "Funk" of Player).
## NET: server decides every outcome. Owners send requests (`request_kick`, `request_hit`), the server
## validates distance/state and answers through Player hooks (`flop`, `apply_knockback`) or prop impulses.
## Public API: `tuning`, `can_grab(who, target)` (every peer), `static grab_allowed(...)`,
## `server_slap(slapper, aim) -> {hit, pos}`, `request_kick(player, prop, impulse)`, `request_hit(player, other, vel)`.
## S21: `request_launch(player)` / `server_launch(player)` (I16 launch a friend, setting `friend_launch`);
## signal `slapped(victim_id, slapper_id)` (server, I11 awards); I17 juice: a stunned player goes limp
## (server `flop` for the stun time, setting `juice`).

## Server: a slap landed on a player (I11 "Most Slapped").
signal slapped(victim_id: int, slapper_id: int)

const JUICE_MAX_FLOP := 2.0 # TUNE: longest stun ragdoll (s)

## Log prefix: [Funky].
var tuning: FunkyTuning

const REACH_SLACK := 1.5 ## m the server adds to reach checks (positions lag between peers)

var _bowled := {} # NET: server. peer_id -> msec of the last prop knock-over
var _launch_ready := {} # NET: server. carrier peer_id -> seconds (ticks) when it may launch again


func _enter_tree() -> void:
	GameEvents.register_system(&"funky", self)


func _ready() -> void:
	tuning = Tuning.load_tuning("res://game/funky/tuning_funky.tres", "funky") as FunkyTuning
	NetworkManager.player_registered.connect(_on_player_registered)
	GameEvents.player_stunned.connect(_on_stunned)


## I17 (S21), server: stunned players ragdoll for the stun (cosmetic + they really are limp; the stun already
## stops their controls).
func _on_stunned(peer_id: int, seconds: float) -> void:
	if not Net.is_server(self) or not GameSettings.enabled(&"juice") or seconds <= 0.0:
		return
	var p := Players.get_player(peer_id) as Player
	if p and p.is_alive and p.carried_by_id == 0 and not p.is_flopping:
		p.flop(minf(seconds, JUICE_MAX_FLOP), Vector3.ZERO)


func _physics_process(_delta: float) -> void:
	if Net.is_server(self):
		_bowl_players()


## May `who` pick `target` up right now? NET: every peer (prompt) and the server (validation).
func can_grab(who: Node, target: Node) -> bool:
	if who == target or not (who is Player) or not (target is Player):
		return false
	var a := who as Player
	var b := target as Player
	if not a.can_control() or not b.is_alive or b.health.is_downed or b.carried_by_id != 0:
		return false
	var interact := GameEvents.system(&"interact") as InteractManager
	if interact and (interact.carried_kind(a.peer_id) != &"" or interact.carried_kind(b.peer_id) != &""):
		return false
	return grab_allowed(a.role, b.role, b.stun_time_left() > 0.0, _in_lobby())


## The grab rules on their own (tests call this). In the lobby anyone grabs anyone. In a round villagers
## grab villagers, the mage grabs villagers, and villagers may only grab a mage while it is stunned.
static func grab_allowed(who_role: int, target_role: int, target_stunned: bool, in_lobby: bool) -> bool:
	if in_lobby:
		return true
	if who_role == Enums.Role.VILLAGER:
		return target_role == Enums.Role.VILLAGER or (target_role == Enums.Role.MAGE and target_stunned)
	if who_role == Enums.Role.MAGE:
		return target_role == Enums.Role.VILLAGER
	return false


## NET: server only. Slaps the closest player (or prop) in front of `slapper`. Returns {hit: bool, pos}.
func server_slap(slapper: Player, aim: Vector3) -> Dictionary:
	var forward := Vector3(aim.x, 0.0, aim.z).normalized()
	if forward.is_zero_approx():
		forward = -slapper.global_basis.z
	var from := slapper.net_position()
	var best: Player = null
	var best_d := INF
	for node in Players.all():
		var p := node as Player
		if p == slapper or not p.is_alive or p.carried_by_id != 0 or p.role == Enums.Role.SPECTATOR:
			continue
		var to := p.net_position() - from
		if absf(to.y) > 1.6:
			continue
		to.y = 0.0
		var d := to.length()
		if d > tuning.slap_range + 0.6 or (d > 0.5 and forward.dot(to / d) < 0.25):
			continue
		if d < best_d:
			best_d = d
			best = p
	if best:
		var push := (best.net_position() - from)
		push.y = 0.0
		push = push.normalized() if push.length() > 0.05 else forward
		if best.role == Enums.Role.MAGE:
			best.apply_knockback(push * tuning.slap_mage_push)
		else:
			best.flop(tuning.slap_flop, push * tuning.slap_push + Vector3.UP * tuning.slap_lift)
		print("[Funky] %s slapped %s" % [slapper.name, best.name])
		slapped.emit(best.peer_id, slapper.peer_id)
		return {"hit": true, "pos": best.global_position + Vector3.UP * best.tuning.height * 0.8}
	var prop := _nearest_prop(from + forward * 0.8, tuning.slap_range)
	if prop:
		prop.push(forward * tuning.slap_prop + Vector3.UP * tuning.slap_prop * 0.4, prop.global_position)
		return {"hit": true, "pos": prop.global_position + Vector3.UP * 0.3}
	return {"hit": false, "pos": from + forward * 1.0 + Vector3.UP * 0.8}


## I16 (S21). Owner peer: `player` throws the villager it carries straight up (setting `friend_launch`).
func request_launch(player: Player) -> void:
	_send(&"_rpc_launch", [player.name])


## NET: server. Launches what `player` carries if it's a player; false when not allowed (setting, cooldown, hands).
func server_launch(player: Player) -> bool:
	if not GameSettings.enabled(&"friend_launch") or not player.can_control() or player.role != Enums.Role.VILLAGER:
		return false
	var interact := GameEvents.system(&"interact") as InteractManager
	if interact == null or interact.carried_kind(player.peer_id) != &"player":
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now < float(_launch_ready.get(player.peer_id, 0.0)):
		return false
	_launch_ready[player.peer_id] = now + tuning.launch_cooldown
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	interact.force_release(player.peer_id, fwd * tuning.launch_forward + Vector3.UP * tuning.launch_up)
	print("[Funky] %s launched a friend" % player.name)
	return true


@rpc("any_peer", "call_local", "reliable")
func _rpc_launch(player_name: StringName) -> void:
	var player := _authorized_player(player_name)
	if player:
		server_launch(player)


## Owner peer: `player` ran (or flew) into `prop`. The server applies a clamped impulse.
func request_kick(player: Player, prop: PhysicsProp, impulse: Vector3) -> void:
	_send(&"_rpc_kick", [player.name, prop.get_path(), impulse])


## Owner peer: `player`, flying, hit `other` at `vel`. The server knocks `other` over (or stuns a mage).
func request_hit(player: Player, other: Player, vel: Vector3) -> void:
	_send(&"_rpc_hit", [player.name, other.name, vel])


@rpc("any_peer", "call_local", "reliable")
func _rpc_kick(player_name: StringName, prop_path: NodePath, impulse: Vector3) -> void:
	var player := _authorized_player(player_name)
	var prop := get_node_or_null(prop_path) as PhysicsProp
	if player == null or prop == null or not impulse.is_finite():
		return
	if player.net_position().distance_to(prop.global_position) > prop.reach() + REACH_SLACK:
		return
	prop.last_pusher_id = player.peer_id
	prop.last_push_msec = Time.get_ticks_msec()
	prop.push(impulse.limit_length(tuning.max_kick), player.net_position().lerp(prop.global_position, 0.8))


@rpc("any_peer", "call_local", "reliable")
func _rpc_hit(player_name: StringName, other_name: StringName, vel: Vector3) -> void:
	var player := _authorized_player(player_name)
	var players := player.get_parent() if player else null
	var other := players.get_node_or_null(NodePath(other_name)) as Player if players else null
	if other == null or other == player or not other.is_alive or other.carried_by_id != 0 or not vel.is_finite():
		return
	if not player.is_flopping or player.net_position().distance_to(other.net_position()) > 1.2 + REACH_SLACK:
		return
	var speed := minf(vel.length(), tuning.throw_speed * 1.6)
	if speed < tuning.hit_flop_speed:
		return
	var dir := Vector3(vel.x, 0.0, vel.z).normalized()
	if other.role == Enums.Role.MAGE:
		var counter := GameEvents.system(&"counterplay")
		if counter and counter.has_method(&"request_stun"):
			counter.request_stun(other, tuning.hit_mage_stun, player.peer_id)
		other.apply_knockback(dir * speed * tuning.hit_push * 0.5)
	else:
		other.flop(tuning.hit_flop, dir * speed * tuning.hit_push + Vector3.UP * 2.5)
	print("[Funky] %s flew into %s at %.1f m/s" % [player.name, other.name, speed])


## Rolling barrels and flying crates knock villagers over (server only, cheap distance checks).
func _bowl_players() -> void:
	var props := get_tree().get_nodes_in_group(&"funky_prop")
	if props.is_empty():
		return
	var now := Time.get_ticks_msec()
	for node in props:
		var prop := node as PhysicsProp
		if prop == null or not prop.is_active() or prop.linear_velocity.length() < tuning.bowl_speed:
			continue
		for p_node in Players.all():
			var p := p_node as Player
			if not p.is_alive or p.is_flopping or p.carried_by_id != 0 or p.role == Enums.Role.MAGE:
				continue
			if now - int(_bowled.get(p.peer_id, 0)) < 1500:
				continue
			if p.peer_id == prop.last_pusher_id and now - prop.last_push_msec < 900:
				continue # your own kick doesn't bowl you over
			var offset := p.global_position + Vector3.UP * p.tuning.height * 0.5 - prop.global_position
			if offset.length() > prop.reach() * 0.75 + p.tuning.radius:
				continue
			_bowled[p.peer_id] = now
			var v := prop.linear_velocity
			p.flop(tuning.bowl_flop, Vector3(v.x, 0.0, v.z) * 0.7 + Vector3.UP * 3.0)
			print("[Funky] %s bowled over %s" % [prop.name, p.name])


func _nearest_prop(pos: Vector3, reach: float) -> PhysicsProp:
	var best: PhysicsProp = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group(&"funky_prop"):
		var prop := node as PhysicsProp
		if prop == null or not prop.is_active():
			continue
		var d := prop.global_position.distance_to(pos)
		if d < reach + prop.reach() * 0.5 and d < best_d:
			best_d = d
			best = prop
	return best


func _in_lobby() -> bool:
	var match_system := GameEvents.system(&"match")
	return match_system == null or match_system.phase == Enums.Phase.LOBBY


# NET: server. The RPC's sender must own the named player (bots belong to the host).
func _authorized_player(player_name: StringName) -> Player:
	if not Net.is_server(self):
		return null
	var main := GameEvents.system(&"main")
	var root: Node = main.get_node(^"Players") if main else null
	var player: Player = null
	if root:
		player = root.get_node_or_null(NodePath(player_name)) as Player
	else:
		for p in Players.all():
			if p.name == player_name:
				player = p
	if player == null or Net.sender_id(self) != player.get_multiplayer_authority():
		return null
	return player


func _send(method: StringName, args: Array) -> void:
	if Net.is_server(self):
		callv(method, args)
	elif Net.is_online(self):
		callv(&"rpc_id", [1, method] + args)


func _on_player_registered(peer_id: int, _name: String) -> void: # NET: server, late joiners
	if not Net.is_online(self) or Players.is_bot_id(peer_id):
		return
	for p in Players.all():
		if p.carried_by_id != 0:
			p.funk.send_carried_to(peer_id)
