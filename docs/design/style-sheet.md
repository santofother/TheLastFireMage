# Style sheet — The Last Fire Mage (Salmara)
Owner: S22. Source: the user's concept art in repo-root `concept-art/` (not committed, 50 MB).
Picks used: **`village-purple/`** for the town (waterfront, dense alley, church square, rooftops, beach),
`red-villager/`, `auntie-purple/`, `fifth-villager/` for villagers, `brainstorm-01/mage-ashen-stranger.png` for the
Mage. If the user picks differently, change the tints in `tools/art/build_materials.gd` and rebuild (see
`tools/art/README.md`); nothing else hard-codes colours.

## One line
A sun-baked Mediterranean fishing town, charming and lived-in, with something burning on the horizon.
Charm plus danger (GDD §Visual style): goofy chunky villagers, warm stone and terracotta, royal purple banners,
then rune fire and a smoky red-violet storm eating the edges.

## Palette (sRGB)
| Role | Colour | Hex | Where |
|---|---|---|---|
| Sandstone wall | honey | `#F2C787` | most facades (`honey`, `ochre`) |
| Limewash | warm white | `#FCF2DB` | `lime`, `cream`, interiors |
| Accent wall | rose / peach | `#E69C87` / `#F2BA99` | 1 house in 4 at most |
| Terracotta | orange-red | `#E0784A` | roofs (`roof`, `tile_sienna`, darker `tile_dusk`), pots |
| Cut limestone | cream stone | `#F2E0BD` | arches, lintels, sills, steps, quay |
| Timber | warm brown | `#B88759` / shutters `#805C42` | balconies, doors, shutters, planks |
| Royal purple | banner | `#5C1C61` | banners, stall cloth, the town's colour |
| Gold | laurel gold | `#EDBA4D` | banner wreath, trims, rune glow core |
| Bougainvillea | magenta | `#DB298C` | flowers spilling over walls |
| Foliage | olive green | `#8CAD5C` | courts, vines, trees |
| Sea | turquoise → teal | `#3FB8C4` → `#1F6F86` | shallows to deep water |
| Fire | ember orange → red | `#FF9A2E` → `#C42A14` | Mage fire, runes |
| Storm | smoky red-violet | `#5A1F3A` | firestorm wall and sky smoke |
| Shadow | cool lavender | `#5A5778` | shadows lean cool, light leans warm |

Rule of thumb: walls and roofs stay warm and light; saturation lives in small accents (purple, magenta, turquoise,
fire). Never more than one strong accent per facade.

## Shapes
- Chunky and slightly hand-made: nothing perfectly straight-edged at close range, but silhouettes stay simple.
- Town: stacked boxy houses climbing a cliff, round arches, overhanging terracotta roofs, wooden balconies and
  outside stairs, laundry and banners across alleys. Big readable masses first, small dressing second.
- Villagers: low-poly, faceted, big heads and hands, short legs, about 1 m tall. Earthy reds and maroons.
- Mage: 1.4 m, hooded ragged cloak (charcoal and rust), glowing ember eyes, gold rune trim, fire in one hand.
  Ominous, not huge (GDD). He is the only dark silhouette in a light town: keep it that way.
- Fire: flame tongues with floating rune glyphs (gold-white core, orange body, red tips), never a plain orange blob.

## Line weight and surface
- No outlines, no toon ramps. Shapes read by value: light walls, darker roofs, darkest Mage.
- Textures are painterly and albedo-only, with light baked in (lit top edges, dark mortar). One shared texture per
  material family, tinted per palette key; world-space triplanar so generated geometry needs no UVs.
- Detail scale: about one feature per 25–40 cm (a block course, a roof tile, a board). Nothing finer.
- One light model for everything (Salmara shading, `game/art/art_style.gd`): walls, props and characters share the
  same soft sun wrap, the same soft painted light/shadow edge and the same faint paint grain. Characters only add a
  warm rim and a little shade at the feet. Busy textures are calmed (cobbles at half contrast, warmed). Shadows
  take the environment's lavender ambient; the sun is warm and comes from above at about 50° (mid-morning).

## Do
- Warm key light from the sun, cool ambient; golden-hour feel by default.
- Accents near player eye level and along routes: banners, lanterns at doors, flowers, laundry.
- Keep gameplay surfaces readable: climbable holds (planks, ledges, flower boxes) stay plain wood/stone so they pop.
- Low-poly, baked, batched. One draw call per material per district where possible (M1 budget, no Nanite-style detail).

## Don't
- No decorative mesh that looks walkable or climbable without collision (no fake balconies, awnings or chimneys
  on parkour roofs).
- No dark or saturated wall colours; no purple on walls (purple is for cloth only).
- No per-lantern real lights or heavy particles; emissive materials and small GPU particle counts.
- Don't change the shared villager rig (emotes, ragdoll and carry sockets depend on it).

## Where it lives
- Textures: `game/art/textures/` (from `tools/art/build_textures.gd`).
- Town materials: `game/art/town/<palette key>.tres` (from `tools/art/build_materials.gd`), used by
  `tools/map/generate.gd`; facade dressing from `tools/art/dress_town.gd`.
- Style test scene: `game/art/style_test.tscn`. VFX: `game/art/vfx/`. Shading: `game/art/shaders/` + `art_style.gd`
  (tune the WORLD / CHARACTER profiles and the per-texture DETAIL / TINT there).
