class_name PlayerFunk
extends Node
## One player's funky physics: being grabbed and carried, thrown, flopping (ragdoll), slips, bounces and
## kicking props. Owner: funky-physics. Child "Funk" of Player (player.tscn); Player reaches it as `funk`.
## NET:
## - The server decides grabs/throws (InteractManager calls Player's Carryable methods, which land here)
##   and broadcasts `_rpc_carried` / `_rpc_released` so every peer agrees on `Player.carried_by_id`.
## - The owning peer moves the body while carried (glued to the carrier's hands) or flopping (ballistic
##   slide), and owns `Player.is_flopping` (synced by Player/Sync).
## - Every peer runs the RagdollRig visuals from those flags.
## Public API: `begin_flop(seconds, impulse, voluntary)` (owner), `carry_point(carrier)`, `ragdoll()`,
## `grab_area` (the "Grab" Interactable), `send_carried_to(peer_id)` (server, late joiners),
## `death_ragdoll_on()` (S21b: the dead body is a ragdoll; tests).
## S21b (I17, setting `death_ragdoll`): every peer turns a dead player's body into a ragdoll, knocked away from
## the killer, hips pinned just above the capsule's feet; it freezes once settled and blends back on revive/reset.

const HELD_GAP := 0.05 ## TUNE(S17): m between the carrier's capsule and a held player's capsule
const DEAD_HIPS := 0.14 ## TUNE(S21b): m above the feet the hips of a dead body are pulled to (lying down)
const DEATH_KICK := 3.0 ## TUNE(S21b): m/s the body is knocked away from the killer
const DEATH_POP := 1.6 ## TUNE(S21b): m/s upward when the body goes limp
const DEATH_SETTLE := 3.5 ## TUNE(S21b): s after death before the corpse freezes in place

var _player: Player
## The Interactable other players press E on to pick this player up.
var grab_area: Interactable

var _rigs := {} # Skeleton3D -> RagdollRig
var _rig: RagdollRig
var _flop_left := 0.0 # owner
var _min_flop_left := 0.0
var _voluntary := false
var _struggles := 0
var _escape_sent := false
var _hits := {} # owner: peer ids already knocked over during this flight
var _kicked := {} # owner: prop instance id -> msec
var _jump := false # owner: captured before Player clears input while it can't control
var _flop_key := false
var _look := Vector2.ZERO
var _saved_layer := 0
var _saved_mask := 0
var _last_pos := Vector3.ZERO
var _seen_velocity := Vector3.ZERO
var _death_kick := Vector3.ZERO # all peers: velocity added when the dead body goes limp
var _dead_for := 0.0


func _ready() -> void:
	_player = get_parent() as Player
	_saved_layer = _player.collision_layer
	_saved_mask = _player.collision_mask
	_last_pos = _player.global_position
	grab_area = Interactable.new()
	grab_area.name = "GrabArea"
	grab_area.collision_layer = 8 # layer 4 "interact"
	grab_area.collision_mask = 0
	grab_area.kind = &"player"
	grab_area.max_distance = 1.8
	grab_area.condition = func(who: Node) -> bool:
		var funky := GameEvents.system(&"funky") as FunkyManager
		return funky != null and funky.can_grab(who, _player)
	grab_area.prompt_provider = func(_who: Node) -> String:
		return ("Grab %s (stunned!)" if _player.role == Enums.Role.MAGE else "Grab %s") % _player.display_name
	_player.add_child.call_deferred(grab_area)
	_player.died.connect(_on_died)


func _tuning() -> FunkyTuning:
	var funky := GameEvents.system(&"funky") as FunkyManager
	return funky.tuning if funky else _fallback_tuning()


static var _fallback: FunkyTuning
static func _fallback_tuning() -> FunkyTuning:
	if _fallback == null:
		_fallback = load("res://game/funky/tuning_funky.tres").duplicate() as FunkyTuning
	return _fallback


# ------------------------------------------------------------------ Carryable (server, via Player)

func can_be_carried() -> bool:
	return _player.is_alive and _player.carried_by_id == 0


## NET: server, right after `_rpc_carried` ran (InteractManager applies it as the carrier's "carry" slow).
func carry_speed_multiplier() -> float:
	var carrier := Players.get_player(_player.carried_by_id) as Player
	if carrier and carrier.role == Enums.Role.MAGE:
		return _tuning().mage_carry_speed
	return _tuning().carry_speed_mage if _player.role == Enums.Role.MAGE else _tuning().carry_speed_villager


