class_name Seagull
extends CharacterBody3D
## I07 seagull spectator body (S21). Owner: S21. Spawned by SpectatorManager's `Seagulls` spawner (server), one per
## dead player who picked seagull view. Group `seagulls`. Everyone sees every seagull.
## Controls (owner, while it is the local view): WASD fly · mouse look · Space up · Ctrl/C down · Shift fast ·
## LMB squawk · E grab/drop a chicken (or steal one a villager carries) · RMB poop on the Mage (blur + stun).
## Public API: `peer_id`, `carrying` (chicken name or &""), `poop_ready_in` (owner), `server_grab()`,
## `server_poop() -> bool`, `server_squawk()`, `camera`, `net_position()` (newest received, for server checks).
## NET: owner peer has authority and moves it (Sync 20 Hz: `net_state`; the others smooth it). Actions are RPCs to the server,
## which validates the sender and acts (stuns only through `CounterplayManager.request_stun`).

const GRAB_HEIGHT := 0.6

## Owning (dead) player's peer id. Set by the spawn function on every peer.
var peer_id := 0
## Name of the chicken this gull holds (&"" = none). Server decides; mirrored to every peer.
var carrying: StringName = &""
## Owner: seconds until the next poop (from the server's answer).
var poop_ready_in := 0.0
## S24, synced: [owner clock s, x, y, z, yaw].
var net_state := PackedFloat32Array():
	set = _set_net_state
var _motion := SnapshotBuffer.new() # other peers: received positions
var _smooth := TickSmoother.new() # own gull: the drawn bird between physics ticks
@onready var camera: Camera3D = $CameraRig/Camera
var _yaw := 0.0
var _pitch := -0.35
var _flap := 0.0
var _last_squawk := 0.0 # server
var _next_poop := {} # server: msec when this gull may poop again (one entry)


func _ready() -> void:
	add_to_group(&"seagulls")
	_yaw = rotation.y
	if is_multiplayer_authority():
		set_physics_process(true)


func _tuning() -> SpectatorTuning:
	var sm := GameEvents.system(&"spectator") as SpectatorManager
	return sm.tuning if sm else load("res://game/spectator/tuning_spectator.tres") as SpectatorTuning


## True when this is the local player's own seagull and it is the active view.
func is_local_view() -> bool:
	return multiplayer.has_multiplayer_peer() and is_multiplayer_authority() and camera.current


func _unhandled_input(event: InputEvent) -> void:
	if not is_local_view() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var s := _tuning().mouse_sensitivity
		_yaw -= event.relative.x * s
		_pitch = clampf(_pitch - event.relative.y * s, -1.3, 0.6)
	elif event.is_action_pressed(&"primary"):
		_send(&"_rpc_squawk")
	elif event.is_action_pressed(&"interact"):
		_send(&"_rpc_grab")
	elif event.is_action_pressed(&"ability_1") and event is InputEventMouseButton:
		_send(&"_rpc_poop")


func _physics_process(delta: float) -> void:
	_flap += delta * (9.0 if velocity.length() > 1.0 else 4.0)
	var wings := get_node_or_null(^"Model/Wings") as Node3D
	if wings:
		wings.rotation.z = sin(_flap) * 0.35
	poop_ready_in = maxf(0.0, poop_ready_in - delta)
	if not is_multiplayer_authority():
		if _motion.sample():
			position = _motion.position
			rotation = Vector3(0.0, _motion.yaw, 0.0)
		return
	var t := _tuning()
	var want := Vector3.ZERO
	if is_local_view() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var dir := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		want = Basis(Vector3.UP, _yaw) * Vector3(dir.x, 0.0, dir.y)
		if Input.is_action_pressed(&"jump"):
			want.y += 1.0
		if Input.is_action_pressed(&"crouch"):
			want.y -= 1.0
		var speed := t.gull_fast_speed if Input.is_action_pressed(&"sprint") else t.gull_speed
		want = want.limit_length(1.0) * speed
	velocity = velocity.lerp(want, clampf(delta * 4.0, 0.0, 1.0))
	move_and_slide()
	global_position.y = clampf(global_position.y, t.gull_min_height, t.gull_max_height)
	rotation = Vector3(0.0, _yaw, 0.0)
	net_state = PackedFloat32Array([Time.get_ticks_usec() / 1000000.0, position.x, position.y, position.z, _yaw])
	_smooth.tick(global_position)
	_place_camera()


# S25: look and glide every drawn frame for the player flying this gull. The body itself stays put between ticks.
func _process(_delta: float) -> void:
	if not is_local_view():
		return
	_place_camera()
	var shift := _smooth.offset()
	($CameraRig as Node3D).position = global_basis.inverse() * shift
	($Model as Node3D).position = global_basis.inverse() * shift


func _set_net_state(v: PackedFloat32Array) -> void: # NET: Sync calls it on the other peers
	net_state = v
	if v.size() >= 5 and is_inside_tree() and not is_multiplayer_authority():
		_motion.push(v[0], Vector3(v[1], v[2], v[3]), v[4])


## Where this gull really is by the newest data, without the smoothing delay.
func net_position() -> Vector3:
	return global_position if is_multiplayer_authority() or _motion.is_empty() else _motion.newest_position()


func _place_camera() -> void:
	var rig := $CameraRig as Node3D
	rig.global_rotation = Vector3(_pitch, _yaw, 0.0)


func _send(method: StringName) -> void:
	if Net.is_server(self):
		call(method)
	else:
		rpc_id(1, method)


