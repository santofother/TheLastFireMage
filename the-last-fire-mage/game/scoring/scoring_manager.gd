class_name ScoringManager
extends Node
## Points per round + party mode (everyone is mage once). Owner: S16. Registered as
## GameEvents.system(&"scoring").
## NET: server counts from GameEvents (player_died, round_ended, phase_changed); fires score_changed /
## party_ended on all peers. In party mode it starts each round with MatchManager.start_round(mage_id).
## Public API: `party_active`, `totals`, `get_total(peer_id)`, `start_party(order)`, `standings()`,
## `mage_order`, `round_index`, `round_total`, `is_last_round()`, `end_party()` (S17, host END GAME);
## GameEvents.score_changed(peer_id, total), party_ended(standings).
## CLI: `--party` (+ `--party-players=N`, default match min_players) starts a party once enough players joined.
## `standings` = Array of {peer_id:int, name:String, total:int} sorted best first (winner = index 0).
## S21: `award_points(peer_id, points, why)` (server, bonus points such as the coop), `last_awards` (I11: Array of
## {title, name, detail, peer_id} for the results screen, every peer), `crown` (I27 ChampionCrown child).

## True while a party (multi-round session) runs.
var party_active := false
## peer_id -> total points (replicated through score_changed; late joiners get a snapshot).
var totals: Dictionary = {}
## Mage order of the running/last party (peer ids). Players that left are skipped when their turn comes.
var mage_order: Array[int] = []
## Number of rounds started in the current party. Synced to every peer with round_total (S17).
var round_index := 0
## Rounds in the current/last party (one per player at party start; 0 = no party yet). Any peer.
var round_total := 0
var tuning: ScoringTuning
## I11 (S21): awards of the last finished round, every peer (empty until the server sends them).
var last_awards: Array = []
## I27 (S21): the champion's crown (local on every peer).
var crown: ChampionCrown
var _awards := Awards.new() # NET: server tallies
var _scream_peak := 0.0 # this peer's own loudest mic level this round (I11 Loudest Scream)

var _names: Dictionary = {}
var _hunt_start_msec := -1
var _round_open := false
var _dead_at: Dictionary = {} # villager id -> survival seconds (server)
var _party_autostarted := false


func _enter_tree() -> void:
	GameEvents.register_system(&"scoring", self)


func _ready() -> void:
	tuning = Tuning.load_tuning("res://game/scoring/tuning_scoring.tres", "scoring") as ScoringTuning
	GameEvents.phase_changed.connect(_on_phase)
	GameEvents.player_died.connect(_on_player_died)
	GameEvents.round_ended.connect(_on_round_ended)
	NetworkManager.player_registered.connect(_on_registered)
	NetworkManager.session_ended.connect(_on_session_ended)
	GameEvents.player_damaged.connect(func(id: int, amount: float, _src: int, cause: StringName) -> void:
		if Net.is_server(self) and _round_open and cause == &"fall":
			_awards.on_fall(id, amount))
	GameEvents.carry_changed.connect(func(id: int, kind: StringName) -> void:
		if Net.is_server(self) and _round_open and kind == &"chicken":
			_awards.on_chicken(id))
	var funky := GameEvents.system(&"funky")
	if funky and funky.has_signal(&"slapped"):
		funky.connect(&"slapped", func(victim: int, _by: int) -> void:
			if _round_open:
				_awards.on_slapped(victim))
	crown = ChampionCrown.new()
	crown.name = "Crown"
	add_child(crown)


func _process(_delta: float) -> void:
	if VoiceManager.local_speaking:
		_scream_peak = maxf(_scream_peak, VoiceManager.mic_level)
	if _party_autostarted or not NetworkManager.args.has("party") or not Net.is_server(self):
		return
	var match_system := _match()
	if match_system == null or match_system.phase != Enums.Phase.LOBBY:
		return
	var needed := maxi(2, int(NetworkManager.args.get("party-players", match_system.tuning.min_players)))
	if Players.all().size() >= needed:
		_party_autostarted = true
		start_party()


## NET: server. Bonus points outside the round tally (S21: the chicken coop). `why` is only logged.
func award_points(peer_id: int, points: int, why: String) -> void:
	if Net.is_server(self) and points != 0:
		print("[Score] +%d %s for %d" % [points, why, peer_id])
		_add(peer_id, points)


## Party total for a peer. Any peer.
func get_total(peer_id: int) -> int:
	return totals.get(peer_id, 0)


## Current standings, best first. Any peer.
func standings() -> Array:
	var list: Array = []
	for id in totals:
		list.append({"peer_id": id, "name": _names.get(id, "Player %d" % id), "total": totals[id]})
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["total"] > b["total"])
	return list


