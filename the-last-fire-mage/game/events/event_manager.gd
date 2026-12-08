class_name EventManager
extends Node3D
## I10 world events (S21). Owner: S21. Node `Systems/Events`, registered as GameEvents.system(&"events").
## One event per round, when the HUNT clock reads `EventTuning.event_time_left` (3:00), after a `warning_time` (10 s)
## warning in the kill feed:
## - `high_tide`: the sea rises to `tide_height` for `tide_time`; anyone standing in it is slowed (`tide_slow`).
## - `fog_bank`: thick fog rolls in for `fog_time`.
## - `festival_firework`: fireworks burst over every living villager for `firework_time`; everyone sees where they are.
## Setting `world_event` (off · random · high_tide · fog_bank · festival_firework, default random).
## Public API: `active` (StringName, &"" = none), `left` (s), `planned` (server: this round's pick),
## `warning` (StringName announced, &"" = none), server `server_start(id)`; GameEvents.world_event(id, seconds) on every
## peer when an event starts.
## NET: the server picks and times events; peers run the effects from reliable RPCs (late joiners get `_rpc_now`).

const EVENTS: Array[StringName] = [&"high_tide", &"fog_bank", &"festival_firework"]
const NAMES := {&"high_tide": "HIGH TIDE", &"fog_bank": "FOG BANK", &"festival_firework": "FESTIVAL FIREWORKS"}
const FOG_BANK_DENSITY := 0.09

var tuning: EventTuning
## Event running now (&"" = none). Every peer.
var active: StringName = &""
## Seconds left of the running event. Every peer.
var left := 0.0
## Server: the event planned for this round (&"" = none).
var planned: StringName = &""
## Event announced but not started yet. Every peer.
var warning: StringName = &""
var _warned := false # server
var _fired := false # server
var _tide_tick := 0.0 # server
var _slowed: Dictionary = {} # server: peer id -> true while slowed by the tide
var _water: MeshInstance3D
var _fog_base := {}


func _enter_tree() -> void:
	GameEvents.register_system(&"events", self)


func _ready() -> void:
	tuning = Tuning.load_tuning("res://game/events/tuning_events.tres", "events") as EventTuning
	GameEvents.phase_changed.connect(_on_phase)
	NetworkManager.player_registered.connect(func(id: int, _n: String) -> void:
		if Net.is_server(self) and id != multiplayer.get_unique_id() and active != &"":
			_rpc_now.rpc_id(id, active, left))
	NetworkManager.session_ended.connect(func(_r: String) -> void: _stop())


func _on_phase(phase: int, _duration: float) -> void:
	if phase != Enums.Phase.HUNT:
		_stop()
		planned = &""
		_warned = false
		_fired = false
		return
	if not Net.is_server(self):
		return
	var pick := GameSettings.choice(&"world_event")
	match String(pick):
		"off", "":
			planned = &""
		"random":
			planned = EVENTS.pick_random()
		_:
			planned = pick if pick in EVENTS else &""
	if planned != &"":
		print("[Events] planned %s" % planned)


func _physics_process(delta: float) -> void:
	if left > 0.0:
		left = maxf(0.0, left - delta)
		_tick_effect(delta)
		if left <= 0.0:
			_stop()
	if not Net.is_server(self) or planned == &"" or _fired:
		return
	var match_system := GameEvents.system(&"match") as MatchManager
	if match_system == null or match_system.phase != Enums.Phase.HUNT:
		return
	var at := minf(tuning.event_time_left, match_system.tuning.hunt_time - tuning.warning_time)
	if not _warned and match_system.time_left <= at + tuning.warning_time:
		_warned = true
		Net.broadcast(self, &"_rpc_warn", [planned, maxf(0.0, match_system.time_left - at)])
	if match_system.time_left <= at:
		server_start(planned)


## NET: server only. Starts `id` now (tests call this directly).
func server_start(id: StringName) -> void:
	if not Net.is_server(self) or id not in EVENTS:
		return
	_fired = true
	Net.broadcast(self, &"_rpc_now", [id, _duration(id)])


