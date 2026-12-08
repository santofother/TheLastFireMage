class_name LobbyGames
extends Node3D
## I28 lobby games on the docks (S21). Owner: S21. Node `Systems/Lobby/Games` (child of LobbyWorld).
## Only in the LOBBY phase with setting `lobby_games` (Match tab):
## - Trampoline record: the server keeps everyone's highest bounce over the trampoline (by display name).
## - Fish-slap ring: in the rope ring, press the attack button (LMB) to slap the nearest player in front of you;
##   they flop away. Push someone out of the ring within RING_OUT_WINDOW s of your slap for a ring-out.
## Records last the whole session (server) and show on a board by the trampoline.
## Public API: `heights` (name -> best m), `ring_outs` (name -> count) (server), `board_text` (every peer),
## server `server_slap(player) -> bool`, `in_ring(pos) -> bool`.
## NET: server measures bounces and decides slaps; `_rpc_board` mirrors the board text (late joiners too).

const RING_CENTER := Vector3(13.0, 0.0, 38.0) # TUNE: open quay east of the wardrobe stall (probed flat)
const RING_RADIUS := 2.8
const SLAP_REACH := 1.9
const SLAP_COOLDOWN := 0.8
const SLAP_PUSH := 7.5
const RING_OUT_WINDOW := 3.0
const TRAMPOLINE_TOP := 0.36 # height of the trampoline mat above the deck
const BOARD_OFFSET := Vector3(2.6, 2.4, -0.6) # from LobbyWorld.TRAMPOLINE_POS

## Server: best trampoline height per display name (m above the mat).
var heights := {}
## Server: ring-outs per display name.
var ring_outs := {}
## The board's text. Every peer.
var board_text := ""
var _next_slap := {} # server: peer id -> msec
var _slapped := {} # server: victim id -> {by: id, until: msec}
var _dirty := false
var _board_clock := 0.0
var _board: Label3D
var _ring: MeshInstance3D


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		_board = Label3D.new()
		_board.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_board.font_size = 34
		_board.outline_size = 8
		_board.modulate = Color(1.0, 0.95, 0.8)
		_board.position = LobbyWorld.TRAMPOLINE_POS + BOARD_OFFSET
		add_child(_board)
		_ring = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = RING_RADIUS - 0.08
		torus.outer_radius = RING_RADIUS + 0.08
		var rope := StandardMaterial3D.new()
		rope.albedo_color = Color(0.85, 0.75, 0.5)
		torus.material = rope
		_ring.mesh = torus
		_ring.position = RING_CENTER + Vector3.UP * 0.05
		add_child(_ring)
	NetworkManager.player_registered.connect(func(id: int, _n: String) -> void:
		if Net.is_server(self) and id != multiplayer.get_unique_id() and board_text != "":
			_rpc_board.rpc_id(id, board_text))
	_show()


func _on() -> bool:
	var lobby := get_parent() as LobbyWorld
	return GameSettings.enabled(&"lobby_games") and lobby != null and lobby.active


## True when `pos` is inside the fish-slap ring (flat distance).
func in_ring(pos: Vector3) -> bool:
	return Vector2(pos.x - RING_CENTER.x, pos.z - RING_CENTER.z).length() <= RING_RADIUS and absf(pos.y - RING_CENTER.y) < 2.0


func _process(delta: float) -> void:
	var on := _on()
	if _board:
		_board.visible = on
		_ring.visible = on
	# WHY: after the host leaves the phase is LOBBY again with no peer; local_player() would error every frame.
	if not on or not multiplayer.has_multiplayer_peer():
		return
	var me := Players.local_player()
	var lobby := get_parent() as LobbyWorld
	if me and in_ring(me.global_position) and Input.is_action_just_pressed(&"primary") and not lobby.any_panel_open():
		if Net.is_server(self):
			server_slap(me as Player)
		else:
			_rpc_slap.rpc_id(1)
	if Net.is_server(self):
		_track(delta)


