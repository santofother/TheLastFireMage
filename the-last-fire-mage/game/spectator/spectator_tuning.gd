class_name SpectatorTuning
extends Tuning
## Tuning for spectator. Owner: S11. Instance: `tuning_spectator.tres`. `--tune=` section: "spectator".
## Defaults are the GDD numbers (mostly guesses, balance in playtests).

@export var vision_radius := 11.0 ## TUNE: m of map visible under the ghost
@export var fog_edge := 5.0 ## TUNE: m width of the fog fade at the radius
@export var camera_height := 24.0 ## TUNE: m, glass layer height: ~5 m above the tallest town structure (~19 m)
@export var move_speed := 7.0 ## TUNE: m/s (sprint doubles it). Was 15: too fast to follow the action
@export var camera_distance := 7.0 ## TUNE: m behind the ghost
@export var mouse_sensitivity := 0.0025
@export var ping_interval := 15.0 ## TUNE: s between pings that mark every living player for dead spectators
@export var ping_duration := 4.0 ## TUNE: s each ping stays on screen

@export_group("Seagull (S21, I07)")
@export var gull_speed := 9.0 ## TUNE: m/s seagull flight
@export var gull_fast_speed := 16.0 ## TUNE: m/s with Shift
@export var gull_min_height := -1.5 ## TUNE: m lowest a seagull can fly (just above the sea)
@export var gull_max_height := 45.0 ## TUNE: m highest
@export var gull_grab_radius := 2.0 ## TUNE: m reach for grabbing a chicken (E)
@export var gull_poop_radius := 2.5 ## TUNE: m sideways a poop can miss the Mage by
@export var gull_poop_height := 25.0 ## TUNE: m highest a seagull can poop from
@export var gull_poop_stun := 1.0 ## TUNE: s stun on the Mage (counterplay rules apply)
@export var gull_poop_blur := 2.0 ## TUNE: s the Mage's screen is splattered
@export var poop_cooldown := 20.0 ## TUNE: s between poops (setting `seagull_poop_cooldown` scales it)
@export var squawk_cooldown := 0.8 ## TUNE: s between squawks
