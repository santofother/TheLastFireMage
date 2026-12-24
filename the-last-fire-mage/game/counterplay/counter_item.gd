class_name CounterItem
extends Node3D
## A throwable villager tool (bucket, clay pot, fishing net). Owner: S15.
## Implements the CARRYABLE interface of the interact system (ARCHITECTURE §Interact), so pick up / drop /
## throw come from S10. Kinds: &"bucket" (stun + puts out Ignite), &"pot" (short stagger), &"net" (area stun:
## opens where it hits or lands and stuns + slows every mage within `net_radius`).
## NET: server simulates (authority 1); clients show synced state ($Sync: net_pos, state, carrier_id).
## Spawned by CounterplayManager's MultiplayerSpawner (data: name, pos, kind, break_chance).
## Flight (server): ballistic, swept against the mage (-> manager applies the effect, item breaks) and the
## world. On world impact it breaks with probability `break_chance` (dead-area items 0.9), else stays. A dead
## player's item that touches a living villager is caught: it drops straight down and cannot break.
## Public API: `kind`, `state`, `carrier_id`, `break_chance`, `thrower_id`, signals `hit_mage`, `broke`.
## S21 I02: `filled` (synced): a bucket carried near water fills (ObjectiveManager.server_bucket_fill); a full bucket
## that lands or hits someone splashes (ObjectiveManager.server_bucket_splash) and is empty again.
## S21b I02: kind &"tub" (spawned by ObjectiveManager at each well, setting `bucket_tub`): a big washtub that fills
## like a bucket and splashes for `tub_delay_mult` buckets. Full, it is slow for one carrier; while another living
## villager walks within `tub_help_radius` the server records them in `helper_id` (synced) and the carry is fast.
## Tubs never break. The server re-applies the carrier's speed whenever `filled` or the helper changes.

enum State { IDLE, CARRIED, AIR }

## Server: the item hit the mage (before the effect is applied).
signal hit_mage(mage: Node)
## Server: the item broke (hit or ground impact).
signal broke

const GRAVITY := 9.8
const KILL_Y := -20.0
## Items above this height are on the dead players' layer and only ghosts can see them.
const DEAD_LAYER_MIN_Y := 21.0 # CONTRACT: below SpectatorTuning.camera_height (24), above the tallest roof (~19)

## Item type, set at spawn on every peer.
var kind: StringName = &"bucket"
var state := State.IDLE
var carrier_id := 0
## Chance to break when it lands on the ground (server). 0 for normal item_spawn items.
var break_chance := 0.0
## Peer id of whoever threw it last (stun cooldown source).
var thrower_id := 0
## S24: where this lies or flies while nobody carries it (synced on change). Not updated while carried, so the
## network never fights the carrier's hands. INF until the server set it.
var net_pos := Vector3.INF
var velocity := Vector3.ZERO
var home := Vector3.ZERO
var _thrown := false # NET: server. In flight from a throw (not a plain drop); a net opens where it lands.
## S21 I02: a bucket full of water (synced). Slower to carry; splashes where it lands.
var filled := false
## S21b: peer id of the villager helping carry this full tub (0 = none). Synced; server decides.
var helper_id := 0
var _water: MeshInstance3D
var _speed_sent := -1.0 # NET: server. Last carry speed sent to the carrier (so it only goes out on a change).

@onready var _mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	add_to_group(&"counter_items")
	process_priority = 1 # WHY: after the carrier's visual has placed the hands
	if home == Vector3.ZERO:
		home = global_position
	var area := $Interactable as Interactable
	area.kind = kind
	area.prompt = "Pick up %s" % kind
	_apply_look()


func _process(_delta: float) -> void:
	if carrier_id != 0 and state == State.CARRIED:
		_follow_hands()
	if (kind == &"bucket" or kind == &"tub") and (_water != null) != filled:
		_show_water()
	var held_by_ghost := state == State.CARRIED and carrier_id == 0
	var spectator := GameEvents.system(&"spectator") as SpectatorManager
	var ghost_view := spectator != null and spectator.is_spectating
	_mesh.visible = not held_by_ghost and (not in_dead_layer() or ghost_view)


## True while resting on the dead players' layer (a ghost may pick it up).
func in_dead_layer() -> bool:
	return state == State.IDLE and global_position.y >= DEAD_LAYER_MIN_Y


## NET: server only. A ghost picked this up; it is hidden until thrown.
func take_by_ghost(ghost_id: int) -> void:
	thrower_id = ghost_id
	state = State.CARRIED


## NET: server only. Launches a ghost's held item from the glass layer.
func throw_by_ghost(from: Vector3, impulse: Vector3) -> void:
	global_position = from
	velocity = impulse
	state = State.AIR
	_thrown = true


