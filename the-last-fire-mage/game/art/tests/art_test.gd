extends Node3D
## S22 art pipeline checks, headless. Owner: S22. Run by tools/tests/art_test.sh.
## Every town palette key has a textured triplanar material; the town keeps its art dressing and that dressing
## has no collision; the chicken model stands on the ground at the old size; RuneFire builds and frees itself;
## the style test scene loads; the game uses the S22 day environment; Salmara shading swaps saved materials (not
## code-built ones) and Main has its ArtStyle node and a sun that shines down.

const CHECKS := 9
var _failed := false


func _ready() -> void:
	_check_materials()
	_check_town()
	_check_chicken()
	_check_style_scene()
	_check_environment()
	_check_salmara()
	await _check_rune_fire()
	print("[TEST] ART %s" % ("FAIL" if _failed else "PASSED"))
	get_tree().quit(1 if _failed else 0)


func _fail(msg: String) -> void:
	_failed = true
	print("[TEST] FAIL art: ", msg)


func _check_materials() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../tools/map/layout.json"))
	var flat_ok := ["paving", "sea", "shallows", "foam"] # cobble textures / water shader
	var count := 0
	for key: String in layout.palette:
		if key in flat_ok:
			continue
		var path := "res://game/art/town/%s.tres" % key
		if not ResourceLoader.exists(path):
			_fail("no art material for palette key " + key)
			continue
		var mat := load(path) as StandardMaterial3D
		if key != "indigo" and (mat.albedo_texture == null or not mat.uv1_triplanar or not mat.uv1_world_triplanar):
			_fail("material %s is not textured world triplanar" % key)
		count += 1
	for kind: String in ["props", "cloth", "bloom", "banner", "glow"]:
		if not ResourceLoader.exists("res://game/art/town/dress_%s.tres" % kind):
			_fail("missing dress material " + kind)
	print("[TEST] art materials: %d" % count)


func _check_town() -> void:
	var town := (load("res://game/map/town.tscn") as PackedScene).instantiate()
	add_child(town)
	var dressing := town.get_node_or_null(^"ArtDressing")
	if dressing == null:
		_fail("town has no ArtDressing (regenerate with tools/map/generate.gd)")
	else:
		var meshes := dressing.find_children("*", "MeshInstance3D", true, false)
		if meshes.size() < 6:
			_fail("only %d dressing meshes" % meshes.size())
		# CONTRACT: dressing never collides, so it can never block a route or a ray.
		if not dressing.find_children("*", "CollisionObject3D", true, false).is_empty():
			_fail("dressing has collision")
		print("[TEST] art dressing meshes: %d" % meshes.size())
	var textured := 0
	for node: Node in town.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mat := mi.material_override as StandardMaterial3D
		if mat == null and mi.mesh and mi.mesh.get_surface_count() > 0:
			mat = mi.mesh.surface_get_material(0) as StandardMaterial3D
		if mat and mat.resource_path.begins_with("res://game/art/town/"):
			textured += 1
	if textured < 500:
		_fail("only %d town meshes use art materials" % textured)
	print("[TEST] art textured town meshes: %d" % textured)
	town.queue_free()


func _check_chicken() -> void:
	var chicken := (load("res://game/chicken/chicken.tscn") as PackedScene).instantiate() as Node3D
	var model := chicken.get_node_or_null(^"Body/Model") as Node3D
	if model == null:
		_fail("chicken has no Body/Model")
		chicken.free()
		return
	var box := AABB()
	var first := true
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var to_model := mi.transform
		var up := mi.get_parent()
		while up != model and up is Node3D:
			to_model = (up as Node3D).transform * to_model
			up = up.get_parent()
		var aabb := to_model * mi.get_aabb()
		if first:
			box = aabb
			first = false
		else:
			box = box.merge(aabb)
	# Model sits 0.2 below Body (Body is at 0.2), so its own origin is the ground.
	if first or box.position.y < -0.03 or box.position.y > 0.03 or box.size.y < 0.35 or box.size.y > 0.6:
		_fail("chicken model bounds off: %s" % box)
	if box.end.z < box.position.z or absf(box.get_center().x) > 0.05:
		_fail("chicken model not centred: %s" % box)
	print("[TEST] art chicken bounds: %s" % box)
	chicken.free()


