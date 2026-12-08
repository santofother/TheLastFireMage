extends SceneTree
## Renders one scene to a PNG from a given camera, with the S22 day environment and a warm sun unless the scene
## brings its own. Needs a window (not --headless). Owner: S22.
## Public API: CLI `Godot --path the-last-fire-mage --script ../tools/art/preview.gd -- --no-steam
## --scene=res://game/art/style_test.tscn --out=/abs/shot.png [--size=960x600] [--eye=x,y,z --at=x,y,z] [--fov=60]`.
## Several shots: repeat `--eye/--at/--out` as `--shot=x,y,z:x,y,z:/abs/out.png`.
## NET: offline preview tool.


func _initialize() -> void:
	_render.call_deferred()


func _vec(text: String) -> Vector3:
	var p := text.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


func _render() -> void:
	var scene_path := "res://game/art/style_test.tscn"
	var size := Vector2i(960, 600)
	var fov := 60.0
	var shots: Array = []
	var eye := ""
	var at := ""
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			scene_path = arg.trim_prefix("--scene=")
		elif arg.begins_with("--size="):
			var s := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(s[0]), int(s[1]))
		elif arg.begins_with("--fov="):
			fov = float(arg.trim_prefix("--fov="))
		elif arg.begins_with("--eye="):
			eye = arg.trim_prefix("--eye=")
		elif arg.begins_with("--at="):
			at = arg.trim_prefix("--at=")
		elif arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--shot="):
			var parts := arg.trim_prefix("--shot=").split(":")
			shots.append([_vec(parts[0]), _vec(parts[1]), parts[2]])
	if not out.is_empty():
		shots.append([_vec(eye) if eye else Vector3.ZERO, _vec(at) if at else Vector3.ZERO, out, eye.is_empty()])
	root.size = size
	var world := Node3D.new()
	root.add_child(world)
	var scene := (load(scene_path) as PackedScene).instantiate()
	world.add_child(scene)
	ArtStyle.stylize(scene) # Salmara shading, as Main does in game (no-op for scenes with their own ArtStyle node)
	if get_first_node_in_group(&"world_environment") == null and scene.find_children("*", "WorldEnvironment").is_empty():
		var env := WorldEnvironment.new()
		env.environment = load("res://game/art/environment/salmara_day.tres")
		world.add_child(env)
		var sun := DirectionalLight3D.new()
		sun.light_color = Color(1.0, 0.88, 0.7) # same as Main's sun
		sun.light_energy = 1.5
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 120
		world.add_child(sun)
		sun.rotation_degrees = Vector3(-50, -35, 0)
	var camera := Camera3D.new()
	camera.fov = fov
	camera.far = 800
	world.add_child(camera)
	var ok := true
	for shot: Array in shots:
		if shot.size() > 3 and shot[3]:
			var own := scene.find_children("*", "Camera3D")
			if not own.is_empty():
				camera.global_transform = (own[0] as Camera3D).global_transform
				camera.fov = (own[0] as Camera3D).fov
		else:
			camera.position = shot[0]
			camera.look_at(shot[1])
		camera.current = true
		for i in 30: # let particles fill in
			await process_frame
		await RenderingServer.frame_post_draw
		var result := root.get_texture().get_image().save_png(shot[2])
		print("[Art] Preview ", shot[2], ": ", result)
		ok = ok and result == OK
	quit(0 if ok else 1)
