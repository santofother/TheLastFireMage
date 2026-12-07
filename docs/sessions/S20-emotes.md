# S20 — Emotes + emote wheel
Agent: **Claude** (head engineer, user asked directly) · Wave 4 · Branch: `s20-emotes`
Depends on: S03 (player), funky-physics (pose modifiers) · Parallel with: anything outside `game/emote/`

Owns: `game/emote/**`, `tools/emote/**`, `tools/tests/emote_test.sh`.
Head-engineer edits: `project.godot` (`emote` on **B**, `emote_camera` on **Z**), `game/common/role_scenes.gd` (Emotes for every
role), `game/common/tests/contract_test.gd` (action list), `game/ui/menu/menu.gd` (camera setting), `docs/ARCHITECTURE.md` §Emotes + §InputMap.
Read: `docs/ARCHITECTURE.md` §Player §RPC §InputMap, `game/funky/slap_pose.gd`, `game/player/body_pose_overlay.gd`.

## Goal
Hold **B** for an emote wheel, flick the mouse at a slice, let go to play it. Everyone (villagers, the mage,
lobby players) sees it. V stays push-to-talk (user decision, 2026-12-07).

## Steps
- Emotes are procedural bone poses (a `SkeletonModifier3D`) on the shared rig, so every villager skin and the
  mage get them with no new Blender clips.
- Set: Wave, Thumbs Up, Jumping Jacks, Blep (tongue out, "nyah nyah"), Chicken Dance, Sea Jig, Facepalm, Mercy!
- Every emote keeps going while you walk; full-body ones fade their legs out while you move (run away from the
  mage with your hands up). Attacking, abilities, interact, drop, flop, mantling, stuns, carry or death stop it.
- NET: purely cosmetic. The owner broadcasts start/stop; every peer animates locally.
- Front view of yourself (user, 2026-12-07): Z toggles it any time; the menu setting "Front camera while emoting"
  (default off) swings it in automatically. No automatic swing by default: some emotes read better from behind.

## Tests
Headless single process: emote starts, bones move, ends on its own, legs fade while moving, upper-body
survives walking, wheel input and slice math. Host + client: emotes sync, a peer can't emote for another. Visual: `tools/emote/preview.gd` contact sheet (needs a window).
