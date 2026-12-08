class_name MageRune
extends Node3D
## I14 fire-trap rune (S21). Owner: S21. Created on every peer by `MageAbilities._rpc_rune` (group `mage_runes`),
## placed on the ground. Faint for villagers, bright on the Mage's own screen. The server checks villagers stepping
## on it (`MageAbilities` tick): slow + burn, then it's gone. Public: `owner_id`, `rune_id`.

## Peer id of the Mage who placed it.
var owner_id := 0
## Unique per Mage: "Rune<owner>_<n>".
var rune_id := ""


func _ready() -> void:
	add_to_group(&"mage_runes")
	var me := Players.local_player()
	var mine: bool = me != null and int(me.get(&"peer_id")) == owner_id
	var disc := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.35, 0.08, 0.75 if mine else 0.18)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.4, 0.1)
	# S22: glyph circle (style sheet rune fire) instead of a flat orange disc. Only the strokes are opaque, so it
	# stays as faint for villagers as the old disc.
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(1.5, 1.5)
	var glyphs := mat.duplicate() as StandardMaterial3D
	glyphs.albedo_color = Color(1.0, 0.55, 0.15, 0.95 if mine else 0.24)
	glyphs.albedo_texture = load("res://game/art/textures/rune_circle.png")
	mesh.material = glyphs
	disc.mesh = mesh
	disc.position.y = 0.03
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(disc)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.62
	torus.outer_radius = 0.75
	torus.rings = 20
	torus.ring_segments = 4
	torus.material = mat
	ring.mesh = torus
	ring.position.y = 0.05
	add_child(ring)


func _process(delta: float) -> void:
	rotation.y += delta * 0.6
