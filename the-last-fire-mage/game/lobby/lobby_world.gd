class_name LobbyWorld
extends Node3D
## The playable lobby on the docks. Owner: lobby (funky-physics). Node `Systems/Lobby`, system `&"lobby"`.
## Players wait in the real town: they spawn on the pier next to two stalls. The HOST'S STALL opens the host
## panel (MatchManager's settings, sliders, START). The WARDROBE changes your villager look and has the
## guidebook. The host can also start from the Esc menu anywhere (3 s countdown for everyone).
## Toys (trampoline, slippery fish, barrels, crates, beach ball) live here too.
## NET: built the same on every peer. Server: lobby spawns (`spawn_point()`, used by Main), teleports back
## to the docks when a party ends, resets props, handles stall use and the start countdown.
## Each peer: its own lobby HUD and panels.
## Public API: `active` (true in the LOBBY phase), `spawn_point(index) -> Vector3`, `request_start()`
## (server), `countdown_left`, `any_panel_open()`, `close_panels() -> bool`, `open_panel(name)` (local),
## `wardrobe`, `book` (panels).

const HOST_STALL_POS := Vector3(-6.5, 0.0, 39.0)
const WARDROBE_POS := Vector3(5.0, 0.0, 39.0)
const TRAMPOLINE_POS := Vector3(-0.5, 0.0, 38.0)
## CONTRACT: lobby spawns on the pier deck (x -3..1.5, z 43..62, y 0 in town.tscn).
const SPAWNS := [Vector2(-1.7, 45.5), Vector2(0.1, 45.5), Vector2(-1.7, 47.0), Vector2(0.1, 47.0),
	Vector2(-1.7, 48.5), Vector2(0.1, 48.5), Vector2(-1.7, 50.0), Vector2(0.1, 50.0), Vector2(-1.7, 51.5),
	Vector2(0.1, 51.5)]
const PROPS := [
	[&"crate", Vector3(8.2, 0.28, 40.4)], [&"crate", Vector3(8.8, 0.28, 40.4)], [&"crate", Vector3(8.5, 0.84, 40.4)],
	[&"crate", Vector3(-3.8, 0.28, 40.2)], [&"barrel", Vector3(-10.0, 0.36, 40.5)],
	[&"barrel", Vector3(-10.7, 0.36, 41.2)], [&"barrel", Vector3(-9.3, 0.36, 41.3)], [&"ball", Vector3(2.5, 0.4, 40.8)],
]
const FISH := [Vector3(1.1, 0.0, 43.8), Vector3(-0.8, 0.0, 53.5), Vector3(3.2, 0.0, 41.6), Vector3(-8.6, 0.0, 38.4)]
const COUNTDOWN := 3.0 # TUNE: seconds between START and the role reveal

## True while the match is in the LOBBY phase (stalls and trampoline are out).
var active := true
## Seconds until the round starts (0 = no countdown). Every peer.
var countdown_left := 0.0
var wardrobe: WardrobePanel
var book: BookPanel

var _stalls: Array[Node3D] = []
var _ui: CanvasLayer
var _banner: Label
var _hint: Label
var _controls: Label
var _countdown_label: Label
var _toast: Label
var _toast_left := 0.0
var _counting := false


func _enter_tree() -> void:
	GameEvents.register_system(&"lobby", self)


func _ready() -> void:
	var host_stall := LobbyStall.create(&"host")
	host_stall.position = HOST_STALL_POS
	add_child(host_stall)
	var wardrobe_stall := LobbyStall.create(&"wardrobe")
	wardrobe_stall.position = WARDROBE_POS
	add_child(wardrobe_stall)
	for stall: LobbyStall in [host_stall, wardrobe_stall]:
		for use in stall.uses:
			use.interacted.connect(_on_stall_used.bind(use.kind))
		_stalls.append(stall)
	var trampoline := _trampoline()
	trampoline.position = TRAMPOLINE_POS
	add_child(trampoline)
	_stalls.append(trampoline)
	var spawns := Node3D.new()
	spawns.name = "Spawns"
	add_child(spawns)
	for i in SPAWNS.size():
		var marker := Marker3D.new()
		marker.name = "LobbySpawn%d" % i
		marker.position = Vector3(SPAWNS[i].x, 0.1, SPAWNS[i].y)
		marker.add_to_group(&"lobby_spawn")
		spawns.add_child(marker)
	var toys := Node3D.new()
	toys.name = "Toys"
	add_child(toys)
	for i in PROPS.size():
		var prop := PhysicsProp.new()
		prop.kind = PROPS[i][0]
		prop.name = "Prop%d" % i
		prop.position = PROPS[i][1]
		toys.add_child(prop)
	for i in FISH.size():
		var fish := SlipperyFish.new()
		fish.name = "Fish%d" % i
		fish.position = FISH[i]
		fish.rotation.y = i * 1.3
		toys.add_child(fish)
	_build_ui()
	GameEvents.phase_changed.connect(_on_phase_changed)
	NetworkManager.session_ended.connect(func(_r: String) -> void:
		close_panels()
		_counting = false
		countdown_left = 0.0)
	_set_active(true)


