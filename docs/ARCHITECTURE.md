# Architecture & contracts
Owner: head engineer (Claude). This is the only place contracts live. Builders don't edit it: put proposals
under "Contract change requested" in your handoff. If a card disagrees with this file, this file wins.
Paths are relative to `the-last-fire-mage/`.

## Folders and owners
| Folder | Owner | Root scene in main.tscn | `GameEvents.system()` |
|---|---|---|---|
| `core/` | S12 (voice), head engineer (rest) | autoloads | — |
| `game/main.*`, `game/common/`, `project.godot`, `game/ui/menu/` | head engineer (S02) | `Main` | `&"main"` |
| `game/player/` | S03 | spawned into `Main/Players` | — |
| `game/match/` | S04 | `Systems/Match` | `&"match"` |
| `game/map/`, `tools/map/` | S05 | loaded into `Main/Map` | — |
| `game/chicken/` | S06 | `Systems/Chickens` | `&"chickens"` |
| `game/bots/`, `tools/tests/` (new files), `tools/run_tests.sh` | S07 | `Systems/Bots` | `&"bots"` |
| `game/ui/hud/` | S08 (`round_end_panel.gd`: S17) | `HUD` (CanvasLayer 10; menu is 20) | `&"hud"` |
| `game/mage/` | S09 | added under `Player/Abilities` | — |
| `game/interact/` | S10 | `Systems/Interact` + `Player/Abilities/Interactor` | `&"interact"` |
| `game/spectator/` | S11 | `Systems/Spectator` | `&"spectator"` |
| `game/power/` | S13 | `Systems/Power` | `&"power"` |
| `game/firestorm/` | S14 | `Systems/Firestorm` | `&"firestorm"` |
| `game/counterplay/` | S15 | `Systems/Counterplay` | `&"counterplay"` |
| `game/scoring/` | S16 | `Systems/Scoring` | `&"scoring"` |
| `game/funky/` | funky-physics | `Systems/Funky` + `Player/Funk` + `Player/Abilities/Funky` | `&"funky"` |
| `game/lobby/`, `tools/lobby/` | funky-physics | `Systems/Lobby` | `&"lobby"` |
| `game/emote/`, `tools/emote/` | S20 | `Player/Abilities/Emotes` (all roles but spectator) | — |
| `game/modifiers/` | S21 | `Systems/Modifiers` (right after Match) | `&"modifiers"` |
| `game/world/` | S21 | `Systems/World` | `&"world"` |
| `game/objectives/` | S21 | `Systems/Objectives` (after Firestorm) | `&"objectives"` |
| `game/events/` | S21 | `Systems/Events` (after Objectives) | `&"events"` |
| `game/art/`, `tools/art/` | S22 | none (resources, VFX, style test) | — |

Rules: **nobody but the head engineer edits `main.tscn`, `main.gd`, `project.godot` or `game/common/`.**
A system changes itself by editing its own root scene (add children, synchronizers, sub-scenes there).
Every system has a stub now with its public API; implement it, keep the signatures. Tests for a system
live in `game/<sys>/tests/` (scenes) + `tools/tests/<sys>_test.sh` (runner).

## Autoloads (in order)
`NetworkManager`, `SteamManager`, `VoiceManager`, `DebugOverlay` (all `core/`, game-agnostic), then
`GameEvents` (`game/common/game_events.gd`). `core/` never references `game/`.

## Authority
- The host is the server (peer 1) and runs every system. **Server decides all outcomes**: damage, deaths,
  stuns, power, timers, phases, scores, pickups. Clients send requests; the server validates.
- Movement is client-authoritative for now: each player node's authority = owning peer. The server changes
  a player's movement only through the player's server hooks (§Player), which RPC to the owner.
- Local bots (`--bots=N`, S07) are players with ids ≥ `Players.BOT_ID_BASE` (1 000 000) and authority 1.
- Offline (no session) counts as server (`Net.is_server()`), so single-process tests work.

## RPC and sync rules
- System roots sit at fixed paths in main.tscn on every peer, so their RPCs always resolve.
- "Server decided, tell everyone": `@rpc("authority", "call_local", "reliable")` on a server-owned node
  (or `@rpc("any_peer", "call_local", "reliable")` + `Net.from_server(self)` on a client-owned node like
  Player), sent with `Net.broadcast(self, &"_rpc_x", [args])`, which also works offline. The RPC body
  updates state and emits the GameEvents signal, so the server's own listeners fire too.
- Client requests: `@rpc("any_peer", "call_local", "reliable")` sent with `.rpc_id(1, ...)`; the server
  checks `Net.sender_id(self)` (works for the host's own calls) and validates everything.
- Continuous state (positions, timers, zone radius): `MultiplayerSynchronizer`, `spawn = true` so late
  joiners get it. Positions `replication_mode = ALWAYS` at 20 Hz; state flags `ON_CHANGE`.
- S24, things that move without an owner player: **never sync a carried object's transform** (every peer places it at
  its own copy of the carrier). Loose chickens: `ChickenManager` sends one packed unreliable batch at 20 Hz, only those
  that moved. Items and boat parts: `net_pos` (ON_CHANGE, not updated while carried). Smooth received positions with
  `SnapshotBuffer` (`game/common/`). Resting things send nothing.
- S24, hit checks: use `Player.net_position()` / `net_forward()` for the attacker and `MageAbilities._seen_position()`
  (`PositionHistory`, rewound by ping + 0.1 s, at most `MAX_REWIND` 0.3 s) for targets; never the smoothed
  `global_position` of a remote player.
- S25, drawn vs real position (local human only): the camera, model and effects glide between physics ticks
  (`TickSmoother`, `Player._shift_view`), and the shift is undone before each tick. Gameplay uses `global_position`;
  anything that must line up with the drawn body in `_process` uses `Player.visual_position()`. Carried things follow
  `carry_socket` in `_process` too, with `process_priority = 1`. Mouse look is applied per drawn frame, not via
  `input.look_delta` (that is for bots and `input_driver`s).