func _duration(id: StringName) -> float:
	match id:
		&"high_tide":
			return tuning.tide_time
		&"fog_bank":
			return tuning.fog_time
	return tuning.firework_time


@rpc("authority", "call_local", "reliable")
func _rpc_warn(id: StringName, seconds: float) -> void:
	warning = id
	print("[Events] warning %s in %.0f s" % [id, seconds])
	_feed("%s in %d s!" % [NAMES.get(id, String(id)), roundi(seconds)])


@rpc("authority", "call_local", "reliable")
func _rpc_now(id: StringName, seconds: float) -> void:
	if active != &"":
		_stop()
	warning = &""
	active = id
	left = seconds
	print("[Events] %s for %.0f s" % [id, seconds])
	match id:
		&"high_tide":
			Sfx.play_2d(&"tide_rush", &"SFX")
			_feed("HIGH TIDE! The low streets flood")
		&"fog_bank":
			Sfx.play_2d(&"fog_horn", &"SFX")
			_feed("A FOG BANK rolls in from the sea")
		&"festival_firework":
			Sfx.play_2d(&"firework_pop", &"SFX")
			_feed("FESTIVAL FIREWORKS! Every villager lights up")
			for v in Players.alive_with_role(Enums.Role.VILLAGER):
				FlareGlow.show_on(v, seconds, v.tuning.height if v.tuning else 1.0)
	GameEvents.world_event.emit(id, seconds)


func _tick_effect(delta: float) -> void:
	match active:
		&"high_tide":
			var level := tide_level()
			if _water == null and DisplayServer.get_name() != "headless":
				_water = _make_water()
				add_child(_water)
			if _water:
				_water.global_position = Vector3(0.0, level, 0.0)
			if Net.is_server(self):
				_tide_tick -= delta
				if _tide_tick <= 0.0:
					_tide_tick = 0.25
					_tide_slow(level)
		&"fog_bank":
			var env := _env()
			if env:
				if _fog_base.is_empty():
					_fog_base = {"on": env.fog_enabled, "density": env.fog_density}
				var ramp := clampf(minf(_duration(&"fog_bank") - left, left) / 3.0, 0.0, 1.0)
				env.fog_enabled = true
				env.fog_density = lerpf(float(_fog_base["density"]), FOG_BANK_DENSITY, ramp)


## Current height of the flood (rises and falls over 4 s at each end). Every peer.
func tide_level() -> float:
	if active != &"high_tide":
		return WorldManager.SEA_LEVEL
	var ramp := clampf(minf(tuning.tide_time - left, left) / 4.0, 0.0, 1.0)
	return lerpf(WorldManager.SEA_LEVEL, tuning.tide_height, ramp)


func _tide_slow(level: float) -> void: # NET: server
	for p in Players.all():
		var player := p as Player
		var wet := player.is_alive and player.global_position.y < level - 0.05
		if wet != _slowed.has(player.peer_id):
			player.set_speed_modifier(&"tide", tuning.tide_slow if wet else 1.0)
			if wet:
				_slowed[player.peer_id] = true
			else:
				_slowed.erase(player.peer_id)


func _stop() -> void:
	if Net.is_server(self):
		for id: int in _slowed:
			var p := Players.get_player(id) as Player
			if p:
				p.set_speed_modifier(&"tide", 1.0)
	_slowed.clear()
	if _water:
		_water.queue_free()
		_water = null
	if not _fog_base.is_empty():
		var env := _env()
		if env:
			env.fog_enabled = bool(_fog_base["on"])
			env.fog_density = float(_fog_base["density"])
		_fog_base.clear()
	active = &""
	left = 0.0


func _env() -> Environment:
	var node := get_tree().get_first_node_in_group(&"world_environment") as WorldEnvironment
	return node.environment if node else null


func _feed(text: String) -> void:
	var hud := GameEvents.system(&"hud")
	if hud and hud.has_method(&"feed"):
		hud.call(&"feed", text, 8.0)


func _make_water() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(260.0, 320.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.36, 0.45, 0.72)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.metallic_specular = 0.8
	plane.material = mat
	mi.mesh = plane
	return mi
