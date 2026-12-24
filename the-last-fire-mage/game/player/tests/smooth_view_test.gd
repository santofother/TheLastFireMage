extends Node
## S25: host alone on the test arena, drawn faster than the 60 physics ticks. The local view glides every frame, the
## model and carried things stay put relative to the camera, mouse look needs no physics tick, the shift never leaks
## into gameplay positions, and hidden UI panels aren't rebuilt. Run by tools/tests/smooth_view_test.sh.

class RunDriver extends RefCounted:
	var stop := false
	var ticks := 0
	func fill_input(_player: Node, input: PlayerInput, _delta: float) -> void:
		input.clear()
		ticks += 1
		if not stop:
			input.move = Vector2(0, -1 if ticks % 180 < 90 else 1)

var _fails := 0
var _me: Player
var _watch := false
var _held: Node3D
var _frames := 0
var _still := 0
var _model_off := 0.0
var _held_off := 0.0
var _last_cam := Vector3.INF
var _leaks := 0
var _shifted_frames := 0


func _ready() -> void:
	process_priority = 1000 # after everything is drawn into place
	process_physics_priority = 1000
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(40.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_run.call_deferred()


func _run() -> void:
	var s := TickSmoother.new()
	_check(s.offset() == Vector3.ZERO, "smoother: nothing before the first tick")
	s.tick(Vector3.ZERO)
	s.tick(Vector3(50, 0, 0))
	_check(s.offset() == Vector3.ZERO, "smoother: a teleport shows at once")
	while Players.local_player() == null:
		await get_tree().process_frame
	_me = Players.local_player() as Player
	await _wait(1.0)

	# Mouse look: turn the view on the very next drawn frame, also without a physics tick in between.
	var instant := 0
	for i in 40:
		await get_tree().process_frame
		var tick := Engine.get_physics_frames()
		var yaw := _me.rotation.y
		_me._pending_look = Vector2(0.01, 0.002)
		await get_tree().process_frame
		if absf(wrapf(_me.rotation.y - yaw + 0.01, -PI, PI)) < 0.0001 and Engine.get_physics_frames() == tick:
			instant += 1
	_check(instant >= 10, "mouse look turns the view between physics ticks (%d of 40)" % instant)
	_me.set_input_lock(&"test", true)
	var before := _me.rotation.y
	_me._pending_look = Vector2(0.5, 0)
	await _wait(0.1)
	_me.set_input_lock(&"test", false)
	await _wait(0.1)
	_check(is_equal_approx(_me.rotation.y, before), "no look while control is locked, and none saved up")

	var driver := RunDriver.new()
	_me.input_driver = driver
	await _wait(0.5)
	_watch = true
	await _wait(3.0)
	_check(_frames > 200 and _still * 50 < _frames, "camera moves in every drawn frame (%d of %d still)" % [_still, _frames])
	_check(_model_off < 0.012, "model doesn't shake against the camera (%.4f m)" % _model_off)
	_check(_shifted_frames > 50 and _leaks == 0, "physics never sees the drawn shift (%d leaks)" % _leaks)

	var interact := GameEvents.system(&"interact") as InteractManager
	var chicken := (GameEvents.system(&"chickens") as ChickenManager).get_chickens()[0] as Chicken
	var bucket := (GameEvents.system(&"counterplay") as CounterplayManager).spawn_item(&"bucket", _me.global_position)
	await _wait(0.2)
	for item: Node3D in [chicken, bucket]:
		interact._begin_carry(_me, item)
		await _wait(1.0)
		_held_off = 0.0
		_held = item
		await _wait(1.5)
		_held = null
		_check(_held_off < 0.002, "%s stays exactly in the drawn hands (%.4f m)" % [item.get_class() if item is Chicken else "bucket", _held_off])
		interact.force_release(_me.peer_id)
		await _wait(0.3)
	_watch = false

	# A role change mid-run sets only heights; the sideways shift must still be undone every time.
	for role in [Enums.Role.MAGE, Enums.Role.VILLAGER, Enums.Role.MAGE, Enums.Role.VILLAGER]:
		await get_tree().process_frame
		await get_tree().process_frame
		_me.set_role(role)
		await _wait(0.15)
	driver.stop = true
	await _wait(1.0)
	await get_tree().physics_frame
	_check(_me.camera_rig.position.x == 0.0 and _me.camera_rig.position.z == 0.0
		and absf(_me.camera_rig.position.y - _me.tuning.camera_height) < 0.01, "camera rig is back home after running %s" % _me.camera_rig.position)
	_check(_visual().position.length() < 0.01, "model is back home after running %s" % _visual().position)

	var hud := GameEvents.system(&"hud") as Hud
	hud._refresh()
	_check(hud.scoreboard.text.is_empty(), "hidden scoreboard isn't built")
	hud._phase = Enums.Phase.HUNT
	hud._refresh()
	var mark := hud._marks.get_child(hud._marks.get_child_count() - 1)
	hud._refresh()
	_check(is_instance_valid(mark) and mark.get_parent() == hud._marks, "power marks aren't rebuilt without a change")
	Input.action_press(&"scoreboard")
	await get_tree().process_frame
	await get_tree().process_frame
	_check(hud.scoreboard.visible and hud.scoreboard.text.contains("SCOREBOARD"), "Tab builds the scoreboard at once")
	Input.action_release(&"scoreboard")
	print("[TEST] SMOOTHVIEW %s (%d)" % ["PASSED" if _fails == 0 else "FAILED", _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _visual() -> Node3D:
	return _me.get_node(^"VillagerVisual") as Node3D


func _process(_delta: float) -> void:
	if not _watch:
		return
	var cam := _me.camera.global_position
	if _me.velocity.length() > 2.0:
		_frames += 1
		_still += int(_last_cam.is_finite() and cam.distance_to(_last_cam) < 0.002)
		_shifted_frames += int(Vector2(_me.camera_rig.position.x, _me.camera_rig.position.z).length() > 0.005)
		# On the flat arena, model and camera rig share the same shift.
		var gap := _me.camera_rig.global_position - _visual().global_position
		_model_off = maxf(_model_off, Vector2(gap.x, gap.z).length())
	_last_cam = cam
	if _held:
		_held_off = maxf(_held_off, _held.global_position.distance_to(_me.carry_socket.global_position))


func _physics_process(_delta: float) -> void:
	if _watch and Vector2(_me.camera_rig.position.x, _me.camera_rig.position.z).length() + Vector2(_visual().position.x, _visual().position.z).length() > 0.0001:
		_leaks += 1


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(ok: bool, what: String) -> void:
	_fails += int(not ok)
	print("[TEST] %s %s" % ["ok  " if ok else "FAIL", what])
