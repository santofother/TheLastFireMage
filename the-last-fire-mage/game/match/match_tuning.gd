class_name MatchTuning
extends Tuning
## Match durations and lobby minimum. Owner: S04. Loaded on all peers by MatchManager.
## Public API: exported seconds/player counts. CLI override section: match.

## TUNE: seconds of the old role-reveal screen. 0 (S17 default) = no screen: ROLE_REVEAL is only a round-reset
## pulse and HEAD_START begins in the same server tick (villagers move at once, the mage is blinded at once).
@export var role_reveal_time := 0.0
## TUNE: seconds villagers hide while the mage is blind and frozen.
@export var head_start_time := 30.0
## TUNE: hunt duration in seconds (card starts at six minutes).
@export var hunt_time := 360.0
## TUNE: seconds to show results before returning to lobby.
@export var results_time := 10.0
## TUNE: lobby minimum; a round always requires at least one mage and one villager.
@export var min_players := 2
## I13 (S21): extra speed for the last villager alive (0.15 = +15 %). Host setting `last_stand_speed` scales it.
@export var last_stand_speed_bonus := 0.15 # TUNE
