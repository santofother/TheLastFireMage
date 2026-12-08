# The Last Fire Mage — Game Design (distilled)
Source: `docs/LastMageBrainstorming.md.txt`. Numbers marked `(guess)` are starting points for playtests, not decisions.
Read only the section your card names. Put tunables in tuning resources (`# TUNE:`).

Pillars: chaotic, social (proximity voice), risky parkour, escalating mage, compact (small map, short rounds), distinctive (rune-fire, coastal fantasy).

## Match flow
- Up to 10 players (the host can fill seats with bots). 1 Mage by default; the host can choose any number, always leaving at least one Villager. Private friend lobbies, no matchmaking.
- No role screen (P1, 2026-12-07): the round loads straight into the head start. Villagers move at once and see a small "you are a villager" banner; the Mage is blinded and frozen at once (its blind screen names the role).
- Villagers get a head start; the Mage doesn't know where they spawned. Then firestorm advances while Mage hunts.
- Round end (P1): 10 s of results with "round N of M · next round in N s"; between mage turns the next round starts by itself. The host can skip the wait (NEXT ROUND NOW) or END GAME (also from the Esc menu mid-round); anyone can leave. After everyone was mage once: final standings on the docks, and the host can PLAY AGAIN with the same lobby.
- Villagers win: timer expires, or every Mage dies to the firestorm. Mages win: all Villagers dead before the timer. Mages share one power pool and cannot hurt each other.
- Final stage is a chaotic last stand.
- S21: villagers can also escape by boat. Part crates spawn around town; once every part is at the mooring with the
  beacon, the boat comes with a host-chosen storm ring, waits 45 s and sails with whoever stands on the mooring.
  Escaped villagers spectate and keep survival points + an escape bonus; the round goes on for the rest. When the last
  standing villager falls, villagers win if anyone escaped ("escaped"), otherwise the Mage wins.
- S21: every feature has a host setting (tabs, search, toggles, exclusive groups). Optional round modifier (one per
  round) and one world event per round at 3:00 with a 10 s warning: high tide, fog bank or festival fireworks.
- S21 lobby (docks): trampoline height records and a fish-slap ring, kept for the whole session.

| Number | Value |
|---|---|
| Head start | 30 s |
| Round length | 8 min (brainstorm says 8; playtest may cut to 6) |
| Players | 6 (1 Mage + 5 Villagers) |
| Hunt (shipped default) | 6 min |
| Boat parts / boarding window / escape bonus | 5 / 45 s / 100 (guess) |
| World event | at 3:00, 10 s warning; fog 45 s, fireworks 2 s, tide 40 s (guess) |

## Roles
- Mage: knife + fire abilities, grows via kills. Villager: cannot damage the Mage, survives.
- Long-term: every player takes a turn as Mage (see Scoring).

| Number | Value |
|---|---|
| Villager height | 1.0 m |
| Mage height | 1.4 m |
| Villager health | 100 (guess) |
| Mage health | 100 (guess) |

## Movement
- Jump simple and responsive. **No climbing.** Getting up = jumps + a simple ledge mantle; getting across =
  parkour jumps between roofs, balconies and crates. Being up high exposes you; rooftops rewarding but risky.
- Falling is funny and costly; collisions cause slapstick; momentum matters; physics creates accidents.
- Hard-to-reach hiding spots are not inherently safe. Mage is powerful but not automatically faster/better.
- S21 parkour v2: a ledge catch (falling just short of a ledge with movement held pulls you up, once per jump) and
  extra rooftop planks / crate stairs where they don't block the map's own routes. Still no climbing.
- Shipped controller (S03 tuning): a sprinting jump clears about 5–6 m, more than the 3 m guessed below.

| Number | Value |
|---|---|
| Villager walk / sprint | 4 / 6.5 m/s (guess) |
| Mage walk / sprint | 4.5 / 6 m/s (guess) |
| Jump height | ~1.2 m (guess) |
| Mantle reach (edge above feet) | up to ~2 m (guess) |
| Running jump gap | ~3 m (guess) |
| Fall damage threshold | 4 m (guess) |

## Mage combat
- Small knife, low base damage. Short-cooldown ability ignites the knife (more damage). Longer-cooldown Fire Wave.

| Number | Value |
|---|---|
| Knife damage | 20 (guess) |
| Knife swing cooldown | 0.7 s (guess) |
| Ignite duration / cooldown | 5 s / 10 s (guess) |
| Ignited knife damage | 40 (guess) |
| Fire Wave cooldown | 25 s (guess) |
| Fire Wave base damage / range | 35 / 6 m (guess) |

