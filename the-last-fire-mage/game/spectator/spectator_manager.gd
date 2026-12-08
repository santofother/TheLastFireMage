class_name SpectatorManager
extends Node3D
## Dead/late-join players watch as a third-person ghost on a one-way glass layer above the map, with fog beyond a radius. Owner: S11.
## Registered as GameEvents.system(&"spectator").
## NET: local only (each peer handles its own view). Reacts to GameEvents.player_died / player_revived /
## role_assigned for the local player. The corpse look is done by Player itself.
## Public API: `is_spectating`, `enter_spectator()`, `exit_spectator()`, `camera`, `focus` (ghost position on the glass),
## `remote_ghost_count()` (other spectators' ghosts currently shown here).
## NET: spectating peers also broadcast their ghost position (`_rpc_ghost`, unreliable, ~10 Hz) so dead players
## see each other on the glass. Only peers that are spectating draw those ghosts; living players never do.
## Signals: `spectating_changed(on)`.
## S21 I07: two views while dead: `view_mode` &"seagull" (a flying `Seagull` body everyone sees, spawned by the
## server through the `Seagulls` spawner, owner authority) or &"overhead" (the glass). Settings `dead_seagull` /
## `dead_overhead` (at least one stays on); seagull first when allowed; `spectate_switch` (H) toggles.
## API: `view_mode`, `set_view_mode(mode)`, `seagull_of(peer_id) -> Seagull`, server `server_set_seagull(id, on)`.

## Fires when the local view enters or leaves the spectator camera.
signal spectating_changed(on: bool)

