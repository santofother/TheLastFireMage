class_name HideMuffle
extends Node
## I06 hiding muffles your voice (S21). Owner: S21. Child of InteractManager on every peer.
## A living player who is crouched under cover (something solid within `COVER_HEIGHT` above their head: a table,
## bed, cart, stair or low roof) counts as hiding; every peer then plays that player's voice through the `muffle`
## preset (low-pass, -6 dB: still audible, so panicking in a hiding spot can give you away).
## Public API: `is_hiding(player) -> bool`, `muffled` (peer ids muffled on this peer right now).
## NET: local only; reads the synced crouch state and positions. Setting `hide_muffle`.

const COVER_HEIGHT := 1.0 # TUNE: m above a crouched head that still counts as cover
const CHECK_EVERY := 0.25

## Peer ids whose voice this peer currently muffles.
var muffled := {}
var _clock := 0.0


func _process(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = CHECK_EVERY
	var on := GameSettings.enabled(&"hide_muffle")
	for node in Players.all():
		var p := node as Player
		var hide := on and is_hiding(p)
		if hide != muffled.has(p.peer_id):
			if hide:
				muffled[p.peer_id] = true
			else:
				muffled.erase(p.peer_id)
			VoiceManager.set_speaker_effect(p.peer_id, &"muffle", 1.0 if hide else 0.0)
	for id in muffled.keys():
		if Players.get_player(id) == null:
			muffled.erase(id)


## True when `p` is alive, crouched and has cover right above the head.
func is_hiding(p: Player) -> bool:
	if p == null or not p.is_alive or not p.is_crouching or not p.is_inside_tree():
		return false
	var head := p.global_position + Vector3.UP * (p.tuning.crouch_height if p.tuning else 0.9)
	var q := PhysicsRayQueryParameters3D.create(head, head + Vector3.UP * COVER_HEIGHT, 1 | 256)
	return not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
