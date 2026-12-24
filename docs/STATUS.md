# Status board

Builders edit **only their own row** when they land on `main` (and may flip TODO→READY for cards whose
dependencies are all DONE). The merge log is written only by merge sessions. See AGENTS.md step 8.

Legend: TODO · READY (dependencies on main, can start) · IN PROGRESS (branch name) · REVIEW (needs merge
session: reason) · DONE (on main, date) · BLOCKED (reason)

## Done before the plan
- Net + voice spike (`feat/net-voice-spike`): LAN + Steam lobby join Mac↔Windows, position sync, proximity
  voice confirmed working by the user (2026-11-06). Merged to `main` in S01.

## Board
| Card | Title | Wave | Status | Branch / note |
|---|---|---|---|---|
| S01 | Foundation: merge spike, GDD, test runner | 0 | DONE | merged to main (push pending user OK) |
| S02 | Architecture + contracts + stubs | 0 | DONE | merged to main |
| S03 | Villager movement v2 | 1 | DONE (2026-11-07) | s03-movement |
| S04 | Match flow, roles, timer, win | 1 | DONE (2026-11-07) | s04-match |
| S05 | Greybox town map v1 | 1 | DONE (2026-11-08) | s05-village-greybox, s05-furnish, map-parkour-multi-mage |
| S06 | Chickens | 1 | DONE (2026-11-07) | s06-chickens |
| S07 | Headless bots + test runner v2 | 1 | DONE (2026-11-07) | s07-bots |
| S08 | HUD shell | 1 | DONE (2026-11-07) | s08-hud; fix-hud-voice (playtest HUD/voice fix) |
| S09 | Mage combat | 2 | DONE (2026-11-07) | s09-mage |
| S10 | Carry, hide, interact | 2 | DONE (2026-11-08) | s10-interact |
| S11 | Death + basic spectator | 2 | DONE (2026-11-08) | s11-death |
| S12 | Voice v2 (bandwidth, mage distortion, dead routing) | 2 | DONE (2026-11-08) | s12-voice |
| S13 | Mage power + decay | 3 | DONE (2026-11-08) | codex/fix-voice-health-power; kill rewards, tiers, decay + sync |
| S14 | Firestorm | 3 | DONE (2026-11-08) | fix-s14-firestorm |
| S15 | Villager stuns / counterplay | 3 | DONE (2026-11-08) | s15-counterplay |
| S16 | Scoring + Mage rotation | 3 | DONE (2026-11-08) | s16-scoring |
| S18 | Sound design (rooms, mage hunt, dread, storm direction) | 4 | DONE (2026-11-09) | game-audio-revamp |
| S19 | Old man villager (third selectable skin) | 4 | DONE (2026-11-22) | s19-old-man |
| S19b | Auntie villager (fourth selectable skin) | 4 | DONE (2026-11-22) | s19-auntie |
| S19c | Chicken carrier villager (fifth selectable skin) | 4 | DONE (2026-11-22) | s19-chicken-carrier |
| FP | Funky physics + playable docks lobby | 4 | DONE (2026-12-07) | funky-physics |
| S20 | Emotes + emote wheel (hold B) | 4 | DONE (2026-12-07) | s20-emotes |
| P1 | Playtest 1 (user + friends) | — | DONE (2026-12-07) | notes in `docs/sessions/S17-triage.md` |
| S17 | Playtest triage + next plan | — | DONE (2026-12-07) | s17-plan; P1 fixes + S21–S23 cards |
| S21 | Whole ideas backlog in one session (I01–I30, parkour v2) | 4 | DONE (2026-12-07) | s21-backlog; S21b leftovers in the handoff |
| S21b | S21 leftovers: setting presets, death ragdoll, wells + two-person tub | 4 | DONE (2026-12-08) | s21-backlog; handoff `docs/handoffs/S21b.md` |
| S22 | Art pipeline (concept art, style sheet, house kit, VFX) | 5 | DONE 2026-12-08 | s22-art (worktree `.claude/worktrees/s22`); handoff `docs/handoffs/S22.md` |
| S25 | Camera + UI smoothness (review group 3, no graphics changes) | 3 | DONE (2026-12-23) | s25-smoothness; handoff `docs/handoffs/S25.md` |
| S24 | Multiplayer fixes + bandwidth (from the 2026-12-23 review) | 5 | DONE (2026-12-23) | s24-net-fixes; handoff `docs/handoffs/S24.md` |
| S23 | Release prep (Steam app id, store page, signing) | 6 | TODO | after S21; needs the user's accounts |

## Merge log
| Date | Card | Merged by | Notes |
|---|---|---|---|
| 2026-11-07 | S01 | Claude | spike + docs fast-forwarded into main; GDD, run_tests.sh added |
| 2026-11-07 | S02 | Claude | fast-forward; ARCHITECTURE.md, common/, stubs, InputMap; contract_test added |
| 2026-11-07 | S03 | Codex | merged s03-movement; all six test suites passed; no contract changes requested |
| 2026-11-07 | S07 | Codex | merged s07-bots; all 10 test suites passed; no conflicts or contract changes requested |
| 2026-11-07 | S07 | Codex | verified hosting-menu bot selector follow-up on main; all 11 test suites passed; no contract changes requested |
| 2026-11-13 | voice-upgrade | Claude | voice v3 (FEC/reorder/PLC/adaptive jitter), mage voice FX removed, dread silent in head start + settles -40 %, interpolated remote players; 28/28 tests |
| 2026-12-07 | S17 | Claude | head engineer: no role-reveal screen, round-end panel (countdown, play again, end game, leave), bot cap 5→9, carried items clear the body; ARCHITECTURE "Approved for S21"; S21–S23 cards |