## True when the round being played (or just finished) is the party's last mage turn. Any peer.
func is_last_round() -> bool:
	return round_total > 0 and round_index >= round_total


## NET: server only. Host END GAME: the party ends now and party_ended fires on every peer with the
## standings so far. MatchManager.end_game() calls this, then sends everyone to the docks.
func end_party() -> void:
	if not Net.is_server(self) or not party_active:
		return
	print("[Score] Party ended early by the host")
	Net.broadcast(self, &"_rpc_party_ended", [standings()])


## NET: server only. Starts a party from the LOBBY: one round per player, each player mage once.
## `order` = mage order (peer ids); empty = random order of everyone connected now.
func start_party(order: Array = []) -> void:
	if not Net.is_server(self) or party_active:
		return
	var match_system := _match()
	if match_system == null or match_system.phase != Enums.Phase.LOBBY:
		return
	var ids: Array[int] = []
	for id in order:
		if Players.get_player(id) != null and not ids.has(int(id)):
			ids.append(int(id))
	if ids.is_empty():
		for p in Players.all():
			ids.append(p.peer_id)
		ids.shuffle()
	mage_order = ids
	round_index = 0
	_awards.reset_party()
	for p in Players.all():
		_names[p.peer_id] = p.display_name
		_set_total(p.peer_id, 0, true)
	party_active = true
	print("[Score] Party start, mage order ", mage_order)
	_start_next_round.call_deferred()


func _match() -> MatchManager:
	return GameEvents.system(&"match") as MatchManager


func _set_total(peer_id: int, total: int, force := false) -> void:
	if not force and totals.get(peer_id, 0) == total:
		return
	Net.broadcast(self, &"_rpc_score", [peer_id, total, _names.get(peer_id, "")])


func _add(peer_id: int, points: int) -> void:
	if points == 0 or peer_id == 0:
		return
	if not _names.has(peer_id):
		var p := Players.get_player(peer_id)
		if p != null:
			_names[peer_id] = p.display_name
	_set_total(peer_id, get_total(peer_id) + points)
	print("[Score] ", peer_id, " +", points, " -> ", get_total(peer_id))


func _on_phase(phase: int, _duration: float) -> void:
	if phase == Enums.Phase.HUNT:
		_hunt_start_msec = Time.get_ticks_msec()
	elif phase == Enums.Phase.ROLE_REVEAL:
		_round_open = true
		_hunt_start_msec = -1
		_dead_at.clear()
		_awards.reset_round()
		_scream_peak = 0.0
		last_awards = []
	elif phase == Enums.Phase.LOBBY and party_active and Net.is_server(self):
		_start_next_round.call_deferred()


func _survived() -> float:
	return 0.0 if _hunt_start_msec < 0 else (Time.get_ticks_msec() - _hunt_start_msec) / 1000.0


func _on_player_died(id: int, killer: int, _cause: StringName) -> void:
	var match_system := _match()
	if not Net.is_server(self) or not _round_open or match_system == null:
		return
	if match_system.get_role(id) != Enums.Role.VILLAGER:
		return
	if ChickenRebirth.is_chicken(Players.get_player(id)): # FIX(S21, Claude): I08 keeps the first death time
		return
	_dead_at[id] = _survived()
	_awards.on_villager_death(id, killer != 0 and match_system.get_role(killer) == Enums.Role.MAGE)
	if killer != 0 and match_system.get_role(killer) == Enums.Role.MAGE:
		_add(killer, tuning.mage_per_kill)


func _on_round_ended(winner: int, _reason: String) -> void:
	# I11: every peer reports its own loudest mic level (trusted: it's just for fun).
	if Net.is_server(self):
		_rpc_scream(_scream_peak)
		if _round_open and GameSettings.enabled(&"awards"):
			get_tree().create_timer(AWARDS_DELAY).timeout.connect(_send_awards)
	elif NetworkManager.is_in_session():
		_rpc_scream.rpc_id(1, _scream_peak)
	# WHY: the round can end inside the killing blow's own signal chain, before our player_died handler
	# ran; settle next frame so that last kill / death time is counted.
	if Net.is_server(self) and _round_open:
		_settle.call_deferred(winner, _survived())


func _settle(winner: int, total_time: float) -> void:
	var match_system := _match()
	if not _round_open or match_system == null:
		return
	_round_open = false
	if winner == Enums.Winner.MAGE:
		for mage: int in match_system.mage_ids():
			_add(mage, tuning.mage_win_bonus)
	for id in match_system.roles:
		if match_system.get_role(id) != Enums.Role.VILLAGER:
			continue
		var seconds: float = _dead_at.get(id, total_time)
		var points := int(seconds * tuning.villager_per_10s / 10.0)
		if winner == Enums.Winner.VILLAGERS:
			points += tuning.villager_win_bonus
		_add(id, points)


