class_name ObjectiveManager
extends Node3D
## Round objectives (S21). Owner: S21. Node `Systems/Objectives`, registered as GameEvents.system(&"objectives").
## I01 escape boat: `boat_parts` crates (BoatPart, Carryable) spawn at HEAD_START; a villager carrying one near any
## `boat_mooring` marker delivers it. With every part in, the boat is called once the storm reaches
## `boat_call_stage` (final · 2 · 3): it heads for a mooring inside the current safe ring (villagers see the spot,
## the Mage doesn't), moors after ObjectiveTuning.boat_arrive_time, waits boat_board_time, then sails with every
## living villager within boat_board_radius of the mooring. They escape (MatchManager.server_escape): spectators
## for the rest of the round, full survival score + escape_points.
## I02 bucket brigade: a counterplay bucket carried near a water source (mooring, `well` node, or wading) fills; a
## full bucket thrown so it lands near the storm edge holds the storm back (FirestormManager.request_delay).
## Settings: escape_boat, boat_call_stage, boat_parts (Villagers); bucket_brigade, bucket_delay (Firestorm).
## Public API: `tuning`, `parts_needed`, `parts_delivered`, `boat_state` (BOAT_*), `boat_mooring` (index into
## `moorings()`), `boat_left` (s), `aboard` (peer ids), `escaped_count`, `moorings() -> Array[Node3D]`,
## `mooring_label(i)`, `status_text(player) -> String` (HUD line); server `server_escape(id)`,
## `server_bucket_fill(carrier_pos) -> bool`, `server_bucket_splash(pos, thrower_id, mult) -> float`, `tubs()`.
## S21b: wells (group `well`: `Well` props + the Cistern marker) are water sources; at HEAD_START the server
## spawns one tub (CounterItem kind &"tub") next to each well (setting `bucket_tub`). The HUD line shows the tub
## carrier/helper hint before the boat line.
## NET: server decides everything; parts come from `PartSpawner`; state reaches peers in reliable RPCs
## (`_rpc_state` also brings late joiners up to date).

const BOAT_NONE := 0
const BOAT_COMING := 1
const BOAT_DOCKED := 2
const BOAT_GONE := 3
const _PART_SPACING := 10.0 # m between spawned parts (relaxed if the map is small)
const _PART_MOORING_GAP := 12.0 # m spawned parts keep from any mooring (relaxed if the map is small)

var tuning: ObjectiveTuning
## Parts this round needs (setting boat_parts). Every peer.
var parts_needed := 5
## Parts delivered at moorings this round. Every peer.
var parts_delivered := 0
## BOAT_NONE / COMING / DOCKED / GONE. Every peer.
var boat_state := BOAT_NONE
## Index into moorings() the boat goes to (-1 = none). Every peer.
var boat_mooring := -1
## Seconds left in the current boat state (COMING: until it moors; DOCKED: until it sails). Every peer.
var boat_left := 0.0
## Peer ids standing aboard (within boat_board_radius) while it is moored. Every peer.
var aboard: Array = []
## Villagers who escaped this round. Every peer.
var escaped_count := 0

var _parts: Node3D
var _part_spawner: MultiplayerSpawner
var _part_seq := 0 # server
var _boat: Node3D # visuals (not headless)
var _beacon: Node3D # villagers' landing-spot marker (not headless)
var _landmarks := false # bollard + name sign at each mooring built (not headless)


func _enter_tree() -> void:
	GameEvents.register_system(&"objectives", self)


func _ready() -> void:
	tuning = Tuning.load_tuning("res://game/objectives/tuning_objectives.tres", "objectives") as ObjectiveTuning
	_parts = Node3D.new()
	_parts.name = "Parts"
	add_child(_parts)
	_part_spawner = MultiplayerSpawner.new()
	_part_spawner.name = "PartSpawner"
	_part_spawner.spawn_function = _spawn_part
	add_child(_part_spawner)
	_part_spawner.spawn_path = _part_spawner.get_path_to(_parts)
	GameEvents.phase_changed.connect(_on_phase)
	NetworkManager.player_registered.connect(_on_registered)
	NetworkManager.session_ended.connect(func(_r: String) -> void: _reset())


