class_name EmoteDefs
extends RefCounted
## The emote list. Owner: S20. Order = wheel slices, clockwise from the top.
## Public API: enum `Id`, `COUNT`, `label(id)`, `duration(id)`, `is_full_body(id)`, `is_valid(id)`.
## Upper-body emotes keep playing while you walk; full-body ones stop when you move (see Emotes).

enum Id { WAVE, THUMBS_UP, BLEP, FACEPALM, MERCY, CHICKEN_DANCE, SEA_JIG, JUMPING_JACKS }

# TUNE: durations in seconds.
const _DATA := [
	{label = "Wave", duration = 2.4, full_body = false},
	{label = "Thumbs Up", duration = 1.8, full_body = false},
	{label = "Blep", duration = 2.6, full_body = false},
	{label = "Facepalm", duration = 2.4, full_body = false},
	{label = "Mercy!", duration = 3.0, full_body = true},
	{label = "Chicken Dance", duration = 4.0, full_body = true},
	{label = "Sea Jig", duration = 4.0, full_body = true},
	{label = "Jumping Jacks", duration = 3.6, full_body = true},
]
const COUNT := 8


## Wheel text for `id`.
static func label(id: int) -> String:
	return _DATA[id].label if is_valid(id) else ""


## Seconds the emote plays before it ends on its own.
static func duration(id: int) -> float:
	return _DATA[id].duration if is_valid(id) else 0.0


## True when the emote moves the legs, so walking cancels it.
static func is_full_body(id: int) -> bool:
	return is_valid(id) and _DATA[id].full_body


static func is_valid(id: int) -> bool:
	return id >= 0 and id < COUNT
