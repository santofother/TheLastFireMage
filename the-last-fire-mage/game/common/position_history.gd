class_name PositionHistory
extends RefCounted
## Short memory of where nodes were, so the server can check a hit against what the attacker saw. Owner: S24.
## NET: server only. Public API: `record(node, pos)` once per physics tick, `position_ago(node, seconds, fallback)`,
## `prune()`.

const KEEP := 0.5 # s of history per node
const TELEPORT := 3.0 # m between two ticks that is a teleport, never blended

var _tracks := {} # instance id -> Array of [time, position], oldest first


## Stores where `node` is now.
func record(node: Node, pos: Vector3, now := _now()) -> void:
	var track: Array = _tracks.get_or_add(node.get_instance_id(), [])
	track.append([now, pos])
	while track.size() > 2 and float(track[1][0]) < now - KEEP:
		track.pop_front()


## Where `node` was `seconds` ago (blended between ticks), or `fallback` if it isn't tracked.
## Stops at a teleport or at the oldest entry instead of guessing.
func position_ago(node: Node, seconds: float, fallback: Vector3, now := _now()) -> Vector3:
	var track: Array = _tracks.get(node.get_instance_id(), [])
	if track.is_empty():
		return fallback
	var t := now - maxf(0.0, seconds)
	for i in range(track.size() - 1, 0, -1):
		var newer: Array = track[i]
		var older: Array = track[i - 1]
		if t >= float(newer[0]) or (newer[1] as Vector3).distance_to(older[1]) > TELEPORT:
			return newer[1]
		if t >= float(older[0]):
			var span := maxf(float(newer[0]) - float(older[0]), 0.0001)
			return (older[1] as Vector3).lerp(newer[1], (t - float(older[0])) / span)
	return track[0][1]


## Forgets nodes that stopped being recorded.
func prune(now := _now()) -> void:
	for id in _tracks.keys():
		var track: Array = _tracks[id]
		if float(track[track.size() - 1][0]) < now - KEEP:
			_tracks.erase(id)


static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0
