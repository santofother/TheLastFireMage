class_name MagePowerLook
extends Node3D
## I12 (S21): the Mage shows its power. Owner: S21. Child of MageAbilities on every peer with a screen.
## Tier 1 faint rune sparks · tier 2 + scorched footprints that fade after `PRINT_LIFE` s · tier 3 + rune trail
## and a louder hum (`mage_power_hum`) · tier 4 + heat shimmer around the body.
## Public API: `tier` (shown tier, 0 = nothing), `set_tier(t)`, `footprint_count()` (visible prints, tests).
## NET: local visuals only, from GameEvents.power_changed for this mage. Setting `mage_power_look`.
## Hidden while the Mage is disguised (`hidden_by_disguise`, I23).

const PRINT_LIFE := 8.0 # TUNE: seconds a scorched footprint lasts
const PRINT_STEP := 0.75 # TUNE: metres between footprints
const PRINT_POOL := 24
const SHIMMER_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 0.007;
void fragment() {
	float n = sin(TIME * 9.0 + SCREEN_UV.y * 90.0) * cos(TIME * 7.0 + SCREEN_UV.x * 70.0);
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 1.6);
	ALBEDO = texture(screen_tex, SCREEN_UV + vec2(n, -n) * strength * (1.0 - rim)).rgb;
	ALPHA = 0.85 * (1.0 - rim);
}
"""

## Tier currently shown (0..4).
var tier := 0
## True while I23 disguise hides every power sign.
var hidden_by_disguise := false

var _player: Player
var _sparks: GPUParticles3D
var _trail: GPUParticles3D
var _shimmer: MeshInstance3D
var _hum: AudioStreamPlayer3D
var _prints: Array[MeshInstance3D] = []
var _print_age := PackedFloat32Array()
var _next_print := 0
var _last_print := Vector3.INF
var _left := false


func _ready() -> void:
	_player = get_parent().get_parent().get_parent() as Player
	GameEvents.power_changed.connect(_on_power)
	_sparks = _particles(10, 0.9, 0.05, Color(1.0, 0.55, 0.15), 0.6, true)
	_trail = _particles(28, 2.4, 0.09, Color(1.0, 0.35, 0.08), 1.0, false)
	_shimmer = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.75
	sphere.height = 1.9
	sphere.radial_segments = 16
	sphere.rings = 8
	_shimmer.mesh = sphere
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = SHIMMER_SHADER
	_shimmer.material_override = mat
	_shimmer.position.y = 0.85
	_shimmer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shimmer)
	for i in PRINT_POOL:
		var m := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.16, 0.3)
		m.mesh = plane
		var pm := StandardMaterial3D.new()
		pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		pm.albedo_color = Color(0.08, 0.04, 0.02, 0.0)
		pm.emission_enabled = true
		pm.emission = Color(0.9, 0.25, 0.05)
		pm.emission_energy_multiplier = 0.0
		m.material_override = pm
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.top_level = true
		m.visible = false
		add_child(m)
		_prints.append(m)
		_print_age.append(PRINT_LIFE)
	_hum = Sfx.attach_loop(self, &"mage_power_hum", &"SFX", 18.0)
	set_tier(0)


## Shows the look for power tier `t` (0..4).
func set_tier(t: int) -> void:
	tier = clampi(t, 0, 4)
	_apply()


## Footprints currently visible (tests).
func footprint_count() -> int:
	var n := 0
	for m in _prints:
		n += int(m.visible)
	return n


func _process(delta: float) -> void:
	var on := _shown()
	for i in _prints.size():
		if not _prints[i].visible:
			continue
		_print_age[i] += delta
		var a := clampf(1.0 - _print_age[i] / PRINT_LIFE, 0.0, 1.0)
		var pm := _prints[i].material_override as StandardMaterial3D
		pm.albedo_color.a = 0.75 * a
		pm.emission_energy_multiplier = 1.4 * a * a
		_prints[i].visible = a > 0.0
	if on and tier >= 2 and _player and _player.is_on_floor() and _player.is_alive:
		var feet := _player.global_position
		if _last_print == Vector3.INF or feet.distance_to(_last_print) >= PRINT_STEP:
			_drop_print(feet)


func _drop_print(feet: Vector3) -> void:
	_last_print = feet
	var m := _prints[_next_print]
	_next_print = (_next_print + 1) % _prints.size()
	var yaw := _player.global_rotation.y
	var side := Vector3(cos(yaw), 0.0, -sin(yaw)) * (0.12 if _left else -0.12)
	_left = not _left
	m.global_transform = Transform3D(Basis(Vector3.UP, yaw), feet + side + Vector3.UP * 0.03)
	m.visible = true
	_print_age[_prints.find(m)] = 0.0


func _on_power(mage_id: int, _power: float, t: int, _multiplier: float) -> void:
	if _player and mage_id == _player.peer_id:
		set_tier(t)


func _shown() -> bool:
	return GameSettings.enabled(&"mage_power_look") and not hidden_by_disguise


func _apply() -> void:
	var on := _shown()
	_sparks.emitting = on and tier >= 1
	_sparks.visible = _sparks.emitting
	_trail.emitting = on and tier >= 3
	_trail.visible = _trail.emitting
	_shimmer.visible = on and tier >= 4
	if _hum:
		if on and tier >= 3:
			Sfx.set_base_db(_hum, -14.0 + 5.0 * float(tier - 3))
			if not _hum.playing and not Sfx.headless:
				_hum.play()
		elif _hum.playing:
			_hum.stop()


## Re-applies after a disguise or settings change.
func refresh() -> void:
	_apply()


func _particles(amount: int, life: float, size: float, color: Color, height: float, local: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = local
	p.emitting = false
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mat.emission_sphere_radius = 0.35
	mat.direction = Vector3.UP
	mat.spread = 30.0
	mat.initial_velocity_min = 0.2
	mat.initial_velocity_max = 0.6
	mat.gravity = Vector3(0, 0.4, 0)
	mat.scale_min = 0.6
	mat.scale_max = 1.2
	p.process_material = mat
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.albedo_color = color
	quad.material = qm
	p.draw_pass_1 = quad
	p.position.y = height
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p