- S25, UI: hidden panels do no work during a round, and theme overrides are set only when they change (each one lays the UI out again).
- S24, joining: `NetworkManager.join_gate` (set by MatchManager) refuses before `player_registered`, so a refused peer
  is never spawned. Steam lobbies carry the `build` id and close to newcomers when `late_join` is off mid-round.
- S24, voice: speakers send audio only to peers who could hear it (`_rpc_ear` from each listener) and a small
  `_voice_presence` to the rest. New voice groups or range rules must go through `voice_rules` / `REACH_SCALE` /
  `set_listener_range_mult`, or the filter won't know about them.
- Late joiners: everything must be either in a synchronizer or re-sent on `NetworkManager.player_registered`
  (server, `rpc_id(new_peer, ...)`).
- Channels: 0 = gameplay reliable (default), 1 = gameplay unreliable (cosmetic: hit flashes, VFX),
  2 = voice (core only).
- Spawned things (players, chickens, items) go through a `MultiplayerSpawner` owned by their system;
  the server frees them and the spawner despawns them on clients.
- Log prefixes: `[Game]` main, `[Match]`, `[Player]`, `[Map]`, `[Chicken]`, `[Bot]`, `[HUD]`, `[Mage]`,
  `[Interact]`, `[Spectator]`, `[Power]`, `[Storm]`, `[Counter]`, `[Score]`, `[Tuning]`, `[TEST]`.

## Physics layers (named in project.godot)
1 world (static map) · 2 players · 3 chickens · 4 interact (Area3D query volumes, no collision) ·
5 props (thrown items, rigid props) · 6 hitboxes (server queries) · 7 triggers (zones) · 8 spectator ·
9 furniture (town props: blocks players and bakes into the navmesh; flame and the camera pass through).
Player: layer 2, mask 1+2+5+9. Chicken: layer 3, mask 1+5. Dead players: layer 0 (still stand on the floor).
Carried players: layer 0, mask 0. Ragdoll capsules (`RagdollRig`): layer 0, mask 1+9 (visual only, never
block anyone). `PhysicsProp` (barrels, crates, ball): layer 5, mask 1+5+9. `Bouncer`/`SlipperyFish`: layer 7, mask 2.

## GameEvents
`game/common/game_events.gd`. A local signal bus plus a registry (`register_system`, `system(name)`).
Emitting is local; the owning system makes it fire on the right peers (see RPC rules). Signatures are
fixed. Each signal's doc comment says the owner and the peers it fires on:

| Signal | Owner | Fires on |
|---|---|---|
| `phase_changed(phase, duration)`, `role_assigned(peer_id, role)`, `round_ended(winner, reason)` | S04 | all |
| `player_damaged(peer_id, amount, source_id, cause)`, `player_died(peer_id, killer_id, cause)`, `player_revived(peer_id)`, `player_stunned(peer_id, seconds)` | Player (from Health) | all |
| `local_player_ready(player)` | Player | local only |
| `chicken_killed(killer_id, pos)` | S06 | all |
| `carry_changed(peer_id, kind)` | S10 | all |
| `interact_prompt_changed(text)` | S10 | local only |
| `power_changed(mage_id, power, tier, multiplier)` | S13 | all |
| `firestorm_stage(stage, center, radius, required_power, time_to_next)`, `firestorm_warning(next_stage, seconds_until)` | S14 | all |
| `score_changed(peer_id, total)`, `party_ended(standings)` | S16 | all |
| `world_event(id, seconds)` (`high_tide`, `fog_bank`, `festival_firework`) | S21 (EventManager) | all |

`source_id`/`killer_id` 0 = environment. Causes: `&"knife"`, `&"ignite"`, `&"fire_wave"`, `&"firestorm"`,
`&"fall"`, `&"item"`, `&"test"`. Enums (`game/common/enums.gd`): `Enums.Role {NONE, VILLAGER, MAGE,
SPECTATOR}`, `Enums.Phase {LOBBY, ROLE_REVEAL, HEAD_START, HUNT, RESULTS}`, `Enums.Winner {NONE, VILLAGERS,
MAGE}`. Sent as ints; only append.

## Common helpers (`game/common/`)
- `Health` (`health.tscn`, child named "Health"): `max_hp`, `hp`, `is_alive` (synced), `invulnerable`
  (server flag); server-only `apply_damage(amount, source_id, cause)`, `kill(source_id, cause)`,
  `heal(amount)`, `revive()`; signals `damaged`, `died`, `revived`, `hp_changed` fire on all peers.
  `Health.find_on(collider)` finds it from any child (hit detection). Always authority 1.
- `Tuning` base: each system has `<sys>_tuning.gd` + `tuning_<sys>.tres` with GDD defaults. Load with
  `Tuning.load_tuning(path, section)` (private copy). Tests override: `--tune=match.hunt_time=10,power.per_chicken=5`.
- `PlayerInput`: one tick of intent (§Player). `Players`: `all()`, `get_player(id)`, `local_player()`,
  `alive_with_role(role)`, `BOT_ID_BASE`. `Net`: `is_server`, `is_online`, `sender_id`, `from_server`,
  `broadcast`. `RoleScenes`: role → ability scenes.

