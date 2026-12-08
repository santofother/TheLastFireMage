class_name HarborCannon
extends Node3D
## I20 human cannonball (S21). Owner: S21. Placed on the harbour wall in `town.tscn` (group `harbor_cannon`).
## Two villagers: one presses E to climb in (input locked inside the barrel), a second presses E to fire it the way
## they face (pitch `FunkyTuning.cannon_pitch_deg`). The cannonball flops through the air (no fall damage) and, like
## any flung body, stuns the Mage it hits. Cooldown `cannon_cooldown`. The Mage can't use it (v1).
## The passenger can climb back out with E or Space (FIX(S22): before, only the 15 s timeout let them out).
## Public API: `loaded_id` (every peer), `cooldown_left` (every peer), `fire_dir(gunner) -> Vector3`,
## `server_climb_out(peer_id)` (server).
## NET: server decides through the Interactable; state mirrored with `_rpc_state`. Setting `harbor_cannon`.

const EXIT_GRACE := 0.35 ## s after climbing in before E/Space climbs out (the same E press must not count)
## s after climbing out before anyone can climb in (on the host the same E press would put you straight back in)
const REENTRY_DELAY := 0.5
const EXIT_PROMPT := "E / Space · Climb out"

## Peer inside the barrel (0 = empty). Every peer.
var loaded_id := 0
## Seconds until it can be loaded again. Every peer (counts down locally).
var cooldown_left := 0.0
var _loaded_for := 0.0 # NET: server, seconds the current passenger has waited
var _seated_for := 0.0 # NET: passenger's peer, seconds since it got in (exit grace + prompt)
var _prompt_shown := false # NET: passenger's peer
var _barrel: Node3D


func _ready() -> void:
	_barrel = $Barrel
	var area := $Interactable as Interactable
	area.condition = _can_use
	area.prompt_provider = _prompt
	area.interacted.connect(_on_interacted)
	GameEvents.player_died.connect(func(id: int, _k: int, _c: StringName) -> void:
		if Net.is_server(self) and id == loaded_id:
			_release(false))
	NetworkManager.peer_left.connect(func(id: int) -> void:
		if Net.is_server(self) and id == loaded_id:
			_set_state(0, cooldown_left))
	NetworkManager.player_registered.connect(func(id: int, _n: String) -> void:
		if Net.is_server(self) and id != 1:
			_rpc_state.rpc_id(id, loaded_id, cooldown_left))
	GameEvents.phase_changed.connect(func(phase: int, _d: float) -> void:
		if Net.is_server(self) and (phase == Enums.Phase.ROLE_REVEAL or phase == Enums.Phase.LOBBY):
			_release(false)
			_set_state(0, 0.0))


func _tuning() -> FunkyTuning:
	var funky := GameEvents.system(&"funky") as FunkyManager
	return funky.tuning if funky else FunkyTuning.new()


func _physics_process(delta: float) -> void:
	cooldown_left = maxf(0.0, cooldown_left - delta)
	_tick_passenger(delta)
	if loaded_id != 0 and Net.is_server(self):
		_loaded_for += delta
		var p := Players.get_player(loaded_id) as Player
		if p and p.global_position.distance_to(_seat()) > 0.6:
			p.teleport(_seat())
		if _loaded_for > _tuning().cannon_max_wait:
			_release(false)


## NET: server only. Lets `peer_id` out of the barrel (not fired) if it is the passenger.
func server_climb_out(peer_id: int) -> void:
	if Net.is_server(self) and peer_id != 0 and peer_id == loaded_id:
		print("[Funky] %d climbed out of the cannon" % peer_id)
		_release(false)
		_set_state(0, REENTRY_DELAY)


# NET: passenger's own peer. The passenger's input is locked (Player clears it), so read the keys here.
func _tick_passenger(delta: float) -> void:
	var me := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	if loaded_id == 0 or loaded_id != me:
		_seated_for = 0.0
		if _prompt_shown:
			_prompt_shown = false
			GameEvents.interact_prompt_changed.emit("")
		return
	_seated_for += delta
	if _seated_for < EXIT_GRACE or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if not _prompt_shown:
		# WHY: the Interactor blanks the prompt while input is locked; it only re-emits on change, so this sticks.
		_prompt_shown = true
		GameEvents.interact_prompt_changed.emit(EXIT_PROMPT)
	if Input.is_action_just_pressed(&"interact") or Input.is_action_just_pressed(&"jump"):
		if Net.is_server(self):
			server_climb_out(me)
		else:
			_rpc_climb_out.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_climb_out() -> void:
	server_climb_out(Net.sender_id(self))


## World direction a shot from `gunner` takes (their facing, pitched up).
func fire_dir(gunner: Node3D) -> Vector3:
	var fwd := -gunner.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else -global_basis.z
	var pitch := deg_to_rad(_tuning().cannon_pitch_deg)
	return (fwd * cos(pitch) + Vector3.UP * sin(pitch)).normalized()


func _seat() -> Vector3:
	return global_position + Vector3.UP * 0.9


func _can_use(player: Node) -> bool:
	if not GameSettings.enabled(&"harbor_cannon") or player.role != Enums.Role.VILLAGER or not player.is_alive:
		return false
	if loaded_id == 0:
		return cooldown_left <= 0.0
	return player.peer_id != loaded_id


func _prompt(player: Node) -> String:
	if loaded_id == 0:
		return "Climb into the cannon"
	return "FIRE THE CANNON" if player.peer_id != loaded_id else ""


func _on_interacted(player: Node) -> void: # NET: server only
	if not _can_use(player):
		return
	if loaded_id == 0:
		var interact := GameEvents.system(&"interact") as InteractManager
		if interact and interact.carried_kind(player.peer_id) != &"":
			interact.force_release(player.peer_id)
		_loaded_for = 0.0
		player.teleport(_seat())
		player.set_input_lock(&"cannon", true)
		print("[Funky] %s climbed into the cannon" % player.name)
		_set_state(player.peer_id, 0.0)
	else:
		var dir := fire_dir(player)
		_aim(dir)
		print("[Funky] %s fired the cannon with %d" % [player.name, loaded_id])
		Net.broadcast(self, &"_rpc_boom", [dir])
		_release(true, dir)


## NET: server. Lets the passenger out; `fire` launches them along `dir`.
func _release(fire: bool, dir := Vector3.ZERO) -> void:
	var p := Players.get_player(loaded_id) as Player
	if p:
		p.set_input_lock(&"cannon", false)
		if fire:
			var t := _tuning()
			p.teleport(_seat() + dir * 1.2)
			p.flop(t.cannon_flop, dir * t.cannon_speed) # cannon_speed follows the launch_height setting
	if loaded_id != 0:
		_set_state(0, _tuning().cannon_cooldown if fire else 0.0)


func _set_state(id: int, cooldown: float) -> void:
	Net.broadcast(self, &"_rpc_state", [id, cooldown])


func _aim(dir: Vector3) -> void:
	if _barrel:
		_barrel.look_at(_barrel.global_position + dir, Vector3.UP)


@rpc("authority", "call_local", "reliable")
func _rpc_state(id: int, cooldown: float) -> void:
	loaded_id = id
	cooldown_left = cooldown


@rpc("authority", "call_local", "reliable")
func _rpc_boom(dir: Vector3) -> void:
	_aim(dir)
	Sfx.play_3d(&"cannon_boom", global_position + Vector3.UP, &"SFX", 60.0)
