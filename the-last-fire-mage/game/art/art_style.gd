class_name ArtStyle
extends Node
## Salmara shading (S22): one stylised light model for the town, its props and the characters, so people and
## places read as one painted world (shader: game/art/shaders/salmara.gdshaderinc). Owner: S22.
## A node "ArtStyle" in main.tscn (and style_test.tscn) watches meshes entering the tree and swaps every opaque,
## saved or imported StandardMaterial3D for a ShaderMaterial of the Salmara shader, cached per source material
## (so draw calls and batching stay the same). Characters (skinned meshes, anything under a CharacterBody3D or a
## chicken) get the CHARACTER look: warm rim, body-locked grain, foot shade.
## CONTRACT: materials built in code (VFX, markers, lobby stalls, flashes) have no resource_path and are never
## touched, so scripts that keep and edit their own StandardMaterial3D keep working. Transparent, unshaded,
## billboard, no-depth-test and emission-textured materials are left alone too.
## Public API: `stylize(root) -> int` (static: swap a whole subtree now, returns surfaces swapped),
## `convert_material(material, character) -> Material` (static: the Salmara version, or the material itself if skipped),
## `enabled` (static, default true: false leaves everything standard, for A/B looks).
## NET: local visuals on every peer; never touches gameplay.

const SHADER := preload("res://game/art/shaders/salmara.gdshader")
const SHADER_DOUBLE := preload("res://game/art/shaders/salmara_double.gdshader")
## TUNE: the town, props and boats.
const WORLD := {"wrap": 0.3, "band": 0.45, "band_softness": 0.45, "rim": 0.0, "gloss": 0.25, "grain": 0.045,
	"grain_scale": 1.3, "grain_local": false, "foot_shade": 0.0, "texture_detail": 0.8}
## TUNE: villagers, the Mage and chickens. Same light as the world, plus a rim and a little ground shade.
const CHARACTER := {"wrap": 0.3, "band": 0.45, "band_softness": 0.45, "rim": 0.55, "gloss": 0.35, "grain": 0.03,
	"grain_scale": 3.5, "grain_local": true, "foot_shade": 0.3, "foot_height": 0.5, "texture_detail": 1.0}
## TUNE: texture file -> texture_detail for busy textures (1 = as painted).
const DETAIL := {"cobble_albedo.png": 0.5, "ashlar.png": 0.7, "rock.png": 0.75}
## TUNE: texture file -> extra tint, so older textures join the warm palette (the S05 cobbles were cool grey).
const TINT := {"cobble_albedo.png": Color(1.0, 0.9, 0.76)}

## False = leave every material standard (A/B comparison, or a future graphics toggle).
static var enabled := true
static var _cache := {} # "<instance id>:<w|c>" -> Material
static var swapped := 0 # surfaces swapped this session (tests, logs)


func _enter_tree() -> void:
	# WHY: headless peers draw nothing; swapping ~4.4k surfaces there only slowed joins (match_test late_join).
	if DisplayServer.get_name() == "headless":
		return
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if node is MeshInstance3D:
		_stylize_mesh(node as MeshInstance3D)


## Swaps the materials of every MeshInstance3D under `root` (root included). Returns surfaces swapped.
static func stylize(root: Node) -> int:
	var count := 0
	if root is MeshInstance3D:
		count += _stylize_mesh(root as MeshInstance3D)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		count += _stylize_mesh(node as MeshInstance3D)
	return count