## Host settings (S21, I18)
`GameSettings` (`game/common/game_settings.gd`): `DEFS` entries have `id`, `label`, `tab` (`TABS`: Match · Mage ·
Villagers · Firestorm · Dead players · World · Modifiers · Debug), `kind` (`mult` · `toggle` · `choice`), optional
`default` (mult 1.0, toggle **on**, choice the first option), `options`, `group` (`GROUPS`: `one` = turning a member on
turns the others off; `at_least_one` = the last member on can't be turned off), `group_options` (which choice options
count as "on"), `help`, and for mults `targets`/`area`. `values` holds only non-default ids (`mults` is gone);
read with `factor(id)`, `enabled(id)` (unknown ids count as on), `choice(id)`. The server applies changes with
`set_value(id, v)` (enforces groups, returns the host notices), `reset_tab(tab)`, `reset()`; `MatchManager` broadcasts
the whole dict (`_rpc_settings`, also in the late-join snapshot). CLI `--setting=id=value[,id=value]` (number or `150%`,
on/off, option name), applied by the server's MatchManager at startup. The panel (`game/match/game_settings_panel.gd`)
builds itself from `DEFS` (tabs, search across tabs, Reset tab/all). Named presets (S21b): `BUILTIN_PRESETS`
(read-only) plus the host's own in `user://settings_presets.cfg` (`save_preset`/`delete_preset`, local file);
`apply_preset(name)` is server-side and goes out in the same `_rpc_settings` broadcast; CLI `--settings-preset=Name`
runs before `--setting=`. Every feature adds one toggle (plus its main
numbers as mults) and reads it where it acts. `contract_test` checks every entry is well formed.
Round-modifier overlay (S21, I09): `GameSettings.set_overlay({"section.prop": mult})` multiplies live tuning on top of
the host factors (section = the `--tune=` section passed to `Tuning.load_tuning`, which now calls
`register(copy, section)`); `{}` undoes it. Only `ModifierManager` sets it.

## Modifiers (S21, I09)
`ModifierManager` (`Systems/Modifiers`, log `[Modifier]`): setting `modifier` (none · random · an id). The server
resolves it at ROLE_REVEAL and broadcasts `_rpc_modifier(id)` (late joiners get it too); every peer applies the
modifier's tuning through the overlay and clears it at LOBBY. API: `active`, `current() -> RoundModifier`,
`static find(id)`, `static ids()`, signal `modifier_changed(id)`. `RoundModifier` = id, label, blurb, tuning dict.
Set: chicken_chaos (×5 chickens), fog_night (WorldManager), low_gravity, tiny_mage (smaller, quicker Mage; looks scaled
here; S21b: `Player._update_stance` follows a radius change live, not only on tuning load), last_villager_wings (the last-stand villager gets low gravity + higher jump), chicken_rebirth (I08, child
`ChickenRebirth`: a villager who dies in HUNT hatches 3 s later as a quick, fragile, player-controlled chicken, once per
round; static `is_chicken(player)` (meta `&"reborn_chicken"`); not a living villager, can't carry (InteractManager),
a Mage kill on it gives chicken power (PowerManager) and is final, Scoring keeps the first death time). It connects `phase_changed` in
`_enter_tree` so its ROLE_REVEAL handler runs before chickens spawn. HUD: `modifier_line()` in the role banner / blind
screen. `PlayerTuning.gravity_scale` (1.0) multiplies gravity in `Player`.

## World (S21, I19 / I21)
`WorldManager` (`Systems/World`, log `[World]`), local on every peer: day to night (`day_night`, `start_time`,
`end_time`; sun, ambient, sky energy, map lights brighten at night; restored in the lobby; `fog_night` wins), wave
shader + shore foam on the map's `Sea` (`water_waves`, subdivisions per graphics preset), bobbing boat meshes,
`water_splash` cue, low-poly scenery outside the playable area (not built headless). API: `hour`, `night_amount()`,
`waves_on()`, `scenery_count()`. `day_night` and the `fog_night` modifier share the `sky` group.
Parkour v2: `ParkourRoutes` (node in `town.tscn`, group `parkour_routes`, setting `parkour_routes`, World tab) builds
rooftop planks and step-ups (awning with a grab valance, or crate stairs) from probed, bot-tested positions (`PLANKS`,
`STEPS`; today 1 plank + 1 crate stair: candidates must keep 1.2 m clear of every route map_test walks, and the map's
~20 designed roof routes leave few gaps); off = hidden with collision layer 0. The same setting turns on the ledge catch in
`Player` (falling with movement held grabs a ledge 0.35–1 m above the feet, once per airtime; `PlayerTuning`
`ledge_catch_fall_speed`, `ledge_catch_min_rise`). No climbing: every route is jumps and normal mantles.

## Events (S21, I10)
`EventManager` (`Systems/Events`, log `[Events]`, tuning `EventTuning` / `tuning_events.tres` section `events`).
Setting `world_event` (random · off · high_tide · fog_bank · festival_firework). The server picks one event per round
at HUNT and starts it when the clock reads `event_time_left` (3:00, or earlier in short rounds) after a
`warning_time` (10 s) warning (`_rpc_warn`, HUD feed). `_rpc_now(id, seconds)` runs it on every peer and emits
`GameEvents.world_event`: `high_tide` raises the sea by `tide_height` for `tide_time` and the server slows anyone below
the water line (speed modifier `&"tide"`, `tide_slow`); `fog_bank` thickens the WorldEnvironment fog for `fog_time`;
`festival_firework` pops `FlareGlow` sparks on every living villager for `firework_time`. API: `active`, `left`,
`planned`, `warning`, `tide_level()`, server `server_start(id)`. Everything is restored when the event ends or at
LOBBY/ROLE_REVEAL. Cues `tide_rush`, `fog_horn`, `firework_pop`.

## Main
`game/main.tscn`: WorldEnvironment (group `world_environment`) + Sun (group `sun`), `Map` (map scene
instanced from `MAP_SCENE_PATH = res://game/map/town.tscn`, override `--map=`), `Players` + `PlayerSpawner`,
`Systems/*`, `HUD`, `MenuCamera`, `Menu`. Server spawns a player per registered peer at `villager_spawn`
markers. `main.spawn_player(id, name, is_bot)` (server) is how S07 adds local bots. Lighting stays in
main.tscn; S14 tints it at runtime through the groups.

