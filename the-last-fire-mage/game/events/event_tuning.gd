class_name EventTuning
extends Tuning
## I10 world event numbers. Owner: S21. Loaded on all peers, used by the server.
## Instance: tuning_events.tres. CLI overrides: --tune=events.<property>=<value>.

## TUNE: the event starts when the HUNT clock shows this many seconds left (180 = 3:00).
@export var event_time_left := 180.0
## TUNE: seconds of warning (kill feed) before it starts.
@export var warning_time := 10.0
## TUNE: high tide: seconds the sea stays up.
@export var tide_time := 40.0
## TUNE: high tide: water height (m, world y). The sea is at -2.15; the quay and lowest streets are just above 0.
@export var tide_height := 0.45
## TUNE: high tide: speed multiplier for anyone standing in the flood.
@export var tide_slow := 0.6
## TUNE: fog bank: seconds of thick fog.
@export var fog_time := 45.0
## TUNE: festival fireworks: seconds every villager glows.
@export var firework_time := 2.0
