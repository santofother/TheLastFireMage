class_name WorldManager
extends Node3D
## World looks (S21). Owner: S21. Node `Systems/World`, system `&"world"`, log `[World]`. Local on every peer.
## - I21 day to night (setting `day_night`, `start_time` / `end_time`): sun angle, colour and energy, ambient and sky
##   energy follow round progress (HEAD_START + HUNT); map lights brighten as it gets dark. Restored in the lobby.
## - I09 `fog_night` modifier: night + thick fog for the whole round (wins over day-to-night).
## - I19 (setting `water_waves`, detail follows GraphicsSettings.preset): wave shader with shore foam on the map's
##   `Sea` plane, gently bobbing boat models, a splash cue when a player drops into the water, low-poly scenery
##   around the playable area (coast, hills, distant houses, islands, ships). The playable edge is walls in town.tscn.
## Public API: `hour` (current time of day, 0..24), `night_amount()` (0 day .. 1 night), `scenery_count()`,
## `waves_on()`. NET: none (every peer computes the same from MatchManager's synced phase/time_left).

const SEA_LEVEL := -2.15
const HOURS := {"dawn": 6.0, "morning": 8.5, "noon": 12.0, "dusk": 19.0, "night": 22.0, "midnight": 24.0}
const FOG_NIGHT_HOUR := 23.0
const FOG_NIGHT_DENSITY := 0.045 # TUNE
const SUBDIVISIONS := [160, 110, 64, 0] # TUNE: sea plane subdivisions per graphics preset (0 = flat)

## Time of day shown now (0..24). The lobby keeps the map's own lighting (hour = -1).
var hour := -1.0

var _env_node: WorldEnvironment
var _sun: DirectionalLight3D
var _base := {} # captured lighting to restore
var _lights: Array[OmniLight3D] = []
var _light_base := PackedFloat32Array()
var _sea: MeshInstance3D
var _sea_base_mesh: Mesh
var _sea_base_mat: Material
var _water_mat: ShaderMaterial
var _bobbers: Array[Node3D] = []
var _bob_base := PackedFloat32Array()
var _scenery: Node3D
var _below := {} # peer -> feet were under water last check
var _map_ready := false


func _enter_tree() -> void:
	GameEvents.register_system(&"world", self)


func _ready() -> void:
	GameEvents.phase_changed.connect(func(phase: int, _d: float) -> void:
		if phase == Enums.Phase.LOBBY:
			# WHY: deferred, after the firestorm visual swapped its environment copy back to the original.
			_restore_lighting.call_deferred()
		if _map_ready:
			_apply_water_setting())


## 0 at full day, 1 at full night.
func night_amount() -> float:
	if hour < 0.0:
		return 0.0
	var h := fposmod(hour, 24.0)
	if h >= 7.0 and h <= 17.5:
		return 0.0
	if h > 17.5 and h < 21.0:
		return (h - 17.5) / 3.5
	if h >= 5.0 and h < 7.0:
		return 1.0 - (h - 5.0) / 2.0
	return 1.0


## True when the wave shader is on the sea.
func waves_on() -> bool:
	return _water_mat != null and _sea != null and _sea.material_override == _water_mat


## Scenery pieces built around the map (0 when off or headless).
func scenery_count() -> int:
	return _scenery.get_child_count() if is_instance_valid(_scenery) else 0


func _process(delta: float) -> void:
	if not _map_ready:
		_map_ready = _find_map()
		return
	_update_time()
	_apply_lighting()
	_update_water(delta)


func _find_map() -> bool:
	var main := GameEvents.system(&"main")
	var map: Node3D = main.get_map() if main and main.has_method(&"get_map") else null
	if map == null or map.get_child_count() == 0:
		return false
	_env_node = get_tree().get_first_node_in_group(&"world_environment") as WorldEnvironment
	_sun = get_tree().get_first_node_in_group(&"sun") as DirectionalLight3D
	_sea = map.find_child("Sea", true, false) as MeshInstance3D
	for n in map.find_children("*", "OmniLight3D", true, false):
		_lights.append(n as OmniLight3D)
		_light_base.append((n as OmniLight3D).light_energy)
	for boat_name in ["Gull", "Otter", "EveningStar", "Sandpiper"]:
		var boat := map.find_child(boat_name, true, false) as Node3D
		if boat:
			for m in boat.find_children("*", "MeshInstance3D", true, false):
				_bobbers.append(m as Node3D)
				_bob_base.append((m as Node3D).position.y)
	if _sea:
		_sea_base_mesh = _sea.mesh
		_sea_base_mat = _sea.material_override
	_apply_water_setting()
	print("[World] map ready: sea=%s lanterns=%d boats=%d" % [_sea != null, _lights.size(), _bobbers.size()])
	return true


# ------------------------------------------------------------------ I21 day to night / fog night

