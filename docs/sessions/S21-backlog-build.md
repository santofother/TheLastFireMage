# S21 — Build the whole ideas backlog in one session
Agent: **Claude only** (one long session with head-engineer rights for this card) · Tier: **T1** · Claude: Opus 5.5,
high · Branch: `s21-backlog` (own worktree)
Depends on: S17 (P1 fixes, this plan, the "Approved for S21" contracts) · Parallel with: S22 concept art only
(see "Running next to other cards")

Owns: everything the steps below need: `the-last-fire-mage/**`, `tools/**`, `docs/KEYBINDS.md`,
`docs/audio/CUE_SHEET.md`, `docs/design/GDD.md`, `docs/design/ideas-backlog.md` (status marks), `docs/handoffs/S21.md`,
its own `docs/STATUS.md` row. Head-engineer files allowed **only for the decisions already listed** in
`docs/ARCHITECTURE.md` §"Approved for S21": `project.godot` (InputMap), `game/main.tscn`/`main.gd` (new systems),
`game/common/` (GameSettings, GameEvents.world_event), `core/voice_manager.gd` (reach byte, listener range, muffle),
`game/common/tests/contract_test.gd`. Anything else that needs a contract change: smallest workaround + "Contract
change requested" in the handoff, then keep going.
Read: `AGENTS.md`, `docs/design/ideas-backlog.md` (the spec for every idea), `docs/ARCHITECTURE.md` (whole file:
you touch most systems), `docs/handoffs/S17.md`, GDD sections only when a step names them. Chart for the water and
boat work: `docs/design/boat-moorings/index.html`.

## Goal
Every approved backlog idea (I01–I29, minus the Passed list) plus the P1 leftovers and the wave-4 parkour work,
built and landed on `main` in one session, phase by phase. Each feature ships behind its own host setting (I18) so
the user can test them one at a time.

## How to run a session this long
- Work phase by phase, in the order below. Inside a phase, any order.
- **Land after every phase** (AGENTS.md step 8: merge `origin/main`, `tools/run_tests.sh` green, push
  `HEAD:main`). Set your STATUS row to `IN PROGRESS (phase N on main)`. Landed phases are never lost, even if
  the session ends early.
- After adding files, re-run the import (`$GODOT --headless --path the-last-fire-mage --import`) or new
  `class_name`s won't resolve in tests.
- Stuck more than ~3 attempts on one feature: leave it **OFF by default** behind its setting, add
  `# TODO(S21b): <what's left>`, note it in the handoff, move on. Don't loop.
- One headless test per feature where it can be tested without a screen (extend the system's test, or add
  `tools/tests/<sys>_test.sh`). Things only a human can judge (feel, looks, voice) go in the handoff's manual list.
- Every new tunable goes in a tuning resource (`# TUNE:`). Every new sound is a named cue in `docs/audio/CUE_SHEET.md`
  (CC0 or synthesized placeholders only, generated with `tools/audio/build_bank.py`).
- Keep the M1 budget: low-poly, few shadow-casting lights, no per-frame allocations in hot paths.
- Memory and usage: no subagent fan-outs, no repo-wide audits; read files in parts.

## Setting ids (I18) — every feature registers exactly these
Tabs: Match · Mage · Villagers · Firestorm · Dead players · World · Modifiers · Debug. Default ON unless noted.

