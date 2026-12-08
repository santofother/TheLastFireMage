# Keyboard and mouse controls

Bindings from `the-last-fire-mage/project.godot`. Movement features below require the S03 controller (branch `s03-movement`, PR #1); an older build may not include them. Ability and UI bindings are listed even where their systems are still under development.

| Action | Key / mouse |
| --- | --- |
| Move | W A S D or arrow keys |
| Look / turn | Move mouse while gameplay has captured the cursor |
| Jump | Space |
| Sprint | Hold Shift while moving |
| Crouch | Hold Ctrl or C |
| Mantle a ledge | Jump toward it with Space while holding movement toward it; automatic grab/pull-up; press Space again in the air for a manual grab |
| Interact | E |
| Drop | G |
| Primary action | Left mouse button (while carrying: throw it; S21: a full bucket thrown at the fire wall holds the storm back) |
| Ability 1 | Right mouse button or Q |
| Ability 2 | F |
| Launch a friend (S21) | Space while carrying a villager |
| Chicken hat (S21) | Right mouse button or Q while carrying a chicken (again to take it off) |
| Harbour cannon (S21) | E on the cannon to climb in; a second villager presses E to fire it where they face |
| Whisper / shout (S21) | Hold Alt to whisper (short range), hold T to shout (long range) while talking |
| Mage extras (S21) | 1 Ember Ears · 2 Disguise · 3 Fire rune · 4 Flare · 5 Creepy broadcast (the HUD shows which are ready) |
| Dead: switch view (S21) | H switches between seagull and overhead (if the host allows both) |
| Boat parts (S21) | E picks up a part crate; carry it to the mooring with the beacon. When the boat docks, stand on the mooring to escape |
| Bucket (S21) | Carry a bucket into the sea, onto a mooring or to a well to fill it, then throw it (left mouse) at the fire wall |
| Tub (S21b) | Same as a bucket, but a full tub is slow alone: a second villager walking right next to you makes it fast |
| Fish-slap ring (S21, lobby) | Left mouse button inside the rope ring on the quay slaps the player in front of you |
| Ledge catch (S21) | Falling just short of a ledge while holding movement toward it pulls you up (host setting "Rooftop planks") |
| Seagull (S21) | WASD fly · mouse look · Space up · Ctrl/C down · Shift fast · LMB squawk · E grab/drop a chicken · RMB poop on the Mage |
| Push to talk | V |
| Scoreboard | Tab |
| Debug overlay | F3 |
| Menu | Escape |

The stamina bar is at the lower right during play, including **Explore Town**. A full bar lasts about 5½ seconds of sprinting; a jump uses a small amount. Walking or resting on the ground refills it after a short delay. If the bar runs dry, you can still run at normal speed and sprint again once it reaches a quarter full.

## How to mantle

1. Find a ledge with a flat, clear top about **1.2–2 metres above your starting feet**.
2. Face the ledge and move toward it (usually hold **W**).
3. Tap **Space** close to the wall and keep holding **W** into it during the jump.
4. When the controller detects the edge within reach, it automatically pulls you onto the top.

For a manual grab, release Space after jumping and press it again near the ledge; you can face the wall without holding movement. Manual grabs reach up to one metre above your airborne feet. Holding Space does not repeat a grab. Sprint is optional. Release crouch first. You must have room for your standing body above the ledge and a clear pull-up path. A tall wall, low overhead ceiling, or walking into a wall without jumping will not trigger a mantle.

**Ledge catch (S21, host setting "Rooftop planks"):** if you jump short of a roof edge and start falling, keep holding
movement toward the wall: a ledge 0.35–1 m above your feet pulls you up by itself. It still counts as your one pull-up.

You get one pull-up per jump. There is no hanging, shimmying, ladder climbing, or repeated wall scaling. For longer gaps, build speed with Shift + W before jumping; takeoff momentum carries through the air.
