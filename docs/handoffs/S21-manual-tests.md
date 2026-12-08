# S21 manual tests (per feature)
For the user's playtest after S21. Every feature has a host setting (GAME SETTINGS at the host stall: tabs + search),
so turn one on at a time if something feels off. Voice items need 2 machines with mics. Headless coverage:
`tools/run_tests.sh` (settings, features, seagull, rejoin, objectives, content and parkour tests are S21's).

- Phase 0 (settings, sea floor): host, open GAME SETTINGS at the host stall: tabs, search "storm", toggle "Firestorm runs" off, start a
  round (no rings). Jump off a cliff into the sea anywhere: you land in shallow water instead of respawning.
- Phase 1 (feel/looks/voice): awards read well after a round; the Mage's sparks/footprints/trail/shimmer by tier;
  last-stand stinger + banner, dead players hear the last villager; crouch under a table and talk (muffled);
  knife kick + damage pulse; coop by the market (carry a chicken, E); throw a chicken at the Mage; die and talk for
  3 s (everyone hears); party leader's crown; step outside the next ring (edge arrow + "fire reaches you in N s").
- Phase 2: each modifier once (Modifiers tab; banner names it; Fog Night is dark + foggy, Tiny Mage is small);
  carry a friend and press Space (high arc, no damage); harbour cannon with two villagers (E in, E fire); the sun
  sets over a round and lights brighten; waves/foam/scenery on Default vs Potato (frame rate on the M1); as Mage,
  look at a hat-wearer standing still 15+ m away (a big chicken); walk to the map edge (invisible wall).
- Phase 3 (needs 2 machines + mics): whisper (Alt) only heard close; shout (T) heard far and the Mage sees a ring;
  Mage 1 Ember Ears (hear villagers from far), 5 broadcast (everyone hears the Mage, banner); die → seagull: fly,
  squawk, grab/drop a chicken, steal one from a villager, poop on the Mage (their screen splats, short stun), H to
  overhead; leave and rejoin with the same name mid-party (points kept); host Join during a round off → refused.
- Phase 4: as Mage at tier 1-4: 2 disguise (a tall villager; knife ends it), 3 rune x3 (oldest goes; step on one as a
  villager: slow + burn), 4 flare near hidden villagers (orange glow through walls, Mage only), knife a villager at
  tier 3+ (embers trail them for 10 s). Check the HUD list reads well.
- Phase 5: villagers carry the crates to moorings (HUD counts them), the boat comes with ring 2/3/final (host
  setting), the beacon shows villagers the spot, the horn sounds, stand on the mooring until it sails → you spectate
  and the round goes on; last villager down → "VILLAGERS WIN · escaped". Fill a bucket at a mooring or in the sea,
  throw it at the fire wall: the storm stops 5 s (15 s max per ring). Two villagers on one tub is not built (optional).
- Moorings: the chart's spots for the four new landing stages are out at sea, so the markers sit on the nearest
  shore a probe could reach from the spawns: docks (-1,0,58), cove (-33,-0.5,49), Sea Gate (30,0,33), Dryers
  (-30,0,32; 24 m north of the chart spot, on flat quay above the slipway slope), Watch-house (24,8.2,-54; cliff top, boat moors below). Real
  jetties/steps are art work (S22). No `well` nodes exist in the town yet: buckets fill at moorings or wading.
- Phase 6 (`content_test.sh`, `parkour_test.sh`): World event "high_tide" in a round: 10 s warning, the sea rises
  over the quay and wading is slow; "fog_bank" (thick fog 45 s); fireworks (sparks over every villager 2 s). Modifier
  Chicken Rebirth: die as a villager → 3 s later you're a fast chicken (can't carry; the Mage gets chicken power for
  a second kill). Lobby: bounce on the trampoline (board shows best heights), fish-slap ring east of the wardrobe
  stall (LMB slaps; slap someone out of the ring). Parkour: a plank on the upper roofs (x -8..-11 z -39.5), crate
  stairs up to the roof at x 21 z -39; jump just short of a roof edge while holding forward: you pull up.
- Phase 7: the sound placeholders for the new cues play (boat horn, tide rush, fog horn, fireworks, fish slap);
  `docs/KEYBINDS.md` matches what you press.
