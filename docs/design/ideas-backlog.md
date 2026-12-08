# Ideas backlog — plan for later implementation
Status: **built by S21 (2026-12-07)**: every idea below has a "Built (S21)" line with its phase and host setting;
parts left for later are marked S21b. The ⚠ decisions now live in their systems' sections of `docs/ARCHITECTURE.md`. Art and release
prep are `S22-art-pipeline.md` and `S23-release-prep.md`. Nothing here is a contract until it is in `docs/ARCHITECTURE.md`.
Numbers are `(guess)` starting points. Each idea names the systems it touches so S17 can avoid two cards
editing the same files at once.

Size: **S** = one short session · **M** = one full session · **L** = two sessions or a split card.
⚠ = needs a head-engineer decision first (new InputMap action, contract change, or GDD change).

**Rule for every idea below (user decision 2026-12-07):** each feature ships with a host setting (I18) so it can be
turned on/off, and its main numbers tuned, from the host stall. That makes features testable one at a time.

---

## 0. Foundation (do these first)

### I18 — Host settings overhaul: tabs, search, toggles, exclusive groups · M ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 0.
- **Built (S21):** phase 0 · `GameSettings` tabs/search/toggles/choices/groups, CLI `--setting=`. S21b: named presets (built-ins Default · Testing: no storm · Classic (no extras) · Chaos night, plus your own saved on the host; CLI `--settings-preset=`).
- **What:** The host settings panel gets **tabs** (suggested: Match · Mage · Villagers · Firestorm · Dead players ·
  World · Modifiers · Debug) and a **search bar** that filters across all tabs by label. Besides today's
  percentage sliders, settings can be **on/off toggles** and **choices** (dropdown). Some settings belong to a
  **mutually exclusive group**: turning one on turns the others in that group off, and the host sees a short
  notice ("Fog Night turned off: only one weather modifier at a time"). A "Reset tab" and "Reset all" button.
  Optional: save/load named presets ("Chaos night", "Testing: no storm").
- **Why:** The user wants the game highly customizable, and it makes testing one feature at a time easy.
- **Build:** extend `game/common/game_settings.gd` (today: `DEFS` of multipliers, broadcast by `MatchManager`
  `_rpc_settings`). Each `DEFS` entry gains `tab`, `kind` (`mult` · `toggle` · `choice`), `default`,
  optional `group` (exclusive) and `help` text. Features read `GameSettings.enabled(&"id")` /
  `GameSettings.choice(&"id")` instead of hard-coding. The panel is built from `DEFS`, so a new feature only adds
  one entry. Exclusive groups are enforced on the **server** (clients just display). CLI arg
  `--setting=id=value` so headless tests can flip features ⚠ (CLI + settings contract).
