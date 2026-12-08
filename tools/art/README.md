# Art pipeline (S22)

Look and rules: `docs/design/style-sheet.md`. Everything here is offline authoring; the game only loads the outputs.

```sh
GODOT="${GODOT:-/Users/santofothergill/Downloads/Godot.app/Contents/MacOS/Godot}"
# 1. Textures (seamless, albedo-only, light baked in) -> game/art/textures/
"$GODOT" --headless --path the-last-fire-mage --script ../tools/art/build_textures.gd -- --no-steam
"$GODOT" --headless --path the-last-fire-mage --import
# 2. Town materials, one per layout.json palette key, + dressing materials -> game/art/town/
"$GODOT" --headless --path the-last-fire-mage --script ../tools/art/build_materials.gd -- --no-steam
# 3. Rebuild the town: generate.gd loads game/art/town/<key>.tres and runs dress_town.gd after furnish.gd
"$GODOT" --headless --path the-last-fire-mage --script ../tools/map/generate.gd -- --no-steam
bash tools/run_tests.sh
```

- Recolour a palette key: edit `LOOK` in `build_materials.gd`, run step 2, then step 3 (the town embeds the
  material references, so only step 2 is needed unless you add a key). Tune the texture look in `build_textures.gd`.
- `generate.gd` no longer overwrites `game/map/town.tscn` when it exists (it holds hand-placed nodes).
- Facade dressing (`dress_town.gd`): banners, door lanterns, laundry lines, bougainvillea. Mesh only, batched per
  district band under `Town/ArtDressing`. Chances are the `*_CHANCE` constants. It prints how many spots each
  check rejected; `proud` means something sticks out of the wall there (shutter, hold, ledge).
- Chicken: `blender/build_chicken.py` builds `game/chicken/chicken_model.glb` (772 tris, 6 materials). Run it in
  Blender (MCP: `exec(open(path).read(), {"OUT": "<abs glb path>"})`, or `blender -b -P build_chicken.py`). It
  cleans up after itself. Never with Unreal open (user rule).
- Rune fire VFX: `game/art/vfx/rune_fire.gd` (`RuneFire.spawn(...)`), used by Mage hits, Fire Wave and Ignite.
- Previews need a window (not `--headless`):
  `"$GODOT" --path the-last-fire-mage --script ../tools/art/preview.gd -- --no-steam --scene=res://game/map/town.tscn
  --shot=-3,6.3,-27:-9,3.5,-12:/tmp/main_street.png` and `contact_sheet.gd` to tile PNGs.