| Phase | Idea | Setting id (tab) | Extra knobs |
|---|---|---|---|
| 1 | I11 Awards | `awards` (Match) | — |
| 1 | I12 Mage shows power | `mage_power_look` (Mage) | — |
| 1 | I13 Last stand | `last_stand` (Villagers) | `last_stand_speed` mult |
| 1 | I06 Hiding muffles voice | `hide_muffle` (Villagers) | — |
| 1 | I17 Juice | `juice` (Match) | — |
| 1 | I03 Chicken coop + throw | `chicken_coop` (Villagers) | `coop_points` mult |
| 1 | I26 Last words | `last_words` (Dead players) | — |
| 1 | I27 Champion's crown | `champion_crown` (Match) | — |
| 1 | I30 Storm compass (P1 note) | `storm_compass` (Firestorm) | — |
| 2 | I09 Round modifiers | `modifier` choice (Modifiers): none · random · chicken_chaos · fog_night · low_gravity · tiny_mage · last_villager_wings (· chicken_rebirth in phase 6), default **none** | exclusive groups |
| 2 | I16 Launch a friend | `friend_launch` (Villagers) | `launch_height` mult |
| 2 | I20 Harbor cannon | `harbor_cannon` (World) | — |
| 2 | I21 Day to night | `day_night` (World) | `start_time` / `end_time` choices |
| 2 | I22 Chicken hat | `chicken_hat` (Villagers) | — |
| 2 | I19 Waves + scenery | `water_waves` (World) | follows graphics quality |
| 3 | I04 Whisper / shout | `whisper_shout` (Match) | — |
| 3 | I05 Ember Ears | `ember_ears` (Mage) | — |
| 3 | I25 Creepy broadcast | `creepy_broadcast` (Mage) | — |
| 3 | I07 Seagull spectators | `dead_seagull`, `dead_overhead` (Dead players; server keeps at least one on) | `seagull_poop_cooldown` mult |
| 3 | I29 Rejoin a running match | `late_join` (Match) | — |
| 4 | I23 Mage disguise | `mage_disguise` (Mage) | — |
| 4 | I24 Ember mark | `ember_mark` (Mage) | — |
| 4 | I14 Fire-trap rune | `fire_rune` (Mage) | — |
| 4 | I15 Flare | `flare` (Mage) | — |
| 5 | I01 Escape boat | `escape_boat` (Villagers) | `boat_call_stage` choice 2 · 3 · final (default final), `boat_parts` (5) |
| 5 | I02 Bucket brigade | `bucket_brigade` (Firestorm) | `bucket_delay` mult |
| 6 | I10 Mid-match events | `world_event` choice (World): off · random · high_tide · fog_bank · festival_firework, default random | — |
| 6 | I28 Lobby games | `lobby_games` (Match) | — |
| 6 | Parkour v2 | `parkour_routes` (World) | — |

## Phase 0 — Foundation (land this before anything else)
1. **I19 fix: water fall-through.** A sea-floor collider under all playable water (only `Town/RecoveryShelf`
   exists today; ~81 % of the water near town has no floor). Map test: drop probes on a 2 m grid over the map
   rectangle + 20 m margin; none may reach `void_height`.
2. **I18 settings overhaul**, per §"Approved for S21" Settings: tabs, search bar (filters by label across tabs),
   toggles, choices, exclusive groups (server-enforced, host sees "X turned off: only one … at a time"), Reset tab
   / Reset all, `--setting=id=value` CLI. Move today's 10 sliders into tabs (circle, length, storm → Firestorm;
   headstart, length → Match; health, fall, speed, stamina → Villagers; mage_dmg, chicken → Mage). Optional if
   cheap: named presets in `user://`. Test: CLI flips a toggle on every peer, exclusive group keeps one, late
   joiner gets the values.

## Phase 1 — Cheap fun
I11 awards (results screen: add an awards block to the HUD results card), I12 mage power look, I13 last stand,
I06 muffle (`muffle` preset next to `cave` in `core/voice/voice_fx.gd`), I17 juice (never touch
`Engine.time_scale`), I03 coop (coop `Interactable` placed in the map; thrown chicken = stun source through
`request_stun`), I26 last words, I27 crown (crown attachment on the skin, leader from `ScoringManager.standings()`).
**I30 storm compass** (P1: "better timing indicators about the fire and when you'll start to take damage"): when
you're outside the next ring, a small screen-edge arrow points at the safe zone with the distance and "fire
reaches you in N s" (from the current shrink speed). Local HUD only.