## Power
- Power upgrades only fire magic: damage, range, spread. Not general stats.
- Design change approved in S17 (from the user's backlog, 2026-12-07): tiers also unlock Mage extras (keys 1–5): fire-trap rune at tier 2, flare and the ember mark at tier 3. See `docs/design/ideas-backlog.md` I14, I15, I24.
- Gain power by killing chickens or villagers (the kill is the sacrifice, no ritual).
- S21 Mage extras: 1 Ember Ears (hear villagers from 2× as far, 6 s / 40 s), 2 Disguise (look like a villager 8 s /
  45 s), 3 fire-trap rune (tier 2), 4 flare (tier 3: villagers within 8 m glow through walls 3 s), 5 creepy broadcast;
  ember mark (tier 3, passive: knifed villagers trail embers 10 s). The Mage's look grows with its tier.
- Effectiveness decays over time; unlocked tiers are never lost. Mage must keep hunting.

| Number | Value |
|---|---|
| Power per chicken | 1 (guess) |
| Power per villager | 3 (guess) |
| Tiers | 4, at 0/3/6/10 power (guess) |
| Decay | 1% of effectiveness per 5 s, floor at tier base (guess) |

## Chickens
- Roam the map with basic pathfinding, make noise. Villagers can pick up and hide them (denies Mage power). Objective for both sides.
- S21: lock a chicken in the coop by the market for 10 points; throw a carried chicken at the Mage to stun it; wear one
  as a hat (from > 15 m you look like a chicken). Round modifier Chicken Rebirth: a fallen villager hatches as a
  player-controlled chicken once per round (a Mage kill on it gives chicken power).

| Number | Value |
|---|---|
| Chicken count | 10 (guess) |
| Chicken health | 1 hit (guess) |
| Noise radius | 12 m (guess) |
| Carry speed penalty | -15% (guess) |

## Firestorm
- Rings like a battle royale: ring 1 covers most of the map at a random spot, each next ring is a random circle inside the previous one, and the storm closes onto it. The last ring covers about 30 % of the map: it never closes to a point (P1).
- Mage must keep power above a threshold that rises over the rings; below it the Mage loses 10 HP/s (no instant death, P1).
- Villagers lost to the storm, falls or bleeding out (not revived) feed the Mage's power like a kill (P1).
- S21: rings are planned at the start of the hunt; the last ring always holds a boat mooring. A full bucket thrown at
  the fire wall holds the storm back 5 s (15 s max per ring). S21b: three wells in town also fill buckets; a big
  tub at each well holds it back 10 s, but full it is slow for one villager and fast for two walking together. A storm compass arrow points to safety when you're
  outside the next ring.
- Clear warnings without clutter (P1): the ring status flashes for 3 s every 30 s; "in the firestorm, losing N HP/s" and the Mage's "power too low" always show; villagers never see the Mage's power; a ping tells you when you're outside the next ring.

| Number | Value |
|---|---|
| Storm start | 30 s into the hunt (guess) |
| Rings | 4; ring 1 ≈ 80 % of the map, last ≈ 30 % (guess) |
| Required power | spread over tiers 1–3 across the rings (guess) |
| Warning lead time | 15 s (guess) |
| Damage outside / Mage below threshold | 10 HP/s / 10 HP/s (guess) |

## Counterplay
- Villagers can't hurt the Mage but can briefly stun/disrupt via environment, teamwork, movement.

| Number | Value |
|---|---|
| Stun duration | 1.5 s (guess) |
| Stun cooldown per source | 20 s (guess) |

## Death and spectator
- Dead players become chaos agents: top-down camera, limited vision radius (fog of war), cannot see highlighted players. The glass layer sits ~5 m above the tallest roof (24 m); dead players see each other (P1).
- S21: dead players are seagulls by default (fly, squawk, grab/drop chickens, steal one from a villager, poop on the
  Mage: 1 s stun, 20 s cooldown) and can switch to the overhead ghost (H). For 3 s after dying everyone hears you (last
  words). Leaving and rejoining by name keeps your points.
- Separate overhead layer; random items spawn; collect then throw. Hit = item breaks + brief stun; miss = item stays for living villagers.
- Multiple dead can coordinate; cooldowns cap their influence. Dead keep proximity voice. Future: megaphone.

| Number | Value |
|---|---|
| Vision radius | 15 m (guess) |
| Item spawn interval | 20 s (guess) |
| Throw cooldown | 10 s (guess) |
| Item stun | 1 s (guess) |

## Voice
- Proximity chat for living and dead. Mage voice is NOT distorted (user decision 2026-11-13: it sounded glitchy online).
- S21: whisper (Alt, short range) and shout (T, long range; the Mage sees a ring where a villager shouted); hiding
  (crouched under cover) muffles your voice; the Mage's Ember Ears and creepy broadcast (everyone hears the Mage).

| Number | Value |
|---|---|
| Hearing range | 25 m (guess) |
| Dead-player range | same as living (guess) |

## Scoring
- Mage: points per villager killed + bonus for a Mage win.
- Villagers lose: points by survival time. Villagers win: win bonus + survival-time points.
- Multi-round (party, the default): everyone plays Mage once, highest total wins; PLAY AGAIN starts a new party in the same lobby.
- S21: awards on the results screen; the party leader wears a crown; escape bonus 100, coop chicken 10.

| Number | Value |
|---|---|
| Mage per kill | 100 (guess) |
| Mage win bonus | 200 (guess) |
| Villager per 10 s survived | 5 (guess) |
| Villager win bonus | 150 (guess) |

## Map
- Dense, colorful seaside town. Every district has multiple escape routes; rooftops and streets connect; no hiding spot stays safe forever.
- Mage can reach most areas; firestorm creates choices; layout encourages movement.
- S21 additions: invisible walls at the playable edge, a sea floor (falling in the sea lands you in shallow water),
  five boat moorings, the chicken coop, the harbour cannon (one villager climbs in, another fires), an extra rooftop
  plank and crate stairs, day turning to night over a round, waves and low-poly scenery outside the playable area.

| Number | Value |
|---|---|
| Footprint | ~120 x 120 m (guess) |
| Spawn points | 5 villager, 1 mage (guess) |

## Visual style
- Charm plus danger: small goofy characters, colorful architecture, rune-emitting fire, ominous distorted Mage, escalating magical atmosphere.
- Mage should feel ominous without being huge.

## Open questions
- Final round length (8 vs 6 min)? Exact power thresholds and decay shape?
- How do villagers stun the Mage (which environmental interactions)?
- How is the dead-player overhead layer shown and what do items do besides stun?
- Do all-dead spectators keep the match running until the timer?
- Brainstorm mentions Unreal; the project is Godot — treat networking notes there as superseded.
