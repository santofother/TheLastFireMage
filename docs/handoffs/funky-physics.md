# funky-physics — Playable docks lobby + grab/throw/ragdoll physics
Agent: Claude Opus 5.5 · effort high · branch `funky-physics` (user-directed, no card)
Result: DONE on branch, awaiting the user's playtest before merging to main

## What exists now
- `game/lobby/`: `LobbyWorld` (pier spawns, host stall, wardrobe stall + guidebook, trampoline, props, fish,
  3 s start countdown, LobbyUI), `LobbyStall`, `WardrobePanel`, `BookPanel` + 8 SVG doodle pages (`art/`,
  made by `tools/lobby/draw_book_doodles.py`).
- `game/funky/`: `FunkyManager` (grab rules, slap, kick, body hits, bowling), `PlayerFunk` (players are
  Carryable, carried/flop/ragdoll owner logic), `RagdollRig` (procedural capsule ragdoll, no downloaded anims),
  `FunkyAbilities` (F slap + `SlapPose`/`SlapPop`), `PhysicsProp`, `Bouncer`, `SlipperyFish`, tuning `.tres`.
- Controls: E grab/use, LMB throw, G drop, F slap (villagers), X flop, Space wriggle free; Esc → START ROUND (host).

## Public API
- See `docs/ARCHITECTURE.md` §Player (funky vars, `flop`), §Interact (`carry_kind`, `throw_impulse`,
  `force_release`), §Funky physics, §Lobby (docks).

## How to test
- Headless: `tools/tests/funky_test.sh` → `[TEST] FUNKY PASSED`; `tools/tests/lobby_test.sh` → `LOBBY TEST PASSED`.
  Full suite 35/35 green on 2026-12-07.
- Manual: host + join on two machines; grab/throw each other on the pier, hit the trampoline and fish,
  kick crates, open the wardrobe + book, host starts from the stall and from Esc. Check ragdolls look sane.

## Touched outside my card
- player.gd/.tscn, player_input.gd, role_scenes.gd, main.gd/.tscn, project.godot (`flop` action), menu.gd,
  match_manager.gd (lobby panel instead of full-screen lobby), interact_manager.gd (`FIX`: carry kind check,
  throw_impulse, force_release), mage_abilities.gd (`FIX`: no knife while carrying), lobby_explore_test.gd.

## Contract change requested
- Already written into ARCHITECTURE.md (head-engineer edit): new InputMap action `flop`, Player funky vars,
  optional Carryable methods. Review before merge.

## Known issues / next steps
- Ragdoll and throw feel are tuned headless only; use `--tune=funky.throw_speed=…` while playtesting.