## Every `boat_mooring` marker on the map, sorted by name (same order on every peer).
func moorings() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for m in get_tree().get_nodes_in_group(&"boat_mooring"):
		out.append(m as Node3D)
	out.sort_custom(func(a: Node3D, b: Node3D) -> bool: return String(a.name) < String(b.name))
	return out


## Display name of mooring `i` (its `label` meta, else the node name).
func mooring_label(i: int) -> String:
	var list := moorings()
	if i < 0 or i >= list.size():
		return "?"
	return String(list[i].get_meta(&"label", list[i].name))


## One HUD line for `player` (empty when there's nothing to say). Villagers and dead players see the parts and
## the landing spot; the Mage only learns about the boat once it has moored.
func status_text(player: Node) -> String:
	var tub := _tub_line(player)
	if not tub.is_empty():
		return tub
	if not GameSettings.enabled(&"escape_boat") or player == null or moorings().is_empty():
		return ""
	var match_system := GameEvents.system(&"match") as MatchManager
	if match_system == null or (match_system.phase != Enums.Phase.HUNT and match_system.phase != Enums.Phase.HEAD_START):
		return ""
	var mage := int(player.get(&"role")) == Enums.Role.MAGE
	match boat_state:
		BOAT_COMING:
			return "" if mage else "BOAT COMING · %s in %d s" % [mooring_label(boat_mooring).to_upper(), ceili(boat_left)]
		BOAT_DOCKED:
			if mage:
				return "A BOAT IS AT %s · sails in %d s" % [mooring_label(boat_mooring).to_upper(), ceili(boat_left)]
			var on := aboard.has(int(player.get(&"peer_id")))
			return "BOAT AT %s · sails in %d s · %s" % [mooring_label(boat_mooring).to_upper(), ceili(boat_left),
				"YOU'RE ABOARD" if on else "GET ABOARD!"]
		BOAT_GONE:
			return "THE BOAT SAILED · %d escaped" % escaped_count
	if mage:
		return ""
	if parts_delivered >= parts_needed:
		return "BOAT PARTS %d/%d · boat comes with ring %d" % [parts_delivered, parts_needed, _call_stage()]
	return "BOAT PARTS %d/%d · carry them to any mooring" % [parts_delivered, parts_needed]


# ------------------------------------------------------------------ round flow

func _on_phase(phase: int, _duration: float) -> void:
	if phase == Enums.Phase.ROLE_REVEAL or phase == Enums.Phase.LOBBY:
		_reset()
	elif phase == Enums.Phase.HEAD_START and Net.is_server(self):
		if GameSettings.enabled(&"escape_boat") and not moorings().is_empty():
			_spawn_parts()
		if GameSettings.enabled(&"bucket_brigade") and GameSettings.enabled(&"bucket_tub"):
			_spawn_tubs()


func _reset() -> void:
	if Net.is_server(self) and _parts:
		for p in _parts.get_children():
			p.queue_free()
	parts_delivered = 0
	boat_state = BOAT_NONE
	boat_mooring = -1
	boat_left = 0.0
	aboard = []
	escaped_count = 0
	_show_boat()


func _call_stage() -> int:
	var storm := GameEvents.system(&"firestorm") as FirestormManager
	var rings := storm.ring_count() if storm else 3
	var pick := String(GameSettings.choice(&"boat_call_stage"))
	return rings if pick == "final" or not pick.is_valid_int() else mini(int(pick), rings)


