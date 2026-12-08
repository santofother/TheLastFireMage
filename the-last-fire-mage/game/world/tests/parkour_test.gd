extends Node3D
## Parkour v2 test (S21). Owner: S21. Standalone (no network): a bot player on physics fixtures and on the town map.
## Checks the ledge catch (on/off), walks every rooftop plank, climbs every step-up (awning or crate stairs) onto
## its roof, then turns `parkour_routes` off and checks the pieces are gone and a step-up no longer works.
## Public API: none. Run tools/tests/parkour_test.sh → `[TEST] PARKOUR PASSED`.

class Driver extends RefCounted:
	var jumps := false
	var still := false
	var cool := 10
	## Holds forward (unless `still`); with `jumps`, presses jump whenever standing (one press per landing).
	func fill_input(p: Player, intent: PlayerInput, _delta: float) -> void:
		intent.clear()
		if still:
			return
		intent.move = Vector2(0, -1)
		cool -= 1
		if jumps and cool <= 0 and p.is_on_floor() and not p.is_mantling:
			intent.jump = true
			intent.jump_pressed = true
			cool = 30

var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("[TEST] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _run() -> void:
	await _ledge_catch()
	var town := (load("res://game/map/town.tscn") as PackedScene).instantiate() as Node3D
	add_child(town)
	for i in 3:
		await get_tree().physics_frame
	var routes := get_tree().get_first_node_in_group(&"parkour_routes") as ParkourRoutes
	_check(routes != null and routes.routes_on(), "routes are out on the town map")
	if routes == null:
		_finish()
		return
	_check(routes.pieces().size() == ParkourRoutes.PLANKS.size() + 2 * ParkourRoutes.STEPS.size(),
		"one body per plank, two per step-up (%d)" % routes.pieces().size())
	for pair: Array in ParkourRoutes.PLANKS:
		var a: Vector3 = pair[0]
		var b: Vector3 = pair[1]
		var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var dir := flat.normalized()
		var ok := await _bot(a - dir * 1.0 + Vector3.UP * 0.3, dir, false, 4.0, func(p: Player) -> bool:
			return (p.global_position - a).dot(dir) >= flat.length() + 0.6 and p.global_position.y >= b.y - 0.4)
		_check(ok, "walk the plank %s -> %s" % [a, b])
	for step: Dictionary in ParkourRoutes.STEPS:
		_check(await _climb(step), "%s step-up onto the roof at %s" % [step["kind"], step["wall"]])
	GameSettings.apply_cli("parkour_routes=off")
	await get_tree().create_timer(ParkourRoutes.POLL + 0.2).timeout
	var off := not routes.routes_on() and not routes.visible
	for body in routes.pieces():
		off = off and body.collision_layer == 0
	_check(off, "setting off hides the pieces and drops their collision")
	_check(not await _climb(ParkourRoutes.STEPS[0]), "with the setting off the step-up is gone")
	GameSettings.reset()
	_finish()


func _climb(step: Dictionary) -> bool:
	var wall: Vector3 = step["wall"]
	var normal: Vector3 = (step["normal"] as Vector3).normalized()
	var roof: float = step["roof"]
	return await _bot(ParkourRoutes.step_start(step), -normal, true, 7.0, func(p: Player) -> bool:
		return p.global_position.y >= roof - 0.35 and (p.global_position - wall).dot(-normal) >= 0.25)


## Ledge catch: a player dropping past a 1.6 m ledge 0.4 m below its top, moving into it, ends on top only when
## `parkour_routes` is on (and never without movement held).
func _ledge_catch() -> void:
	var floor_body := _box(Vector3(20, 1, 20), Vector3(0, -0.5, 30))
	var ledge := _box(Vector3(3, 1.6, 3), Vector3(0, 0.8, 27.7))
	for scenario in ["on", "off", "no_move"]:
		GameSettings.apply_cli("parkour_routes=%s" % ("off" if scenario == "off" else "on"))
		var player := (load("res://game/player/player.tscn") as PackedScene).instantiate() as Player
		player.is_bot = true
		var driver := Driver.new()
		driver.still = scenario == "no_move"
		player.input_driver = driver
		add_child(player)
		player.global_position = Vector3(0, 1.2, 29.75)
		var top := false
		for t in 90:
			await get_tree().physics_frame
			top = top or (player.global_position.y >= 1.55 and player.global_position.z < 29.15)
		_check(top == (scenario == "on"), "ledge catch %s (%s)" % [scenario, "caught" if top else "fell"])
		player.free()
		await get_tree().physics_frame
	GameSettings.reset()
	floor_body.free()
	ledge.free()


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)
	add_child(body)
	body.position = at
	return body


func _bot(at: Vector3, facing: Vector3, jumps: bool, seconds: float, done: Callable) -> bool:
	var player := (load("res://game/player/player.tscn") as PackedScene).instantiate() as Player
	player.is_bot = true
	var driver := Driver.new()
	driver.jumps = jumps
	player.input_driver = driver
	add_child(player)
	player.global_position = at
	player.rotation.y = atan2(-facing.x, -facing.z)
	var ok := false
	for t in int(seconds * 60.0):
		await get_tree().physics_frame
		if done.call(player):
			ok = true
			break
	player.free()
	await get_tree().physics_frame
	return ok


func _finish() -> void:
	print("[TEST] PARKOUR %s" % ["PASSED" if _fails == 0 else "FAILED (%d failures)" % _fails])
	get_tree().quit(0 if _fails == 0 else 1)
