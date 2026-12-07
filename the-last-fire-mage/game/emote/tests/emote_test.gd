extends Node3D
## S20 emote regression. Owner: S20. Run by tools/tests/emote_test.sh.
## Offline (default, one process): wheel slice math and B/mouse input, play/timeout, cooldown, walking keeps
## upper-body emotes, moving fades full-body legs, action/stun cancels, tongue, every emote on the mage rig.
## Online (`--online`, host with `--host` + one client): each peer sees the other's emote; a peer can't
## start an emote on someone else's player.

class Driver:
	## One-tick presses, cleared after use.
	var next := {}
	## Held fields, kept until changed.
	var hold := {}

	func fill_input(_player: Node, input: PlayerInput, _delta: float) -> void:
		input.clear()
		for k in hold:
			input.set(k, hold[k])
		for k in next:
			input.set(k, next[k])
		next.clear()


var _fails := 0
var _hand_above := 0.0 # hand.R minus upper_arm.R height, sampled after the modifiers ran
# online
var _hosting := false
var _spawner: MultiplayerSpawner
var _client_id := 0
var _elapsed := 0.0
var _sent := false
var _saw_other := false
var _saw_spoof := false
var _done := false


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	add_child(floor_body)
	get_tree().create_timer(40.0).timeout.connect(func() -> void:
		print("[TEST] FAIL emote watchdog")
		get_tree().quit(1))
	if NetworkManager.args.has("online"):
		_start_online()
	else:
		_offline.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[TEST] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# WHY: injected input events reach _input on idle frames, not physics ticks.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _seconds(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout


