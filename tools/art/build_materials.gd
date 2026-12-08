extends SceneTree
## Writes one triplanar town material per palette key of tools/map/layout.json into game/art/town/<key>.tres,
## using the S22 style textures and the style-sheet tints. Owner: S22.
## Public API: CLI `Godot --headless --path the-last-fire-mage --script ../tools/art/build_materials.gd -- --no-steam`
## (after build_textures.gd and an import). tools/map/generate.gd loads these instead of flat colours.
## NET: offline authoring tool.

const OUT := "res://game/art/town/%s.tres"
const TEX := "res://game/art/textures/%s.png"
## TUNE: palette key -> [texture, tint (sRGB), tiles per metre]. Keys left out keep the generator's flat colour
## (paving already has cobble; sea, shallows and foam are water). Tints follow docs/design/style-sheet.md.
const LOOK := {
	# Plastered and limewashed facades: warm sandstone family, a few rose and peach houses.
	"cream": ["plaster", Color(0.96, 0.89, 0.75), 0.33],
	"honey": ["plaster", Color(0.95, 0.78, 0.53), 0.33],
	"ochre": ["plaster", Color(0.92, 0.73, 0.48), 0.33],
	"peach": ["plaster", Color(0.95, 0.73, 0.6), 0.33],
	"rose": ["plaster", Color(0.9, 0.61, 0.53), 0.33],
	"lime": ["plaster", Color(0.99, 0.95, 0.86), 0.33],
	"interior": ["plaster", Color(0.88, 0.8, 0.68), 0.45],
	# Terracotta barrel-tile roofs (three kiln batches).
	"roof": ["roof_tiles", Color(0.88, 0.47, 0.29), 0.4],
	"tile_sienna": ["roof_tiles", Color(0.95, 0.56, 0.33), 0.4],
	"tile_dusk": ["roof_tiles", Color(0.74, 0.38, 0.3), 0.4],
	# Timber.
	"wood": ["planks", Color(0.72, 0.53, 0.36), 0.67],
	"shutter": ["planks", Color(0.5, 0.36, 0.26), 0.67],
	# Cut stone, flagstones, footings.
	"ashlar": ["ashlar", Color(0.95, 0.88, 0.74), 0.33],
	"stone": ["ashlar", Color(0.86, 0.8, 0.7), 0.5],
	"deep_stone": ["ashlar", Color(0.72, 0.65, 0.56), 0.33],
	"square": ["ashlar", Color(0.88, 0.81, 0.7), 0.22],
	# Cliffs and rocks.
	"cliff": ["rock", Color(0.7, 0.62, 0.53), 0.15],
	"rock_light": ["rock", Color(0.88, 0.8, 0.67), 0.15],
	# Ground.
	"garden": ["grass", Color(0.55, 0.68, 0.36), 0.3],
	"sand": ["sand", Color(0.98, 0.88, 0.67), 0.25],
	"wet_sand": ["sand", Color(0.8, 0.69, 0.52), 0.25],
	# Market stall cloth: the town's royal purple.
	"indigo": ["", Color(0.42, 0.17, 0.45), 1.0],
}


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://game/art/town"))
	var written := 0
	for key: String in LOOK:
		var look: Array = LOOK[key]
		var mat := StandardMaterial3D.new()
		mat.resource_name = key
		mat.albedo_color = look[1]
		mat.roughness = 1.0
		if not String(look[0]).is_empty():
			var tex := load(TEX % look[0]) as Texture2D
			if tex == null:
				push_error("[Art] Missing texture %s: run build_textures.gd and --import first" % look[0])
				quit(1)
				return
			mat.albedo_texture = tex
			# CONTRACT: world-space triplanar, so the generator's UV-less meshes tile seamlessly across pieces.
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_triplanar_sharpness = 4.0
			mat.uv1_scale = Vector3.ONE * float(look[2])
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if ResourceSaver.save(mat, OUT % key) == OK:
			written += 1
	written += _dress_materials()
	print("[Art] Wrote %d town materials" % written)
	quit(0 if written == LOOK.size() + 5 else 1)


## Materials for tools/art/dress_town.gd: double-sided, vertex-coloured, plus the banner cloth and lantern glass.
func _dress_materials() -> int:
	var written := 0
	for kind: String in ["props", "cloth", "bloom", "banner", "glow"]:
		var mat := StandardMaterial3D.new()
		mat.resource_name = "dress_" + kind
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.95
		match kind:
			"banner":
				mat.albedo_texture = load(TEX % "banner")
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			"glow":
				# TUNE: lantern glass. Emissive only: no light per lantern on the M1 budget.
				mat.albedo_color = Color(1.0, 0.78, 0.45)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.62, 0.25)
				mat.emission_energy_multiplier = 2.2
			_:
				mat.vertex_color_use_as_albedo = true
				mat.vertex_color_is_srgb = true
		if ResourceSaver.save(mat, OUT % mat.resource_name) == OK:
			written += 1
	return written
