class_name Emotes
extends Node
## Emotes: hold B for the wheel, flick the mouse at a slice, let go to play it. Owner: S20.
## Ability scene root "Emotes", added under Player/Abilities for every role except spectators (RoleScenes).
## NET: the owning peer starts and stops emotes and broadcasts them (`_rpc_emote`, owner-checked). Every peer
## animates locally with an EmotePose on the visible skeleton. Purely cosmetic, so the server checks nothing.
##
## Public API:
## - `play(id) -> bool` (owner: the local human or a bot's authority): start `EmoteDefs.Id` on every peer.
## - `stop()` (owner): end the current emote on every peer.
## - `can_emote() -> bool`, `current` (id or -1, every peer), `time_left()`, `pose` (EmotePose or null).
## - `wheel`: the EmoteWheel, only on the local human's player.
## - `camera`: the EmoteCamera front view, only on the local human's player (tests may set one on a bot).
## - `toggle_camera()`: what the Z key does.
## - signals `emote_started(id)`, `emote_stopped` (every peer).
## Owner cancels on: attack/ability/interact/drop/flop presses, mantling, or losing control (stun, carry,
## flop, death). Moving does not cancel: full-body emotes just fade their legs out (EmotePose).
## Front view (EmoteCamera): Z flips it any time (`toggle_camera`). With the menu setting on, emoting while
## standing still swings it to your front and moving, jumping or the emote ending swings it back.

## Every peer: an emote started on this player.
signal emote_started(id: int)
## Every peer: the emote ended (timed out or cancelled).
signal emote_stopped

const REQUEST_COOLDOWN := 0.3 # TUNE: s between emote starts
const CLUCK_TIMES := [0.15, 1.5, 2.9] # TUNE: Chicken Dance cluck cues, s
const MOVE_DEADZONE := 0.2 # move input above this counts as walking (ends an automatic front view)

## Emote playing (EmoteDefs.Id) or -1. Every peer.
var current := -1
## The wheel UI (local human only, else null).
var wheel: EmoteWheel
## The front view (local human only, else null).
var camera: EmoteCamera
## The pose modifier on the visible skeleton (built on the first emote).
var pose: EmotePose

var _player: Player
var _left := 0.0
var _elapsed := 0.0
var _cooldown := 0.0
var _cue := 0


func _ready() -> void:
	_player = get_parent().get_parent() as Player
	if _player != null and _player.is_local():
		camera = EmoteCamera.new()
		camera.name = &"EmoteCamera"
		add_child(camera)
		var layer := CanvasLayer.new()
		layer.layer = 15 # WHY: above the HUD (10), below the Esc menu (20)
		add_child(layer)
		wheel = EmoteWheel.new()
		wheel.can_open = can_emote
		wheel.chosen.connect(func(id: int) -> void: play(id))
		layer.add_child(wheel)


## True when this player may start an emote now.
func can_emote() -> bool:
	return _player != null and _player.can_control() and _player.role != Enums.Role.SPECTATOR \
		and not _player.is_mantling


## NET: owner. Starts emote `id` on every peer. False if not allowed right now.
func play(id: int) -> bool:
	if not EmoteDefs.is_valid(id) or not is_multiplayer_authority() or not can_emote() or _cooldown > 0.0:
		return false
	_cooldown = REQUEST_COOLDOWN
	Net.broadcast(self, &"_rpc_emote", [id])
	return true


## NET: owner. Ends the current emote on every peer.
func stop() -> void:
	if current >= 0 and is_multiplayer_authority():
		Net.broadcast(self, &"_rpc_emote", [-1])


## Seconds until the current emote ends on its own (0 when none).
func time_left() -> float:
	return _left if current >= 0 else 0.0


# NET: every peer. Only the owning peer may send it.
@rpc("any_peer", "call_local", "reliable")
func _rpc_emote(id: int) -> void:
	if Net.sender_id(self) != get_multiplayer_authority():
		return
	if EmoteDefs.is_valid(id):
		_start(id)
	elif current >= 0:
		current = -1
		if pose != null and is_instance_valid(pose):
			pose.stop()
		_end_camera()
		emote_stopped.emit()


func _start(id: int) -> void:
	current = id
	_left = EmoteDefs.duration(id)
	_elapsed = 0.0
	_cue = 0
	var sk := _skeleton()
	if sk != null:
		if pose == null or not is_instance_valid(pose) or pose.get_skeleton() != sk:
			pose = _find_pose(sk)
		sk.move_child(pose, -1) # WHY: run after the crouch/slap modifiers so the emote wins
		pose.play(id)
	if camera != null and is_multiplayer_authority() and EmoteCamera.auto_on_emote and not _moving():
		camera.begin(_player, false)
	print("[Emote] %d plays %s" % [_player.peer_id, EmoteDefs.label(id)])
	emote_started.emit(id)


func _physics_process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)
	if current < 0:
		return
	_elapsed += delta
	_left -= delta
	_play_cues()
	if _left <= 0.0:
		current = -1
		_end_camera()
		emote_stopped.emit()
		return
	if camera != null and camera.wants_front() and _moving():
		camera.end_auto()
	if is_multiplayer_authority() and _should_cancel():
		stop()


func _should_cancel() -> bool:
	if not _player.can_control() or _player.is_mantling:
		return true
	var i := _player.input
	return i.primary_pressed or i.ability_1_pressed or i.ability_2_pressed or i.ability_3_pressed \
		or i.interact_pressed or i.drop_pressed or i.flop_pressed


func _moving() -> bool:
	return _player.input.move.length() > MOVE_DEADZONE or _player.input.jump or _player.is_airborne


func _end_camera() -> void:
	if camera != null:
		camera.end_auto()


## Flips between the normal camera and the front view (local human; the Z key).
func toggle_camera() -> void:
	if camera != null and _player != null:
		camera.toggle(_player)


func _unhandled_input(event: InputEvent) -> void:
	if camera != null and event.is_action_pressed(&"emote_camera") \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		toggle_camera()
		get_viewport().set_input_as_handled()


func _play_cues() -> void:
	if current != EmoteDefs.Id.CHICKEN_DANCE or _cue >= CLUCK_TIMES.size() or _elapsed < CLUCK_TIMES[_cue]:
		return
	_cue += 1
	Sfx.play_3d(&"chicken_cluck", _player.global_position + Vector3.UP, &"SFX", 0.0, -6.0, randf_range(1.05, 1.3))


func _skeleton() -> Skeleton3D:
	var visual := _player.get_node_or_null(^"MageVisual" if _player.role == Enums.Role.MAGE else ^"VillagerVisual")
	return visual.find_child("Skeleton3D", true, false) as Skeleton3D if visual != null else null


func _find_pose(sk: Skeleton3D) -> EmotePose:
	for c in sk.get_children():
		if c is EmotePose:
			return c
	var p := EmotePose.new()
	p.name = &"EmotePose"
	sk.add_child(p)
	return p
