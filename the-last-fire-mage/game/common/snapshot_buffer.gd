class_name SnapshotBuffer
extends RefCounted
## Smooth motion for things another peer simulates (loose chickens, seagulls). Owner: S24.
## Feed it timestamped positions as they arrive; `sample()` returns the pose DELAY seconds in the past, blended
## between the two surrounding snapshots, so 20 Hz updates look continuous. Same idea as Player's own buffer.
## Public API: `push(t, pos, yaw)`, `sample() -> bool` then `position` / `yaw`, `newest_position()`, `is_empty()`,
## `clear()`, `drop_older_than(seconds)`. Runs on the receiving peer only; sends nothing.

const DELAY := 0.1 # TUNE: s behind the newest data (2 send intervals)
const MAX_EXTRAPOLATE := 0.1 # TUNE: s of guessed movement when data is late
const SNAP_DISTANCE := 4.0 # m between two snapshots that counts as a teleport

## Result of the last successful `sample()`.
var position := Vector3.ZERO
## Result of the last successful `sample()`.
var yaw := 0.0
var _snaps: Array = [] # [sender time, position, yaw, local arrival time], oldest first
var _offset := INF


## Adds a received snapshot. `t` = the sender's clock in seconds. Duplicates and late ones are ignored.
func push(t: float, pos: Vector3, new_yaw: float) -> void:
	var now := _now()
	var off := now - t
	# Min-filtered: follows the fastest delivery, drifts up slowly if the route gets slower.
	_offset = off if off < _offset else _offset + (off - _offset) * 0.02
	if not _snaps.is_empty():
		var last: Array = _snaps[_snaps.size() - 1]
		if t <= float(last[0]):
			return
		if pos.distance_to(last[1]) > SNAP_DISTANCE:
			_snaps.clear()
	_snaps.append([t, pos, new_yaw, now])
	if _snaps.size() > 32:
		_snaps.pop_front()


## Computes `position` and `yaw` for this moment. False when nothing has arrived yet.
func sample() -> bool:
	if _snaps.is_empty():
		return false
	var rt := _now() - _offset - DELAY
	while _snaps.size() > 2 and float(_snaps[1][0]) <= rt:
		_snaps.pop_front()
	var a: Array = _snaps[0]
	position = a[1]
	yaw = a[2]
	if _snaps.size() == 1 or rt <= float(a[0]):
		return true
	var b: Array = _snaps[1]
	var span := maxf(float(b[0]) - float(a[0]), 0.001)
	var w := (rt - float(a[0])) / span
	if w > 1.0:
		w = 1.0 + minf(rt - float(b[0]), MAX_EXTRAPOLATE) / span
	position = (a[1] as Vector3).lerp(b[1], w)
	yaw = lerp_angle(a[2], b[2], clampf(w, 0.0, 1.0))
	return true


## Newest received position (no smoothing delay). Only valid when not `is_empty()`.
func newest_position() -> Vector3:
	return _snaps[_snaps.size() - 1][1]


func is_empty() -> bool:
	return _snaps.is_empty()


func clear() -> void:
	_snaps.clear()


## Forgets snapshots that arrived more than `seconds` ago (used while something is carried).
func drop_older_than(seconds: float) -> void:
	var limit := _now() - seconds
	while not _snaps.is_empty() and float(_snaps[0][3]) < limit:
		_snaps.pop_front()


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0