func _physics_process(delta: float) -> void:
	if not _landmarks and DisplayServer.get_name() != "headless" and not moorings().is_empty():
		_build_landmarks()
	if boat_left > 0.0:
		boat_left = maxf(0.0, boat_left - delta)
	if not Net.is_server(self) or not GameSettings.enabled(&"escape_boat"):
		return
	var match_system := GameEvents.system(&"match") as MatchManager
	if match_system == null or (match_system.phase != Enums.Phase.HUNT and match_system.phase != Enums.Phase.HEAD_START):
		return
	_check_deliveries()
	match boat_state:
		BOAT_NONE:
			if parts_delivered >= parts_needed and match_system.phase == Enums.Phase.HUNT and _storm_ready():
				_call_boat()
		BOAT_COMING:
			if boat_left <= 0.0:
				Net.broadcast(self, &"_rpc_boat", [BOAT_DOCKED, boat_mooring, tuning.boat_board_time])
		BOAT_DOCKED:
			var now := _villagers_aboard()
			if now != aboard:
				Net.broadcast(self, &"_rpc_aboard", [now])
			if boat_left <= 0.0:
				_sail(now)


func _storm_ready() -> bool:
	var storm := GameEvents.system(&"firestorm") as FirestormManager
	if storm == null or not GameSettings.enabled(&"storm_on"):
		return true
	return storm.stage >= _call_stage()


func _check_deliveries() -> void:
	var interact := GameEvents.system(&"interact") as InteractManager
	if interact == null:
		return
	var list := moorings()
	for v in Players.alive_with_role(Enums.Role.VILLAGER):
		var part := interact.carried_by(v.peer_id) as BoatPart
		if part == null:
			continue
		for m in list:
			if _flat_distance(v.global_position, m.global_position) <= tuning.deliver_radius:
				interact.force_release(v.peer_id)
				part.queue_free()
				print("[Objectives] part delivered by %d at %s (%d/%d)" % [v.peer_id, m.name, parts_delivered + 1, parts_needed])
				Net.broadcast(self, &"_rpc_parts", [parts_delivered + 1, parts_needed, m.global_position])
				break


func _call_boat() -> void:
	var list := moorings()
	var storm := GameEvents.system(&"firestorm") as FirestormManager
	var ring: Dictionary = storm.next_ring() if storm and storm.stage > 0 else {}
	var final_ring: Dictionary = {}
	if storm and not storm.planned_rings().is_empty():
		final_ring = storm.planned_rings()[-1]
	var best := 0
	var best_score := INF
	for i in list.size():
		var pos := list[i].global_position
		var score := 0.0
		if not ring.is_empty():
			score = _flat_distance(pos, ring["center"]) - float(ring["radius"]) # < 0: inside the current ring
		if not final_ring.is_empty() and _flat_distance(pos, final_ring["center"]) <= float(final_ring["radius"]):
			score -= 1000.0 # prefer the mooring the final ring was planned around
		if score < best_score:
			best_score = score
			best = i
	print("[Objectives] boat called to %s" % list[best].name)
	Net.broadcast(self, &"_rpc_boat", [BOAT_COMING, best, tuning.boat_arrive_time])


func _villagers_aboard() -> Array:
	var out: Array = []
	var list := moorings()
	if boat_mooring < 0 or boat_mooring >= list.size():
		return out
	var spot := list[boat_mooring].global_position
	for v in Players.alive_with_role(Enums.Role.VILLAGER):
		if not v.health.is_downed and _flat_distance(v.global_position, spot) <= tuning.boat_board_radius \
				and absf(v.global_position.y - spot.y) < 4.0:
			out.append(v.peer_id)
	out.sort()
	return out


func _sail(on_board: Array) -> void:
	print("[Objectives] boat sails with %s" % [on_board])
	Net.broadcast(self, &"_rpc_boat", [BOAT_GONE, boat_mooring, 0.0])
	for id in on_board:
		server_escape(int(id))