## The Salmara version of `material` (cached), or `material` itself when it must stay standard.
static func convert_material(material: Material, character: bool) -> Material:
	var base := material as BaseMaterial3D
	if not enabled or base == null or not _eligible(base):
		return material
	var key := "%d:%s" % [base.get_instance_id(), "c" if character else "w"]
	if _cache.has(key):
		return _cache[key]
	var mat := ShaderMaterial.new()
	mat.resource_name = base.resource_name + " (salmara)"
	mat.shader = SHADER_DOUBLE if base.cull_mode == BaseMaterial3D.CULL_DISABLED else SHADER
	mat.render_priority = base.render_priority
	mat.next_pass = base.next_pass
	mat.set_shader_parameter(&"albedo", base.albedo_color)
	if base.albedo_texture:
		mat.set_shader_parameter(&"albedo_texture", base.albedo_texture)
		mat.set_shader_parameter(&"use_albedo_texture", true)
	if base.normal_enabled and base.normal_texture:
		mat.set_shader_parameter(&"normal_texture", base.normal_texture)
		mat.set_shader_parameter(&"use_normal_texture", true)
		mat.set_shader_parameter(&"normal_scale", base.normal_scale)
	mat.set_shader_parameter(&"world_triplanar", base.uv1_triplanar and base.uv1_world_triplanar)
	mat.set_shader_parameter(&"uv1_scale", base.uv1_scale)
	mat.set_shader_parameter(&"uv1_offset", base.uv1_offset)
	mat.set_shader_parameter(&"triplanar_sharpness", base.uv1_triplanar_sharpness)
	mat.set_shader_parameter(&"use_vertex_color", base.vertex_color_use_as_albedo)
	mat.set_shader_parameter(&"vertex_color_srgb", base.vertex_color_is_srgb)
	mat.set_shader_parameter(&"roughness", base.roughness)
	mat.set_shader_parameter(&"metallic", base.metallic)
	mat.set_shader_parameter(&"specular", base.metallic_specular)
	if base.emission_enabled:
		mat.set_shader_parameter(&"emission", base.emission)
		mat.set_shader_parameter(&"emission_energy", base.emission_energy_multiplier)
	var look: Dictionary = CHARACTER if character else WORLD
	for param: String in look:
		mat.set_shader_parameter(StringName(param), look[param])
	if base.albedo_texture:
		var file := base.albedo_texture.resource_path.get_file()
		if TINT.has(file):
			mat.set_shader_parameter(&"albedo", base.albedo_color * (TINT[file] as Color))
		if DETAIL.has(file):
			mat.set_shader_parameter(&"texture_detail", DETAIL[file])
		elif not (base.uv1_triplanar and base.uv1_world_triplanar):
			# WHY: UV-mapped palette and costume textures carry the design (stripes, tartan, faces): keep them.
			mat.set_shader_parameter(&"texture_detail", 1.0)
	_cache[key] = mat
	return mat


static func _eligible(m: BaseMaterial3D) -> bool:
	# CONTRACT: only saved/imported materials; code-built ones belong to scripts that may still edit them.
	if m.resource_path.is_empty():
		return false
	return m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
		and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
		and m.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
		and m.cull_mode != BaseMaterial3D.CULL_FRONT \
		and not m.no_depth_test and not m.detail_enabled \
		and not (m.emission_enabled and (m.emission_texture != null or m.emission_operator != BaseMaterial3D.EMISSION_OP_ADD)) \
		and not m.get_feature(BaseMaterial3D.FEATURE_REFRACTION) and not m.get_feature(BaseMaterial3D.FEATURE_SUBSURFACE_SCATTERING)


static func _stylize_mesh(mi: MeshInstance3D) -> int:
	if not enabled or mi.mesh == null:
		return 0
	var character := _is_character(mi)
	var count := 0
	if mi.material_override != null:
		var o := convert_material(mi.material_override, character)
		if o != mi.material_override:
			mi.material_override = o
			count += 1
		swapped += count
		return count
	for i in mi.mesh.get_surface_count():
		var active := mi.get_active_material(i)
		if active == null:
			continue
		var m := convert_material(active, character)
		if m != active:
			mi.set_surface_override_material(i, m)
			count += 1
	swapped += count
	return count


static func _is_character(mi: MeshInstance3D) -> bool:
	if mi.skin != null or mi.get_parent() is Skeleton3D:
		return true
	var n: Node = mi.get_parent()
	for i in 8:
		if n == null:
			return false
		if n is CharacterBody3D or n.is_in_group(&"chickens"):
			return true
		n = n.get_parent()
	return false