# S25: called every physics tick and every drawn frame while carried.
func _follow_hands() -> void:
	var carrier := Players.get_player(carrier_id) as Node3D
	if carrier:
		var socket := carrier.get(&"carry_socket") as Node3D
		global_transform = socket.global_transform if socket else carrier.global_transform


func _physics_process(delta: float) -> void:
	if carrier_id != 0 and state == State.CARRIED:
		var carrier := Players.get_player(carrier_id) as Node3D
		if carrier and (kind == &"bucket" or kind == &"tub") and Net.is_server(self):
			var objectives := GameEvents.system(&"objectives") as ObjectiveManager
			if not filled and objectives and objectives.server_bucket_fill(carrier.global_position):
				filled = true
				print("[Objectives] %s %s filled by %d" % [kind, name, carrier_id])
			if kind == &"tub":
				_server_check_helper(carrier)
			_server_send_speed(carrier)
		_follow_hands()
		return
	if state == State.AIR and Net.is_server(self):
		_fly(delta)
	_sync_loose(delta)


# S24: loose motion. The server publishes its position; clients glide to it (and jump when it is far away).
func _sync_loose(delta: float) -> void:
	if Net.is_server(self):
		net_pos = position
	elif net_pos.is_finite() and not position.is_equal_approx(net_pos):
		position = net_pos if position.distance_to(net_pos) > 4.0 else position.lerp(net_pos, 1.0 - exp(-18.0 * delta))


func _fly(delta: float) -> void: # NET: server only
	velocity.y -= GRAVITY * delta
	var from := global_position
	var to := from + velocity * delta
	var target := _target_hit(from, to)
	if target != null:
		global_position = to
		_splash(to)
		if target.role == Enums.Role.MAGE:
			hit_mage.emit(target)
		var manager := GameEvents.system(&"counterplay") as CounterplayManager
		if manager:
			manager.apply_item_hit(self, target)
		if kind == &"tub": # S21b: too big to break; it just drops
			velocity = Vector3.ZERO
			state = State.IDLE
			return
		_break("hit %s" % ("mage" if target.role == Enums.Role.MAGE else "villager"))
		return
	if break_chance > 0.0 and _villager_hit(from, to):
		print("[Counterplay] %s %s caught by a living villager" % [kind, name])
		break_chance = 0.0
		velocity = Vector3.ZERO
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		global_position = hit.position + Vector3.UP * 0.05
		velocity = Vector3.ZERO
		state = State.IDLE
		_splash(global_position)
		var opened := kind == &"net" and _thrown
		_thrown = false
		if opened:
			var manager := GameEvents.system(&"counterplay") as CounterplayManager
			if manager and manager.net_burst(self, global_position) > 0:
				_break("net caught the mage")
				return
		if randf() < break_chance:
			_break("hit the ground")
			return
		break_chance = 0.0 # WHY: it landed intact, so living villagers can use it like any other item.
		return
	global_position = to
	if to.y < KILL_Y:
		global_position = home
		velocity = Vector3.ZERO
		state = State.IDLE


func _villager_hit(from: Vector3, to: Vector3) -> bool:
	for v in Players.alive_with_role(Enums.Role.VILLAGER):
		var base: Vector3 = v.global_position
		var height: float = v.tuning.height if v.tuning else 1.0
		for t in [0.0, 0.5, 1.0]:
			var p := from.lerp(to, t)
			if p.y >= base.y - 0.1 and p.y <= base.y + height \
					and Vector2(p.x - base.x, p.z - base.z).length() <= 0.6:
				return true
	return false


## First stunnable player whose body the segment passes through (cylinder around the player's axis):
## any living mage, or another living villager when a living villager threw it (never the thrower).
func _target_hit(from: Vector3, to: Vector3) -> Node:
	var manager := GameEvents.system(&"counterplay") as CounterplayManager
	var radius := (manager.tuning.hit_radius if manager else 0.45) + 0.3
	for m in CounterplayManager.stun_targets(thrower_id):
		var base: Vector3 = m.global_position
		var height: float = m.tuning.height if m.tuning else 1.8
		for t in [0.0, 0.5, 1.0]:
			var p := from.lerp(to, t)
			if p.y >= base.y - 0.1 and p.y <= base.y + height \
					and Vector2(p.x - base.x, p.z - base.z).length() <= radius:
				return m
	return null


func _splash(pos: Vector3) -> void: # NET: server only (I02)
	if not filled:
		return
	filled = false
	var objectives := GameEvents.system(&"objectives") as ObjectiveManager
	if objectives:
		objectives.server_bucket_splash(pos, thrower_id, objectives.tuning.tub_delay_mult if kind == &"tub" else 1.0)


