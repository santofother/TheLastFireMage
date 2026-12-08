class_name EmberTrail
extends GPUParticles3D
## I24 ember mark (S21). Owner: S21. Glowing embers falling behind a villager the Mage hit (tier 3+), on every
## peer, for `seconds`. Added to the player as "EmberTrail" by `MageAbilities._rpc_ember`; frees itself.

var _left := 0.0


## Attaches (or refreshes) the trail on `player` for `seconds`.
static func show_on(player: Node3D, seconds: float) -> EmberTrail:
	var t := player.get_node_or_null(^"EmberTrail") as EmberTrail
	if t == null:
		t = EmberTrail.new()
		t.name = "EmberTrail"
		t.amount = 24
		t.lifetime = 1.6
		t.local_coords = false # WHY: embers stay where they fell, so they mark the path
		t.position.y = 0.6
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.DOWN
		pm.spread = 30.0
		pm.initial_velocity_min = 0.2
		pm.initial_velocity_max = 0.6
		pm.gravity = Vector3(0, -1.5, 0)
		pm.scale_min = 0.6
		pm.scale_max = 1.2
		pm.color = Color(1.0, 0.5, 0.12)
		t.process_material = pm
		var quad := QuadMesh.new()
		quad.size = Vector2(0.07, 0.07)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color(1.0, 0.6, 0.2)
		quad.material = mat
		t.draw_pass_1 = quad
		player.add_child(t)
	t._left = seconds
	t.emitting = true
	return t


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