## A lobby spawn position (wraps around). Used by Main for players joining in the LOBBY phase.
func spawn_point(index: int) -> Vector3:
	var s: Vector2 = SPAWNS[posmod(index, SPAWNS.size())]
	return Vector3(s.x, 0.1, s.y)


## NET: server (the host). Starts the 3-second countdown, then the round. Returns false (and shows why)
## if the round can't start yet.
func request_start() -> bool:
	var match_system := GameEvents.system(&"match") as MatchManager
	if not Net.is_server(self) or match_system == null or not active or _counting:
		return false
	if not match_system.can_host_start():
		_show_toast(match_system.start_blocker())
		return false
	close_panels()
	Net.broadcast(self, &"_rpc_countdown", [COUNTDOWN])
	return true


func any_panel_open() -> bool:
	var match_system := GameEvents.system(&"match") as MatchManager
	return wardrobe.visible or book.visible or (match_system != null and match_system.lobby_panel_open())


## Closes every lobby panel; true if one was open (Esc uses this before opening the menu).
func close_panels() -> bool:
	var was := any_panel_open()
	wardrobe.visible = false
	book.visible = false
	var match_system := GameEvents.system(&"match") as MatchManager
	if match_system:
		match_system.close_lobby_panel()
	if was:
		_capture_mouse(true)
	return was


## Local: opens &"host", &"wardrobe" or &"book".
func open_panel(panel: StringName) -> void:
	if not active:
		return
	close_panels()
	match panel:
		&"host":
			var match_system := GameEvents.system(&"match") as MatchManager
			if match_system:
				match_system.open_lobby_panel()
		&"wardrobe":
			wardrobe.open()
		&"book":
			book.open()
	_capture_mouse(false)
	print("[Lobby] Opened %s" % panel)


func _process(delta: float) -> void:
	if _counting:
		countdown_left = maxf(0.0, countdown_left - delta)
		if countdown_left <= 0.0:
			_counting = false
			if Net.is_server(self):
				var match_system := GameEvents.system(&"match") as MatchManager
				if match_system and active:
					match_system.host_start()
	_toast_left = maxf(0.0, _toast_left - delta)
	_update_ui()


func _on_stall_used(player: Node, use_kind: StringName) -> void: # NET: server, after InteractManager validated
	if not active or player.is_bot:
		return
	var panel: StringName = {&"stall_host": &"host", &"stall_wardrobe": &"wardrobe", &"stall_book": &"book"}.get(use_kind, &"")
	if panel == &"":
		return
	if player.peer_id == multiplayer.get_unique_id() or not Net.is_online(self):
		_rpc_open(panel)
	else:
		_rpc_open.rpc_id(player.peer_id, panel)


@rpc("authority", "call_local", "reliable")
func _rpc_open(panel: StringName) -> void:
	open_panel(panel)


@rpc("authority", "call_local", "reliable")
func _rpc_countdown(seconds: float) -> void:
	countdown_left = seconds
	_counting = true
	print("[Lobby] Round starts in %.0f" % seconds)


func _on_phase_changed(phase: int, _duration: float) -> void: # every peer
	_set_active(phase == Enums.Phase.LOBBY)
	if Net.is_server(self) and (phase == Enums.Phase.LOBBY or phase == Enums.Phase.ROLE_REVEAL):
		for prop in get_tree().get_nodes_in_group(&"funky_prop"):
			(prop as PhysicsProp).reset_home()
	# WHY: leaving a session also drops the phase back to LOBBY, after the peer is gone. Teleporting
	# then would run the RPC body offline, where `Net.from_server` has no peer id and errors.
	if Net.is_server(self) and Net.is_online(self) and phase == Enums.Phase.LOBBY:
		var i := 0
		for p in Players.all():
			p.teleport(spawn_point(i))
			i += 1


