class_name ModifierManager
extends Node
## I09 round modifiers (S21). Owner: S21. Node `Systems/Modifiers`, system `&"modifiers"`, log `[Modifier]`.
## The host picks one in GAME SETTINGS (Modifiers tab, setting `modifier`: none · random · a modifier id). At
## ROLE_REVEAL the server resolves "random" and broadcasts the id once (`_rpc_modifier`); every peer patches tuning
## through `GameSettings.set_overlay()` and undoes it at LOBBY.
## Public API: `active` (id this round, &"" = none), `current() -> RoundModifier`, `static find(id)`,
## `static ids()`, signal `modifier_changed(id)` (every peer).
## Non-tuning effects: `tiny_mage` scales the Mage's look (here), `fog_night` is drawn by WorldManager,
## `last_villager_wings` gives the last-stand villager low gravity + a higher jump (here, from MatchManager.last_stand_id),
## `chicken_rebirth` (I08): the `ChickenRebirth` child (fallen villagers hatch again as chickens).
## NET: server decides; RPC on this fixed node. Late joiners get the id in `player_registered`.

## Fires on every peer when the round's modifier is set or cleared.
signal modifier_changed(id: StringName)

const TINY_SCALE := 0.6 # TUNE
## Starter set. Order = the dropdown order after none/random.
static var ALL: Array[RoundModifier] = [
	RoundModifier.make(&"chicken_chaos", "Chicken Chaos", "Fifty chickens.", {"chicken.count": 5.0}),
	RoundModifier.make(&"fog_night", "Fog Night", "A foggy night. Lanterns help."),
	RoundModifier.make(&"low_gravity", "Low Gravity", "Everyone jumps higher and falls softly.",
		{"villager.gravity_scale": 0.45, "mage.gravity_scale": 0.45, "villager.fall_damage_scale": 0.4, "mage.fall_damage_scale": 0.4}),
	RoundModifier.make(&"tiny_mage", "Tiny Mage", "The Mage is small and quick.",
		{"mage.height": TINY_SCALE, "mage.crouch_height": TINY_SCALE, "mage.radius": 0.8, "mage.walk_speed": 1.15, "mage.sprint_speed": 1.15}),
	RoundModifier.make(&"last_villager_wings", "Last Villager Gets Wings", "The last villager floats and jumps high."),
	RoundModifier.make(&"chicken_rebirth", "Chicken Rebirth", "Fallen villagers hatch again as chickens."),
]
const WINGS_TUNING := {"villager.gravity_scale": 0.35, "villager.jump_velocity": 1.35}

## Modifier id this round (&"" = none). Every peer.
var active: StringName = &""
var _wings := false


func _enter_tree() -> void:
	GameEvents.register_system(&"modifiers", self)
	# WHY: connect in _enter_tree so this runs before other systems' ROLE_REVEAL handlers (chickens spawn there).
	GameEvents.phase_changed.connect(_on_phase)


func _ready() -> void:
	var rebirth := ChickenRebirth.new()
	rebirth.name = "ChickenRebirth"
	add_child(rebirth)
	NetworkManager.player_registered.connect(func(id: int, _n: String) -> void:
		if Net.is_server(self) and id != 1 and active != &"":
			_rpc_modifier.rpc_id(id, String(active)))


## The modifier definitions' ids.
static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for m in ALL:
		out.append(m.id)
	return out


## Definition for `id`, or null.
static func find(id: StringName) -> RoundModifier:
	for m in ALL:
		if m.id == id:
			return m
	return null


## This round's modifier, or null.
func current() -> RoundModifier:
	return find(active)


func _process(_delta: float) -> void:
	if active != &"last_villager_wings":
		return
	var match_system := GameEvents.system(&"match") as MatchManager
	var want := match_system != null and match_system.last_stand_id != 0
	if want != _wings:
		_wings = want
		_apply_overlay()


func _on_phase(phase: int, _duration: float) -> void:
	if phase == Enums.Phase.ROLE_REVEAL and Net.is_server(self):
		var pick := GameSettings.choice(&"modifier")
		if pick == &"random":
			var pool := ids()
			pick = pool[randi() % pool.size()]
		Net.broadcast(self, &"_rpc_modifier", [String(pick) if find(pick) != null else ""])
	elif phase == Enums.Phase.LOBBY and active != &"":
		_set_active(&"")
	elif phase == Enums.Phase.HEAD_START:
		_apply_looks()


@rpc("authority", "call_local", "reliable")
func _rpc_modifier(id: String) -> void:
	if StringName(id) != active:
		_set_active(StringName(id))


func _set_active(id: StringName) -> void:
	active = id
	_wings = false
	_apply_overlay()
	_apply_looks()
	print("[Modifier] round modifier: ", id if id != &"" else &"none")
	modifier_changed.emit(id)


func _apply_overlay() -> void:
	var m := current()
	var overlay: Dictionary = m.tuning.duplicate() if m else {}
	if _wings:
		for k in WINGS_TUNING:
			overlay[k] = WINGS_TUNING[k]
	GameSettings.set_overlay(overlay)


## Tiny Mage: shrink every mage's look to match its smaller capsule (local; capsule size comes from tuning).
func _apply_looks() -> void:
	var tiny := active == &"tiny_mage"
	for p in Players.all():
		var visual := p.get_node_or_null(^"MageVisual") as Node3D
		if visual:
			visual.scale = Vector3.ONE * (TINY_SCALE if tiny and p.role == Enums.Role.MAGE else 1.0)
