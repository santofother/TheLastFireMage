class_name ChickenCoop
extends Node3D
## I03 chicken coop (S21). Owner: S21. Placed in the map (`town.tscn`, group `chicken_coop`).
## A villager carrying a chicken presses E here: the chicken is locked in for the rest of the round (hidden,
## invulnerable, so the Mage can't kill it) and the villager scores `ScoringTuning.coop_points`.
## Public API: `cooped` (count, every peer), `cooped_by` (server: peer -> chickens), signal `chicken_cooped(peer_id)`.
## NET: server decides (Interactable → `_on_interacted`); the count is mirrored with `_rpc_count`.
## Resets on `phase_changed(ROLE_REVEAL)` (ChickenManager respawns the flock). Setting `chicken_coop`.

## Fires on the server when a villager locks a chicken in.
signal chicken_cooped(peer_id: int)

## Chickens locked in this round. Every peer.
var cooped := 0
## Server: peer -> chickens they cooped this round.
var cooped_by := {}
var _label: Label3D


func _ready() -> void:
	var area := $Interactable as Interactable
	area.condition = _can_use
	area.prompt_provider = func(_p: Node) -> String: return "Lock chicken in the coop"
	area.interacted.connect(_on_interacted)
	_label = $Count as Label3D
	GameEvents.phase_changed.connect(func(phase: int, _d: float) -> void:
		if phase == Enums.Phase.ROLE_REVEAL or phase == Enums.Phase.LOBBY:
			cooped = 0
			cooped_by.clear()
			_show())
	NetworkManager.player_registered.connect(func(id: int, _n: String) -> void:
		if Net.is_server(self) and id != 1:
			_rpc_count.rpc_id(id, cooped))
	_show()


func _can_use(player: Node) -> bool:
	var manager := GameEvents.system(&"interact") as InteractManager
	return GameSettings.enabled(&"chicken_coop") and manager != null and player.role == Enums.Role.VILLAGER \
		and manager.carried_kind(player.peer_id) == &"chicken"


func _on_interacted(player: Node) -> void: # NET: server only
	var manager := GameEvents.system(&"interact") as InteractManager
	var chicken := manager.carried_by(player.peer_id) as Chicken if manager else null
	if chicken == null or not _can_use(player):
		return
	manager.force_release(player.peer_id)
	chicken.on_hidden(self)
	chicken.health.invulnerable = true
	cooped_by[player.peer_id] = int(cooped_by.get(player.peer_id, 0)) + 1
	var scoring := GameEvents.system(&"scoring") as ScoringManager
	if scoring:
		scoring.award_points(player.peer_id, scoring.tuning.coop_points, "coop")
	print("[Chicken] %d locked %s in the coop" % [player.peer_id, chicken.name])
	chicken_cooped.emit(player.peer_id)
	Net.broadcast(self, &"_rpc_count", [cooped + 1])


@rpc("authority", "call_local", "reliable")
func _rpc_count(count: int) -> void:
	cooped = count
	_show()
	if count > 0 and is_inside_tree():
		Sfx.play_3d(&"coop_lock", global_position + Vector3.UP, &"SFX", 20.0)


func _show() -> void:
	if _label:
		_label.text = "COOP · %d safe" % cooped if cooped > 0 else "COOP"
		_label.visible = GameSettings.enabled(&"chicken_coop")
	visible = true