## NET: server only. Villager `id` escapes: out of the round (spectates), scores full survival + escape_points.
func server_escape(id: int) -> void:
	var match_system := GameEvents.system(&"match") as MatchManager
	if not Net.is_server(self) or match_system == null or not match_system.server_escape(id):
		return
	var scoring := GameEvents.system(&"scoring") as ScoringManager
	if scoring:
		scoring.award_points(id, tuning.escape_points, "escaped")
	Net.broadcast(self, &"_rpc_escaped", [escaped_count + 1])


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ------------------------------------------------------------------ parts

func _spawn_parts() -> void:
	var pick := String(GameSettings.choice(&"boat_parts"))
	parts_needed = int(pick) if pick.is_valid_int() else 5
	Net.broadcast(self, &"_rpc_parts", [0, parts_needed, Vector3.INF])
	for spot in _part_spots(parts_needed):
		_part_seq += 1
		_part_spawner.spawn({"name": "Part%d" % _part_seq, "pos": spot})
	print("[Objectives] %d boat parts out" % parts_needed)


## Spread-out spots near `item_spawn` / `villager_spawn` markers, away from the moorings when the map allows.
func _part_spots(count: int) -> Array[Vector3]:
	var candidates: Array = get_tree().get_nodes_in_group(&"item_spawn") + get_tree().get_nodes_in_group(&"villager_spawn")
	candidates.shuffle()
	var list := moorings()
	var out: Array[Vector3] = []
	for relax in [1.0, 0.5, 0.0]:
		for c in candidates:
			if out.size() >= count:
				return out
			var pos := (c as Node3D).global_position + Vector3(0.9, 0.0, 0.6)
			var ok := true
			for o in out:
				ok = ok and _flat_distance(o, pos) >= _PART_SPACING * relax
			for m in list:
				ok = ok and _flat_distance(m.global_position, pos) >= _PART_MOORING_GAP * relax
			if ok and pos not in out:
				out.append(_ground(pos))
	while out.size() < count and not candidates.is_empty():
		out.append(_ground((candidates.pick_random() as Node3D).global_position + Vector3(randf_range(-2, 2), 0, randf_range(-2, 2))))
	return out