func _track(delta: float) -> void: # NET: server
	var now := Time.get_ticks_msec()
	for p in Players.all():
		var player := p as Player
		var off := Vector2(player.global_position.x - LobbyWorld.TRAMPOLINE_POS.x, player.global_position.z - LobbyWorld.TRAMPOLINE_POS.z)
		if off.length() <= 1.6:
			var h := player.global_position.y - LobbyWorld.TRAMPOLINE_POS.y - TRAMPOLINE_TOP
			var key := player.display_name
			if h > 0.5 and h > float(heights.get(key, 0.0)) + 0.05:
				heights[key] = snappedf(h, 0.1)
				_dirty = true
		if _slapped.has(player.peer_id):
			var s: Dictionary = _slapped[player.peer_id]
			if now > int(s["until"]):
				_slapped.erase(player.peer_id)
			elif not in_ring(player.global_position):
				var slapper := Players.get_player(int(s["by"])) as Player
				if slapper:
					ring_outs[slapper.display_name] = int(ring_outs.get(slapper.display_name, 0)) + 1
					print("[Lobby] %s ring-out by %s" % [player.display_name, slapper.display_name])
					_dirty = true
				_slapped.erase(player.peer_id)
	_board_clock -= delta
	if _dirty and _board_clock <= 0.0:
		_dirty = false
		_board_clock = 0.5
		Net.broadcast(self, &"_rpc_board", [_compose()])


## NET: server only. `player` slaps the nearest player in front of it in the ring. True if someone got slapped.
func server_slap(player: Player) -> bool:
	if not Net.is_server(self) or not _on() or not in_ring(player.global_position):
		return false
	var now := Time.get_ticks_msec()
	if now < int(_next_slap.get(player.peer_id, 0)):
		return false
	_next_slap[player.peer_id] = now + int(SLAP_COOLDOWN * 1000.0)
	var fwd := -player.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
	var best: Player = null
	var best_d := SLAP_REACH
	for p in Players.all():
		var other := p as Player
		if other == player or not in_ring(other.global_position):
			continue
		var to := other.global_position - player.global_position
		to.y = 0.0
		if to.length() < best_d and (to.length() < 0.5 or to.normalized().dot(fwd) > 0.2):
			best = other
			best_d = to.length()
	Net.broadcast(self, &"_rpc_slap_fx", [player.global_position + Vector3.UP * 1.2, best != null])
	if best == null:
		return false
	var dir := best.global_position - player.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.01 else fwd
	best.flop(0.8, dir * SLAP_PUSH + Vector3.UP * 3.0)
	_slapped[best.peer_id] = {"by": player.peer_id, "until": now + int(RING_OUT_WINDOW * 1000.0)}
	print("[Lobby] %s slapped %s" % [player.display_name, best.display_name])
	return true


@rpc("any_peer", "call_remote", "reliable")
func _rpc_slap() -> void:
	var p := Players.get_player(Net.sender_id(self)) as Player
	if Net.is_server(self) and p:
		server_slap(p)


@rpc("authority", "call_local", "reliable")
func _rpc_slap_fx(pos: Vector3, hit: bool) -> void:
	Sfx.play_3d(&"fish_slap" if hit else &"water_splash", pos, &"SFX", 20.0, -4.0 if hit else -14.0)


func _compose() -> String:
	var lines := PackedStringArray(["LOBBY RECORDS", "Trampoline"])
	lines.append_array(_top(heights, "%.1f m"))
	lines.append("Fish-slap ring-outs")
	lines.append_array(_top(ring_outs, "%d"))
	return "\n".join(lines)


func _top(scores: Dictionary, fmt: String) -> PackedStringArray:
	var names := scores.keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool: return float(scores[a]) > float(scores[b]))
	var out := PackedStringArray()
	for i in mini(3, names.size()):
		out.append(("%d. %s  " + fmt) % [i + 1, names[i], scores[names[i]]])
	if out.is_empty():
		out.append("-")
	return out


@rpc("authority", "call_local", "reliable")
func _rpc_board(text: String) -> void:
	board_text = text
	_show()


func _show() -> void:
	if _board:
		_board.text = board_text if board_text != "" else "LOBBY RECORDS\nBounce on the trampoline!\nSlap fish in the ring!"