## NET: server -> every peer, just before the server frees this gull: stop syncing (owner) and hide it.
@rpc("any_peer", "call_local", "reliable")
func _rpc_retire() -> void:
	var sender := multiplayer.get_remote_sender_id()
	if sender != 1 and sender != 0:
		return
	set_meta(&"retiring", true) # SpectatorManager.seagull_of() skips it from now on
	visible = false
	set_physics_process(false)
	var sync := get_node_or_null(^"Sync") as MultiplayerSynchronizer
	if sync:
		sync.public_visibility = false


func _from_owner() -> bool:
	return Net.is_server(self) and Net.sender_id(self) == get_multiplayer_authority()


# ------------------------------------------------------------------ server actions

@rpc("any_peer", "call_remote", "reliable")
func _rpc_squawk() -> void:
	if _from_owner():
		server_squawk()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_grab() -> void:
	if _from_owner():
		server_grab()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_poop() -> void:
	if _from_owner():
		server_poop()


## NET: server. Squawk (rate-limited); everyone hears it.
func server_squawk() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_squawk < _tuning().squawk_cooldown:
		return
	_last_squawk = now
	Net.broadcast(self, &"_rpc_squawk_fx", [])


## NET: server. Drops the held chicken, else picks up the nearest free chicken, else steals one from a villager.
func server_grab() -> void:
	var t := _tuning()
	var held := _held()
	if held:
		held.server_gull_drop(net_position() - Vector3.UP * GRAB_HEIGHT)
		_set_carrying(&"")
		return
	var best: Chicken = null
	var best_d := t.gull_grab_radius
	for c in get_tree().get_nodes_in_group(&"chickens"):
		var ch := c as Chicken
		if ch == null or not ch.health.is_alive or ch.is_hidden or ch.gull_id != 0:
			continue
		var d := ch.global_position.distance_to(net_position())
		if d <= best_d and (ch.carrier_id == 0 or _may_steal_from(ch.carrier_id)):
			best = ch
			best_d = d
	if best == null:
		return
	if best.carrier_id != 0:
		var interact := GameEvents.system(&"interact") as InteractManager
		print("[Spectator] seagull %d stole %s from %d" % [peer_id, best.name, best.carrier_id])
		if interact:
			interact.force_release(best.carrier_id)
	best.server_gull_grab(peer_id)
	_set_carrying(best.name)


func _may_steal_from(carrier: int) -> bool:
	var p := Players.get_player(carrier) as Player
	return p != null and p.role == Enums.Role.VILLAGER


func _held() -> Chicken:
	if carrying == &"":
		return null
	for c in get_tree().get_nodes_in_group(&"chickens"):
		if c.name == carrying and c is Chicken and (c as Chicken).gull_id == peer_id:
			return c
	return null


## NET: server. Poops on a Mage below (within `gull_poop_radius` sideways, 1..`gull_poop_height` m below):
## blur on the Mage's screen + `gull_poop_stun` through counterplay. Cooldown `poop_cooldown`. True if it hit.
func server_poop() -> bool:
	var t := _tuning()
	var now := Time.get_ticks_msec()
	if now < int(_next_poop.get(0, 0)):
		return false
	var target: Player = null
	var from := net_position()
	for node in Players.alive_with_role(Enums.Role.MAGE):
		var p := node as Player
		var flat := Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length()
		var dy := from.y - p.global_position.y
		if flat <= t.gull_poop_radius and dy >= 1.0 and dy <= t.gull_poop_height:
			target = p
	_next_poop[0] = now + int(t.poop_cooldown * 1000.0)
	if get_multiplayer_authority() == 1:
		_rpc_poop_state(t.poop_cooldown)
	else:
		_rpc_poop_state.rpc_id(get_multiplayer_authority(), t.poop_cooldown)
	if target == null:
		Net.broadcast(self, &"_rpc_poop_fx", [global_position + Vector3.DOWN * 3.0, false])
		return false
	var counter := GameEvents.system(&"counterplay") as CounterplayManager
	if counter:
		counter.request_stun(target, t.gull_poop_stun, peer_id)
	Net.broadcast(self, &"_rpc_poop_fx", [target.global_position + Vector3.UP * target.tuning.height, true])
	if target.get_multiplayer_authority() == 1:
		_rpc_splat(t.gull_poop_blur)
	else:
		_rpc_splat.rpc_id(target.get_multiplayer_authority(), t.gull_poop_blur)
	print("[Spectator] seagull %d pooped on the Mage %d" % [peer_id, target.peer_id])
	return true


func _set_carrying(chicken_name: StringName) -> void:
	Net.broadcast(self, &"_rpc_carrying", [String(chicken_name)])


@rpc("authority", "call_local", "reliable")
func _rpc_carrying(chicken_name: String) -> void:
	carrying = StringName(chicken_name)


# ------------------------------------------------------------------ fx (every peer / target)

@rpc("any_peer", "call_local", "reliable")
func _rpc_squawk_fx() -> void:
	if Net.from_server(self):
		Sfx.play_3d(&"seagull_squawk", global_position, &"SFX", 40.0)


@rpc("any_peer", "call_local", "reliable")
func _rpc_poop_fx(pos: Vector3, hit: bool) -> void:
	if Net.from_server(self) and hit:
		Sfx.play_3d(&"seagull_poop", pos, &"SFX", 20.0)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_poop_state(cooldown: float) -> void:
	if Net.from_server(self) or Net.is_server(self):
		poop_ready_in = cooldown


@rpc("any_peer", "call_remote", "reliable")
func _rpc_splat(seconds: float) -> void:
	if not (Net.from_server(self) or Net.is_server(self)):
		return
	var hud := GameEvents.system(&"hud")
	if hud and hud.has_method(&"splat"):
		hud.call(&"splat", seconds)