func _update_time() -> void:
	var match_system := GameEvents.system(&"match") as MatchManager
	var mods := GameEvents.system(&"modifiers") as ModifierManager
	if match_system == null or match_system.phase == Enums.Phase.LOBBY:
		hour = -1.0
		return
	if mods and mods.active == &"fog_night":
		hour = FOG_NIGHT_HOUR
		return
	if not GameSettings.enabled(&"day_night"):
		hour = -1.0
		return
	var head := match_system.tuning.head_start_time
	var total := maxf(1.0, head + match_system.tuning.hunt_time)
	var elapsed := 0.0
	match match_system.phase:
		Enums.Phase.HEAD_START:
			elapsed = head - match_system.time_left
		Enums.Phase.HUNT:
			elapsed = head + match_system.tuning.hunt_time - match_system.time_left
		_:
			elapsed = total
	var start: float = HOURS.get(String(GameSettings.choice(&"start_time")), 8.5)
	var finish: float = HOURS.get(String(GameSettings.choice(&"end_time")), 22.0)
	hour = lerpf(start, maxf(start, finish), clampf(elapsed / total, 0.0, 1.0))


func _apply_lighting() -> void:
	if hour < 0.0 or _env_node == null or _env_node.environment == null:
		return
	var env := _env_node.environment
	if _base.is_empty():
		_base = {"ambient": env.ambient_light_energy, "bg": env.background_energy_multiplier,
			"sun_energy": _sun.light_energy if _sun else 1.0, "sun_color": _sun.light_color if _sun else Color.WHITE,
			"sun_basis": _sun.global_basis if _sun else Basis(), "fog": env.fog_enabled, "fog_density": env.fog_density,
			"fog_color": env.fog_light_color}
	var night := night_amount()
	var fog_night := (GameEvents.system(&"modifiers") as ModifierManager).active == &"fog_night"
	# Sun: rises in the east (+x), sets in the west; low and orange near the ends of the day.
	var day_t := clampf((fposmod(hour, 24.0) - 6.0) / 13.0, 0.0, 1.0)
	var elevation := lerpf(deg_to_rad(8.0), deg_to_rad(62.0), sin(day_t * PI))
	if _sun:
		_sun.global_basis = Basis.from_euler(Vector3(-elevation, lerpf(-1.2, 1.2, day_t), 0.0))
		var warm := Color(1.0, 0.62, 0.38).lerp(Color(1.0, 0.97, 0.92), sin(day_t * PI))
		_sun.light_color = warm.lerp(Color(0.45, 0.55, 0.85), night)
		_sun.light_energy = lerpf(float(_base["sun_energy"]), 0.06, night)
	env.ambient_light_energy = lerpf(float(_base["ambient"]), 0.18, night)
	env.background_energy_multiplier = lerpf(float(_base["bg"]), 0.12, night)
	if fog_night:
		env.fog_enabled = true
		env.fog_density = maxf(env.fog_density, FOG_NIGHT_DENSITY)
		env.fog_light_color = Color(0.12, 0.14, 0.2)
	for i in _lights.size():
		if is_instance_valid(_lights[i]):
			# WHY: by day the map's lights keep their authored look; they only brighten as it gets dark.
			_lights[i].light_energy = _light_base[i] * lerpf(1.0, 1.6, night)


func _restore_lighting() -> void:
	hour = -1.0
	if _base.is_empty():
		return
	if _env_node and _env_node.environment:
		var env := _env_node.environment
		env.ambient_light_energy = float(_base["ambient"])
		env.background_energy_multiplier = float(_base["bg"])
		env.fog_enabled = bool(_base["fog"])
		env.fog_density = float(_base["fog_density"])
		env.fog_light_color = _base["fog_color"]
	if _sun:
		_sun.light_energy = float(_base["sun_energy"])
		_sun.light_color = _base["sun_color"]
		_sun.global_basis = _base["sun_basis"]
	for i in _lights.size():
		if is_instance_valid(_lights[i]):
			_lights[i].light_energy = _light_base[i]
	_base.clear()


# ------------------------------------------------------------------ I19 water, boats, scenery

## Puts the wave shader + scenery on or off to match the `water_waves` setting (map ready and every phase change).
func _apply_water_setting() -> void:
	var on := GameSettings.enabled(&"water_waves")
	if is_instance_valid(_scenery):
		_scenery.visible = on
	if _sea == null or on == waves_on():
		return
	if not on:
		_sea.mesh = _sea_base_mesh
		_sea.material_override = _sea_base_mat
		for i in _bobbers.size():
			if is_instance_valid(_bobbers[i]):
				_bobbers[i].position.y = _bob_base[i]
		return
	var preset := clampi(int(GraphicsSettings.get(&"preset")), 0, SUBDIVISIONS.size() - 1)
	var plane := PlaneMesh.new()
	plane.size = (_sea_base_mesh as PlaneMesh).size if _sea_base_mesh is PlaneMesh else Vector2(650, 650)
	plane.subdivide_width = SUBDIVISIONS[preset]
	plane.subdivide_depth = SUBDIVISIONS[preset]
	_sea.mesh = plane
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://game/world/water.gdshader")
	_water_mat.set_shader_parameter(&"use_foam", preset <= 1)
	_water_mat.set_shader_parameter(&"wave_height", 0.12 if SUBDIVISIONS[preset] > 0 else 0.0)
	_sea.material_override = _water_mat
	_sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if DisplayServer.get_name() != "headless" and not is_instance_valid(_scenery):
		_build_scenery()


