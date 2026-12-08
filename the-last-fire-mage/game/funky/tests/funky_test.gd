extends Node3D
## Single-process regression for the funky physics. Owner: funky-physics. Run by tools/tests/funky_test.sh.
## Offline counts as server, so one process drives the real Player/Interactor/FunkyAbilities code with
## scripted input: grab rules, grab + carry + ragdoll, throw, wriggle free, slap, self-flop, flying body
## knocks someone over, prop kick, trampoline (no fall damage), slippery fish.

var interact: InteractManager
var funky: FunkyManager
var _fails := 0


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


func _ready() -> void:
	interact = $Interact as InteractManager
	funky = $Funky as FunkyManager
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	shape.shape = box
	shape.position.y = -0.5
	floor_body.add_child(shape)
	add_child(floor_body)
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_run.call_deferred()


func _player(id: int, pos: Vector3) -> Player:
	var p := preload("res://game/player/player.tscn").instantiate() as Player
	p.peer_id = id
	p.is_bot = true
	p.name = str(id)
	p.position = pos
	add_child(p)
	p.set_role(Enums.Role.NONE)
	p.input_driver = Driver.new()
	return p


func _run() -> void:
	_check(FunkyManager.grab_allowed(Enums.Role.NONE, Enums.Role.NONE, false, true), "lobby: anyone grabs anyone")
	_check(FunkyManager.grab_allowed(Enums.Role.VILLAGER, Enums.Role.VILLAGER, false, false), "villager grabs villager")
	_check(FunkyManager.grab_allowed(Enums.Role.MAGE, Enums.Role.VILLAGER, false, false), "mage grabs villager")
	_check(not FunkyManager.grab_allowed(Enums.Role.VILLAGER, Enums.Role.MAGE, false, false), "villager can't grab a fresh mage")
	_check(FunkyManager.grab_allowed(Enums.Role.VILLAGER, Enums.Role.MAGE, true, false), "villager grabs a stunned mage")
	_check(not FunkyManager.grab_allowed(Enums.Role.MAGE, Enums.Role.MAGE, true, false), "mages don't grab mages")

	var a := _player(Players.BOT_ID_BASE, Vector3(0, 0.05, 0))
	var b := _player(Players.BOT_ID_BASE + 1, Vector3(0, 0.05, -1.0))
	await _ticks(20)
	_check(b.funk.grab_area != null and b.funk.grab_area.is_inside_tree(), "players have a grab Interactable")
	_check(not funky.can_grab(a, a), "can't grab yourself")
	# --- grab + carry
	_press(a, "interact_pressed")
	_check(await _until(func() -> bool: return b.carried_by_id == a.peer_id, 30), "E grabs the player in front")
	_check(interact.carried_kind(a.peer_id) == &"player", "carry kind is player")
	_check(b.collision_layer == 0 and not b.can_control(), "held player has no collision and no control")
	(a.input_driver as Driver).hold = {"move": Vector2(0, -1)}
	await _ticks(30)
	(a.input_driver as Driver).hold = {}
	await _ticks(3)
	var hips := b.global_position + Vector3.UP * b.funk.pelvis_height()
	_check(hips.distance_to(b.funk.carry_point(a)) < 0.3, "held player rides the carrier's hands (%.2f m)" % hips.distance_to(b.funk.carry_point(a)))
	var apart := Vector2(b.global_position.x - a.global_position.x, b.global_position.z - a.global_position.z).length()
	_check(apart >= a.tuning.radius + b.tuning.radius, "S17: held player's body clears the carrier's (%.2f m apart)" % apart)
	var rig := b.funk.ragdoll()
	_check(rig != null and rig.is_running() and rig.body_count() >= 10, "held player goes ragdoll (%d bodies)" % (rig.body_count() if rig else 0))
	_check(rig != null and rig.max_spread() < 1.4, "ragdoll holds together (%.2f m)" % (rig.max_spread() if rig else INF))
	# --- throw
	var hp := b.health.hp
	var start := b.global_position
	_press(a, "primary_pressed")
	_check(await _until(func() -> bool: return b.carried_by_id == 0, 20), "LMB throws the held player")
	_check(b.is_flopping, "thrown player flops")
	var peak := start.y
	var landed := false
	for i in 300:
		await get_tree().physics_frame
		peak = maxf(peak, b.global_position.y)
		if not b.is_flopping:
			landed = true
			break
	_check(landed, "thrown player gets back up")
	_check(Vector2(b.global_position.x - start.x, b.global_position.z - start.z).length() > 2.5, "throw carries %.1f m" % Vector2(b.global_position.x - start.x, b.global_position.z - start.z).length())
	_check(peak > 1.2, "throw arcs up (%.1f m above the floor)" % peak)
	_check(is_equal_approx(b.health.hp, hp), "thrown player takes no damage")
	_check(b.collision_layer == 2 and b.can_control(), "collision and control come back")
	await _ticks(20)
	_check(not rig.is_running(), "ragdoll blends back to animation")
	# --- wriggle free
	b.global_position = a.global_position - a.global_basis.z * 1.0
	await _ticks(5)
	_press(a, "interact_pressed")
	_check(await _until(func() -> bool: return b.carried_by_id == a.peer_id, 30), "grab again")
	for i in funky.tuning.struggle_presses + 1:
		_press(b, "jump_pressed")
		await _ticks(3)
	_check(await _until(func() -> bool: return b.carried_by_id == 0, 30), "mashing Jump wriggles free")
	_check(interact.carried_kind(a.peer_id) == &"", "carrier's hands are free again")
	await _until(func() -> bool: return b.can_control(), 200)
	# --- slap
	b.global_position = a.global_position + Vector3(6, 0, 6) # out of the way
	var c := _player(Players.BOT_ID_BASE + 2, a.global_position - a.global_basis.z * 1.1)
	await _ticks(10)
	var c_start := c.global_position
	_press(a, "ability_2_pressed")
	_check(await _until(func() -> bool: return c.is_flopping, 30), "F slaps the player in front into a flop")
	await _until(func() -> bool: return not c.is_flopping, 300)
	_check(c.global_position.distance_to(c_start) > 0.8, "slap shoves (%.1f m)" % c.global_position.distance_to(c_start))
	# --- self flop
	_press(c, "flop_pressed")
	_check(await _until(func() -> bool: return c.is_flopping, 10), "X flops on purpose")
	await _ticks(60)
	_check(c.is_flopping, "voluntary flop lasts until you get up")
	_press(c, "jump_pressed")
	_check(await _until(func() -> bool: return not c.is_flopping, 30), "Jump gets back up")
	# --- flying body knocks someone over
	a.global_position = Vector3(10, 0.05, 0)
	a.rotation = Vector3.ZERO
	b.global_position = Vector3(10, 0.05, -1.0)
	c.global_position = Vector3(10, 0.05, -3.2)
	await _ticks(10)
	_press(a, "interact_pressed")
	_check(await _until(func() -> bool: return b.carried_by_id == a.peer_id, 30), "grab for the bowling throw")
	a.camera_rig.rotation.x = -0.45 # aim a bit down so the body flies low
	_press(a, "primary_pressed")
	_check(await _until(func() -> bool: return c.is_flopping, 90), "a thrown friend knocks another player over")
	await _until(func() -> bool: return not b.is_flopping and not c.is_flopping, 400)
	a.camera_rig.rotation.x = 0.0
	# --- kick a prop
	var prop := PhysicsProp.new()
	prop.kind = &"crate"
	prop.position = Vector3(-10, 0.3, -2.0)
	add_child(prop)
	a.global_position = Vector3(-10, 0.05, 0)
	a.rotation = Vector3.ZERO
	await _ticks(10)
	var prop_start := prop.global_position
	(a.input_driver as Driver).hold = {"move": Vector2(0, -1), "sprint": true}
	await _ticks(45)
	(a.input_driver as Driver).hold = {}
	await _ticks(30)
	_check(prop.global_position.distance_to(prop_start) > 0.4, "running into a crate kicks it (%.2f m)" % prop.global_position.distance_to(prop_start))
	# --- trampoline: big bounce, no fall damage
	var pad := Bouncer.new()
	var pad_shape := CollisionShape3D.new()
	var pad_box := BoxShape3D.new()
	pad_box.size = Vector3(2, 0.4, 2)
	pad_shape.shape = pad_box
	pad.add_child(pad_shape)
	pad.position = Vector3(20, 0.15, 0)
	add_child(pad)
	c.global_position = Vector3(20, 1.5, 0)
	c.velocity = Vector3.ZERO
	var c_hp := c.health.hp
	var top := 0.0
	for i in 150:
		await get_tree().physics_frame
		top = maxf(top, c.global_position.y)
	_check(top > 3.5, "trampoline launches (%.1f m)" % top)
	_check(is_equal_approx(c.health.hp, c_hp), "bounces never hurt")
	pad.queue_free()
	# --- slippery fish
	var fish := SlipperyFish.new()
	fish.position = Vector3(-20, 0, -2.0)
	add_child(fish)
	c.global_position = Vector3(-20, 0.05, 0)
	c.rotation = Vector3.ZERO
	await _ticks(15)
	(c.input_driver as Driver).hold = {"move": Vector2(0, -1), "sprint": true}
	_check(await _until(func() -> bool: return c.is_flopping, 90), "running over a fish slips you up")
	(c.input_driver as Driver).hold = {}
	print("[TEST] FUNKY PASSED" if _fails == 0 else "[TEST] FUNKY FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _press(p: Player, field: String) -> void:
	(p.input_driver as Driver).next[field] = true


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _until(cond: Callable, max_ticks: int) -> bool:
	for i in max_ticks:
		if cond.call():
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _check(ok: bool, message: String) -> void:
	print("[TEST] %s %s" % ["ok" if ok else "FAIL", message])
	if not ok:
		_fails += 1
