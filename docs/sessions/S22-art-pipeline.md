# S22 — Art pipeline (wave 5)
Agent: step 1 **ChatGPT only** (image generation) · steps 2–4 **Claude only** (Blender MCP) or Either with CC0 kits ·
Tier: **T2** · Claude: Opus 5.5, medium · Branch: `s22-art`
Depends on: S21 DONE (map and lights settle first) · Parallel with: step 1 can run any time

Owns: `the-last-fire-mage/game/art/**` (new), `the-last-fire-mage/game/map/` visual meshes and materials (not
gameplay markers or colliders), `game/player/villager/` and `game/player/mage/` models/textures, `game/chicken/`
model, `game/mage/` VFX scenes, `tools/art/**`, `docs/design/style-sheet.md` (new).
Read: `docs/design/GDD.md` §Visual style, the user's concept art (repo-root `concept-art/`, if present), handoffs
S19 (villager skins), funky-physics (rig).

## Steps
1. Concept art + style sheet (ChatGPT image generation): town, villagers, mage, chicken, rune fire. The user picks.
   Write `docs/design/style-sheet.md` (palette, shapes, line weight, do/don't) from the picks.
2. Style test scene in that palette (Lean Claude): one street, one house, one villager, fire.
3. Modular house kit (Claude via Blender MCP, or CC0 kits like Kenney/Quaternius): walls, roofs, awnings,
   planks that match the map's collision sizes; swap the greybox meshes, keep every collider and marker.
4. Characters + chicken polish, rune fire VFX (cheap particles; M1 budget).

## Rules
Never have Blender and Unreal open at the same time (user rule). No Nanite-style detail; low-poly, baked where
possible. Keep the shared villager rig (emotes, ragdoll and carry sockets depend on it). Screenshots are allowed
here (visual card), few and small.

## Tests
`tools/run_tests.sh` green (map, villager visual and emote tests catch broken rigs and colliders); a contact sheet
of the new models in the handoff.
