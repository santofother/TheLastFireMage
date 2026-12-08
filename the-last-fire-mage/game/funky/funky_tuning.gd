class_name FunkyTuning
extends Tuning
## Tuning for grab/throw, flop (ragdoll), slap, slips, bounces and kickable props. Owner: funky-physics.
## Instance: `tuning_funky.tres`. `--tune=` section: "funky".

@export_group("Carry and throw")
@export var carry_speed_villager := 0.75 ## TUNE: carrier speed while holding a villager
@export var carry_speed_mage := 0.6 ## TUNE: carrier speed while holding a stunned mage
@export var mage_carry_speed := 0.9 ## TUNE: the mage's speed while holding a villager
@export var carry_lift := 0.32 ## TUNE: m the held body's hips sit above the carrier's hand socket
@export var throw_speed := 8.0 ## TUNE: m/s along the aim when a player is thrown
@export var throw_lift := 6.5 ## TUNE: m/s extra upward so throws arc (aim up 30 deg ~ 5.5 m high: roof height)
@export var mage_throw_bonus := 1.25 ## TUNE: the mage throws villagers this much harder
@export var struggle_presses := 7 ## TUNE: Jump presses a held villager needs to wriggle free
@export var escape_hop := 4.0 ## TUNE: m/s upward when a held player wriggles free

@export_group("Flop (ragdoll)")
@export var self_flop_min := 0.6 ## TUNE: s before a voluntary flop can get back up
@export var flung_flop := 0.5 ## TUNE: s spent lying down after a thrown player lands
@export var flop_friction := 14.0 ## TUNE: m/s^2 a flopped body slows down sliding on the floor
@export var hit_flop_speed := 5.0 ## TUNE: m/s a flying body needs to knock another player over
@export var hit_flop := 1.2 ## TUNE: s the knocked-over player flops
@export var hit_push := 0.6 ## TUNE: share of the flyer's speed passed to the player it hits
@export var hit_mage_stun := 1.0 ## TUNE: s stun when a thrown body hits the mage (counterplay rules apply)

@export_group("Slap")
@export var slap_range := 1.7 ## TUNE: m reach of a slap
@export var slap_cooldown := 1.1 ## TUNE: s between slaps
@export var slap_push := 4.5 ## TUNE: m/s sideways shove on a slapped villager
@export var slap_lift := 2.5 ## TUNE: m/s upward on a slapped villager
@export var slap_flop := 1.0 ## TUNE: s a slapped villager flops
@export var slap_mage_push := 3.0 ## TUNE: m/s shove on a slapped mage (no flop: the mage shrugs it off)
@export var slap_prop := 5.0 ## TUNE: impulse on a slapped prop (N s)

@export_group("Toys")
@export var bounce_speed := 11.0 ## TUNE: m/s upward from a trampoline or bouncy awning
@export var slip_speed := 2.5 ## TUNE: m/s a player must be running to slip on a fish
@export var slip_flop := 1.1 ## TUNE: s on your back after slipping
@export var kick_scale := 0.6 ## TUNE: impulse per (m/s into the prop) when a player runs into a prop
@export var flung_kick_scale := 2.5 ## TUNE: same, for a flying body
@export var max_kick := 40.0 ## TUNE: largest impulse the server accepts from one kick
@export var bowl_speed := 4.5 ## TUNE: m/s a rolling prop needs to knock a villager over
@export var bowl_flop := 0.9 ## TUNE: s a bowled villager flops

@export_group("Launch and cannon (S21)")
@export var launch_up := 13.0 ## TUNE: m/s upward when you launch the villager you carry (I16; ~8 m high)
@export var launch_forward := 3.0 ## TUNE: m/s forward on a friend launch
@export var launch_cooldown := 2.0 ## TUNE: s between launches by the same carrier
@export var cannon_speed := 22.0 ## TUNE: m/s muzzle speed of the harbour cannon (I20)
@export var cannon_pitch_deg := 35.0 ## TUNE: degrees the cannon aims above the gunner's facing
@export var cannon_cooldown := 30.0 ## TUNE: s before the cannon can be loaded again
@export var cannon_max_wait := 15.0 ## TUNE: s a loaded villager waits for a gunner before climbing out
@export var cannon_flop := 0.8 ## TUNE: s the cannonball lies on the floor after landing