func _check_style_scene() -> void:
	var scene := (load("res://game/art/style_test.tscn") as PackedScene).instantiate()
	if scene.get_node_or_null(^"FirePit/RuneFire") == null:
		_fail("style test has no rune fire")
	scene.free()


func _check_environment() -> void:
	var main := load("res://game/main.tscn") as PackedScene
	var state := main.get_state()
	var found := false
	for i in state.get_node_count():
		if state.get_node_name(i) == &"WorldEnvironment":
			for p in state.get_node_property_count(i):
				if state.get_node_property_name(i, p) == &"environment":
					var env := state.get_node_property_value(i, p) as Environment
					found = env != null and env.resource_path == "res://game/art/environment/salmara_day.tres"
	if not found:
		_fail("main.tscn does not use the S22 day environment")


func _check_salmara() -> void:
	var town_mat := load("res://game/art/town/honey.tres") as Material
	var swapped := ArtStyle.convert_material(town_mat, false) as ShaderMaterial
	if swapped == null or swapped.get_shader_parameter(&"world_triplanar") != true:
		_fail("town material not swapped to Salmara world triplanar")
	elif ArtStyle.convert_material(town_mat, false) != swapped:
		_fail("Salmara materials are not cached (draw calls would grow)")
	# CONTRACT: scripts keep editing their own code-built materials, so those are never swapped.
	var own := StandardMaterial3D.new()
	if ArtStyle.convert_material(own, false) != own:
		_fail("a code-built material was swapped")
	var villager := (load("res://game/player/villager/red-villager-animations.glb") as PackedScene).instantiate()
	var count := ArtStyle.stylize(villager)
	var rim := 0.0
	for node: Node in villager.find_children("*", "MeshInstance3D", true, false):
		var m := (node as MeshInstance3D).get_active_material(0) as ShaderMaterial
		if m:
			rim = maxf(rim, float(m.get_shader_parameter(&"rim")))
	if count < 5 or rim <= 0.0:
		_fail("villager not stylised as a character (%d surfaces, rim %.2f)" % [count, rim])
	villager.free()
	var state := (load("res://game/main.tscn") as PackedScene).get_state()
	var has_node := false
	for i in state.get_node_count():
		if state.get_node_name(i) == &"ArtStyle":
			has_node = true
		if state.get_node_name(i) != &"Sun":
			continue
		for p in state.get_node_property_count(i):
			if state.get_node_property_name(i, p) == &"transform":
				var sun_dir := -(state.get_node_property_value(i, p) as Transform3D).basis.z
				# FIX(S22): the sun used to point up, so floors and roofs never got sunlight or shadows.
				if sun_dir.y > -0.3:
					_fail("Main's sun does not shine down (direction %s)" % sun_dir)
	if not has_node:
		_fail("main.tscn has no ArtStyle node")
	print("[TEST] art salmara: villager %d surfaces" % count)


func _check_rune_fire() -> void:
	var fire := RuneFire.spawn(self, Vector3(1, 0, 1), 0.5, true)
	if fire.find_children("*", "GPUParticles3D", false, false).size() != 3:
		_fail("rune fire should build flames, runes and embers")
	var steady := RuneFire.new()
	steady.duration = 0.2
	add_child(steady)
	await get_tree().create_timer(RuneFire.RUNE_LIFE + 0.6).timeout
	if is_instance_valid(fire):
		_fail("burst rune fire did not free itself")
	if is_instance_valid(steady):
		_fail("timed rune fire did not free itself")
