class_name ChickenRebirth
extends Node
## I08 chicken rebirth (S21), part of ModifierManager (round modifier `chicken_rebirth`). Owner: S21.
## A villager who dies during HUNT comes back REBIRTH_DELAY s later as a player-controlled chicken where they fell
## (once per round): chicken look, quick, CHICKEN_HP, can't carry anything (InteractManager.may_carry), doesn't count
## as a living villager (the Mage still wins once every villager is down). A Mage killing a reborn chicken gets
## chicken power (PowerManager) and the second death is final; scoring keeps the first death time.
## Public API: static `is_chicken(player) -> bool` (meta &"reborn_chicken"), `reborn` (server: id -> true).
## NET: server decides on player_died and revives; `_rpc_look` swaps the look on every peer; ROLE_REVEAL/LOBBY clear it.

const META := &"reborn_chicken"
const REBIRTH_DELAY := 3.0 # TUNE: seconds dead before the chicken hatches
const CHICKEN_SPEED := 1.15 # TUNE: speed multiplier as a chicken
const CHICKEN_HP := 30.0 # TUNE: a chicken's hit points (one good knife)
const LOOK_SCALE := 2.4 # TUNE: chicken model scale on a player body

## Server: villagers already reborn this round.
var reborn := {}


## True when `player` is a reborn chicken right now. Any peer.
static func is_chicken(player: Node) -> bool:
	return player != null and player.has_meta(META)


func _ready() -> void:
	GameEvents.player_died.connect(_on_died)
	GameEvents.phase_changed.connect(func(phase: int, _d: float) -> void:
		if phase == Enums.Phase.ROLE_REVEAL or phase == Enums.Phase.LOBBY:
			_clear())


func _on_died(id: int, _killer: int, _cause: StringName) -> void:
	var mods := get_parent() as ModifierManager
	var match_system := GameEvents.system(&"match") as MatchManager
	if not Net.is_server(self) or mods == null or mods.active != &"chicken_rebirth" or match_system == null:
		return
	if match_system.phase != Enums.Phase.HUNT or match_system.get_role(id) != Enums.Role.VILLAGER or reborn.has(id):
		return
	var p := Players.get_player(id) as Player
	if p == null or is_chicken(p) or match_system.escaped_ids.has(id):
		return
	reborn[id] = true
	await get_tree().create_timer(REBIRTH_DELAY).timeout
	if match_system.phase != Enums.Phase.HUNT or not is_instance_valid(p) or p.is_alive:
		return
	p.health.revive()
	p.health.downs_used = 99 # WHY: a lethal fall kills a chicken outright instead of downing it
	p.set_speed_modifier(&"chicken", CHICKEN_SPEED)
	Net.broadcast(self, &"_rpc_look", [id, true])
	print("[Modifier] %d reborn as a chicken" % id)


@rpc("authority", "call_local", "reliable")
func _rpc_look(id: int, on: bool) -> void:
	var p := Players.get_player(id) as Player
	if p == null:
		return
	var villager := p.get_node_or_null(^"VillagerVisual") as Node3D
	if villager:
		villager.visible = not on
	var look := p.get_node_or_null(^"ChickenLook") as Node3D
	if on:
		p.set_meta(META, true)
		p.health.hp = CHICKEN_HP
		if look == null:
			var src := (load("res://game/chicken/chicken.tscn") as PackedScene).instantiate()
			look = (src.get_node(^"Body") as Node3D).duplicate() as Node3D
			src.free()
			look.name = "ChickenLook"
			look.scale = Vector3.ONE * LOOK_SCALE
			p.add_child(look)
		Sfx.play_3d(&"chicken_cluck", p.global_position + Vector3.UP, &"SFX", 20.0)
	else:
		p.remove_meta(META)
		if look:
			look.queue_free()


func _clear() -> void:
	for p in Players.all():
		if is_chicken(p):
			if Net.is_server(self):
				(p as Player).set_speed_modifier(&"chicken", 1.0)
			_rpc_look(p.peer_id, false)
	reborn.clear()