## Phase 2 — Variety + world
I09 modifiers (`game/modifiers/`, `RoundModifier` patches tuning at ROLE_REVEAL, undoes at LOBBY; HUD shows the
modifier name in the round-start banner), I16 launch a friend (FunkyManager `request_launch`, reuses the flung-body
code), I20 harbor cannon (two-seat `Interactable`: one climbs in, one aims and fires; mage can't use it in v1),
I21 day to night (local `WorldEnvironment` + sun from match time; lanterns/windows switch on; few shadow lights),
I22 chicken hat (Q/RMB while carrying a chicken; the Mage's client shows far hat-wearers as a chicken), I19 proper
waves (shader, shore foam, bobbing boats/props, splash + lapping cues), scenery around the map (coast, cliffs,
distant houses, islands, ships, haze) and the world edge: **invisible walls at the playable boundary** (decision),
scenery stays outside.

## Phase 3 — Voice + dead players
I04 whisper (hold Alt) / shout (hold T) with the `reach` byte; the shout ring for mages is drawn locally from the
packet. I05 Ember Ears (key 1, `set_listener_range_mult`, server checks the cooldown). I25 creepy broadcast (key 5,
one charge, `voice_rules` global ≤ 10 s, "the Mage is speaking" marker). I07 seagulls (pick on death, H switches,
squawk LMB, grab/drop small items E, steal a carried item, poop on the Mage RMB: blur + 1 s stun via
`request_stun`, 20 s cooldown; seagulls see each other; everyone sees them). I29 rejoin (join any time as a
spectator, party total kept by name).

## Phase 4 — Mage extras (keys 1–5, decided)
I23 disguise (key 2: villager skin for 8 s, cooldown 45 s, stays 1.4 m tall, attacking ends it), I24 ember mark
(passive from tier 3: a hit villager trails embers 10 s), I14 fire-trap rune (key 3, tier 2+, max 2 placed, slow +
burn), I15 flare (key 4, tier 3+, villagers within 8 m glow through walls 3 s). HUD lists all extras with key,
lock tier and cooldown.

## Phase 5 — Objectives
1. **Firestorm planned rings** (§"Approved for S21" Firestorm plan): plan all rings at HUNT start, final first,
   re-roll until the final ring holds a mooring; keep the P1 behaviour (ring 1 ≈ 80 %, last ≈ 30 %).
   Extend `firestorm_test` (final ring holds a mooring, rings nested).
2. **I01 escape boat**, user decision option A (safe mooring): 5 moorings (Harbour docks, Crescent Beach cove,
   Sea Gate jetty, Dryers slipway, Watch-house steps; markers in group `boat_mooring`), parts deliverable at any
   mooring, boat called at the earliest `boat_call_stage`, lands at a mooring inside the current safe zone,
   villagers see the landing spot first, 45 s boarding window, then it sails with whoever is aboard. Decisions:
   launching doesn't end the round for the others; escaped villagers spectate (their seagull/overhead choice) and
   score full survival + escape bonus (100, guess); the Mage can't burn parts in v1; win reason `&"escaped"` as in
   the contract. Parts counter on the villager HUD; boat horn cue.
3. **I02 bucket brigade**: fill at the sea or a well, carry (slow), throw at the storm edge →
   `request_delay(5 s)`, max 15 s per stage; two villagers on a tub move faster.

## Phase 6 — Content
I10 events (`game/events/`, one per round at 3:00 with a 10 s warning: high tide floods the lowest streets via a
water volume in the map, fog bank 45 s, festival firework 2 s position sparks), I08 chicken rebirth (modifier:
dead villagers respawn as player-controlled chickens; a Mage kill counts as a chicken), I28 lobby games (docks:
fish-slap ring, trampoline height record board, records kept by the server for the session), **parkour v2**
(wave 4: more jump routes between roofs with planks/awnings, mantle polish from the S03/fix-mantle notes; no
climbing).

## Phase 7 — Wrap up
Audio pass (every new cue in the cue sheet has a sound), tuning pass (compare defaults with the GDD tables),
`docs/KEYBINDS.md`, GDD sections changed by the phases, move each "Approved for S21" line in ARCHITECTURE.md into
its system's section, mark every idea in `ideas-backlog.md` as built (or `S21b` if left OFF), handoff
`docs/handoffs/S21.md` with a per-feature manual test list, STATUS row DONE.

## Running next to other cards
This card touches almost every system, so **no other builder card runs at the same time**, except S22 step 1
(concept art in ChatGPT: no repo files until the user picks images). S22's Blender/kit work and S23 wait until
S21 is DONE. Fix cards from new playtests wait too (or go into S21 if it's still running).

## Done when
Every row of the settings table works with its setting on and does nothing with it off; `tools/run_tests.sh` is
green on `main`; the handoff lists what's OFF by default and why.