const AWARDS_DELAY := 1.0 ## s after round end, so every client's scream report is in


func _send_awards() -> void:
	var match_system := _match()
	if match_system == null or match_system.phase != Enums.Phase.RESULTS:
		return
	var hp := {}
	for p in Players.alive_with_role(Enums.Role.VILLAGER):
		hp[p.peer_id] = p.health.hp
	var names := _names.duplicate()
	for p in Players.all():
		names[p.peer_id] = p.display_name
	Net.broadcast(self, &"_rpc_awards", [_awards.pick(names, hp)])


@rpc("any_peer", "call_local", "reliable")
func _rpc_scream(peak: float) -> void:
	if Net.is_server(self):
		_awards.on_scream(Net.sender_id(self), peak)


@rpc("authority", "call_local", "reliable")
func _rpc_awards(list: Array) -> void:
	last_awards = list
	print("[Score] awards ", list.map(func(a: Dictionary) -> String: return "%s=%s" % [a["title"], a["name"]]))


## Starts the next mage's round, skipping players who left; ends the party when none are left.
func _start_next_round() -> void:
	var match_system := _match()
	if not party_active or not Net.is_server(self) or match_system == null \
			or match_system.phase != Enums.Phase.LOBBY:
		return
	while round_index < mage_order.size() and Players.get_player(mage_order[round_index]) == null:
		print("[Score] Skip mage turn of ", mage_order[round_index], " (left)")
		round_index += 1
	if round_index >= mage_order.size() or Players.all().size() < maxi(2, match_system.tuning.min_players):
		Net.broadcast(self, &"_rpc_party_ended", [standings()])
		return
	var mage: int = mage_order[round_index]
	round_index += 1
	Net.broadcast(self, &"_rpc_progress", [round_index, mage_order.size()])
	print("[Score] Party round ", round_index, "/", mage_order.size(), " mage ", mage)
	match_system.start_round(mage)
	if match_system.phase == Enums.Phase.LOBBY: # WHY: a silent refusal here used to leave the party stuck in the lobby.
		print("[Score] Party round ", round_index, " refused to start (players=", Players.all().size(), ")")


func _on_registered(id: int, player_name: String) -> void:
	_names[id] = player_name
	if not Net.is_server(self) or id == 1:
		return
	_restore_returning(id, player_name)
	_rpc_snapshot.rpc_id(id, totals, _names, party_active)
	_rpc_progress.rpc_id(id, round_index, round_total)


## I29 (S21), server: a player who left and joins again with the same name gets their points (and mage turn) back.
func _restore_returning(id: int, player_name: String) -> void:
	for old in totals.keys():
		if old != id and String(_names.get(old, "")) == player_name and Players.get_player(old) == null \
				and not multiplayer.get_peers().has(old):
			print("[Score] %s came back: %d -> %d keeps %d points" % [player_name, old, id, int(totals[old])])
			Net.broadcast(self, &"_rpc_move_total", [old, id])
			var i := mage_order.find(old)
			if i >= 0:
				mage_order[i] = id
			return


@rpc("authority", "call_local", "reliable")
func _rpc_move_total(old: int, id: int) -> void:
	var total := int(totals.get(old, 0))
	totals.erase(old)
	totals[id] = total
	_names[id] = _names.get(old, _names.get(id, ""))
	_names.erase(old)
	GameEvents.score_changed.emit(id, total)


func _on_session_ended(_message: String) -> void:
	party_active = false
	totals.clear()
	_names.clear()
	mage_order.clear()
	round_index = 0
	round_total = 0
	_round_open = false
	_party_autostarted = false


@rpc("authority", "call_local", "reliable")
func _rpc_score(peer_id: int, total: int, player_name: String) -> void:
	totals[peer_id] = total
	if player_name != "":
		_names[peer_id] = player_name
	GameEvents.score_changed.emit(peer_id, total)


@rpc("authority", "call_remote", "reliable")
func _rpc_snapshot(all_totals: Dictionary, names: Dictionary, active: bool) -> void:
	_names = names.duplicate()
	party_active = active
	for id in all_totals:
		_rpc_score(id, all_totals[id], "")


@rpc("authority", "call_local", "reliable")
func _rpc_progress(index: int, total: int) -> void:
	round_index = index
	round_total = total
	if index > 0 and index <= total and not Net.is_server(self):
		party_active = true # clients only learn party_active from snapshots otherwise


@rpc("authority", "call_local", "reliable")
func _rpc_party_ended(final: Array) -> void:
	party_active = false
	print("[Score] Party ended, winner ", final[0]["name"] if not final.is_empty() else "-")
	GameEvents.party_ended.emit(final)
