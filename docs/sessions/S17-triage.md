# S17 — Playtest triage + next plan
Agent: **Claude only** (head-engineer role, not capability) · Tier: **T2** · Claude: Opus 5.5, medium (Codex could do it equally well: GPT-6.1 Sol, high) · Branch: `s17-plan`
Depends on: P1 notes

Owns: `docs/sessions/**`, `docs/STATUS.md`, `docs/design/GDD.md`, `docs/design/ideas-backlog.md`, `docs/ARCHITECTURE.md`
Read: `docs/playtests/P1.md`, `docs/STATUS.md`, `docs/design/GDD.md`, `docs/design/ideas-backlog.md` (approved ideas,
decisions, suggested order), handoffs' "Known issues" sections only. Chart for the boat/water work:
`docs/design/boat-moorings/index.html`

## Goal
Turn the playtest into the next waves of cards.

## Steps (all done in this one session)
- Bugs → small fix cards (T3/T4, mostly Either/Codex mini).
- Tuning changes → edit tuning resources directly if trivial, otherwise a tuning card.
- Update GDD where the playtest changed the design.
- Turn `docs/design/ideas-backlog.md` into cards, following its suggested wave order: **wave 0 first** (I19 water
  fall-through fix, I18 host settings overhaul: every later feature registers its own host setting). Respect its
  "Passed" list and its shared-file hot spots. Mark each idea in the backlog with the card that covers it.
- Write the remaining waves 4–6 cards (dead-player throwables → now I07 seagull spectators, parkour v2 (no climbing), art pipeline, audio, release prep; see
  WORKFLOW.md "Later waves") with Agent/Tier/Owns/Depends and the concurrency table.
- Update STATUS.md.


#Notes

if mage does not have enough power for the storm they should losse health over time, maybe 10 hp a second. intead of dying instatly. and villagers who die to fire or fall damage(and are not revived), 
should count towards mage power level
also there should be better timign indicators about the fire and when youll start to take damage


in lobby, you can host 10 players, i had a local host lobby with myself, i could only add 5 bots, there should be no limit it the ratio of mages to villagers as long as there is atleeast 1 mage,

chickens should avoid the fire

]

---

after round end have a play again option,
or continue to next round, which will auto continue in 10 seconds, as this is a multi round party game ) cause during a party settings
or each player has an exit lobby option. and the host can end game


i set the fire zone to the smallest size in the settings, one it didnt really start moving in until the final zone, and even then it disnt cover a large portion of the playable map

glitch i noticed, refer to sc, it gave mesaage i was below the thresghold when i was notes
--------


villagers should be able to stun other villagers, like they can the mage

two players who are dead, cannot see it each in the spectator world

the spectator area should be movede closer to map, like 5 meters taller than the taller scteructetr in the full world

the fire strorm 2 next shrink in x seconds, mage power at 3, should not stay on screen for the full 180 seconds or howevery long, 
but instead maybe every 30 secods flashes on for like 3
and maybe be less big and instrusive

it doesnt need to say mages need x ammount of power unless the mage is below that thresghold, seems to fire consients at mages needs 3 power regalrys if mage is above or not
villagers should not see the part about mage strengh, 

curenly the last fire zone is much too lage an area on deafult settings, what i want is there is x ammount of rings.
like in fortnit, ring 1 covers most of the map randonly, then the zone fills the outer edges of ring 1,.  then ring 2 cover a random area inside ring 1, then the zone fills the outside of ring 2, and so on.
the main difference is that intead of closing on a pinpoint, i want the last ring to close on an area that covers roughly 30% of the total map area
-----

holding items phases through body




you will be working on the lobyynmage-testing work tree branch, 
when complted give me code to run this test version.

if you have any question or clarification ask them with the option boxes