func _ground(pos: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 2.0, pos + Vector3.DOWN * 20.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return (hit.position as Vector3) if not hit.is_empty() else pos


func _spawn_part(data: Dictionary) -> Node: # every peer (spawner)
	var part := (load("res://game/objectives/boat_part.tscn") as PackedScene).instantiate() as BoatPart
	part.name = String(data["name"])
	part.position = data["pos"]
	part.home = data["pos"]
	return part


# ------------------------------------------------------------------ bucket brigade (I02)

## NET: server. True when a bucket carried at `pos` can be filled here (a mooring, a `well` node, or wading).
func server_bucket_fill(pos: Vector3) -> bool:
	if not GameSettings.enabled(&"bucket_brigade"):
		return false
	if pos.y < WorldManager.SEA_LEVEL + 0.4:
		return true
	for src in moorings() + get_tree().get_nodes_in_group(&"well"):
		if _flat_distance((src as Node3D).global_position, pos) <= tuning.bucket_fill_radius:
			return true
	return false


## NET: server. A full bucket landed (or hit someone) at `pos`: near the storm edge it holds the storm back.
## `mult` scales the delay (a tub is `tuning.tub_delay_mult` buckets).
## Returns the seconds of delay given (0 = too far from the edge, storm not closing, or the stage cap reached).
func server_bucket_splash(pos: Vector3, thrower_id: int, mult := 1.0) -> float:
	var storm := GameEvents.system(&"firestorm") as FirestormManager
	if storm == null or not GameSettings.enabled(&"bucket_brigade") or storm.stage <= 0:
		return 0.0
	var edge := absf(_flat_distance(pos, storm.zone_center) - storm.zone_radius)
	if edge > tuning.bucket_edge_distance:
		print("[Objectives] bucket splashed %.1f m from the storm edge" % edge)
		return 0.0
	var given := storm.request_delay(tuning.bucket_delay * mult, thrower_id)
	Net.broadcast(self, &"_rpc_splash", [pos, given])
	return given


## Every tub on the map this round (all peers).
func tubs() -> Array:
	return get_tree().get_nodes_in_group(&"counter_items").filter(func(i: Node) -> bool:
		return i is CounterItem and i.kind == &"tub" and not i.is_queued_for_deletion())


# NET: server. One tub on the ground next to every well (`tub_offset` meta, local to the well).
func _spawn_tubs() -> void:
	var counterplay := GameEvents.system(&"counterplay") as CounterplayManager
	if counterplay == null:
		return
	var n := 0
	for w: Node3D in get_tree().get_nodes_in_group(&"well"):
		var offset: Vector3 = w.get_meta(&"tub_offset", Vector3(1.5, 0.0, 0.0))
		counterplay.spawn_item(&"tub", _ground(w.global_transform * offset) + Vector3.UP * 0.05)
		n += 1
	print("[Objectives] %d tubs out" % n)


# The tub hint for `player`: carrying a full tub, or helping someone carry one.
func _tub_line(player: Node) -> String:
	if player == null or not GameSettings.enabled(&"bucket_brigade"):
		return ""
	var me := int(player.get(&"peer_id"))
	for t: CounterItem in tubs():
		if not t.filled:
			continue
		if t.carrier_id == me:
			return "FULL TUB · %s" % ("TWO OF YOU: FAST" if t.helper_id != 0 else "HEAVY: GET A FRIEND RIGHT NEXT TO YOU")
		if t.helper_id == me:
			var carrier := Players.get_player(t.carrier_id) as Player
			return "HELPING %s CARRY THE TUB · STAY CLOSE" % (carrier.display_name.to_upper() if carrier else "")
	return ""


# ------------------------------------------------------------------ RPCs (every peer)

@rpc("authority", "call_local", "reliable")
func _rpc_parts(delivered: int, needed: int, where: Vector3) -> void:
	parts_delivered = delivered
	parts_needed = needed
	if where != Vector3.INF:
		Sfx.play_3d(&"boat_part", where + Vector3.UP, &"SFX", 30.0)
		var me := Players.local_player()
		var hud := GameEvents.system(&"hud")
		if hud and hud.has_method(&"feed") and (me == null or int(me.get(&"role")) != Enums.Role.MAGE):
			hud.call(&"feed", "Boat part delivered (%d/%d)" % [delivered, needed])


@rpc("authority", "call_local", "reliable")
func _rpc_boat(state: int, mooring: int, seconds: float) -> void:
	boat_state = state
	boat_mooring = mooring
	boat_left = seconds
	if state != BOAT_DOCKED:
		aboard = []
	print("[Objectives] boat state %d at %d (%.0f s)" % [state, mooring, seconds])
	if state == BOAT_DOCKED or state == BOAT_GONE:
		Sfx.play_2d(&"boat_horn", &"SFX")
	_show_boat()


@rpc("authority", "call_local", "reliable")
func _rpc_aboard(ids: Array) -> void:
	aboard = ids


@rpc("authority", "call_local", "reliable")
func _rpc_escaped(count: int) -> void:
	escaped_count = count


@rpc("authority", "call_local", "reliable")
func _rpc_splash(pos: Vector3, given: float) -> void:
	Sfx.play_3d(&"water_splash", pos + Vector3.UP * 0.3, &"SFX", 25.0)
	if given > 0.0:
		var hud := GameEvents.system(&"hud")
		if hud and hud.has_method(&"feed"):
			hud.call(&"feed", "Bucket brigade! The fire waits %d s" % roundi(given))


@rpc("authority", "call_local", "reliable")
func _rpc_state(delivered: int, needed: int, state: int, mooring: int, seconds: float, on_board: Array, escaped: int) -> void:
	parts_delivered = delivered
	parts_needed = needed
	boat_state = state
	boat_mooring = mooring
	boat_left = seconds
	aboard = on_board
	escaped_count = escaped
	_show_boat()


func _on_registered(id: int, _player_name: String) -> void:
	if Net.is_server(self) and id != multiplayer.get_unique_id():
		_rpc_state.rpc_id(id, parts_delivered, parts_needed, boat_state, boat_mooring, boat_left, aboard, escaped_count)


# ------------------------------------------------------------------ visuals (not headless)

func _show_boat() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var list := moorings()
	var has_spot := boat_mooring >= 0 and boat_mooring < list.size()
	var me := Players.local_player()
	var mage := me != null and int(me.get(&"role")) == Enums.Role.MAGE
	if _beacon == null:
		_beacon = _make_beacon()
		add_child(_beacon)
	_beacon.visible = has_spot and boat_state == BOAT_COMING and not mage
	if _boat == null:
		_boat = _make_boat()
		add_child(_boat)
	_boat.visible = has_spot and boat_state == BOAT_DOCKED
	if not has_spot:
		return
	var spot := list[boat_mooring].global_position
	var out := _sea_side(spot)
	_beacon.global_position = spot
	_boat.global_position = Vector3(spot.x, WorldManager.SEA_LEVEL + 0.2, spot.z) + out * 4.0
	_boat.look_at(_boat.global_position + out.cross(Vector3.UP), Vector3.UP)


## Flat direction from `spot` towards open water (the first of 16 directions whose ground 5 m out is below the sea).
func _sea_side(spot: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var fallback := Vector3(spot.x, 0.0, spot.z).normalized()
	for i in 16:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 16.0)
		var probe := spot + dir * 5.0
		var ray := PhysicsRayQueryParameters3D.create(probe + Vector3.UP * 30.0, probe + Vector3.DOWN * 40.0, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or (hit.position as Vector3).y < WorldManager.SEA_LEVEL - 0.3:
			return dir
	return fallback if not fallback.is_zero_approx() else Vector3.FORWARD


func _build_landmarks() -> void:
	_landmarks = true
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.2, 0.12)
	for i in moorings().size():
		var m := moorings()[i]
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.16
		cyl.bottom_radius = 0.2
		cyl.height = 0.9
		cyl.material = wood
		post.mesh = cyl
		post.position = Vector3(0.0, 0.45, 0.0)
		m.add_child(post)
		var sign := Label3D.new()
		sign.text = "MOORING · %s" % mooring_label(i)
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.font_size = 40
		sign.outline_size = 10
		sign.position = Vector3(0.0, 2.2, 0.0)
		sign.modulate = Color(1.0, 0.92, 0.7)
		m.add_child(sign)


func _make_beacon() -> Node3D:
	var root := Node3D.new()
	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.6
	mesh.bottom_radius = 0.9
	mesh.height = 30.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.95, 0.6, 0.35)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material = mat
	beam.mesh = mesh
	beam.position.y = 15.0
	root.add_child(beam)
	return root


func _make_boat() -> Node3D:
	var root := Node3D.new()
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.3, 0.18)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.92, 0.88, 0.78)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var parts := [
		[BoxMesh, Vector3(2.2, 0.9, 6.0), Vector3(0, 0.45, 0), wood],
		[BoxMesh, Vector3(1.8, 0.2, 5.4), Vector3(0, 0.95, 0), wood],
		[CylinderMesh, Vector3(0.12, 5.5, 0.12), Vector3(0, 3.6, 0.4), wood],
		[BoxMesh, Vector3(0.05, 3.6, 2.6), Vector3(0, 3.8, -0.9), cloth],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var mesh: PrimitiveMesh = null
		if p[0] == BoxMesh:
			var box := BoxMesh.new()
			box.size = p[1]
			mesh = box
		else:
			var cyl := CylinderMesh.new()
			cyl.top_radius = (p[1] as Vector3).x
			cyl.bottom_radius = (p[1] as Vector3).x
			cyl.height = (p[1] as Vector3).y
			mesh = cyl
		mesh.material = p[3]
		mi.mesh = mesh
		mi.position = p[2]
		root.add_child(mi)
	return root
