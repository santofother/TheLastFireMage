class_name BoatPart
extends Node3D
## I01 boat part (S21). Owner: S21. A crate villagers carry to any `boat_mooring` marker (ObjectiveManager
## delivers it automatically within ObjectiveTuning.deliver_radius). Implements the Carryable interface
## (ARCHITECTURE §Interact). The Mage can't pick parts up or burn them (v1).
## Public API: `carrier_id` (synced), `home`.
## NET: server simulates (authority 1), spawned by ObjectiveManager's `PartSpawner` (data {name, pos});
## $Sync replicates position and carrier_id. Dropped/thrown parts land on the ground below the release point.

## Peer carrying this part (0 = on the ground). Synced.
var carrier_id := 0
## Where it was spawned (it goes back here if it falls off the world).
var home := Vector3.ZERO


func _ready() -> void:
	add_to_group(&"boat_parts")
	if home == Vector3.ZERO:
		home = global_position
	var area := $Interactable as Interactable
	area.condition = func(player: Node) -> bool:
		return GameSettings.enabled(&"escape_boat") and player.role == Enums.Role.VILLAGER
	area.prompt_provider = func(_p: Node) -> String: return "Pick up boat part"


func _physics_process(_delta: float) -> void:
	if carrier_id == 0:
		return
	var carrier := Players.get_player(carrier_id) as Node3D
	if carrier:
		var socket := carrier.get(&"carry_socket") as Node3D
		global_transform = socket.global_transform if socket else carrier.global_transform


# ------------------------------------------------------------------ Carryable (S10 calls on the server)

## Carryable: a part on the ground can be picked up.
func can_be_carried() -> bool:
	return carrier_id == 0


## Carryable: parts are heavy.
func carry_speed_multiplier() -> float:
	var objectives := GameEvents.system(&"objectives") as ObjectiveManager
	return objectives.tuning.part_carry_speed if objectives else 0.85


## Carryable, NET: server only.
func on_picked_up(carrier: Node3D) -> void:
	carrier_id = int(carrier.get(&"peer_id"))


## Carryable, NET: server only. Lands on the ground under the release point (pushed a little by a throw).
func on_dropped(pos: Vector3, impulse: Vector3) -> void:
	carrier_id = 0
	rotation = Vector3.ZERO
	var spot := pos + Vector3(impulse.x, 0.0, impulse.z) * 0.25
	var ray := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 1.0, spot + Vector3.DOWN * 30.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	global_position = (hit.position as Vector3) if not hit.is_empty() else home


## Carryable: parts can't be hidden; dropped where the carrier stands.
func on_hidden(_spot: Node3D) -> void:
	on_dropped(global_position, Vector3.ZERO)


## Carryable.
func on_unhidden() -> void:
	pass