func _player(id: int, pos: Vector3, role: int) -> Player:
	var p := (load("res://game/player/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.is_bot = true
	p.name = str(id)
	p.position = pos
	add_child(p)
	p.set_role(role)
	p.input_driver = Driver.new()
	return p


# ------------------------------------------------------------------ offline

func _offline() -> void:
	_check(EmoteWheel.slice_at(Vector2(0, -100), 8, 26.0) == 0, "wheel: up is slice 0")
	_check(EmoteWheel.slice_at(Vector2(70, -70), 8, 26.0) == 1, "wheel: up-right is slice 1")
	_check(EmoteWheel.slice_at(Vector2(100, 0), 8, 26.0) == 2, "wheel: right is slice 2")
	_check(EmoteWheel.slice_at(Vector2(0, 100), 8, 26.0) == 4, "wheel: down is slice 4")
	_check(EmoteWheel.slice_at(Vector2(-100, 0), 8, 26.0) == 6, "wheel: left is slice 6")
	_check(EmoteWheel.slice_at(Vector2(10, 5), 8, 26.0) == -1, "wheel: centre picks nothing")
	await _wheel_input()

	var p := _player(Players.BOT_ID_BASE, Vector3(0, 0.05, 0), Enums.Role.VILLAGER)
	var drv := p.input_driver as Driver
	await _ticks(20)
	var e := p.get_ability(&"Emotes") as Emotes
	_check(e != null, "villagers get Emotes")
	if e == null:
		_finish()
		return
	_check(e.wheel == null, "bots get no wheel")
	var stops := [0]
	e.emote_stopped.connect(func() -> void: stops[0] += 1)
	_check(e.play(EmoteDefs.Id.WAVE), "wave starts")
	_check(not e.play(EmoteDefs.Id.BLEP), "cooldown blocks emote spam")
	var sk := e.pose.get_skeleton()
	_check(sk != null and sk.get_child(-1) == e.pose, "pose is the last modifier on the villager skeleton")
	sk.skeleton_updated.connect(_sample.bind(sk))
	await _seconds(0.6)
	_check(e.current == EmoteDefs.Id.WAVE and e.pose.weight > 0.9, "wave blends in (weight %.2f)" % e.pose.weight)
	_check(_hand_above > 0.05, "wave lifts the right hand above the shoulder (%.3f)" % _hand_above)
	await _seconds(EmoteDefs.duration(EmoteDefs.Id.WAVE))
	_check(e.current == -1 and e.pose.emote == -1 and not e.pose.active, "wave ends on its own")
	_check(stops[0] == 1, "emote_stopped fired once (%d)" % stops[0])
	_check(_hand_above < 0.0, "the arm is back down afterwards (%.3f)" % _hand_above)

	_check(e.play(EmoteDefs.Id.THUMBS_UP), "thumbs up starts")
	drv.hold = {move = Vector2(0, -1)}
	await _seconds(0.8)
	_check(e.current == EmoteDefs.Id.THUMBS_UP, "walking keeps an upper-body emote going")
	drv.hold = {}
	await _seconds(1.5)

	_check(e.play(EmoteDefs.Id.JUMPING_JACKS), "jumping jacks start")
	drv.hold = {move = Vector2(0, -1)}
	await _seconds(0.8)
	_check(e.current == EmoteDefs.Id.JUMPING_JACKS and e.pose.weight > 0.8 and e.pose.legs_weight < 0.3,
		"moving fades a full-body emote's legs, arms keep going (w %.2f legs %.2f)" % [e.pose.weight, e.pose.legs_weight])
	drv.hold = {}
	await _seconds(1.2)
	_check(e.pose.legs_weight > 0.7, "standing still brings the legs back (%.2f)" % e.pose.legs_weight)
	drv.next = {interact_pressed = true}
	await _ticks(3)
	_check(e.current == -1, "pressing interact cancels the emote")

	await _seconds(0.5)
	_check(e.play(EmoteDefs.Id.BLEP), "blep starts")
	await _seconds(0.6)
	_check(e.pose.tongue != null and _tongue_shown(e.pose), "blep sticks the tongue out")
	p.stun(0.6)
	await _ticks(3)
	_check(e.current == -1, "a stun cancels the emote")
	_check(not e.play(EmoteDefs.Id.WAVE), "stunned players can't emote")
	await _seconds(0.8)
	_check(not _tongue_shown(e.pose) and e.pose.emote == -1, "tongue goes away when the emote fades")

	# Front camera: only the local human gets one, so give this bot one.
	var cam := EmoteCamera.new()
	e.add_child(cam)
	e.camera = cam
	p.camera.make_current()
	_check(not EmoteCamera.auto_on_emote, "the automatic front camera setting defaults to off")
	_check(e.play(EmoteDefs.Id.WAVE), "wave with the default camera setting")
	await _seconds(0.6)
	_check(p.camera.current and not cam.current, "by default emoting keeps the normal camera")
	e.toggle_camera()
	await _seconds(0.8)
	_check(cam.current and cam.blend >= 0.99 and cam.is_manual(), "Z swings to the front view")
	_check((cam.global_position - _cam_target(p)).normalized().dot(-p.global_basis.z) > 0.8,
		"the front camera is in front of the character")
	await _seconds(EmoteDefs.duration(EmoteDefs.Id.WAVE))
	_check(e.current == -1 and cam.wants_front(), "a front view picked with Z stays after the emote ends")
	drv.hold = {move = Vector2(0, -1)}
	await _seconds(0.5)
	drv.hold = {}
	_check(cam.wants_front(), "and stays while walking")
	e.toggle_camera()
	var closest := await _swing_back(p, cam)
	_check(p.camera.current and not cam.current, "Z again swings back to the normal camera")
	_check(closest > 0.5, "the swing goes around the character, not through it (%.2f m)" % closest)

	EmoteCamera.auto_on_emote = true
	await _seconds(0.3)
	_check(e.play(EmoteDefs.Id.THUMBS_UP), "thumbs up with the automatic setting on")
	await _seconds(0.8)
	_check(cam.current and not cam.is_manual(), "the setting swings to the front when emoting standing still")
	drv.hold = {move = Vector2(0, -1)}
	await _swing_back(p, cam)
	drv.hold = {}
	_check(p.camera.current and e.current == EmoteDefs.Id.THUMBS_UP, "walking swings an automatic view back, the emote goes on")
	await _seconds(EmoteDefs.duration(EmoteDefs.Id.THUMBS_UP))
	EmoteCamera.auto_on_emote = false
	e.toggle_camera()
	await _seconds(0.3)
	p.set_role(Enums.Role.MAGE)
	await _ticks(5)
	_check(p.camera.current, "a role change mid-emote hands the view back to the player camera")
	var m := p.get_ability(&"Emotes") as Emotes
	_check(m != null, "the mage gets Emotes")
	for id in EmoteDefs.COUNT:
		m._cooldown = 0.0
		var ok := m.play(id)
		await _seconds(0.3)
		_check(ok and m.current == id and m.pose.weight > 0.5, "mage plays %s" % EmoteDefs.label(id))
	_check(m.pose.get_skeleton().get_parent() != null and p.get_node(^"MageVisual").is_ancestor_of(m.pose),
		"mage emotes pose the mage rig")
	p.set_role(Enums.Role.SPECTATOR)
	await _ticks(2)
	_check(p.get_ability(&"Emotes") == null, "spectators can't emote")
	_finish()


func _wheel_input() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var wheel := EmoteWheel.new()
	wheel.needs_captured_mouse = false
	layer.add_child(wheel)
	var picked := [-1]
	wheel.chosen.connect(func(id: int) -> void: picked[0] = id)
	_press_emote(true)
	await _frames(3)
	_check(wheel.is_open, "holding B opens the wheel")
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(120, 0)
	Input.parse_input_event(motion)
	await _frames(3)
	_check(wheel.hovered == 2, "moving the mouse right hovers slice 2 (%d)" % wheel.hovered)
	_press_emote(false)
	await _frames(3)
	_check(not wheel.is_open and picked[0] == 2, "releasing B picks the hovered slice (%d)" % picked[0])
	picked[0] = -1
	_press_emote(true)
	await _frames(3)
	_press_emote(false)
	await _frames(3)
	_check(picked[0] == -1, "letting go in the centre picks nothing")
	wheel.can_open = func() -> bool: return false
	_press_emote(true)
	await _frames(3)
	_check(not wheel.is_open, "the wheel stays shut when emoting isn't allowed")
	_press_emote(false)
	layer.queue_free()


func _press_emote(down: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = &"emote"
	ev.pressed = down
	Input.parse_input_event(ev)


func _cam_target(p: Player) -> Vector3:
	return p.global_position + Vector3.UP * p.tuning.height * EmoteCamera.LOOK_HEIGHT


# Waits (up to 2 s) for the front camera to hand the view back; returns its closest pass to the character.
func _swing_back(p: Player, cam: EmoteCamera) -> float:
	var closest := INF
	var give_up := Time.get_ticks_msec() + 2000
	while cam.current and Time.get_ticks_msec() < give_up:
		closest = minf(closest, cam.global_position.distance_to(_cam_target(p)))
		await get_tree().process_frame
	return closest


func _sample(sk: Skeleton3D) -> void:
	var hand := sk.find_bone("hand.R")
	var shoulder := sk.find_bone("upper_arm.R")
	_hand_above = sk.get_bone_global_pose(hand).origin.y - sk.get_bone_global_pose(shoulder).origin.y


func _tongue_shown(pose: EmotePose) -> bool:
	return pose.tongue != null and is_instance_valid(pose.tongue) and pose.tongue.get_child_count() > 0 \
		and (pose.tongue.get_child(0) as Node3D).visible


func _finish() -> void:
	print("[TEST] EMOTE %s (%d failures)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


# ------------------------------------------------------------------ online

func _start_online() -> void:
	var players := Node3D.new()
	players.name = "Players"
	add_child(players)
	_spawner = MultiplayerSpawner.new()
	_spawner.name = "Spawner"
	_spawner.spawn_path = ^"../Players"
	_spawner.spawn_function = _spawn_player
	add_child(_spawner)
	var peer := ENetMultiplayerPeer.new()
	var port := int(NetworkManager.args.get("port", 24697))
	_hosting = NetworkManager.args.has("host")
	var error := peer.create_server(port) if _hosting else peer.create_client("127.0.0.1", port)
	if error != OK:
		print("[TEST] FAIL emote peer startup: ", error)
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	if _hosting:
		multiplayer.peer_connected.connect(func(id: int) -> void:
			_client_id = id
			_spawner.spawn(1)
			_spawner.spawn(id))


func _spawn_player(id: int) -> Node:
	var p := (load("res://game/player/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.name = str(id)
	p.position = Vector3(0.0 if id == 1 else 1.5, 0.05, 0.0)
	p.ready.connect(func() -> void: p.set_role(Enums.Role.VILLAGER), CONNECT_ONE_SHOT)
	return p


func _physics_process(delta: float) -> void:
	if not NetworkManager.args.has("online") or not multiplayer.has_multiplayer_peer():
		return
	var me := multiplayer.get_unique_id()
	var other_id := _client_id if _hosting else 1
	var mine := get_node_or_null("Players/%d/Abilities/Emotes" % me) as Emotes
	var theirs := get_node_or_null("Players/%d/Abilities/Emotes" % other_id) as Emotes
	if mine == null or theirs == null:
		return
	_elapsed += delta
	if _elapsed > 0.5 and not _sent:
		_sent = true
		_check(mine.play(EmoteDefs.Id.THUMBS_UP if _hosting else EmoteDefs.Id.WAVE), "own emote starts")
		if not _hosting:
			theirs._rpc_emote.rpc(EmoteDefs.Id.BLEP) # spoof: start an emote on the host's player
	var want := EmoteDefs.Id.WAVE if _hosting else EmoteDefs.Id.THUMBS_UP
	_saw_other = _saw_other or theirs.current == want
	_saw_spoof = _saw_spoof or (mine.current == EmoteDefs.Id.BLEP) or (theirs.current == EmoteDefs.Id.BLEP)
	# WHY: the client reports and leaves first; once the host quits, the client loses its players.
	if _elapsed > (2.6 if _hosting else 2.0) and not _done:
		_done = true
		_check(_saw_other, "%s sees the other peer's emote" % ("host" if _hosting else "client"))
		_check(not _saw_spoof, "a peer can't emote for someone else")
		print("[TEST] EMOTE %s %s" % ["HOST" if _hosting else "CLIENT", "PASSED" if _fails == 0 else "FAILED"])
		get_tree().quit(0 if _fails == 0 else 1)
