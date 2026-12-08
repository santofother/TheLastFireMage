class_name RuneFire
extends Node3D
## Rune fire VFX (S22 style sheet): flame tongues, floating gold rune glyphs and embers. Cheap GPU particles
## (about 35 quads at size 1) for the M1 budget. Owner: S22. Cosmetic only, runs on every peer, no networking.
## Public API:
## - `size`, `burst`, `duration`: set before adding to the tree.
## - `RuneFire.spawn(parent, at, size, burst, duration)`: add one at a world position; it frees itself when done
##   (`duration` > 0 or `burst`).
## - `stop()`: stop emitting and free once the last particle has faded.

const TEX := "res://game/art/textures/%s.png"
const FLAME_LIFE := 0.8
const RUNE_LIFE := 1.5

## World size multiplier (1 = a campfire about 1 m tall).
@export var size := 1.0
## One-shot puff (hits) instead of a steady fire.
@export var burst := false
## Seconds to keep emitting, then fade out and free. 0 = until `stop()` or freed (ignored for bursts).
@export var duration := 0.0
## Floating rune glyphs on/off (small fires look cleaner without).
@export var runes := true

static var _materials: Dictionary = {}
var _emitters: Array[GPUParticles3D] = []


## Adds a rune fire to `parent` at world position `at`. Returns it (already in the tree).
static func spawn(parent: Node, at: Vector3, fire_size := 1.0, one_shot := true, seconds := 0.0) -> RuneFire:
	var fire := RuneFire.new()
	fire.size = fire_size
	fire.burst = one_shot
	fire.duration = seconds
	parent.add_child(fire)
	fire.global_position = at
	return fire


func _ready() -> void:
	var amount := 1.0 if not burst else 0.8
	_emitters.append(_emitter(int(14 * amount), FLAME_LIFE, "flame", Vector2(0.5, 0.85), _flame_ramp(),
		Vector2(0.6, 1.4), 12.0, 0.22, false))
	if runes:
		_emitters.append(_emitter(int(5 * amount) + 1, RUNE_LIFE, "rune_glyphs", Vector2(0.34, 0.34), _rune_ramp(),
			Vector2(0.35, 0.7), 25.0, 0.35, true))
	_emitters.append(_emitter(int(12 * amount), 1.1, "soft_dot", Vector2(0.06, 0.06), _ember_ramp(),
		Vector2(1.0, 2.2), 35.0, 0.25, false))
	if burst:
		get_tree().create_timer(RUNE_LIFE + 0.2).timeout.connect(queue_free)
	elif duration > 0.0:
		get_tree().create_timer(duration).timeout.connect(stop)


## Stops emitting; frees itself once the last particle has faded.
func stop() -> void:
	if not is_inside_tree():
		return
	for p in _emitters:
		p.emitting = false
	get_tree().create_timer(RUNE_LIFE + 0.2).timeout.connect(queue_free)


func _emitter(amount: int, life: float, texture: String, quad: Vector2, ramp: Gradient, speed: Vector2,
		spread: float, radius: float, atlas: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.one_shot = burst
	p.explosiveness = 0.8 if burst else 0.0
	p.randomness = 0.5
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-1.5, -0.5, -1.5) * size, Vector3(3, 4, 3) * size)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius * size
	pm.direction = Vector3.UP
	pm.spread = spread
	pm.initial_velocity_min = speed.x * size
	pm.initial_velocity_max = speed.y * size
	pm.gravity = Vector3(0, 0.8 * size, 0) # hot air rises
	pm.damping_min = 0.4
	pm.damping_max = 1.2
	pm.angle_min = -25.0
	pm.angle_max = 25.0
	pm.scale_min = 0.7
	pm.scale_max = 1.25
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.45))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1.0, 0.25))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = curve
	pm.scale_curve = scale_tex
	var colours := GradientTexture1D.new()
	colours.gradient = ramp
	pm.color_ramp = colours
	if atlas:
		pm.anim_offset_max = 1.0 # one random glyph per particle, no animation
	p.process_material = pm
	var mesh := QuadMesh.new()
	mesh.size = quad * size
	mesh.material = _material(texture, atlas)
	p.draw_pass_1 = mesh
	add_child(p)
	return p


static func _material(texture: String, atlas: bool) -> StandardMaterial3D:
	if _materials.has(texture):
		return _materials[texture]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = load(TEX % texture)
	if atlas:
		m.particles_anim_h_frames = 4
		m.particles_anim_v_frames = 4
		m.particles_anim_loop = false
	_materials[texture] = m
	return m


static func _ramp(points: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(points.map(func(p: Array) -> float: return p[0]))
	g.colors = PackedColorArray(points.map(func(p: Array) -> Color: return p[1]))
	return g


func _flame_ramp() -> Gradient:
	# WHY: additive quads stack; keep alpha low so the middle stays orange-gold instead of burning to white.
	return _ramp([[0.0, Color(1, 0.7, 0.3, 0)], [0.12, Color(1, 0.6, 0.2, 0.6)], [0.5, Color(0.95, 0.3, 0.07, 0.5)],
		[0.85, Color(0.55, 0.1, 0.05, 0.25)], [1.0, Color(0.2, 0.05, 0.05, 0)]])


func _rune_ramp() -> Gradient:
	return _ramp([[0.0, Color(1, 0.9, 0.5, 0)], [0.15, Color(1, 0.85, 0.4, 1)], [0.7, Color(1, 0.5, 0.15, 0.8)],
		[1.0, Color(1, 0.3, 0.1, 0)]])


func _ember_ramp() -> Gradient:
	return _ramp([[0.0, Color(1, 0.85, 0.45, 1)], [1.0, Color(1, 0.3, 0.05, 0)]])