# NET: server. Another living villager within tub_help_radius of the carrier helps (closest one wins).
func _server_check_helper(carrier: Node3D) -> void:
	var objectives := GameEvents.system(&"objectives") as ObjectiveManager
	var best := 0
	var best_d := objectives.tuning.tub_help_radius if objectives else 2.5
	for v: Player in Players.alive_with_role(Enums.Role.VILLAGER):
		var d: float = (v.global_position - carrier.global_position).length()
		if v != carrier and not v.health.is_downed and d <= best_d:
			best = v.peer_id
			best_d = d
	if best != helper_id:
		helper_id = best
		print("[Objectives] tub %s helper %d" % [name, helper_id])


# NET: server. Re-sends the carrier's carry slow when it changed (bucket filled, tub helper came or went).
func _server_send_speed(carrier: Node) -> void:
	var mult := carry_speed_multiplier()
	if is_equal_approx(mult, _speed_sent):
		return
	_speed_sent = mult
	if carrier.has_method(&"set_speed_modifier"):
		carrier.call(&"set_speed_modifier", &"carry", mult)


func _show_water() -> void:
	if filled and _water == null:
		_water = MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.15 if kind != &"tub" else 0.14 # the tub's mesh is scaled up
		disc.bottom_radius = disc.top_radius
		disc.height = 0.02
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 0.6, 0.95, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc.material = mat
		_water.mesh = disc
		_water.position.y = 0.27 if kind != &"tub" else 0.1
		_mesh.add_child(_water)
	elif not filled and _water != null:
		_water.queue_free()
		_water = null


func _break(why: String) -> void: # NET: server only
	print("[Counterplay] %s %s broke (%s)" % [kind, name, why])
	broke.emit()
	state = State.IDLE
	queue_free()


func _apply_look() -> void:
	var mat := StandardMaterial3D.new()
	match kind:
		&"bucket":
			mat.albedo_color = Color(0.35, 0.55, 0.85)
		&"pot":
			mat.albedo_color = Color(0.75, 0.4, 0.25)
		&"tub":
			mat.albedo_color = Color(0.5, 0.36, 0.22)
		_:
			mat.albedo_color = Color(0.8, 0.75, 0.55)
	_mesh.material_override = mat
	if kind == &"net":
		_mesh.scale = Vector3(1.6, 0.4, 1.6)
	elif kind == &"tub":
		_mesh.scale = Vector3(3.2, 1.3, 3.2)
		_mesh.position.y = 0.2
		var zone := SphereShape3D.new() # WHY: the scene's zone shape is shared by every item
		zone.radius = 1.0
		($Interactable/Zone as CollisionShape3D).shape = zone
		($Interactable as Interactable).prompt = "Pick up the tub"


# ------------------------------------------------------------------ Carryable (S10 calls on the server)

## Carryable: free items on the ground can be picked up.
func can_be_carried() -> bool:
	return carrier_id == 0 and state != State.AIR


## Carryable: carrier speed multiplier.
func carry_speed_multiplier() -> float:
	var objectives := GameEvents.system(&"objectives") as ObjectiveManager
	if kind == &"tub" and objectives:
		if not filled:
			return objectives.tuning.tub_empty_speed
		return objectives.tuning.tub_team_speed if helper_id != 0 else objectives.tuning.tub_alone_speed
	if filled and objectives:
		return objectives.tuning.full_bucket_speed
	var manager := GameEvents.system(&"counterplay") as CounterplayManager
	return manager.tuning.carry_speed_mult if manager else 0.9


## Carryable, NET: server only.
func on_picked_up(carrier: Node3D) -> void:
	_speed_sent = carry_speed_multiplier() # InteractManager applies this one itself
	carrier_id = int(carrier.get(&"peer_id"))
	thrower_id = carrier_id
	state = State.CARRIED
	velocity = Vector3.ZERO


## Carryable, NET: server only. `impulse` = throw velocity (zero = plain drop, which falls but never breaks).
func on_dropped(pos: Vector3, impulse: Vector3) -> void:
	carrier_id = 0
	helper_id = 0
	_speed_sent = -1.0
	global_position = pos
	net_pos = position # WHY: must travel in the same update as carrier_id = 0
	velocity = impulse
	state = State.AIR
	_thrown = not impulse.is_zero_approx()


## Carryable: items can't be hidden.
func on_hidden(_spot: Node3D) -> void:
	on_dropped(global_position, Vector3.ZERO)


## Carryable.
func on_unhidden() -> void:
	state = State.IDLE