func _update_water(_delta: float) -> void:
	if not GameSettings.enabled(&"water_waves"):
		return
	var t := Time.get_ticks_msec() / 1000.0
	for i in _bobbers.size():
		if is_instance_valid(_bobbers[i]):
			_bobbers[i].position.y = _bob_base[i] + sin(t * 1.1 + float(i) * 0.7) * 0.035
	for node in Players.all():
		var p := node as Player
		var under := p.global_position.y < SEA_LEVEL - 0.05
		if under and not _below.get(p.peer_id, true) and p.velocity.y < -2.0:
			Sfx.play_3d(&"water_splash", p.global_position + Vector3.UP * 0.3, &"SFX", 30.0)
		_below[p.peer_id] = under


func _build_scenery() -> void:
	_scenery = Node3D.new()
	_scenery.name = "Scenery"
	add_child(_scenery)
	var rock := _mat(Color(0.42, 0.4, 0.36))
	var grass := _mat(Color(0.36, 0.46, 0.27))
	var sand := _mat(Color(0.78, 0.7, 0.52))
	var wall := _mat(Color(0.86, 0.82, 0.72))
	var roof := _mat(Color(0.62, 0.27, 0.18))
	var tree := _mat(Color(0.2, 0.34, 0.2))
	var hull := _mat(Color(0.3, 0.2, 0.14))
	var sail := _mat(Color(0.93, 0.9, 0.82))
	# Hills and cliffs behind the town (north) and the coast continuing east and west.
	for i in 9:
		var x := -200.0 + i * 50.0
		_box(Vector3(x, 6.0 + (i % 3) * 5.0, -150.0 - (i % 2) * 25.0), Vector3(60, 30 + (i % 3) * 10.0, 50), rock, 0.2 * i)
		_box(Vector3(x + 10.0, 22.0 + (i % 3) * 5.0, -170.0), Vector3(70, 14, 60), grass, 0.1 * i)
	for side in [-1.0, 1.0]:
		for i in 6:
			var z := -110.0 + i * 45.0
			_box(Vector3(side * (110.0 + (i % 2) * 18.0), 3.0 + (i % 3) * 3.0, z), Vector3(50, 16, 46), rock, 0.3 * i * side)
			_box(Vector3(side * (95.0 + (i % 2) * 10.0), -1.6, z + 10.0), Vector3(22, 1.5, 40), sand, 0.0)
		# A headland reaching south on each side.
		_box(Vector3(side * 140.0, 8.0, 150.0), Vector3(40, 22, 90), rock, side * 0.4)
	# Distant houses and trees on the hills.
	for i in 14:
		var x := -170.0 + i * 26.0
		var z := -125.0 - (i % 4) * 9.0
		var y := 22.0 + (i % 3) * 4.0
		_box(Vector3(x, y, z), Vector3(6, 5, 5), wall, 0.2 * i)
		_prism(Vector3(x, y + 3.6, z), Vector3(6.6, 2.4, 5.4), roof, 0.2 * i)
		_cone(Vector3(x + 9.0, y - 1.0, z + 6.0), 2.2, 7.0, tree)
	# Small islands and ships on the horizon (south).
	for i in 4:
		var c := Vector3(-180.0 + i * 120.0, -2.0, 230.0 + (i % 2) * 40.0)
		_box(c + Vector3(0, 3, 0), Vector3(30 + i * 6, 10, 22), rock, 0.5 * i)
		_cone(c + Vector3(4, 10, 0), 3.0, 9.0, tree)
	for i in 3:
		var s := Vector3(-120.0 + i * 130.0, -1.6, 190.0 + i * 25.0)
		_box(s, Vector3(9, 2, 3), hull, 0.3 * i)
		_box(s + Vector3(0, 5, 0), Vector3(0.3, 8, 0.3), hull, 0.0)
		_prism(s + Vector3(0, 5.5, 0.2), Vector3(0.2, 6, 5), sail, 0.0)
	print("[World] scenery: %d pieces" % _scenery.get_child_count())


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


func _add(mesh: Mesh, pos: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scenery.add_child(mi)


func _box(pos: Vector3, size: Vector3, mat: Material, yaw: float) -> void:
	var b := BoxMesh.new()
	b.size = size
	b.material = mat
	_add(b, pos, yaw)


func _prism(pos: Vector3, size: Vector3, mat: Material, yaw: float) -> void:
	var p := PrismMesh.new()
	p.size = size
	p.material = mat
	_add(p, pos, yaw)


func _cone(pos: Vector3, radius: float, height: float, mat: Material) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 6
	c.material = mat
	_add(c, pos, 0.0)