## Breakable furniture
`game/props/breakable_manager.gd` (`Systems/Breakables`, system `&"breakables"`) decides breaks on the server:
`report_impact(player, prop, momentum)` from the mover, `burn_cone(origin, aim, reach, angle_deg)` from S09. Momentum is
`tuning.body_mass` x speed into the surface. `BreakableProp` is the visual side on every peer. Late joiners get a snapshot;
`phase_changed(ROLE_REVEAL)` restores everything.

## Player
`game/player/player.tscn` (`class_name Player`, CharacterBody3D, group `players`, node name = peer id).
S02 wrote the contract; S03 owns the file and must keep all of this working:
- Vars: `peer_id`, `display_name`, `is_bot`, `role`, `is_alive`, `velocity`, `tuning` (PlayerTuning:
  villager/mage .tres, swapped by role), `input`, `input_driver`.
- Nodes: `health` ($Health), `carry_socket` ($CarrySocket Marker3D), `abilities` ($Abilities Node3D),
  `camera_rig` ($CameraRig = pitch; body = yaw), `camera`, `voice` (AudioStreamPlayer3D for VoiceManager).
- `set_role(role)`: called on **every** peer by S04 inside its RPC. Swaps tuning and rebuilds `Abilities`
  from `RoleScenes` (mage: `MageAbilities` + `Interactor`; villager: `Interactor`); abilities get the
  player's authority. Then S04 emits `role_assigned`.
- `is_local()` = this peer's human controls it. `can_control()` = alive, not stunned, no input lock.
- Server hooks (server calls, all peers get it, owner applies): `stun(seconds)`, `set_input_lock(reason,
  on)` (head start freeze, reveal), `teleport(pos)`, `apply_knockback(impulse)`, `set_speed_modifier(source,
  mult)` (carry, nets; 1.0 removes).
- Input: the player fills `input` (PlayerInput) at the start of `_physics_process` from the InputMap, or
  from `input_driver.fill_input(player, input, delta)` (bots). **Movement and abilities read only
  `player.input`**, never `Input`, so bots drive the human code path. Abilities are children, so they run
  after the player in the same tick. Input is cleared while `!can_control()`.
- Death look is the player's job: on `Health.died` it drops to layer 0, lies flat, re-emits
  `GameEvents.player_died`; on revive it restores. Camera: any card takes the view with its own
  `camera.make_current()` and gives it back with `player.camera.make_current()`.
- Sync: `Sync` (`net_state` at 20 Hz: time, position, rotation, packed stance flags + `villager_skin`, tuck; plus
  `is_flopping` on change), owner authority. New per-tick flags go into `_pack_stance()`.
