class_name MageCombatTuning
extends Tuning
## Tuning for mage. Owner: S09. Instance: `tuning_mage_combat.tres`. `--tune=` section: "mage_combat".
## Defaults are the GDD numbers (mostly guesses, balance in playtests).

@export var knife_damage := 20.0 ## TUNE: hp
@export var knife_cooldown := 0.7 ## TUNE: s
@export var knife_range := 1.6 ## TUNE: m
@export var knife_angle_deg := 60.0 ## TUNE: deg, full cone
@export var ignite_duration := 5.0 ## TUNE: s
@export var ignite_cooldown := 10.0 ## TUNE: s
@export var ignite_damage := 40.0 ## TUNE: hp per ignited swing
# FIX(S14, Codex): Fire Wave comes back faster at each unlocked mage tier.
@export var wave_cooldown := 15.0 ## TUNE: base seconds
@export var wave_cooldown_per_tier := 0.8 ## TUNE: remaining fraction of cooldown per tier
@export var wave_damage := 35.0 ## TUNE: hp against chickens and other targets
@export var wave_player_damage := 45.0 ## TUNE: hp against players
@export var wave_range := 6.0 ## TUNE: m
@export var wave_angle_deg := 60.0 ## TUNE: deg
@export var wave_knockback := 6.0 ## TUNE: m/s impulse

## FIX(S14, Codex): TUNE: Maximum distance to a villager for Locate, in meters.
@export var locator_range := 20.0
## TUNE: Seconds between Locate casts.
@export var locator_cooldown := 10.0
## TUNE: Seconds the Locate markers stay on screen.
@export var locator_show_time := 2.5

@export_group("Mage extras (S21, keys 1-5)")
## TUNE: I05 Ember Ears: seconds between uses.
@export var ember_ears_cooldown := 40.0
## TUNE: I05 Ember Ears: seconds it lasts.
@export var ember_ears_time := 6.0
## TUNE: I05 Ember Ears: multiplier on every distance the Mage hears voices from.
@export var ember_ears_mult := 2.5
## TUNE: I25 creepy broadcast: seconds the Mage's voice reaches everyone (one charge per round).
@export var broadcast_time := 10.0
## TUNE: I23 disguise: seconds between uses.
@export var disguise_cooldown := 45.0
## TUNE: I23 disguise: seconds it lasts (attacking ends it early).
@export var disguise_time := 8.0
## TUNE: I23 disguise: villager model scale while disguised (the Mage stays ~1.4 m tall, a giveaway).
@export var disguise_scale := 1.4
## TUNE: I24 ember mark: seconds a hit villager trails embers.
@export var ember_mark_time := 10.0
## TUNE: I24 ember mark: power tier (as the HUD counts) it unlocks at.
@export var ember_mark_tier := 3
## TUNE: I14 rune: seconds between placing runes.
@export var rune_cooldown := 6.0
## TUNE: I14 rune: most runes one Mage has down (placing another removes the oldest).
@export var rune_max := 2
## TUNE: I14 rune: m from the rune centre that triggers it.
@export var rune_radius := 0.9
## TUNE: I14 rune: m in front of the Mage it is placed.
@export var rune_place_distance := 1.5
## TUNE: I14 rune: speed multiplier on the villager who steps on it...
@export var rune_slow := 0.5
## TUNE: ...for this many seconds...
@export var rune_slow_time := 2.5
## TUNE: ...plus this burn damage (hp).
@export var rune_damage := 15.0
## TUNE: I15 flare: seconds between flares.
@export var flare_cooldown := 30.0
## TUNE: I15 flare: m in front of the Mage it bursts.
@export var flare_distance := 6.0
## TUNE: I15 flare: villagers within this many m of the burst glow through walls...
@export var flare_radius := 8.0
## TUNE: ...for this many seconds (on the Mage's screen).
@export var flare_time := 3.0
