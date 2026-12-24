class_name TickSmoother
extends RefCounted
## Smooth picture between physics ticks. Owner: S25. Local visuals only, never gameplay.
## Bodies move 60 times a second; a faster screen draws the same position two or three times and then jumps.
## The owner of a body calls `tick(point)` at the end of each physics tick; every drawn frame asks `offset()`: how far
## to shift the picture back so it glides from the previous tick's point to the newest one (at most one tick behind).
## Public API: `tick(point)`, `offset()`, `reset()`.
## NET: local only.

const SNAP_DISTANCE := 1.5 # metres in one tick: a teleport, shown at once

var _from := Vector3.INF
var _to := Vector3.INF


## Physics: the body's (or camera's) world position after this tick.
func tick(point: Vector3) -> void:
	_from = _to if _to.is_finite() and _to.distance_to(point) < SNAP_DISTANCE else point
	_to = point


## Drawn frame: world-space shift for the picture right now.
func offset() -> Vector3:
	if not _to.is_finite():
		return Vector3.ZERO
	return (_from - _to) * (1.0 - clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0))


## Forget the last points, so the next one shows at once.
func reset() -> void:
	_from = Vector3.INF
	_to = Vector3.INF