- **Absorbs I09:** round modifiers become the "Modifiers" tab (exclusive groups where two can't mix).

### I19 — Water, sea and world edge · M (fix part: S, do first)
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 0 (fix) + 2 (waves, scenery, edge). Its open questions are decided in the card.
- **Built (S21):** phases 0 + 2 · `SeaFloor`, `EdgeWalls`, `water_waves` (waves, foam, bobbing boats, scenery).
- **Fix (priority bug):** some spots in the water under/around the town let players fall through the world and
  respawn at the centre (`player.gd` teleports to `respawn_height` below `void_height`). **Cause (scanned
  2026-12-07):** the only floor under the sea (surface −2.2 m) is `Town/RecoveryShelf` (x −33..33, z 36..75, at
  −3 m). Everywhere else, about 81 % of the water within 20 m of town, has no collision at all. Fix: a sea-floor
  collider across all playable water in `town_geometry.scn`; add a map test that drops probes over the whole sea
  area and checks none reach `void_height`. Chart: `docs/design/boat-moorings/index.html`.
- **Proper waves:** a water shader with rolling waves, foam at the shore and around posts, and gentle bobbing
  of boats and floating props. Matching splash + lapping sounds (audio cues by name in `sound_bank`).
- **Scenery around the map (not playable):** a believable surrounding: the coastline continuing left and right,
  cliffs and hills behind the town with distant houses and trees, a headland, a few small islands and moored or
  sailing ships on the horizon, fog/haze blending the far edge into the sky. Low-poly and cheap (no Nanite-style
  detail; must run on the user's M1). Invisible walls or deep water stop players leaving the playable area.
- **Open:** How should the edge stop players: deep water you can't swim far in, or a current that pushes you back?

## A. Villager objectives (give villagers a reason to take risks)

### I01 — Escape boat at the docks · L ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 5. Its open questions are decided in the card.
- **Built (S21):** phase 5 · `escape_boat`, `boat_call_stage`, `boat_parts`; win reason "escaped".
- **What:** A half-built boat sits at the docks. Boat parts (oar, sail, rope, plank; 4–6 parts (guess)) spawn
  around the town. Villagers carry them to the boat. When every part is in, the boat launches after a short
  countdown, and villagers standing on board escape. A second way for villagers to win.
- **Why:** Hiding forever is the dominant strategy today. Parts pull villagers across rooftops and streets, into
  the Mage's view, and give the voice chat something to plan ("I've got the sail, cover me").
- **Build:** new `game/objectives/` system (`ObjectiveManager`, server). Parts reuse `Carryable` (S10, carry
  speed penalty). Boat = `Interactable` deposit point on the map. `MatchManager` needs a new win reason
  (`&"escaped"`) ⚠. Scoring: escape bonus. HUD: parts counter. Audio: boat horn stinger.
- **Decision (user, 2026-12-07): option A, safe mooring.** No fixed boat: 5 coastal moorings (Harbour docks,
  Crescent Beach cove, Sea Gate jetty, Dryers slipway, Watch-house steps; Laurel slipway and Pigeon cove are
  spares). Parts can be delivered to any mooring. When called, the boat lands at a mooring inside the current safe
  zone. `FirestormManager` plans all rings at round start (final ring first, then rings grow out from it) and
  re-rolls until the final ring holds at least one mooring ⚠ (firestorm contract; do with the ring-zone rework).
  Earliest stage the boat can be called: **decide in playtest** (user, 2026-12-07). Make it a host setting (I18),
  default "final stage", options stage 2 / stage 3 / final.
- **Storm vs boat (background):** a boat fixed at the docks is in the fire by the final
  ring in about 79 % of random storms. Options A safe mooring / B always docks / C moves each stage were compared on the
  chart `docs/design/boat-moorings/index.html` (5 coastal moorings: at least one safe in the final ring ~47 % of
  storms without a rule). Anti-camp plan: deliver parts to any mooring, villagers see the landing spot first,
  45 s boarding window, power decay punishes camping, escaping doesn't end the round.
- **Open:** Do escaped villagers become seagulls (I07)? Does launching end the round for everyone, or does the
  Mage keep hunting whoever missed the boat? Can the Mage burn a delivered part?

### I02 — Bucket brigade · M ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 5. Its open questions are decided in the card.
- **Built (S21):** phase 5 · `bucket_brigade`, `bucket_delay`. S21b: three wells (Cistern, OliveYard, LaurelYard) and a tub at each (`bucket_tub`): full, slow alone, fast with a second villager alongside, splashes for two buckets.
- **What:** Buckets near the sea and the wells. Fill one, carry it (slow, sloshing), throw it at the storm edge
  to delay the next shrink by a few seconds (5 s per bucket (guess), capped per stage). Two villagers carrying
  one big tub move faster.
- **Why:** Teamwork that needs talking. A choice: run away from the fire, or toward it to fight it.
- **Build:** `Carryable` bucket with a `filled` state; `FirestormManager` gets `request_delay(seconds, source)`
  (server, capped) ⚠. Do this **after** the ring-zone firestorm rework from the S17 notes.
- **Open:** Delay the timer, or push back one section of the edge? (Delay is far simpler with ring zones.)

### I03 — Chicken coop + chicken throw · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1. Its open questions are decided in the card.
- **Built (S21):** phase 1 · `chicken_coop`, `coop_points`.
- **What:** A coop in town. A chicken put in the coop is safe from the Mage for the rest of the round and
  scores villager points (10 (guess)). Throwing a carried chicken at the Mage counts as a stun source.
- **Why:** Gives the chicken objective an end point; throwing a chicken at a fire mage is funny.
- **Build:** `chicken_manager.gd` (coop deposit = `Interactable`, removes the chicken from the Mage's targets);
  `CounterplayManager.request_stun` for the hit; `ScoringManager` for points.
- **Open:** Can the Mage burn the coop open at a high power tier?

## B. Voice as a mechanic

### I04 — Whisper / shout · M ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 3. Its open questions are decided in the card.
- **Built (S21):** phase 3 · `whisper_shout`.
- **What:** Hold a whisper key: range about 5 m. Hold a shout key: range about 40 m, but every Mage briefly sees a
  sound ring where you are.
- **Build:** `core/voice_manager.gd` needs a per-speaker range multiplier sent in the packet (the `group`
  field or a new byte) ⚠ voice contract. The shout ring can be **local**: the Mage's own client already
  receives the voice, so it draws the ring from that speaker's packet level; no new RPC. New InputMap
  actions ⚠.
- **Open:** Keys? (Suggestion: hold Alt = whisper; shout key to pick. B is taken by the emote wheel, Z by the emote camera.
  Both work with push-to-talk V.)

### I05 — Mage ability "Ember Ears" · S ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 3.
- **Built (S21):** phase 3 · `ember_ears` (key 1).
- **What:** For 6 s (guess), villager voices reach the Mage from 2× as far away, with stronger left/right
  direction. Cooldown 40 s (guess). Talking becomes a real risk.
- **Build:** mostly local on the Mage's client (raise listener gain/range for villager speakers through a
  `core` hook such as `set_listener_range_mult`) ⚠. Server only validates the cooldown. Needs a key: see I14.

### I06 — Hiding muffles your voice · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `hide_muffle`.
- **What:** Inside a barrel or hide spot your voice is muffled (low-pass, -6 dB) but still audible. Panicking
  in a barrel can give you away.
- **Build:** each client applies `VoiceManager.set_speaker_effect(peer, "muffle", ...)` when that player's synced
  hide state changes (S10). Needs a `muffle` preset next to `cave` in `core/voice/voice_fx.gd`.

## C. Dead players

### I07 — Seagull spectators (a choice next to the overhead spectator area) · L ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 3.
- **Built (S21):** phase 3 · `dead_seagull`, `dead_overhead`, `seagull_poop_cooldown`.
- **User decision 2026-12-07:** seagulls and the overhead spectator area are **both kept as options each dead
  player chooses** (pick on death, switch any time while dead). The host can disable either one (I18, "Dead
  players" tab).
- **What:** Dead players come back as seagulls flying over the town (just above the tallest roof). Everyone can
  see them. They squawk (a decoy or a warning), pick up and drop small items, steal a carried item, and can
  poop on the Mage (brief blur + 1 s stun, cooldown 20 s (guess)). Seagulls can see each other.
- **Why:** Funnier than a top-down camera, fits the seaside, and replaces the planned "dead-player throwables"
  card. Also fixes two P1 notes (dead players can't see each other; spectator layer too high).
- **Build:** rework `game/spectator/` into a synced `Seagull` body (server-spawned like players, owner
  authority, 20 Hz sync). Effects only through `CounterplayManager.request_stun`. Voice group stays `dead`.
  Spectator contract change ⚠.

### I08 — Chicken rebirth · M
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 6.
- **Built (S21):** phase 6 · modifier `chicken_rebirth`.
- **What:** Ship as a **round modifier** (I09), not instead of seagulls: dead villagers respawn as chickens.
  They cluck (decoy noise) but if the Mage kills them the Mage gains power. Being a pest is a gamble.
- **Build:** a player-controlled chicken skin in `RoleScenes`; reuse chicken noise; `PowerManager` counts the
  kill as a chicken.

## D. Round variety

### I09 — Round modifiers · M (now part of I18's "Modifiers" tab)
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 2.
- **Built (S21):** phase 2 · `modifier` (Modifiers tab). S21b: Tiny Mage's smaller radius now reaches the live capsule.
- **What:** The host picks modifiers in the host settings Modifiers tab, or "Random". Starter set: Chicken Chaos (50
  chickens), Fog Night, Low Gravity, Tiny Mage, Last Villager Gets Wings, Chicken Rebirth (I08).
- **Build:** `game/modifiers/`: a `RoundModifier` resource that patches tuning resources at round start and
  undoes them at round end. Server picks and syncs the id once. Lobby host panel gets a dropdown. HUD shows the
  modifier name at round start.

### I10 — Mid-match events · M (each)
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 6.
- **Built (S21):** phase 6 · `world_event` (high tide, fog bank, festival fireworks).
- **What:** One random event per round (at 3:00 (guess)), with a 10 s warning:
  - **High tide:** the lowest streets flood. Slow, loud and splashy, footsteps get louder.
  - **Fog bank:** visibility drops to about 20 m for 45 s.
  - **Festival firework:** for 2 s, everyone's position shows as a spark above their head.
- **Build:** `game/events/` server scheduler + `GameEvents.world_event(id)`; tide needs a water volume in the map
  (map owner); fog is a local `Environment` change.

## E. Post-round awards

### I11 — Awards screen · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `awards`.
- **What:** 3–4 awards on the results screen each round: Longest Fall, Chicken Hoarder, Loudest Scream, Closest
  Escape (survived with < 10 HP), Mage's Favourite Victim (killed first the most), Most Slapped.
- **Build:** server tally in `ScoringManager` (or `game/telemetry/`) from existing GameEvents. Loudest scream:
  each client sends its own peak mic level once at round end (trusted, it's just for fun). Results UI.

## F. Mage feel and balance

### I12 — The Mage shows its power · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `mage_power_look`.
- **What:** Tier 1: faint rune sparks. Tier 2: scorched footprints that fade after 8 s. Tier 3: rune trail +
  louder hum. Tier 4: heat shimmer around the body. Villagers can track a strong Mage, which balances the
  snowball.
- **Build:** local visuals/audio from `power_changed` (mage scene + `audio_director`). No netcode.

### I13 — Last Stand · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `last_stand`, `last_stand_speed`.
- **What:** When one villager is left: +15 % speed (guess), a short stinger, and every dead player hears them
  at any distance (they cheer them on).
- **Build:** server detects it in `MatchManager` → `Player.set_speed_modifier`; voice via the `voice_rules`
  table. Audio stinger.

### I14 — Fire-trap rune · M ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 4.
- **Built (S21):** phase 4 · `fire_rune` (key 3, tier 2).
- **What:** Unlocks at tier 2. The Mage places a glowing rune on the ground (max 2). A villager stepping on it is
  slowed and burned for a moment.
- **Build:** `MageAbilities` new ability; `ability_3` (R) already exists in the InputMap; deciding which Mage extras share R, or need another key, is ⚠
  (also the Ember Ears key).
  GDD says power only upgrades damage/range/spread, so unlocking abilities by tier is a design change ⚠.

### I15 — Flare · S ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 4.
- **Built (S21):** phase 4 · `flare` (key 4, tier 3).
- **What:** Unlocks at tier 3. Throw a flare: villagers within 8 m (guess) glow through walls for 3 s.
  Counters permanent hiding.
- **Build:** same as I14 (new key, design change).

## G. Slapstick physics (builds on funky physics)

### I16 — Boost / launch a friend · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 2.
- **Built (S21):** phase 2 · `friend_launch`, `launch_height`.
- **What:** A villager grabbing another villager (already allowed) presses jump to launch them up and forward.
  Good aim gets a friend onto a roof; a bad throw sends them into the sea.
- **Build:** `FunkyManager` server `request_launch` (cooldown, max height); reuses the flung-body code.

### I17 — Juice: ragdoll + hit feel · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `juice` (hit feel, stun ragdoll). S21b: death ragdoll, setting `death_ragdoll` (Match).
- **What:** Ragdoll on stun and on death (the `RagdollRig` already exists), a short local freeze + camera kick when
  the knife hits, and a screen pulse when you take damage.
- **Build:** local only. Never change `Engine.time_scale` (it's multiplayer); pause the animation and shake the
  camera instead.

## H. Second batch (liked by the user, 2026-12-07)

### I20 — Human cannonball (harbor cannon) · M
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 2. Its open questions are decided in the card.
- **Built (S21):** phase 2 · `harbor_cannon`.
- **What:** A cannon on the harbor wall. One villager climbs in, a second villager aims and fires. The
  cannonball villager flies across the town (great escape) and stuns the Mage on a hit (flops on landing,
  fall damage reduced). Needs two players, so it needs talking.
- **Build:** `Interactable` cannon (enter seat + aim seat) in `game/funky/` or `game/counterplay/`; launch reuses
  the flung-body code (I16); hit through `request_stun`. Server validates. Cooldown 30 s (guess).
- **Open:** Can the Mage climb in too (a Mage cannonball)?

### I21 — Day to night · M
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 2.
- **Built (S21):** phase 2 · `day_night`, `start_time`, `end_time`.
- **What:** The round starts in bright morning sun and ends at dusk/night as the storm closes in: sun angle, sky
  colour, fog and lights (lanterns and windows switch on) follow round progress. The fire glows more at night.
- **Build:** local `WorldEnvironment` + sun driven by match time (every peer already knows it); lantern lights
  in the map. Ties into the audio dread arc. Watch the M1 budget: few shadow-casting lights.
- **Setting:** on/off + "start time / end time".

### I22 — Chicken hat · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 2.
- **Built (S21):** phase 2 · `chicken_hat`.
- **What:** A villager can lift a carried chicken onto their head. From far away (> 15 m (guess)) they look like
  a chicken: shown as a chicken shape to the Mage. Moving fast breaks the disguise. Terrible disguise, which is
  the joke.
- **Build:** carry state `on_head` (S10 carry); the Mage's client swaps the far-away look (local LOD trick).

### I23 — Mage disguise · M ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 4.
- **Built (S21):** phase 4 · `mage_disguise` (key 2).
- **What:** The Mage looks like a villager for 8 s (guess), cooldown 45 s. The Mage stays 1.4 m tall, so sharp
  eyes can spot it. Attacking ends the disguise.
- **Build:** synced `disguised` flag (server), the villager skin shown on all clients. Needs the ability key ⚠
  (shared with I05, I14, I15: decide one key layout for all Mage extras).

### I24 — Ember mark (unlocks at Mage tier 3) · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 4.
- **Built (S21):** phase 4 · `ember_mark` (tier 3).
- **What:** From **power tier 3** (user decision), a villager hit by the Mage leaves glowing embers behind them for
  10 s (guess), so a wounded villager is easy to follow.
- **Build:** server sets `ember_until` on the hit player (synced); local trail particles. Unlock read from
  `PowerManager.current_tier()`.

### I25 — Creepy broadcast · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 3.
- **Built (S21):** phase 3 · `creepy_broadcast` (key 5).
- **What:** Once per round, the Mage holds a key and speaks to every villager at once, wherever they are, with a
  faint eerie echo. Villagers see a "the Mage is speaking" marker.
- **Build:** voice rule: the Mage's group heard globally for up to 10 s (`voice_rules` table); a one-shot
  server-tracked charge. Key ⚠ (same Mage key layout).

### I26 — Last words · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `last_words`.
- **What:** When you die, for 3 s everyone hears you, at any distance.
- **Build:** server opens a 3 s global voice rule for the dead peer, then moves them to the `dead` group.

### I27 — Champion's crown · S
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `champion_crown`.
- **What:** Whoever leads the party scoreboard wears a crown in the next round, visible to everyone. Everyone
  wants to take them out.
- **Build:** `ScoringManager` marks the leader; a hat attachment on the player skin (wardrobe system).

### I28 — Lobby games · M
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 6.
- **Built (S21):** phase 6 · `lobby_games`.
- **What:** Things to do on the docks while waiting: a fish-slap ring (knock others into the sea), a trampoline
  height record board, maybe a chicken-catching race. Records last for the session.
- **Build:** `game/lobby/` (lobby is already playable with fish and a trampoline); records kept by the server.

### I29 — Rejoin a running match · M ⚠
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 3.
- **Built (S21):** phase 3 · `late_join`; rejoin by name keeps points.
- **What:** If you disconnect, or join late, you can join a match already running. You come in as a dead player
  (seagull or overhead spectator, your choice) and play normally from the next round. A disconnected player who
  comes back keeps their party score.
- **Build:** `NetworkManager` + `MatchManager` allow joins outside LOBBY ⚠; the spawner sends current match
  state to the joiner; score kept by name/Steam id.

## I. From the P1 playtest notes (added by S17)

### I30 — Storm compass · S
- **What:** When you're outside the next ring, a small screen-edge arrow points at the safe zone with the distance
  and "fire reaches you in N s". P1: "better timing indicators about the fire and when you'll start to take damage".
- **Build:** local HUD from `FirestormManager` (zone, target ring, shrink speed). Setting `storm_compass`.
- **Card (S17):** `docs/sessions/S21-backlog-build.md` phase 1.
- **Built (S21):** phase 1 · `storm_compass`.

---

## Passed (the user said no, 2026-12-07; don't re-propose)
Lighthouse beam · bell tower · barricade doors · burning town · betting for dead players · nemesis ·
ping markers. (Fishing net: already in the game.)

## Not decided yet
Water douses the Mage (slowed in the sea, can't ignite) · solo practice against bots · sound captions and a
colourblind storm edge.

---

## Suggested order (S17 decides)
| Wave | Ideas | Why this order |
|---|---|---|
| 0. Foundation | I19 fix part, I18 | Fix falling out of the world first; then the settings system every other idea plugs into |
| 1. Cheap fun | I11, I12, I13, I06, I17, I03, I26, I27 | Mostly local, small, very visible in the next playtest |
| 2. Variety + world | I09 modifiers, I16, I20, I21, I22, I19 waves + scenery | Replay value and looks |
| 3. Voice + dead | I04, I05, I25, I07, I29 | Need voice/spectator/net contract changes: one head-engineer session first |
| 4. Mage extras | I23, I24, I14, I15 | Decide one key layout for all Mage extras first |
| 5. Objectives | I01, I02 | I02 waits for the ring-zone firestorm rework |
| 6. Content | I10, I08, I28 | More map and lobby work |

**Shared-file hot spots** (don't run these cards in parallel): `game_settings.gd` + host panel (I18, then every
card adds one entry: tiny, but merge one at a time) · `MatchManager` (I01, I13, I29) · `FirestormManager` (I02,
ring rework) · `core/voice_manager.gd` (I04, I05, I06, I25, I26) · `MageAbilities` (I05, I14, I15, I23, I25) ·
`ScoringManager` (I01, I03, I11, I27) · map files (I19, I10, I20, I21).