func _set_active(on: bool) -> void:
	active = on
	if not on:
		_counting = false
		countdown_left = 0.0
		close_panels()
	for stall in _stalls:
		stall.visible = on
		stall.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _capture_mouse(capture: bool) -> void:
	if DisplayServer.get_name() == "headless" or not NetworkManager.is_in_session():
		return
	var menu := get_tree().root.find_child("Menu", true, false) as CanvasLayer
	var menu_open := menu != null and menu.get(&"_root") != null and (menu.get(&"_root") as Control).visible
	if capture and menu_open:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast_left = 3.0


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.name = "LobbyUI"
	_ui.layer = 11 # above the HUD (10), below the menu (20)
	add_child(_ui)
	var top := PanelContainer.new()
	top.name = "Banner"
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -330
	top.offset_right = 330
	top.offset_top = 14
	var style := UiStyle.panel()
	style.set_content_margin_all(10)
	top.add_theme_stylebox_override("panel", style)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(top)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	top.add_child(v)
	_banner = UiStyle.heading("THE DOCKS", 26)
	v.add_child(_banner)
	_hint = UiStyle.caption("", 16)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_hint)
	_controls = Label.new()
	_controls.text = "E  grab / use     LMB  throw     G  drop     F  slap     X  flop     SPACE  wriggle free"
	_controls.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_controls.offset_top = -40
	_controls.offset_bottom = -14
	_controls.offset_left = -420
	_controls.offset_right = 420
	_controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_controls.add_theme_font_override("font", UiStyle.body_font())
	_controls.add_theme_font_size_override("font_size", 16)
	_controls.add_theme_color_override("font_color", Color("f2dcae"))
	_controls.add_theme_color_override("font_outline_color", Color("1a0a06"))
	_controls.add_theme_constant_override("outline_size", 6)
	_ui.add_child(_controls)
	_countdown_label = UiStyle.heading("", 72)
	_countdown_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_countdown_label.offset_left = -400
	_countdown_label.offset_right = 400
	_countdown_label.offset_top = -160
	_countdown_label.offset_bottom = -60
	_ui.add_child(_countdown_label)
	_toast = UiStyle.caption("", 20)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.offset_top = -40
	_toast.offset_bottom = 0
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ui.add_child(_toast)
	wardrobe = WardrobePanel.new()
	wardrobe.closed.connect(func() -> void: _capture_mouse(true))
	wardrobe.book_requested.connect(func() -> void: open_panel(&"book"))
	_ui.add_child(wardrobe)
	book = BookPanel.new()
	book.closed.connect(func() -> void: _capture_mouse(true))
	_ui.add_child(book)


func _update_ui() -> void:
	var show := active and NetworkManager.is_in_session()
	_ui.visible = show
	if not show:
		return
	var roster := Players.all()
	var host_name := ""
	for p in roster:
		if p.peer_id == 1:
			host_name = p.display_name
	_banner.text = "THE DOCKS  ·  %d / %d" % [roster.size(), NetworkManager.MAX_PLAYERS]
	if Net.is_server(self):
		_hint.text = "Your HOST'S STALL is on the left: settings, sliders and START.\nOr press Esc anywhere → START ROUND."
	else:
		_hint.text = "Waiting for %s to start the round.\nThe WARDROBE (right) has new looks and the guidebook." % (host_name if host_name != "" else "the host")
	_countdown_label.visible = _counting
	_countdown_label.text = "ROUND STARTS IN %d" % ceili(countdown_left)
	_toast.visible = _toast_left > 0.0
	_controls.visible = not any_panel_open()


func _trampoline() -> Node3D:
	var root := Node3D.new()
	root.name = "Trampoline"
	var body := StaticBody3D.new()
	body.collision_layer = LobbyStall.FURNITURE_LAYER
	body.collision_mask = 0
	root.add_child(body)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.1
	cyl.height = 0.35
	shape.shape = cyl
	shape.position.y = 0.175
	body.add_child(shape)
	var frame := MeshInstance3D.new()
	var frame_mesh := CylinderMesh.new()
	frame_mesh.top_radius = 1.1
	frame_mesh.bottom_radius = 1.15
	frame_mesh.height = 0.3
	frame.mesh = frame_mesh
	frame.material_override = LobbyStall._wood()
	frame.position.y = 0.15
	root.add_child(frame)
	var mat := MeshInstance3D.new()
	var mat_mesh := CylinderMesh.new()
	mat_mesh.top_radius = 1.0
	mat_mesh.bottom_radius = 1.0
	mat_mesh.height = 0.06
	mat.mesh = mat_mesh
	mat.material_override = LobbyStall._stripes(Color("e67e22"))
	mat.position.y = 0.33
	root.add_child(mat)
	var bouncer := Bouncer.new()
	bouncer.name = "Bounce"
	bouncer.wobble = mat
	var area := CollisionShape3D.new()
	var area_shape := CylinderShape3D.new()
	area_shape.radius = 1.0
	area_shape.height = 0.4
	area.shape = area_shape
	bouncer.add_child(area)
	bouncer.position.y = 0.5
	root.add_child(bouncer)
	return root
