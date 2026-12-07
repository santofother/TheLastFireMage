class_name SlapPose
extends SkeletonModifier3D
## A quick procedural right-hand slap on top of whatever clip plays. Owner: funky-physics.
## Added under a villager Skeleton3D by FunkyAbilities. NET: visuals only, every peer.
## Public API: `play()`.

const DURATION := 0.34 # TUNE: s for wind-up, swing and recovery
const WIND_DIR := Vector3(-1.0, 0.45, -0.5) # skeleton space (+Z = facing): out to the right, a bit back
const HIT_DIR := Vector3(0.35, 0.35, 1.0) # forward and across the body

var _t := -1.0


func play() -> void:
	_t = 0.0
	active = true


func _process_modification_with_delta(delta: float) -> void:
	if _t < 0.0:
		active = false
		return
	_t += delta
	if _t >= DURATION:
		_t = -1.0
		return
	var sk := get_skeleton()
	var upper := sk.find_bone("upper_arm.R")
	var fore := sk.find_bone("forearm.R")
	if upper < 0 or fore < 0:
		return
	var u := _t / DURATION
	var weight := smoothstep(0.0, 0.3, u) * (1.0 - smoothstep(0.65, 1.0, u))
	var desired := WIND_DIR.normalized().slerp(HIT_DIR.normalized(), smoothstep(0.3, 0.62, u))
	var pose := sk.get_bone_global_pose(upper)
	var current := sk.get_bone_global_pose(fore).origin - pose.origin
	if current.length() < 0.001:
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(current.normalized(), desired), weight)
	sk.set_bone_global_pose(upper, Transform3D(Basis(turn) * pose.basis, pose.origin))
