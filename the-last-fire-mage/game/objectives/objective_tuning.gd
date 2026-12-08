class_name ObjectiveTuning
extends Tuning
## Escape boat (I01) and bucket brigade (I02) numbers. Owner: S21. Loaded on all peers, used by the server.
## Instance: tuning_objectives.tres. CLI overrides: --tune=objectives.<property>=<value>.

## TUNE: carry speed while holding a boat part.
@export var part_carry_speed := 0.85
## TUNE: m from a mooring marker where a carried part is delivered (automatic).
@export var deliver_radius := 4.0
## TUNE: seconds from calling the boat to it mooring (villagers see the spot during this time).
@export var boat_arrive_time := 15.0
## TUNE: seconds the boat waits at the mooring before it sails with whoever is aboard.
@export var boat_board_time := 45.0
## TUNE: m from the boat's mooring a villager must stand in when it sails.
@export var boat_board_radius := 4.5
## TUNE: score bonus for escaping on the boat (on top of full survival).
@export var escape_points := 100
## TUNE: m from a water source (mooring, well) where a carried bucket fills.
@export var bucket_fill_radius := 4.5
## TUNE: carry speed while holding a full bucket.
@export var full_bucket_speed := 0.75
## TUNE: seconds one full bucket holds the storm back (FirestormTuning.max_delay_per_stage caps a stage).
@export var bucket_delay := 5.0
## TUNE: m from the storm edge (either side) a full bucket must land to count.
@export var bucket_edge_distance := 5.0
## TUNE(S21b): a full tub splashes for this many buckets (still capped per ring).
@export var tub_delay_mult := 2.0
## TUNE(S21b): carry speed with an empty tub.
@export var tub_empty_speed := 0.85
## TUNE(S21b): carry speed with a full tub and nobody helping.
@export var tub_alone_speed := 0.45
## TUNE(S21b): carry speed with a full tub while another villager walks alongside.
@export var tub_team_speed := 0.85
## TUNE(S21b): m from the carrier another villager counts as helping with the tub.
@export var tub_help_radius := 2.5