- Funky physics (`$Funk`, `PlayerFunk`): vars `carried_by_id` (0 = free), `is_flopping` (synced, ragdoll on),
  `fall_immune` (skip the hard-landing sprawl once, set by bounces/throws). `can_control()` is also false while
  carried or flopping. Server hook `flop(seconds, impulse)` (owner ragdolls and slides). Players are
  **Carryable** (methods delegate to `funk`) with `carry_kind() == &"player"`; the owner moves its own body
  while carried (glued to the carrier's `carry_socket`) and wriggles free with Jump.

## InputMap (all defined; don't add actions without the head engineer)
move_forward/back/left/right (WASD + arrows), jump (Space), sprint (Shift), crouch (Ctrl, C), interact (E),
drop (G), primary (LMB: mage knife, villager throw), ability_1 (RMB, Q: ignite), ability_2 (F: fire wave),
push_to_talk (V), scoreboard (Tab), debug (F3), menu (Esc), flop (X: go ragdoll on purpose), emote (B: hold for
the emote wheel), emote_camera (Z: flip to a front view of yourself and back). Villagers'
ability_2 (F) is the funky slap; the mage keeps F for fire wave. `core/` still reads raw keys (V, F3, F4) to stay
game-agnostic; S12 may switch voice to the `push_to_talk` action with a key fallback.
S21: `mage_extra_1`..`5` (keys 1-5 → `PlayerInput.extra_pressed`), `voice_whisper` (hold Alt), `voice_shout` (hold T),
`spectate_switch` (H: seagull ↔ overhead while dead). A villager carrying a chicken uses ability_1 for the hat (I22);
carrying a villager, jump launches them (I16). The seagull reads its keys directly (it is not a Player).

## Match
`MatchManager` (`game/match/`): `phase`, `time_left` (synced), `mage_id` (lobby pick / first mage), `mage_count`,
`roles`, `tuning`; server `start_round(mage_id = 0)`, `end_round(winner, reason)`; `get_role(id)`, `mage_ids()`,
`is_round_active()`, `skip_results()`, `end_game()` (S17, server: host round-end buttons). A round has 1 to
players−1 mages (`MAX_MAGES` 9, at least one villager); code that means "a mage" must use the role, not `mage_id`.
**ROLE_REVEAL is a zero-length round-reset pulse (S17):** `role_reveal_time` defaults to 0, so HEAD_START follows
in the same server tick (no role screen; villagers move at once). Systems keep resetting on
`phase_changed(ROLE_REVEAL)`; never put a timed effect on it. `end_game()` ends the party and returns to LOBBY
from any phase (a running round is dropped with no winner, no `round_ended`).
Uses Player hooks for spawning (`teleport` to `villager_spawn`/`mage_spawn`), freezing (`set_input_lock`),
and `Health.revive()` / `invulnerable` for resets. Ends the round once every mage has died (any cause, including
firestorm) or disconnected. The host lobby UI lives inside the match scene.
S21 I13: `last_stand_id` (every peer) — when one villager is left (of at least two), `_rpc_last_stand(id)`: server speed
modifier `&"last_stand"` (1 + `last_stand_speed_bonus`), that player's peer joins voice group `last_stand`, stinger;
cleared at ROLE_REVEAL/LOBBY.
S21 I01: `escaped_ids` (every peer), server `server_escape(id) -> bool`: the villager leaves `_living_villagers`, its
body is hidden (no collision, input lock `&"escaped"`, invulnerable) and set to SPECTATOR on every peer (spectates with
its seagull/overhead choice), but `roles[id]` stays VILLAGER so scoring counts full survival. When no villager is
left standing the round ends: **VILLAGERS win with reason `"escaped"` if anyone escaped**, else MAGE `"all_dead"`.
Escaping is not dying (no power for the Mage). Bodies come back at ROLE_REVEAL/LOBBY.

## Map
Map scene root: Node3D with static geometry on layer 1, a baked `NavigationRegion3D` (chickens), no
lighting. Marker nodes (Marker3D or any Node3D) in groups: `villager_spawn`, `mage_spawn`, `chicken_spawn`,
`item_spawn`; hiding places are instances of `res://game/interact/hide_spot.tscn` (group `hide_spot`).
`game/map/test_arena.tscn` is the small test map (stable, for tests); `town.tscn` is the real map: it wraps the
generated `town_geometry.scn` and adds `SeaFloor` (S21, I19 fix: one collider 5 cm below the recovery shelf under all
water, so nobody falls through the sea; `map_test` probes a 2 m grid over the town + 20 m), `EdgeWalls` (S21: invisible
layer-1 walls at x ±56, z -92 / 98, 50 m high), the `HarborCannon` on the quay and five `Moorings/*` Marker3D in group
`boat_mooring` (S21 I01, meta `label`: Harbour docks, Crescent Beach cove, Sea Gate jetty, Dryers slipway,
Watch-house steps). Keep hand-made additions in
`town.tscn` so regenerating the geometry doesn't lose them.

## Chicken
`ChickenManager` spawns `chicken.tscn` (`class_name Chicken`, layer 3, group `chickens`) via its own
spawner, server-simulated. Chickens have a `Health`; on death they emit `chicken_killed` and the server
frees them. Synced `carrier_id` and `is_hidden`. They implement **Carryable** (below).
S21 I03: `ChickenCoop` (`game/chicken/chicken_coop.tscn`, group `chicken_coop`, placed in `town.tscn`): a villager carrying a
chicken locks it in (hidden + invulnerable for the round) for `ScoringTuning.coop_points`. A thrown chicken that reaches
a living Mage stuns it through `CounterplayManager.request_stun` (source = thrower, `ChickenTuning.throw_stun`).
S21 I22 chicken hat: Q/RMB while carrying a chicken → `ChickenManager.request_hat(player)` → server
`Chicken.server_set_hat(on)`; synced `on_head` (dropping/throwing/hiding takes it off). Locally on the Mage's own client,
a hat-wearer further than `hat_disguise_distance` and slower than `hat_disguise_speed` is drawn as a big chicken
(`Chicken.disguising`; their `VillagerVisual` hides).

## Interact
`Interactable` (Area3D on layer 4, child of any usable object): `prompt`, `kind`, `max_distance`,
`can_interact(player)`, server `interact(player)` → `interacted`. The player-side `Interactor` ability does
detection, prompt (`interact_prompt_changed`) and requests; `InteractManager` keeps the server's carry
table (one carrier per object) and fires `carry_changed`.
**Carryable** interface (methods on the carried object's root, called by S10 on the server):
`can_be_carried() -> bool`, `carry_speed_multiplier() -> float`, `on_picked_up(carrier)`,
`on_dropped(pos, impulse)`, `on_hidden(spot)`, `on_unhidden()`. The object syncs its own state and every
peer places it at the carrier's `carry_socket` while carried (no reparenting of networked nodes).
S10 applies the carry slow with `player.set_speed_modifier(&"carry", obj.carry_speed_multiplier())`.
Optional Carryable methods: `carry_kind() -> StringName` (a carry only starts if it matches the
Interactable's `kind`, so a player's other Interactables can't pick them up), `throw_impulse(aim) -> Vector3`
(overrides the default throw). `InteractManager.force_release(peer_id, impulse)` (server) drops whatever that
peer carries, used when a held player wriggles free.

## Mage
`MageAbilities` (Node3D, under `Player/Abilities`). Owner peer reads `player.input` and RPCs requests;
server validates range/angle/cooldown/line of sight and calls `Health.apply_damage`. Chickens are valid
targets (find with `Health.find_on`). `power_multiplier` (default 1.0) is updated on all peers from
`power_changed`. HUD reads `cooldown_left(&"knife"|&"ignite"|&"fire_wave")`, `is_ignited()`.
S21 Mage extras (keys 1-5): `MageAbilities.EXTRAS` (id → [key, min tier as the HUD counts, setting]), `BUILT_EXTRAS`,
`extra_state(id)` (HUD: OFF · SOON · TIER n · USED · Ns · READY), `static extra_for_key(n)`. Requests reuse
`_rpc_request`; the server checks setting, tier, cooldown and charges. I05 `ember_ears` (`ears_left`; the human owner's
`VoiceManager.set_listener_range_mult(ember_ears_mult)`), I25 `creepy_broadcast` (one charge per round, `broadcast_left`;
the human owner's voice group `SpectatorManager.GROUP_BROADCAST`, heard everywhere; HUD banner via `VoiceReach`).
I23 `disguise` (`disguise_left`; every peer hides MageVisual and shows VillagerVisual scaled `disguise_scale`; knife,
ignite and fire wave end it via `_rpc_end_disguise`), I14 `fire_rune` (`MageRune` nodes under Main, group `mage_runes`,
max `rune_max`, server `_check_runes`: `request_slow` + burn `rune_damage`), I15 `flare` (`last_flare_ids`; `FlareGlow`
through walls on the Mage's own peer), I24 ember mark (passive from `ember_mark_tier`: `EmberTrail` on a villager the
knife/wave hits, setting `ember_mark`). **GDD change approved (S17): power tiers unlock Mage extras.**

## Power
`PowerManager`: server counts kills from `chicken_killed` / `player_died` (killer = any mage) into one shared
pool, applies tier/decay from `tuning_power.tres`, fires `power_changed` once per mage. `current_power()`, `current_tier()`,
`multiplier()`; `add_power()` for tests. Calls `VoiceManager.set_speaker_effect(mage_id, "mage", strength)`
once S12 provides it.

## Firestorm
`FirestormManager`: server runs stages during HUNT, fires `firestorm_warning` / `firestorm_stage`, damages
players outside the zone (`apply_damage(..., 0, &"firestorm")`), drains mages below `required_power()`
(`mage_damage_per_second`, 10 HP/s, `apply_damage(..., 0, &"firestorm")`; no instant kill). Rings: `ring_count()`
nested random circles, ring 1 ≈ 80 % of `map_area`, the last ≈ 30 % (`ring_fraction(k)`). `is_inside(pos)`,
`zone_center`, `zone_radius`, `final_zone_center/radius`; S21: `next_ring()` ({center, radius} the zone closes to) and
`seconds_until_fire(pos)` (I30 storm compass); host setting `storm_on` off = no storm at all.
S21 I01/I02: at HUNT start the server plans every ring (`planned_rings() -> Array[Dictionary]` {center, radius}, ring 1
first): final ring around a random `boat_mooring`, each earlier ring grown out from the next, ring 1 inside the start
circle; re-rolled up to 64 times (random forward rings when the map has no moorings). Server
`request_delay(seconds, source_id) -> float` pauses the current shrink (later boundaries move back), at most
`max_delay_per_stage` (15 s) per stage; peers mirror the pause via `_rpc_delay`. Villagers lost to `firestorm`/`fall`/`bled_out` feed
mage power (PowerManager).

## Counterplay
`CounterplayManager`: items at `item_spawn` (using Interactable/Carryable), environment pieces as reusable
scenes. Server applies effects only through `request_stun(target, seconds, source_id)` (diminishing
returns) and `Player.set_speed_modifier`.
S21 I02: `CounterItem.filled` (synced): a carried bucket fills near water (`ObjectiveManager.server_bucket_fill`), is
slower to carry, and splashes where it lands or hits (`server_bucket_splash`). The server re-sends the carrier's
`carry` speed modifier whenever `carry_speed_multiplier()` changes while carried (S21b: filling now slows you).
S21b I02: kind `&"tub"` (never breaks, hits like a bucket): synced `helper_id` = the closest other living villager within
`tub_help_radius` of the carrier (server); speed `tub_empty_speed` / `tub_alone_speed` / `tub_team_speed`.

## Objectives (S21, I01 / I02)
`ObjectiveManager` (`Systems/Objectives`, `&"objectives"`, tuning `ObjectiveTuning`): escape boat and bucket brigade.
Boat: at HEAD_START the server spawns `boat_parts` `BoatPart`s (Carryable, kind `&"boat_part"`, villagers only, the Mage
can't burn them) via `PartSpawner`; a villager carrying one within `deliver_radius` of any mooring delivers it. With
every part in, once the storm reaches `boat_call_stage` (final · 2 · 3; immediately with the storm off) the boat heads
for a mooring inside the current ring (preferring the one the final ring holds): BOAT_COMING (`boat_arrive_time`,
villagers see a beacon and a HUD line; the Mage sees nothing), BOAT_DOCKED (`boat_board_time`, horn for everyone,
`aboard` = living villagers within `boat_board_radius`), BOAT_GONE (those aboard → `server_escape(id)`:
`MatchManager.server_escape` + `escape_points`). Public: `parts_needed`, `parts_delivered`, `boat_state`, `boat_mooring`,
`boat_left`, `aboard`, `escaped_count`, `moorings()`, `mooring_label(i)`, `status_text(player)` (HUD `Objective` line).
Buckets: `server_bucket_fill(pos)` (a mooring, a `well` node, or wading below sea level), `server_bucket_splash(pos,
thrower)` → `FirestormManager.request_delay(bucket_delay)` when it lands within `bucket_edge_distance` of the storm
edge. Settings: `escape_boat`, `boat_call_stage`, `boat_parts` (Villagers), `bucket_brigade`, `bucket_delay` (Firestorm).
S21b: `server_bucket_splash(pos, thrower, mult)` (a tub = `tub_delay_mult` buckets, same per-stage cap). Wells = group
`well`: `Well` props (`game/objectives/well.gd`, OliveYard + LaurelYard) and the Cistern landmark's Marker3D, all in
`town.tscn` `Wells`; meta `tub_offset`. At HEAD_START the server spawns one tub per well through
`CounterplayManager.spawn_item(&"tub")` (setting `bucket_tub`); `tubs()`; the HUD Objective line shows the tub
carrier/helper hint before the boat line.

## Spectator
`SpectatorManager` (local per peer): on the local player's death (or role SPECTATOR) switch to its own
top-down camera with a vision radius; `exit_spectator()` gives the view back. Doesn't touch the body
(Player does). Voice routing via S12's `set_voice_group` when available.
S21 I07: `view_mode` &"seagull" | &"overhead" (settings `dead_seagull` / `dead_overhead`, group `dead_view`: at least
one on; seagull first; H switches; `set_view_mode(mode)`). `Seagull` (`game/spectator/seagull.tscn`, group `seagulls`,
CharacterBody3D layer 0 / mask 1) is spawned by the server through `Spectator/GullSpawner` into `Spectator/Seagulls`
(name `Gull<peer>`, authority = owner, Sync 20 Hz), seen by everyone; `seagull_of(peer)`, server
`server_set_seagull(id, on)`, any peer `request_seagull(on)`. Gull actions are RPCs to the server: squawk, grab/drop a
chicken or steal one from a villager (`Chicken.gull_id`), poop on a Mage below (`request_stun` + `Hud.splat()` on the
Mage's peer, cooldown `SpectatorTuning.poop_cooldown`, setting `seagull_poop_cooldown`). Gulls go at ROLE_REVEAL/LOBBY.

## Scoring
`ScoringManager`: server tallies from `player_died`, `round_ended`, `phase_changed`; fires `score_changed`;
party mode calls `MatchManager.start_round(next_mage)` after RESULTS and fires `party_ended`. S17: `round_index` /
`round_total` are synced to every peer, `is_last_round()`, server `end_party()` (host END GAME).
S21 I29: a player who rejoins with the same display name gets their total and mage turn back (`_rpc_move_total`).
MatchManager refuses joins during a round when the host turned `late_join` off (`NetworkManager.refuse(id, reason)`,
new core API that the build check also follows). `Players.is_bot_id` now means BOT_ID_BASE..+BOT_ID_SPAN (1000).
S21: server `award_points(peer_id, points, why)` (bonus points, e.g. the coop); I11 `last_awards` (every peer, sent with
`_rpc_awards` 1 s after `round_ended`; clients report their own loudest mic peak with `_rpc_scream`); I27 `crown`
(`ChampionCrown`, local on every peer: the strict party leader wears a crown from HEAD_START to LOBBY).

## UI
`Hud` (`game/ui/hud/`): reads only GameEvents + public vars through `GameEvents.system(...)`; never
changes game state. Menu (`game/ui/menu/`, head engineer) owns Esc and the mouse capture.
Exception (S17): `RoundEndPanel` (`Hud.round_end`) shows the results countdown and final standings with buttons.
S21 HUD children: `compass` (`StormCompass`, I30), `juice` (`Juice`, I17 local pulse/kick/hit-stop), `awards_text()` under the
results, last-stand banner. I17's stun ragdoll is server-side in `FunkyManager` (`player_stunned` → `flop`); FunkyManager also
emits `slapped(victim_id, slapper_id)` on the server. I12 `MagePowerLook` is a child of `MageAbilities` (`power_look`).
Host buttons call the server functions directly (the host is the server): `MatchManager.skip_results()` /
`end_game()`, `LobbyWorld.request_start()` (PLAY AGAIN); LEAVE calls `NetworkManager.leave()`. It frees the
mouse while shown and re-captures it after. The Esc menu also has END GAME for the host during a round.

## Voice
`core/voice_manager.gd` + `core/voice/` (S12) stay game-agnostic. Capture is 16 kHz mono, sent as IMA ADPCM
(~65 kbit/s; raw PCM fallback via `--voice-raw`), RPC `_voice_packet(seq, data, codec, red, group)`, UNRELIABLE
(not ordered), channel 2. S21: a sixth arg `reach` (0 normal, 1 whisper, 2 shout; `REACH_SCALE` 1.0 / 0.2 / 1.6 on
the falloff distances) from `local_reach` (set every frame by the HUD's `VoiceReach`, setting `whisper_shout`; CLI
`--voice-reach=N` forces it); `listener_range_mult` (`set_listener_range_mult`, local) scales every proximity
distance this peer hears; `speaker_reach(peer)`, `is_speaking(peer)`. `red` = 8 kHz ADPCM copy of chunk seq-1 (FEC, ~100 kbit/s total; `--voice-no-fec` turns it off).
Receivers reorder by `seq`, rebuild single losses from `red`, conceal the rest, and size an adaptive jitter buffer
(60..250 ms) from measured arrival jitter. Loudness tuning (MIC_GAIN 12, full through 10.8 m, silent at 50 m,
`max_distance = 0`) is a contract.
Game hooks: `register_speaker(peer_id, player, node)`, `listener` (set by Player),
`set_speaker_effect(peer_id, preset, strength)` (presets `mage deep distort cave muffle none`; `muffle` = low-pass 700 Hz −6 dB,
used by `HideMuffle` for I06; the mage preset is unused since the user removed the mage voice effect, 2026-11-13),
`set_voice_group(peer_id, group)` for the LOCAL peer (`alive`/`dead`; S11 SpectatorManager calls it) with the
data-driven `voice_rules` table (`set_voice_rule`). The game calls them; `core/` knows nothing about mages or death.
S21 game groups (registered by `SpectatorManager.register_voice_rules()` on every peer; each peer sets its OWN group and
it travels in its packets): `last_words` (I26, 3 s after dying: heard by everyone at any distance), `last_stand` (I13:
the last villager, heard by `dead` at any distance), `mage_broadcast` (I25: heard by everyone at any distance).

## Bots
`--bot` (client) or `--bots=N` (host) handled by `BotManager`. A `BotBrain` implements
`fill_input(player, input, delta)` and is set as `player.input_driver`.

## Funky physics
`FunkyManager` (`Systems/Funky`, tuning `game/funky/tuning_funky.tres`, log `[Funky]`). Server rules for
grabbing players: `can_grab(who, target)`, `static grab_allowed(who_role, target_role, target_stunned,
in_lobby)` (lobby: anyone; villager → villager or a stunned mage; mage → villager). Server `server_slap`,
owner requests `request_kick(player, prop, impulse)` and `request_hit(player, other, vel)` (a flung body
flops villagers and stuns the mage). `FunkyAbilities` (`Player/Abilities/Funky`, all roles via `RoleScenes`)
does the villager slap. `RagdollRig` is a SkeletonModifier3D built lazily per visible skeleton; it only
changes looks, the CharacterBody3D stays the source of truth. S21b I17 (setting `death_ragdoll`): every peer turns a
dead player's body into a ragdoll from `Health.died` (`PlayerFunk`: knocked away from the killer, hips pinned just above
the capsule's feet) and `RagdollRig.settle()` freezes it after a few seconds; revive/round reset blends back. `PhysicsProp` (group `funky_prop`) is
simulated on the server, frozen and lerped on clients (`net_xform`, 20 Hz). `Bouncer` and `SlipperyFish`
are trigger Areas that act on the local owner's player only.
S21 I16: Jump while carrying a villager → `FunkyManager.request_launch(player)` → server `server_launch(player)` (setting
`friend_launch`, `launch_up`/`launch_forward`/`launch_cooldown`): a force-release with a big upward impulse (flung
flop, no fall damage). I20 `HarborCannon` (`game/funky/harbor_cannon.tscn`, group `harbor_cannon`, setting
`harbor_cannon`): Interactable kind `harbor_cannon`; first villager climbs in (input lock `&"cannon"`, kept in the
seat), a second fires the way they face (`cannon_pitch_deg`, `cannon_speed`, flop `cannon_flop`), cooldown
`cannon_cooldown`; mages can't use it. State `loaded_id`, `cooldown_left` via `_rpc_state`.

## Lobby (docks)
`LobbyWorld` (`Systems/Lobby`, log `[Lobby]`) is active only in `Phase.LOBBY`: players spawn on the pier
(`spawn_point(i)`; `main.gd` uses it in LOBBY), with two stalls (host settings + start, wardrobe + guidebook),
a trampoline, props and fish. Stalls are Interactables (`stall_host`, `stall_wardrobe`, `stall_book`); the
server answers with `_rpc_open` to that peer. Host start: `request_start()` (stall or Esc-menu "START ROUND")
runs a 3 s synced countdown, then `MatchManager.host_start()`. Panels: `open_panel(kind)`, `any_panel_open()`,
`close_panels()`; the old match lobby UI shows only while the host panel is open. Leaving the lobby phase
hides and disables the stalls; returning to it resets props and teleports everyone back to the pier.
I28 `LobbyGames` (S21, `Systems/Lobby/Games`, setting `lobby_games`, Match tab), LOBBY phase only: the server keeps
each player's highest trampoline bounce and fish-slap ring-outs for the whole session (`heights`, `ring_outs`, by
display name) on a board by the trampoline (`_rpc_board`, late joiners too). The rope ring sits on the quay east of
the wardrobe stall (`RING_CENTER`); attack in the ring = `server_slap(player)`: the nearest player in front flops
away; leaving the ring within 3 s of a slap is a ring-out. Cues `fish_slap`, `water_splash`.

## Emotes
`Emotes` (`Player/Abilities/Emotes`, from `RoleScenes` for NONE/VILLAGER/MAGE, log `[Emote]`). Hold B: `EmoteWheel`
(local human only, CanvasLayer 15) eats mouse motion while open and picks on release; freeing the mouse closes it.
Owner `play(id) -> bool` / `stop()` broadcast `_rpc_emote(id)` (any_peer, reliable, ignored unless the sender owns the
player); every peer animates with `EmotePose`, a SkeletonModifier3D kept last under the visible skeleton. Cosmetic
only: the server decides nothing. Ids/labels/durations live in `EmoteDefs`. The owner cancels on attack, ability,
interact, drop, flop, mantle or losing control; moving only fades a full-body emote's legs. Bots may call `play()`.
`EmoteCamera` (local human only) borrows the view with `make_current()` only while the player camera has it and
always hands it back with `player.camera.make_current()`: Z toggles it any time; the Esc-menu setting
`EmoteCamera.auto_on_emote` (saved as `emotes/auto_front_camera`, default off) also swings it in for standing emotes.

## Art (S22)
Look rules: `docs/design/style-sheet.md`; pipeline: `tools/art/README.md`. `game/art/textures/` (generated, albedo-only),
`game/art/town/<palette key>.tres` (one world-triplanar material per `tools/map/layout.json` palette key, loaded by
`generate.gd`; `dress_*.tres` for the facade dressing), `game/art/environment/salmara_day.tres` (the `Main`
WorldEnvironment; `WorldManager`, `FirestormVisual` and `EventManager` still adjust it at runtime from its values).
`Town/ArtDressing` (from `tools/art/dress_town.gd`): banners, door lanterns, laundry, bougainvillea, batched per band.
CONTRACT: dressing is mesh only (no collision, nav or markers); `art_test` checks it. `RuneFire`
(`game/art/vfx/rune_fire.gd`): cosmetic GPU particles, `RuneFire.spawn(parent, at, size, burst, seconds)`, `stop()`;
used by `MageFeedback` (hit, Fire Wave) and the Ignite flame. The Potato preset hides it with all other particles.
Chicken visual: `chicken.tscn` `Body/Model` = `game/chicken/chicken_model.glb` (Blender, `tools/art/blender/`).
Salmara shading (`game/art/art_style.gd`, shader `game/art/shaders/salmara.gdshaderinc`): an `ArtStyle` node in
`Main` swaps every opaque, saved or imported `StandardMaterial3D` on meshes entering the tree for a cached
`ShaderMaterial` with one shared light model (soft wrap, painted light/shadow edge, paint grain; characters add a rim
and foot shade), so town, props and characters match. CONTRACT: code-built materials (no `resource_path`) and
transparent/unshaded/billboard ones are never swapped, so scripts can keep editing their own materials. `Main`'s
`Sun` must shine down (`art_test` checks it: until S22 it pointed up, so floors and roofs got no sun or shadows).

## Tests
`tools/run_tests.sh` runs every `tools/tests/*.sh`. Existing: `net_test.sh` (3 peers, positions + voice),
`contract_test.sh` (boots main.tscn, checks every contract above: systems, InputMap, markers, Player API,
tuning overrides, Health events). Keep both green; extend the contract test only via the head engineer.