## One-way glass: back faces are culled, so it is invisible from below (living players never see it).
## Opaque dark fog outside `radius` around the ghost, clear inside, so the map shows through underneath.
const GLASS_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 ghost_pos = vec3(0.0);
uniform float radius = 15.0;
uniform float edge = 5.0;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float d = distance(wpos.xz, ghost_pos.xz);
	float fog = smoothstep(radius - edge, radius, d);
	ALBEDO = mix(vec3(0.55, 0.75, 1.0), vec3(0.01, 0.01, 0.03), fog);
	ALPHA = mix(0.07, 0.97, fog);
}
"""

const MODE_SEAGULL := &"seagull"
const MODE_OVERHEAD := &"overhead"
const GROUP_BROADCAST := &"mage_broadcast" # I25 (S21): the Mage's creepy broadcast
## Local view while spectating (I07): MODE_SEAGULL or MODE_OVERHEAD.
var view_mode: StringName = MODE_OVERHEAD
var _gulls: Node3D
var _gull_spawner: MultiplayerSpawner

## True while the local view is the spectator camera.
var is_spectating := false
## The spectator third-person camera (created on first use).
var camera: Camera3D
## Ghost position on the glass layer (y = tuning.camera_height).
var focus := Vector3.ZERO
var tuning: SpectatorTuning

var _ghost: Node3D
var _ghost_anim: AnimationPlayer
var _ghost_clip: StringName = &""
var _ghost_for_peer := 0
var _last_focus := Vector3.ZERO
var _glass: MeshInstance3D
var _glass_mat: ShaderMaterial
var _yaw := 0.0
var _pitch := -0.45
var _prev_listener: Node3D
var _own_peer := 0
var _hint: Label
var _remote := {} # peer_id -> {node: Node3D, anim: AnimationPlayer, clip, pos: Vector3, yaw: float, prev: Vector3, seen: float}
var _send_left := 0.0
var _ui_layer: CanvasLayer
var _ping_clock := 0.0
var _ping_left := 0.0
var _ping_marks := {} # peer_id -> Label (local only)

const _SEND_INTERVAL := 0.1
const _REMOTE_TIMEOUT := 1.0


func _enter_tree() -> void:
	GameEvents.register_system(&"spectator", self)


## Voice groups added by S21 (see register_voice_rules).
const GROUP_LAST_WORDS := &"last_words"
const GROUP_LAST_STAND := &"last_stand"
const LAST_WORDS_TIME := 3.0 # TUNE (I26)
## Seconds of I26 last words left (0 = normal dead voice). Local.
var last_words_left := 0.0
var _died_in_round := false


func _ready() -> void:
	register_voice_rules()
	tuning = Tuning.load_tuning("res://game/spectator/tuning_spectator.tres", "spectator") as SpectatorTuning
	_gulls = Node3D.new()
	_gulls.name = "Seagulls"
	add_child(_gulls)
	_gull_spawner = MultiplayerSpawner.new()
	_gull_spawner.name = "GullSpawner"
	_gull_spawner.spawn_function = _spawn_gull
	add_child(_gull_spawner)
	_gull_spawner.spawn_path = _gull_spawner.get_path_to(_gulls)
	GameEvents.phase_changed.connect(func(phase: int, _d: float) -> void:
		if Net.is_server(self) and (phase == Enums.Phase.ROLE_REVEAL or phase == Enums.Phase.LOBBY):
			for g in _gulls.get_children():
				_retire_gull(g))
	NetworkManager.peer_left.connect(func(id: int) -> void:
		if Net.is_server(self) and _gull_node(id):
			_gull_node(id).queue_free())
	set_process(false)
	GameEvents.player_died.connect(_on_player_died)
	GameEvents.player_revived.connect(_on_player_revived)
	GameEvents.role_assigned.connect(_on_role_assigned)


## Switch the local view to the spectator ghost.
func enter_spectator() -> void:
	if is_spectating:
		return
	var me := Players.local_player() as Player
	_ensure_nodes()
	if me != null:
		_own_peer = me.peer_id
		focus = Vector3(me.global_position.x, tuning.camera_height, me.global_position.z)
		_yaw = me.rotation.y
	_prev_listener = VoiceManager.listener
	is_spectating = true
	_build_ghost_model(me)
	_ghost.visible = true
	_glass.visible = true
	_hint.visible = true
	_ping_clock = 3.0 # first ping shortly after dying, then every tuning.ping_interval
	_ping_left = 0.0
	_update_view()
	camera.make_current()
	VoiceManager.listener = camera # WHY: dead players keep proximity voice, heard from where they watch
	_set_voice_group(&"dead")
	_start_last_words()
	view_mode = MODE_SEAGULL if GameSettings.enabled(&"dead_seagull") else MODE_OVERHEAD
	_apply_view_mode()
	set_process(true)
	print("[Spectator] enter peer=%d" % _own_peer)
	spectating_changed.emit(true)


## Give the view back to the local player's camera.
func exit_spectator() -> void:
	if not is_spectating:
		return
	is_spectating = false
	var me := Players.local_player() as Player
	if me != null:
		me.camera.make_current()
		VoiceManager.listener = me
	elif is_instance_valid(_prev_listener):
		VoiceManager.listener = _prev_listener
	last_words_left = 0.0
	if view_mode == MODE_SEAGULL:
		request_seagull(false)
	view_mode = MODE_OVERHEAD
	_set_voice_group(&"alive")
	_ghost.visible = false
	_glass.visible = false
	_hint.visible = false
	_clear_ping()
	_clear_remote()
	set_process(false)
	print("[Spectator] exit peer=%d" % _own_peer)
	spectating_changed.emit(false)


## Test hook: move the ghost by a ground-plane vector.
func move_focus(delta: Vector3) -> void:
	focus += Vector3(delta.x, 0.0, delta.z)


func _ensure_nodes() -> void:
	if camera != null:
		return
	camera = Camera3D.new()
	camera.name = "SpectatorCamera"
	camera.far = 500.0
	add_child(camera)
	# Local-only visuals (never networked): translucent ghost + the glass/fog plane.
	_ghost = Node3D.new()
	_ghost.top_level = true
	_ghost.visible = false
	add_child(_ghost)
	_glass = MeshInstance3D.new()
	var quad := PlaneMesh.new() # faces up (+Y): front face seen from above only
	quad.size = Vector2(1.0, 1.0)
	_glass.mesh = quad
	var shader := Shader.new()
	shader.code = GLASS_SHADER
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = shader
	_glass.material_override = _glass_mat
	_glass.top_level = true
	_glass.visible = false
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glass)
	var layer := CanvasLayer.new()
	_ui_layer = layer
	add_child(layer)
	_hint = Label.new()
	_hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint.position.y -= 120.0
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.add_theme_font_size_override(&"font_size", 22)
	_hint.visible = false
	layer.add_child(_hint)


# Dead players grab items off the glass (E) and throw them down at the living (left mouse).
func _update_items() -> void:
	var manager := GameEvents.system(&"counterplay") as CounterplayManager
	if manager == null:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if manager.ghost_held_kind != &"":
		_hint.text = "[Left click] Throw %s" % manager.ghost_held_kind
		if captured and Input.is_action_just_pressed(&"primary"):
			manager.ghost_throw(focus, -camera.global_basis.z)
		return
	var item := manager.ghost_nearest_item(focus)
	_hint.text = "[E] Grab %s" % item.kind if item else ""
	if item and captured and Input.is_action_just_pressed(&"interact"):
		manager.ghost_pickup(item, focus)


## Rebuild the ghost from the player's own villager model, so future model choices carry over.
## Falls back to a translucent capsule when the player has no villager model (e.g. the mage).
func _build_ghost_model(me: Player) -> void:
	for c in _ghost.get_children():
		c.queue_free()
	_ghost_clip = &""
	_ghost_anim = _fill_ghost(_ghost, me)


## Puts `player`'s villager model (or a translucent capsule) under `root`. Returns its AnimationPlayer or null.
func _fill_ghost(root: Node3D, me: Player) -> AnimationPlayer:
	var src := me.get_node_or_null("VillagerVisual/Model") as Node3D if me != null else null
	if src != null and src.scene_file_path != "":
		var model := (load(src.scene_file_path) as PackedScene).instantiate() as Node3D
		model.transform = src.transform
		# FIX(villager picker, Claude): the file path is always the red GLB, so reapply the player's chosen body.
		if me.villager_skin != 0:
			VillagerMeshSwap.apply(model.find_child("Skeleton3D", true, false) as Skeleton3D, VillagerSkins.scene(me.villager_skin))
		root.add_child(model)
		return model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	mesh.mesh = capsule
	mesh.position.y = 0.85
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.7, 0.85, 1.0, 0.45)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material_override = gm
	root.add_child(mesh)
	return null


func _animate_ghost(delta: float) -> void:
	if _ghost_anim == null:
		return
	var speed := Vector2(focus.x - _last_focus.x, focus.z - _last_focus.z).length() / maxf(delta, 0.0001)
	var next: StringName = &"idle"
	var rate := 1.0
	if speed > 12.0:
		next = &"sprint"
		rate = speed / 16.0
	elif speed > 0.5:
		next = &"run"
		rate = clampf(speed / 8.0, 0.5, 2.0)
	if next != _ghost_clip and _ghost_anim.has_animation(next):
		_ghost_clip = next
		_ghost_anim.play(next, 0.12)
	_ghost_anim.speed_scale = rate


func _unhandled_input(event: InputEvent) -> void:
	if is_spectating and event.is_action_pressed(&"spectate_switch"):
		set_view_mode(MODE_OVERHEAD if view_mode == MODE_SEAGULL else MODE_SEAGULL)
		return
	if is_spectating and view_mode == MODE_SEAGULL:
		return
	if is_spectating and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * tuning.mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * tuning.mouse_sensitivity, -1.2, 0.2)


func _process(delta: float) -> void:
	if last_words_left > 0.0:
		last_words_left -= delta
		if last_words_left <= 0.0 and is_spectating:
			_set_voice_group(&"dead")
	if not is_spectating:
		return
	if view_mode == MODE_SEAGULL:
		_tick_seagull_view()
		_update_ping(delta)
		return
	var dir := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if dir != Vector2.ZERO and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var speed := tuning.move_speed * (2.0 if Input.is_action_pressed(&"sprint") else 1.0)
		var basis := Basis(Vector3.UP, _yaw)
		focus += basis * Vector3(dir.x, 0.0, dir.y) * speed * delta
	_update_view()
	_update_items()
	_animate_ghost(delta)
	_last_focus = focus
	_send_left -= delta
	if _send_left <= 0.0 and multiplayer.has_multiplayer_peer() \
			and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_send_left = _SEND_INTERVAL
		_rpc_ghost.rpc(focus, _yaw)
	_update_remote(delta)
	_update_ping(delta)


## Every tuning.ping_interval seconds all living players are marked on the dead player's screen for
## tuning.ping_duration seconds (arrows clamp to the screen edge), so ghosts can find targets to throw at.
## NET: local only; positions come from the normal synced player nodes.
func _update_ping(delta: float) -> void:
	_ping_clock -= delta
	if _ping_clock <= 0.0:
		_ping_clock = tuning.ping_interval
		_ping_left = tuning.ping_duration
		print("[Spectator] ping")
	if _ping_left <= 0.0:
		_clear_ping()
		return
	_ping_left -= delta
	var size := get_viewport().get_visible_rect().size
	var seen := {}
	for p in Players.all():
		if p.peer_id == _own_peer or not p.is_alive or p.role == Enums.Role.SPECTATOR:
			continue
		seen[p.peer_id] = true
		var label: Label = _ping_marks.get(p.peer_id)
		if label == null:
			label = Label.new()
			label.add_theme_font_size_override(&"font_size", 18)
			label.add_theme_color_override(&"font_color", Color(1.0, 0.85, 0.3))
			label.add_theme_color_override(&"font_outline_color", Color.BLACK)
			label.add_theme_constant_override(&"outline_size", 6)
			_ui_layer.add_child(label)
			_ping_marks[p.peer_id] = label
		var world: Vector3 = p.global_position + Vector3(0, 2.3, 0)
		var screen := camera.unproject_position(world)
		var behind := camera.is_position_behind(world)
		if behind:
			screen = size - screen
		screen = screen.clamp(Vector2(40, 60), size - Vector2(140, 60))
		var dist := roundi(camera.global_position.distance_to(p.global_position))
		label.text = "◆ %s %dm" % [p.display_name, dist]
		label.position = screen
		label.modulate.a = clampf(_ping_left, 0.0, 1.0)
	for id in _ping_marks.keys():
		if not seen.has(id):
			_ping_marks[id].queue_free()
			_ping_marks.erase(id)


func _clear_ping() -> void:
	for id in _ping_marks:
		_ping_marks[id].queue_free()
	_ping_marks.clear()


## Number of other spectators' ghosts drawn on this peer (test hook).
func remote_ghost_count() -> int:
	return _remote.size()


# NET: any spectating peer -> everyone. Receivers draw it only while they spectate themselves.
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_ghost(pos: Vector3, yaw: float) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_spectating or id == _own_peer:
		return
	var sender := Players.get_player(id) as Player
	if sender != null and sender.is_alive and sender.role != Enums.Role.SPECTATOR:
		return # WHY: a late packet from a peer that was just revived
	var entry: Dictionary = _remote.get(id, {})
	if entry.is_empty():
		var node := Node3D.new()
		node.top_level = true
		add_child(node)
		entry = {"node": node, "anim": _fill_ghost(node, sender), "clip": &"", "pos": pos, "prev": pos, "yaw": yaw}
		node.global_position = pos
		_remote[id] = entry
		print("[Spectator] sees ghost %d" % id)
	entry.pos = pos
	entry.yaw = yaw
	entry.seen = Time.get_ticks_msec() / 1000.0


func _update_remote(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for id in _remote.keys():
		var entry: Dictionary = _remote[id]
		var node: Node3D = entry.node
		if now - float(entry.seen) > _REMOTE_TIMEOUT or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_remote.erase(id)
			continue
		var target: Vector3 = entry.pos
		node.global_position = node.global_position.lerp(target, clampf(delta * 12.0, 0.0, 1.0))
		node.global_rotation = Vector3(0, lerp_angle(node.global_rotation.y, float(entry.yaw), clampf(delta * 12.0, 0.0, 1.0)), 0)
		var anim: AnimationPlayer = entry.anim
		if anim != null:
			var speed := Vector2(node.global_position.x - entry.prev.x, node.global_position.z - entry.prev.z).length() / maxf(delta, 0.0001)
			var clip: StringName = &"sprint" if speed > 12.0 else (&"run" if speed > 0.5 else &"idle")
			if clip != entry.clip and anim.has_animation(clip):
				entry.clip = clip
				anim.play(clip, 0.12)
		entry.prev = node.global_position


func _clear_remote() -> void:
	for id in _remote:
		if is_instance_valid(_remote[id].node):
			_remote[id].node.queue_free()
	_remote.clear()


func _update_view() -> void:
	focus.y = tuning.camera_height
	_ghost.global_position = focus
	_ghost.global_rotation = Vector3(0, _yaw, 0)
	# Third-person boom: behind and above the ghost, looking at it.
	var boom := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch) * Vector3(0, 0, tuning.camera_distance)
	camera.global_position = focus + Vector3(0, 1.4, 0) + boom
	camera.look_at(focus + Vector3(0, 1.0, 0), Vector3.UP)
	# Glass sits at ghost's feet, large enough to cover the fog radius from any angle; fog centred on ghost.
	var size := (tuning.vision_radius + 60.0) * 2.0
	_glass.global_position = Vector3(focus.x, tuning.camera_height, focus.z)
	_glass.scale = Vector3(size, 1.0, size)
	_glass_mat.set_shader_parameter("ghost_pos", focus)
	_glass_mat.set_shader_parameter("radius", tuning.vision_radius)
	_glass_mat.set_shader_parameter("edge", tuning.fog_edge)


func _set_voice_group(group: StringName) -> void:
	# TODO(S12): VoiceManager.set_voice_group(peer, group) does not exist yet; call it once S12 lands.
	if VoiceManager.has_method(&"set_voice_group") and _own_peer != 0:
		VoiceManager.call(&"set_voice_group", _own_peer, group)


func _on_player_died(peer_id: int, _killer: int, _cause: StringName) -> void:
	var me := Players.local_player()
	if me != null and me.peer_id == peer_id:
		_died_in_round = true
		enter_spectator()


## I26 (S21): right after dying in a round, everyone hears you at any distance for LAST_WORDS_TIME s, then the
## normal `dead` group. Local (the dying peer's own group travels with its voice packets).
func _start_last_words() -> void:
	var died := _died_in_round
	_died_in_round = false
	if not died or not GameSettings.enabled(&"last_words"):
		return
	_set_voice_group(GROUP_LAST_WORDS)
	last_words_left = LAST_WORDS_TIME
	print("[Spectator] last words")


# ------------------------------------------------------------------ I07 seagull view (S21)

## Local: switch the dead view. Refused (stays) when the host turned that view off.
func set_view_mode(mode: StringName) -> void:
	if not is_spectating or mode == view_mode:
		return
	if mode == MODE_SEAGULL and not GameSettings.enabled(&"dead_seagull"):
		return
	if mode == MODE_OVERHEAD and not GameSettings.enabled(&"dead_overhead"):
		return
	view_mode = mode
	_apply_view_mode()
	print("[Spectator] view ", mode)


## This peer's (or any peer's) seagull, or null (also while a removed gull is winding down). Every peer.
func seagull_of(peer_id: int) -> Seagull:
	var g := _gull_node(peer_id)
	return null if g == null or g.has_meta(&"retiring") else g


func _gull_node(peer_id: int) -> Seagull:
	return _gulls.get_node_or_null(NodePath("Gull%d" % peer_id)) as Seagull if _gulls else null


## Any peer: ask the server for (on) or to remove (off) our own seagull.
func request_seagull(on: bool) -> void:
	if Net.is_server(self):
		server_set_seagull(multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1, on)
	elif Net.is_online(self):
		_rpc_want_gull.rpc_id(1, on)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_want_gull(on: bool) -> void:
	if Net.is_server(self):
		server_set_seagull(Net.sender_id(self), on)


## NET: server only. Spawns `id`'s seagull above its body (dead or spectator players only) or removes it.
func server_set_seagull(id: int, on: bool) -> void:
	var existing := _gull_node(id)
	if not on:
		if existing:
			_retire_gull(existing)
		return
	if existing and existing.has_meta(&"retiring"): # old gull still winding down: try again once it is gone
		get_tree().create_timer(GULL_RETIRE_TIME + 0.1).timeout.connect(server_set_seagull.bind(id, true))
		return
	var p := Players.get_player(id) as Player
	if existing or p == null or not GameSettings.enabled(&"dead_seagull") or (p.is_alive and p.role != Enums.Role.SPECTATOR):
		return
	var pos := p.global_position + Vector3.UP * 6.0
	pos.y = clampf(pos.y, tuning.gull_min_height + 2.0, tuning.gull_max_height - 2.0)
	_gull_spawner.spawn({"id": id, "pos": pos, "yaw": p.rotation.y})
	print("[Spectator] seagull for %d" % id)


# WHY: the owner has sync authority, so freeing a gull at once raced its last sync packets ("Node not found
# .../Sync" errors). The server first tells every peer to stop syncing and hide it, then frees it a moment later.
const GULL_RETIRE_TIME := 0.6

func _retire_gull(g: Node) -> void: # NET: server only
	if g == null or g.is_queued_for_deletion() or g.has_meta(&"retiring"):
		return
	g.set_meta(&"retiring", true)
	g.rpc(&"_rpc_retire")
	get_tree().create_timer(GULL_RETIRE_TIME).timeout.connect(func() -> void:
		if is_instance_valid(g):
			g.queue_free())


func _spawn_gull(data: Dictionary) -> Node: # every peer (spawner)
	var g := (load("res://game/spectator/seagull.tscn") as PackedScene).instantiate() as Seagull
	g.name = "Gull%d" % int(data["id"])
	g.peer_id = int(data["id"])
	g.position = data["pos"]
	g.rotation.y = float(data.get("yaw", 0.0))
	g.set_multiplayer_authority(int(data["id"]))
	return g


func _apply_view_mode() -> void:
	var gull := view_mode == MODE_SEAGULL
	_ghost.visible = not gull
	_glass.visible = not gull
	request_seagull(gull)
	if not gull:
		camera.make_current()
		VoiceManager.listener = camera
		_update_view()


## Seagull view: once our gull exists, look through its camera and listen from it.
func _tick_seagull_view() -> void:
	var gull := seagull_of(_own_peer)
	var both := GameSettings.enabled(&"dead_seagull") and GameSettings.enabled(&"dead_overhead")
	_hint.text = ("[H] Overhead view   " if both else "") + "[LMB] Squawk   [E] Grab chicken   [RMB] Poop on the Mage" \
		+ ("   (poop in %.0fs)" % gull.poop_ready_in if gull and gull.poop_ready_in > 0.0 else "")
	if gull == null:
		return
	if not gull.camera.current:
		gull.camera.make_current()
	VoiceManager.listener = gull


## Game voice groups (S21): registered once on every peer; core/ only sees names and numbers.
static func register_voice_rules() -> void:
	VoiceManager.set_voice_rule(GROUP_LAST_WORDS, &"alive", VoiceManager.RULE_GLOBAL)
	VoiceManager.set_voice_rule(GROUP_LAST_WORDS, &"dead", VoiceManager.RULE_GLOBAL)
	VoiceManager.set_voice_rule(GROUP_LAST_WORDS, GROUP_LAST_STAND, VoiceManager.RULE_GLOBAL)
	VoiceManager.set_voice_rule(GROUP_LAST_STAND, &"dead", VoiceManager.RULE_GLOBAL)
	for listener_group in [&"alive", &"dead", GROUP_LAST_STAND, GROUP_LAST_WORDS]:
		VoiceManager.set_voice_rule(GROUP_BROADCAST, listener_group, VoiceManager.RULE_GLOBAL)


func _on_player_revived(peer_id: int) -> void:
	if is_spectating and peer_id == _own_peer:
		var me := Players.local_player() as Player
		if me == null or me.role != Enums.Role.SPECTATOR:
			exit_spectator()


func _on_role_assigned(peer_id: int, role: int) -> void:
	var me := Players.local_player()
	if me == null or me.peer_id != peer_id:
		return
	if role == Enums.Role.SPECTATOR:
		enter_spectator()
	elif is_spectating and me.is_alive:
		exit_spectator()
