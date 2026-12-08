extends Node
## Host + client regression for the docks lobby. Owner: lobby (funky-physics). Run by tools/tests/lobby_test.sh.
## Boots the real main.tscn (town map). Client: spawns on the pier, opens the wardrobe with a real E press
## (server RPC back), changes look, grabs and throws the host. Host: sees all of it replicated, starts the
## round from the Esc-menu button (3 s countdown) and checks the stalls pack away.

const HOST_SPOT := Vector3(2.0, 0.1, 40.0)

var _fails := 0
var _host := false
var _lobby: LobbyWorld
var _match: MatchManager


class Driver:
	var next := {}

	func fill_input(_player: Node, input: PlayerInput, _delta: float) -> void:
		input.clear()
		for k in next:
			input.set(k, next[k])
		next.clear()


func _ready() -> void:
	_host = NetworkManager.args.has("host")
	add_child(load("res://game/main.tscn").instantiate())
	get_tree().create_timer(70.0).timeout.connect(func() -> void:
		print("[TEST] FAIL watchdog")
		get_tree().quit(1))
	_run.call_deferred()


func _run() -> void:
	await _until(func() -> bool: return Players.all().size() >= 2, 1800)
	_lobby = GameEvents.system(&"lobby") as LobbyWorld
	_match = GameEvents.system(&"match") as MatchManager
	await _ticks(30)
	_check(Players.all().size() == 2, "two players in the lobby")
	for p in Players.all():
		_check(p.global_position.z > 44.0 and p.global_position.z < 53.0 and absf(p.global_position.x) < 2.5,
			"%s spawned on the pier at %s" % [p.display_name, p.global_position])
	_check(_lobby.active and _match.phase == Enums.Phase.LOBBY and not _match.lobby_panel_open(), "docks lobby, no lobby screen")
	if _host:
		await _host_flow()
	else:
		await _client_flow()


func _host_flow() -> void:
	var me: Player = Players.local_player()
	var other: Player = null
	for p in Players.all():
		if p != me:
			other = p
	var skin := other.villager_skin
	_check(await _until(func() -> bool: return other.villager_skin != skin, 900), "client's wardrobe change replicates")
	me.global_position = HOST_SPOT
	me.rotation = Vector3.ZERO
	_check(await _until(func() -> bool: return me.carried_by_id == other.peer_id, 900), "client grabbed the host")
	_check(await _until(func() -> bool: return me.is_flopping and me.carried_by_id == 0, 600), "client threw the host")
	await _until(func() -> bool: return not me.is_flopping, 400)
	var menu := get_tree().root.find_child("Menu", true, false)
	menu.call(&"_refresh_buttons")
	var start_btn := menu.get(&"_start_round_btn") as Button
	_check(start_btn != null and start_btn.visible, "Esc menu shows START ROUND to the host")
	menu.call(&"_on_start_round")
	_check(_lobby.countdown_left > 2.0, "start counts down")
	_check(_match.phase == Enums.Phase.LOBBY, "round waits for the countdown")
	# FIX(S17, Claude): ROLE_REVEAL is now a zero-length pulse, so poll for "round started" instead.
	_check(await _until(func() -> bool: return _match.phase != Enums.Phase.LOBBY, 300), "round starts after the countdown")
	await _ticks(5)
	var stall := _lobby.get_node(^"HostStall") as Node3D
	_check(not _lobby.active and not stall.visible and not stall.can_process(), "stalls pack away for the round")
	await _ticks(90)
	print("[TEST] LOBBY PASSED" if _fails == 0 else "[TEST] LOBBY FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _client_flow() -> void:
	var me: Player = Players.local_player()
	var driver := Driver.new()
	me.input_driver = driver
	me.global_position = LobbyWorld.WARDROBE_POS + Vector3(-0.5, 0.1, 1.7)
	me.rotation = Vector3.ZERO # face -Z, toward the stall front
	# WHY: the server checks reach against my *synced* position, which lags the teleport by a few
	# sync ticks, so the first E can be rejected as "too far". Press again until it answers.
	_check(await _press_until(driver, func() -> bool: return _lobby.wardrobe.visible, 6), "E at the wardrobe opens it (server answered)")
	var skin := me.villager_skin
	_lobby.wardrobe._cycle(1)
	_check(me.villager_skin != skin, "wardrobe changes my look")
	_lobby.wardrobe.book_requested.emit()
	var book := _lobby.book
	_check(book.visible, "wardrobe opens the guidebook")
	for page in BookPanel.PAGES.size():
		var texture := book._picture.texture
		var expected := "res://game/lobby/art/book_%d.png" % (page + 1)
		_check(texture != null and texture.resource_path == expected,
			"guidebook page %d loads its illustration" % (page + 1))
		if not book._next.disabled:
			book._next.pressed.emit()
	_check(book._next.disabled and book.page == BookPanel.PAGES.size() - 1, "guidebook reaches the last page")
	_check(_lobby.close_panels() and not book.visible and not _lobby.wardrobe.visible, "panels close")
	var host_player: Player = Players.get_player(1)
	await _until(func() -> bool: return host_player.global_position.distance_to(HOST_SPOT) < 0.5, 900)
	await _ticks(15)
	me.global_position = HOST_SPOT + Vector3(0, 0, 1.0)
	me.rotation = Vector3.ZERO
	_check(await _press_until(driver, func() -> bool: return host_player.carried_by_id == me.peer_id, 6), "I grabbed the host")
	await _ticks(20)
	var hips := host_player.global_position + Vector3.UP * host_player.funk.pelvis_height()
	_check(hips.distance_to(host_player.funk.carry_point(me)) < 0.35, "held host rides my hands on my screen")
	driver.next["primary_pressed"] = true
	_check(await _until(func() -> bool: return host_player.carried_by_id == 0, 180), "I threw the host")
	_check(await _until(func() -> bool: return _lobby.countdown_left > 0.0, 1200), "I see the start countdown")
	_check(await _until(func() -> bool: return _match.phase != Enums.Phase.LOBBY, 400), "round starts for me too") # FIX(S17, Claude)
	await _ticks(5)
	_check(not _lobby.active and not (_lobby.get_node(^"WardrobeStall") as Node3D).visible, "stalls pack away for me")
	print("[TEST] LOBBY CLIENT PASSED" if _fails == 0 else "[TEST] LOBBY CLIENT FAILED (%d)" % _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## Presses E (after letting the position sync) up to `tries` times until `cond` holds.
func _press_until(driver: Driver, cond: Callable, tries: int) -> bool:
	for i in tries:
		await _ticks(20)
		driver.next["interact_pressed"] = true
		if await _until(cond, 40):
			return true
	return false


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
