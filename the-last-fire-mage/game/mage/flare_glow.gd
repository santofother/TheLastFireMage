class_name FlareGlow
extends MeshInstance3D
## I15 flare (S21) / I24 ember mark helper. Owner: S21. A see-through glowing capsule attached to a player on the
## Mage's own screen (flare: visible through walls) for `seconds`, then it frees itself. Local only.

var _left := 0.0


## Attaches (or refreshes) a glow named "FlareGlow" on `player` for `seconds`.
static func show_on(player: Node3D, seconds: float, height: float) -> FlareGlow:
	var g := player.get_node_or_null(^"FlareGlow") as FlareGlow
	if g == null:
		g = FlareGlow.new()
		g.name = "FlareGlow"
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.38
		mesh.height = maxf(0.8, height + 0.1)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true # WHY: seen through walls
		mat.albedo_color = Color(1.0, 0.55, 0.15, 0.4)
		mesh.material = mat
		g.mesh = mesh
		g.position.y = height * 0.5
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		player.add_child(g)
	g._left = seconds
	return g


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
