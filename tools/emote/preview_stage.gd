extends Node3D
## Emote contact-sheet stage, loaded by preview.gd once the autoloads exist. Owner: S20.
## NET: offline preview tool only.

const TILE := Vector2i(560, 300)

var _players: Array[Player] = []


func _ready() -> void:
	_run.call_deferred()


func _arg(key: String, fallback: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % key):
			return a.get_slice("=", 1)
	return fallback


func _floats(text: String) -> Array[float]:
	var out: Array[float] = []
	for s in text.split(",", false):
		out.append(float(s))
	return out


func _run() -> void:
	get_tree().root.size = TILE
	var out := _arg("out", "/tmp/emotes.png")
	var times := _floats(_arg("times", "0.6,1.4"))
	var ids: Array[float] = _floats(_arg("emotes", "0,1,2,3,4,5,6,7"))
	var skins := _floats(_arg("skins", "0,2"))
	var side := "--side" in OS.get_cmdline_user_args()
	var world := Node3D.new()
	add_child(world)
	_stage(world, side)
	var x := 0.0
	for s in skins:
		_players.append(_spawn(world, Players.BOT_ID_BASE + _players.size(), Vector3(x, 0, 0), Enums.Role.VILLAGER, int(s)))
		x += 0.9
	_players.append(_spawn(world, Players.BOT_ID_BASE + _players.size(), Vector3(x, 0, 0), Enums.Role.MAGE, 0))
	for i in 30:
		await get_tree().process_frame
	if "--wheel" in OS.get_cmdline_user_args():
		await _wheel_shot(out)
		return
	if "--selfie" in OS.get_cmdline_user_args():
		await _selfie_shot(out, _players[int(_arg("focus", "0"))])
		return
	var sheet := Image.create(TILE.x * times.size(), TILE.y * ids.size(), false, Image.FORMAT_RGBA8)
	for row in ids.size():
		var id := int(ids[row])
		for p in _players:
			var emotes := p.get_ability(&"Emotes") as Emotes
			emotes._cooldown = 0.0
			if not emotes.play(id):
				push_error("emote %d refused on %d" % [id, p.peer_id])
		var started := Time.get_ticks_msec()
		for col in times.size():
			while (Time.get_ticks_msec() - started) / 1000.0 < times[col]:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_tree().root.get_texture().get_image()
			img.convert(Image.FORMAT_RGBA8)
			img.resize(TILE.x, TILE.y)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, TILE), Vector2i(col * TILE.x, row * TILE.y))
		for p in _players:
			(p.get_ability(&"Emotes") as Emotes).stop()
		for i in 25:
			await get_tree().process_frame
	sheet.save_png(out)
	print("[TEST] emote sheet -> %s" % out)
	get_tree().quit(0)


func _spawn(world: Node3D, id: int, pos: Vector3, role: int, skin: int) -> Player:
	var p := (load("res://game/player/player.tscn") as PackedScene).instantiate() as Player
	p.peer_id = id
	p.is_bot = true
	p.name = str(id)
	p.position = pos
	world.add_child(p)
	p.set_role(role)
	p.villager_skin = skin
	(p.get_node(^"VillagerVisual") as VillagerVisual).set_skin(skin)
	p.set_physics_process(false) # WHY: no floor physics needed; keep them standing still
	return p


func _stage(world: Node3D, side: bool) -> void:
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	floor_mesh.mesh = plane
	world.add_child(floor_mesh)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.42, 0.48)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.95)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 160, 0)
	sun.shadow_enabled = true
	world.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 32
	world.add_child(cam)
	var centre := Vector3(0.9, 0.5, 0)
	var dist := 1.0
	var focus := _arg("focus", "")
	if focus != "":
		centre = Vector3(0.9 * float(focus), float(_arg("focus-y", "0.62")), 0)
		dist = 0.38
	cam.position = centre + (Vector3(-2.6, 0.25, 0.0) if side else Vector3(0.7, 0.35, -2.9)) * dist
	cam.look_at(centre)
	cam.current = true


func _wheel_shot(out: String) -> void:
	get_tree().root.size = Vector2i(1280, 720)
	var layer := CanvasLayer.new()
	add_child(layer)
	var wheel := EmoteWheel.new()
	wheel.needs_captured_mouse = false
	layer.add_child(wheel)
	wheel.open()
	wheel.point_at(Vector2(150, 40))
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out)
	print("[TEST] emote wheel -> %s (hovered %d)" % [out, wheel.hovered])
	get_tree().quit(0)


func _selfie_shot(out: String, p: Player) -> void:
	get_tree().root.size = Vector2i(1280, 720)
	var emotes := p.get_ability(&"Emotes") as Emotes
	emotes.camera = EmoteCamera.new()
	emotes.add_child(emotes.camera)
	p.camera.make_current()
	emotes.play(int(_arg("emotes", "2")))
	emotes.toggle_camera()
	await get_tree().create_timer(0.9).timeout
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out)
	print("[TEST] emote selfie -> %s" % out)
	get_tree().quit(0)
