class_name FunkyAbilities
extends Node3D
## Slap: villagers (and lobby players) press F to slap whoever is in front of them. Owner: funky-physics.
## Ability scene root "Funky", added under Player/Abilities for every role (see RoleScenes). The mage
## keeps F for Fire Wave, so its slap is off. Flop (X) lives in PlayerFunk, because it works while held.
## NET: owner reads `player.input.ability_2_pressed` and asks the server; the server picks the target,
## applies the shove through Player hooks (FunkyManager.server_slap) and broadcasts the swing to everyone.
## S21: also reads Jump (launch a carried villager, I16) and Q/RMB (chicken hat, I22) while carrying.
## Public API: `cooldown_left() -> float` (owner/server), signal `slapped(hit: bool)` on every peer.

## Every peer: this player swung (hit = something got slapped).
signal slapped(hit: bool)

var _player: Player
var _cooldown := 0.0
var _pose: SlapPose


func _ready() -> void:
	_player = get_parent().get_parent() as Player


func cooldown_left() -> float:
	return _cooldown


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if _player == null or not _player.is_multiplayer_authority() or _player.role == Enums.Role.MAGE:
		return
	_extra_inputs() # FIX(S21, Claude): I16 launch + I22 chicken hat ride on the carrier's own keys
	if _player.input.ability_2_pressed and _player.can_control() and _cooldown <= 0.0:
		var interact := GameEvents.system(&"interact") as InteractManager
		if interact and interact.carried_kind(_player.peer_id) != &"":
			return # hands are full
		_cooldown = _funky_tuning().slap_cooldown if _funky_tuning() else 1.0
		var aim := -_player.camera_rig.global_basis.z
		if Net.is_server(self):
			_rpc_slap(aim)
		else:
			_rpc_slap.rpc_id(1, aim)


## S21: Jump while carrying a villager = launch them (I16). Q/RMB while carrying a chicken = hat on (I22).
func _extra_inputs() -> void:
	if not _player.can_control():
		return
	var interact := GameEvents.system(&"interact") as InteractManager
	var kind := interact.carried_kind(_player.peer_id) if interact else &""
	if kind == &"player" and _player.input.jump_pressed and GameSettings.enabled(&"friend_launch"):
		(GameEvents.system(&"funky") as FunkyManager).request_launch(_player)
	elif kind == &"chicken" and _player.input.ability_1_pressed and GameSettings.enabled(&"chicken_hat"):
		var chickens := GameEvents.system(&"chickens") as ChickenManager
		if chickens:
			chickens.request_hat(_player)


func _funky_tuning() -> FunkyTuning:
	var funky := GameEvents.system(&"funky") as FunkyManager
	return funky.tuning if funky else null


@rpc("any_peer", "call_local", "reliable")
func _rpc_slap(aim: Vector3) -> void:
	if not Net.is_server(self) or Net.sender_id(self) != _player.get_multiplayer_authority():
		return
	var funky := GameEvents.system(&"funky") as FunkyManager
	if funky == null or not _player.can_control() or _player.role == Enums.Role.MAGE or not aim.is_finite():
		return
	if Net.sender_id(self) != 1 and _cooldown > 0.05: # the owner already counted down its own cooldown
		return
	_cooldown = funky.tuning.slap_cooldown
	var result := funky.server_slap(_player, aim)
	Net.broadcast(self, &"_rpc_slap_fx", [result.hit, result.pos])


# NET: every peer. Arm swing, "SLAP!" pop and sound.
@rpc("authority", "call_local", "reliable")
func _rpc_slap_fx(hit: bool, pos: Vector3) -> void:
	slapped.emit(hit)
	_swing()
	Sfx.play_3d(&"knife_swing", _player.global_position + Vector3.UP * 0.6, &"SFX", 0.0, -4.0, 1.5)
	if hit:
		Sfx.play_3d(&"hit_flesh", pos, &"SFX", 0.0, 0.0, 1.6)
		SlapPop.spawn(get_tree().current_scene if get_tree().current_scene else get_tree().root, pos)


func _swing() -> void:
	var visual := _player.get_node(^"VillagerVisual") as Node3D
	var sk := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return
	if _pose == null or not is_instance_valid(_pose) or _pose.get_skeleton() != sk:
		_pose = SlapPose.new()
		sk.add_child(_pose)
	sk.move_child(_pose, -1)
	_pose.play()
