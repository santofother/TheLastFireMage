class_name ChickenManager
extends Node3D
## Spawns and tracks chickens. Owner: S06. Registered as GameEvents.system(&"chickens").
## NET: server spawns chickens into `$Chickens` through `$ChickenSpawner` (MultiplayerSpawner), at nodes in
## group `chicken_spawn`. Chickens are server-simulated.
## Lobby: when hosting starts the server spawns `tuning.count`. Round hook: on `phase_changed(ROLE_REVEAL)`
## the server clears and spawns a fresh `tuning.count`.
## Firestorm: on every `firestorm_stage` the server tops the flock back up to `tuning.count` inside the zone.
## Respawn: if `tuning.respawn_time > 0`, a killed chicken is replaced after that many seconds (server).
## Public API: `spawn_chickens(count)`, `clear_chickens()`, `get_chickens()`, `alive_count()`, `tuning`.

const CHICKEN_SCENE := preload("res://game/chicken/chicken.tscn")
## Used if the map has no `chicken_spawn` markers.
const FALLBACK_SPAWN := Vector3(0, 0.5, 0)

var tuning: ChickenTuning
var _next_id := 1

@onready var chickens_root: Node3D = $Chickens
@onready var spawner: MultiplayerSpawner = $ChickenSpawner


func _enter_tree() -> void:
	GameEvents.register_system(&"chickens", self)


func _ready() -> void:
	tuning = Tuning.load_tuning("res://game/chicken/tuning_chicken.tres", "chicken") as ChickenTuning
	spawner.spawn_function = _spawn_chicken
	GameEvents.phase_changed.connect(_on_phase_changed)
	GameEvents.chicken_killed.connect(_on_chicken_killed)
	GameEvents.firestorm_stage.connect(_on_firestorm_stage)
	NetworkManager.session_ended.connect(func(_r: String) -> void: clear_chickens())
	# WHY: playtesters run around the lobby before any round; chickens should be there from the start.
	NetworkManager.hosting_started.connect(func() -> void:
		if alive_count() == 0:
			spawn_chickens.call_deferred(tuning.count))


## I22 (S21). Owner peer: put the chicken `player` carries on its head, or back in its hands.
func request_hat(player: Node) -> void:
	if Net.is_server(self):
		_rpc_hat(player.name)
	else:
		_rpc_hat.rpc_id(1, player.name)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_hat(player_name: StringName) -> void:
	if not Net.is_server(self) or not GameSettings.enabled(&"chicken_hat"):
		return
	var player: Node = null
	for p in Players.all():
		if p.name == player_name:
			player = p
	if player == null or (Net.sender_id(self) != 0 and Net.sender_id(self) != player.get_multiplayer_authority()):
		return
	for c in get_chickens():
		if c.carrier_id == player.peer_id:
			c.server_set_hat(not c.on_head)
			return


## NET: server only. Spawns `count` chickens spread over the `chicken_spawn` markers (random jitter).
## Optional `zone_radius` > 0 limits markers to those inside that horizontal radius around `zone_center`.
func spawn_chickens(count: int, zone_center: Vector3 = Vector3.ZERO, zone_radius: float = 0.0) -> void:
	if not Net.is_server(self):
		return
	var spawns := get_tree().get_nodes_in_group(&"chicken_spawn")
	if zone_radius > 0.0:
		var inside: Array[Node] = []
		for m in spawns:
			var d := (m as Node3D).global_position - zone_center
			if Vector2(d.x, d.z).length() <= zone_radius:
				inside.append(m)
		spawns = inside
	spawns.shuffle()
	for i in count:
		var base: Vector3 = (spawns[i % spawns.size()] as Node3D).global_position if not spawns.is_empty() \
			else (zone_center + Vector3(0, 0.5, 0) if zone_radius > 0.0 else FALLBACK_SPAWN)
		var jitter := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) if i >= spawns.size() \
			else Vector3.ZERO
		var pos := base + jitter + Vector3(0, 0.2, 0)
		spawner.spawn({"name": "Chicken%d" % _next_id, "pos": pos})
		print("[Chicken] Chicken%d at (%.0f, %.0f, %.0f)" % [_next_id, pos.x, pos.y, pos.z])
		_next_id += 1
	print("[Chicken] Spawned %d (alive %d)" % [count, alive_count()])


## NET: server only. Removes all chickens (round reset). Also runs locally when the session ends.
func clear_chickens() -> void:
	for c in get_chickens():
		c.queue_free()


## All chicken nodes (every peer).
func get_chickens() -> Array[Node]:
	return chickens_root.get_children()


## Living chickens (every peer).
func alive_count() -> int:
	var n := 0
	for c in get_chickens():
		if not c.is_queued_for_deletion() and (c as Chicken).health.is_alive:
			n += 1
	return n


func _spawn_chicken(data: Dictionary) -> Node: # every peer (spawner)
	var c := CHICKEN_SCENE.instantiate() as Chicken
	c.name = data["name"]
	c.tuning = tuning
	c.position = data["pos"]
	c.home = data["pos"]
	return c


func _on_phase_changed(phase: int, _duration: float) -> void:
	if phase == Enums.Phase.ROLE_REVEAL and Net.is_server(self):
		clear_chickens()
		spawn_chickens(tuning.count)


# FIX(S16, Claude): user request, the flock is topped back up to `tuning.count` every time the firestorm
# wall closes in (each stage), inside the new safe zone, so mage power can keep growing.
func _on_firestorm_stage(_stage: int, center: Vector3, radius: float, _req: float, _next: float) -> void:
	if not Net.is_server(self):
		return
	var missing := tuning.count - alive_count()
	if missing > 0:
		spawn_chickens(missing, center, radius)


func _on_chicken_killed(_killer_id: int, _pos: Vector3) -> void:
	if tuning.respawn_time > 0.0 and Net.is_server(self):
		get_tree().create_timer(tuning.respawn_time).timeout.connect(func() -> void:
			if alive_count() < tuning.count:
				spawn_chickens(1))