## NET: server. Speed along the (validated) aim for a throw; the mage throws harder.
func throw_impulse(aim: Vector3) -> Vector3:
	var t := _tuning()
	var carrier := Players.get_player(_player.carried_by_id) as Player
	var bonus := t.mage_throw_bonus if carrier and carrier.role == Enums.Role.MAGE else 1.0
	return aim * t.throw_speed * bonus + Vector3.UP * t.throw_lift


func server_picked_up(carrier: Node) -> void:
	Net.broadcast(self, &"_rpc_carried", [carrier.peer_id])
	print("[Funky] %s picked up %s" % [carrier.name, _player.name])


func server_dropped(pos: Vector3, impulse: Vector3) -> void:
	Net.broadcast(self, &"_rpc_released", [pos, impulse])
	print("[Funky] %s released (%s)" % [_player.name, "thrown" if impulse.length() > 0.5 else "dropped"])


## NET: server. Tells a late joiner who is holding this player.
func send_carried_to(peer_id: int) -> void:
	_rpc_carried.rpc_id(peer_id, _player.carried_by_id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_carried(carrier_id: int) -> void:
	if not Net.from_server(self):
		return
	_player.carried_by_id = carrier_id
	_player.collision_layer = 0 # held bodies don't block the carrier or anyone else
	_player.collision_mask = 0
	_struggles = 0
	_escape_sent = false
	if _player.is_multiplayer_authority():
		_player.is_flopping = false
		_flop_left = 0.0
		_player.velocity = Vector3.ZERO


@rpc("any_peer", "call_local", "reliable")
func _rpc_released(pos: Vector3, impulse: Vector3) -> void:
	if not Net.from_server(self):
		return
	var was_carried := _player.carried_by_id != 0
	_player.carried_by_id = 0
	_restore_collision()
	var feet := pos - Vector3.UP * pelvis_height() if was_carried else pos
	if not _player.is_multiplayer_authority():
		_player._snaps.clear() # don't slide back toward the hand position
		_player.global_position = feet
		return
	_player.global_position = feet
	_player._reset_movement()
	if impulse.length() > 0.5:
		begin_flop(_tuning().flung_flop, impulse)


func _restore_collision() -> void:
	if _player.is_alive:
		_player.collision_layer = _saved_layer
	_player.collision_mask = _saved_mask


# ------------------------------------------------------------------ owner movement

## Called by Player._read_input before it clears input for players who can't act. Keeps the presses
## a held or flopped player still uses (wriggle, get up, look around).
func capture_input(input: PlayerInput) -> void:
	_jump = input.jump_pressed
	_flop_key = input.flop_pressed
	_look = input.look_delta


## NET: owner. Movement while held or flopping. Returns true when it moved the body this tick
## (Player then skips its normal movement).
func owner_step(delta: float) -> bool:
	if _player.carried_by_id != 0:
		_tick_carried(delta)
		return true
	if not _player.is_flopping and _flop_key and _player.can_control() and _player.air_tuck_lift <= 0.0:
		begin_flop(0.0, -_player.global_basis.z * 1.5 + Vector3.UP * 1.5, true)
	if _player.is_flopping:
		_tick_flop(delta)
		return true
	return false


## NET: owner. Go limp for at least `seconds` (counted on the floor) with `impulse` added to velocity.
## Voluntary flops last until the player presses Jump or the flop key again.
func begin_flop(seconds: float, impulse: Vector3, voluntary := false) -> void:
	if not _player.is_multiplayer_authority() or _player.carried_by_id != 0 or not _player.is_alive:
		return
	if _player.health.is_downed:
		return
	if not _player.is_flopping:
		_hits.clear()
		_voluntary = voluntary
		_min_flop_left = _tuning().self_flop_min if voluntary else 0.0
	elif not voluntary:
		_voluntary = false
	_player.is_flopping = true
	_player.is_crouching = false
	_player.is_sprinting = false
	_player.is_mantling = false
	_player._update_stance()
	_flop_left = maxf(_flop_left, seconds)
	_player.velocity += impulse


## NET: owner, from bouncers. Launches the player straight up (no fall damage from the bounce).
func bounce(speed: float) -> void:
	if not _player.is_multiplayer_authority() or _player.carried_by_id != 0:
		return
	# WHY: through _knockback, which Player adds after its "grounded: no upward speed" clamp, so walking or
	# landing onto a pad both launch.
	_player.velocity.y = 0.0
	_player._knockback.y = speed
	_player.fall_immune = true # landing from a bounce never counts as a fall


func _tick_carried(_delta: float) -> void:
	_apply_look()
	var carrier := Players.get_player(_player.carried_by_id) as Player
	if carrier == null:
		return
	_player.global_position = carry_point(carrier) - Vector3.UP * pelvis_height()
	_player.velocity = Vector3.ZERO
	_player.is_airborne = true
	if _escape_sent:
		return
	if _jump:
		_struggles += 1
	var mage_free := _player.role == Enums.Role.MAGE and _player.stun_time_left() <= 0.0
	if _struggles >= _tuning().struggle_presses or mage_free:
		_escape_sent = true
		if Net.is_server(self):
			_rpc_escape()
		else:
			_rpc_escape.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_escape() -> void:
	if not Net.is_server(self) or Net.sender_id(self) != _player.get_multiplayer_authority():
		return
	var interact := GameEvents.system(&"interact") as InteractManager
	if interact == null or _player.carried_by_id == 0:
		return
	var carrier := Players.get_player(_player.carried_by_id) as Player
	var back := carrier.global_basis.z if carrier else Vector3.ZERO
	print("[Funky] %s wriggled free" % _player.name)
	interact.force_release(_player.carried_by_id, back * 1.5 + Vector3.UP * _tuning().escape_hop)


func _tick_flop(delta: float) -> void:
	_apply_look()
	var t := _tuning()
	var grounded := _player.is_on_floor()
	if grounded:
		var planar := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
		planar = planar.move_toward(Vector3.ZERO, t.flop_friction * delta)
		# WHY: no "grounded: no upward speed" clamp here. A launch (throw, slap, bounce) starts on the floor,
		# and is_on_floor() is stale right after a carry (no move_and_slide while held).
		_player.velocity = Vector3(planar.x, _player.velocity.y, planar.z)
	else:
		_player.velocity += _player.get_gravity() * delta
	_player.velocity += _player._knockback
	_player._knockback = Vector3.ZERO
	var approach := _player.velocity
	_player.move_and_slide()
	_player.is_airborne = not _player.is_on_floor()
	after_move(approach, true)
	if _player.global_position.y < _player.tuning.void_height:
		_player.global_position = Vector3(0.0, _player.tuning.respawn_height, 0.0)
		_end_flop()
		return
	_min_flop_left = maxf(0.0, _min_flop_left - delta)
	if _player.is_on_floor():
		_flop_left = maxf(0.0, _flop_left - delta)
	var resting := _player.is_on_floor() and Vector2(_player.velocity.x, _player.velocity.z).length() < 1.0
	if _voluntary:
		if _min_flop_left <= 0.0 and (_jump or _flop_key) and resting:
			_end_flop()
	elif _flop_left <= 0.0 and resting:
		_end_flop()


func _end_flop() -> void:
	_player.is_flopping = false
	_flop_left = 0.0
	_voluntary = false
	_player._reset_movement() # also resets the fall peak, so flops never deal fall damage


func _apply_look() -> void:
	_player.rotate_y(-_look.x)
	_player.camera_rig.rotation.x = clampf(_player.camera_rig.rotation.x - _look.y,
		_player.tuning.pitch_min, _player.tuning.pitch_max)


## NET: owner. After any move: kick props we ran into; while flying, knock over players we hit.
func after_move(approach: Vector3, flying: bool) -> void:
	var funky := GameEvents.system(&"funky") as FunkyManager
	if funky == null:
		return
	var now := Time.get_ticks_msec()
	for i in _player.get_slide_collision_count():
		var hit := _player.get_slide_collision(i)
		var other := hit.get_collider()
		if other is PhysicsProp:
			var into := -approach.dot(hit.get_normal())
			if into < 0.6 or now - int(_kicked.get(other.get_instance_id(), 0)) < 180:
				continue
			_kicked[other.get_instance_id()] = now
			var dir := Vector3(-hit.get_normal().x, 0.0, -hit.get_normal().z).normalized()
			var scale := funky.tuning.flung_kick_scale if flying else funky.tuning.kick_scale
			funky.request_kick(_player, other, (dir + Vector3.UP * 0.35) * into * scale * (other as PhysicsProp).kick_mass())
		elif flying and other is Player and not _hits.has(other.peer_id):
			if approach.length() >= funky.tuning.hit_flop_speed:
				_hits[other.peer_id] = true
				funky.request_hit(_player, other, approach)


# ------------------------------------------------------------------ every peer

## Where a held player's hips go: just above the carrier's hands.
func carry_point(carrier: Player) -> Vector3:
	var point := carrier.carry_socket.global_position + Vector3.UP * _tuning().carry_lift
	# FIX(S17, Claude): P1 "held things phase through the body". The hands are ~0.35 m ahead, so a held body
	# (0.3 m capsule) sat half inside the carrier. Push it out until the two capsules just clear.
	var body := carrier.visual_position() # FIX(S25, Claude): the hands follow the drawn body between ticks
	var forward := point - body
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = -carrier.global_basis.z
	forward = forward.normalized()
	var need := carrier.tuning.radius + _player.tuning.radius + HELD_GAP
	var ahead := (point - body).dot(forward)
	if ahead < need:
		point += forward * (need - ahead)
	return point


## NET: remote peers. Glues a held player to the carrier's hands as this peer sees them.
## Returns true when it placed the body (Player skips snapshot interpolation).
func place_remote() -> bool:
	if _player.carried_by_id == 0:
		return false
	var carrier := Players.get_player(_player.carried_by_id) as Player
	if carrier == null:
		return false
	_player.global_position = carry_point(carrier) - Vector3.UP * pelvis_height()
	return true


## Hips height above the feet for the visible rig.
func pelvis_height() -> float:
	return 0.5 if _player.role == Enums.Role.MAGE else 0.36


## The rig on the visible model (built lazily), or null.
func ragdoll() -> RagdollRig:
	var visual := _player.get_node(^"MageVisual") as Node3D
	if not visual.visible:
		visual = _player.get_node(^"VillagerVisual") as Node3D
	var sk := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if sk == null:
		return null
	if not _rigs.has(sk):
		var rig := RagdollRig.new()
		rig.name = "Ragdoll"
		sk.add_child(rig)
		_rigs[sk] = rig
	return _rigs[sk]


## True while this dead body is a ragdoll (S21b).
func death_ragdoll_on() -> bool:
	return not _player.is_alive and _rig != null and _rig.is_running()


# NET: all peers (Health.died fires everywhere). Knock the body away from the killer when it goes limp.
func _on_died(killer_id: int, _cause: StringName) -> void:
	_dead_for = 0.0
	var killer := Players.get_player(killer_id) as Node3D if killer_id > 0 else null
	var away := Vector3.ZERO
	if killer and killer != _player:
		away = _player.global_position - killer.global_position
		away.y = 0.0
	if away.length() < 0.01:
		away = -_player.global_basis.z.rotated(Vector3.UP, randf_range(-0.6, 0.6)) # fall forward-ish
	_death_kick = away.normalized() * DEATH_KICK + Vector3.UP * DEATH_POP


func _physics_process(delta: float) -> void:
	var moved := _player.global_position - _last_pos
	_last_pos = _player.global_position
	_seen_velocity = moved / maxf(delta, 0.001) if moved.length() < 2.0 else Vector3.ZERO
	if Net.is_server(self):
		_server_check_carry()
	if _player.fall_immune and _player.is_multiplayer_authority() and _player.is_on_floor() and _player.velocity.y <= 0.0:
		_player.fall_immune = false
	var dead := not _player.is_alive and GameSettings.enabled(&"death_ragdoll")
	var want := dead or (_player.is_alive and (_player.is_flopping or _player.carried_by_id != 0))
	if want:
		var rig := ragdoll()
		if rig != _rig and _rig != null:
			_rig.stop()
		_rig = rig
		if _rig and not _rig.is_running():
			var vel := _player.velocity if _player.is_multiplayer_authority() else _seen_velocity
			_rig.start(vel + (_death_kick if dead else Vector3.ZERO))
		if _rig:
			_rig.drive(_player.global_position + Vector3.UP * (DEAD_HIPS if dead else pelvis_height()), delta)
		if dead:
			_dead_for += delta
			if _dead_for >= DEATH_SETTLE and _rig:
				_rig.settle()
	elif _rig and _rig.is_running():
		_rig.drive(_player.global_position + Vector3.UP * pelvis_height(), delta)
		_rig.stop()


# NET: server. InteractManager forgets a carry when the held player dies (and on some edge cases) without
# calling on_dropped; release the body here so it never stays glued to the carrier.
func _server_check_carry() -> void:
	if _player.carried_by_id == 0:
		return
	var interact := GameEvents.system(&"interact") as InteractManager
	if interact == null or interact.carrier_of(_player) == 0:
		server_dropped(_player.global_position + Vector3.UP * pelvis_height(), Vector3.ZERO)
