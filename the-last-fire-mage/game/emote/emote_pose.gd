class_name EmotePose
extends SkeletonModifier3D
## Procedural emote animation layered on top of whatever clip plays. Owner: S20.
## Emotes adds one under the visible Skeleton3D (villager or mage rig) and keeps it last among the modifiers.
## NET: every peer, visuals only. Emotes says what to play; this stops itself on death, flop or carry.
##
## Public API: `play(id)`, `stop()` (fade out), `emote` (EmoteDefs.Id or -1), `time` (s into it),
## `weight` (0..1 blend), `legs_weight` (leg part; fades out while the player moves), `tongue` (Blep, or null).
#
# WHY: the villager and mage rigs differ in size and bone roll, so poses are written in "body space"
# (x = the character's right, y = up, z = its front, lengths in arm lengths) and applied by aiming bones and
# two-bone IK toward body landmarks. That looks the same on both rigs and every villager skin.

const BLEND_IN := 0.18 # TUNE: s
const BLEND_OUT := 0.25 # TUNE: s
const LEGS_FADE_SPEED := Vector2(0.4, 1.5) # TUNE: m/s where the leg part starts / finishes fading out
const CURL_MAX := 1.45 # TUNE: radians a finger bends for a full fist
const CURL_SIGN := 1.0 # Which way fingers close on the left hand (the right hand mirrors it).
const MOUTH_UP := 0.15 # TUNE: mouth height above the head bone, in arm lengths
const TONGUE_COLOR := Color(0.93, 0.36, 0.45)

## Emote playing (EmoteDefs.Id) or -1.
var emote := -1
## Seconds since the emote started.
var time := 0.0
## Overall blend (0..1).
var weight := 0.0
## Leg/hip blend (0..1); lower than `weight` while the player is moving.
var legs_weight := 0.0
## The Blep tongue (BoneAttachment3D on the head), built on first use.
var tongue: Node3D

var _end := 0.0
var _player: Player
var _sk: Skeleton3D
var _mesh_key := 0
var _b := {} # bone name -> index
var _right := Vector3.LEFT
var _up := Vector3.UP
var _fwd := Vector3.BACK
var _arm := 0.27 # skeleton units, shoulder to wrist
var _leg := 0.31 # skeleton units, hip to ankle
var _face := 0.12 # head bone to the face surface along _fwd
var _head_half := 0.12 # head (with hair/hood) half width
var _speed := 0.0
var _last_pos := Vector3.INF
var _tongue_pivot: Node3D


## Starts emote `id` from its first frame.
func play(id: int) -> void:
	emote = id
	time = 0.0
	_end = EmoteDefs.duration(id)
	active = true


## Fades the current emote out.
func stop() -> void:
	if emote >= 0:
		_end = minf(_end, time + BLEND_OUT)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if emote < 0 or sk == null:
		_finish()
		return
	if _player == null:
		_player = _find_player()
	if _player != null and (not _player.is_alive or _player.health.is_downed or _player.is_flopping \
			or _player.carried_by_id != 0):
		_finish()
		return
	time += delta
	if time >= _end:
		_finish()
		return
	if sk != _sk or _mesh_key != _meshes_key(sk): # WHY: a skin swap replaces the meshes, so re-measure the head
		_measure(sk)
	_track_speed(delta)
	weight = smoothstep(0.0, BLEND_IN, time) * smoothstep(0.0, BLEND_OUT, _end - time)
	var airborne := _player != null and _player.is_airborne
	legs_weight = 0.0 if airborne else weight * (1.0 - smoothstep(LEGS_FADE_SPEED.x, LEGS_FADE_SPEED.y, _speed))
	match emote:
		EmoteDefs.Id.WAVE: _wave(time, weight)
		EmoteDefs.Id.THUMBS_UP: _thumbs_up(time, weight)
		EmoteDefs.Id.BLEP: _blep(time, weight)
		EmoteDefs.Id.FACEPALM: _facepalm(time, weight)
		EmoteDefs.Id.MERCY: _mercy(time, weight, legs_weight)
		EmoteDefs.Id.CHICKEN_DANCE: _chicken(time, weight, legs_weight)
		EmoteDefs.Id.SEA_JIG: _jig(time, weight, legs_weight)
		EmoteDefs.Id.JUMPING_JACKS: _jacks(time, weight, legs_weight)
	_update_tongue()


func _finish() -> void:
	emote = -1
	weight = 0.0
	legs_weight = 0.0
	active = false
	_last_pos = Vector3.INF
	if _tongue_pivot != null and is_instance_valid(_tongue_pivot):
		_tongue_pivot.visible = false


# ------------------------------------------------------------------ the emotes

func _wave(t: float, w: float) -> void:
	_turn(_bi("head"), _roll_axis(), 0.12 * sin(t * 2.4) * w)
	_turn(_bi("chest"), _roll_axis(), -0.06 * w)
	var swing := sin(t * TAU * 1.5)
	_aim_arm(1.0, Vector3(0.6, 0.75, 0.2), Vector3(0.2 + 0.45 * swing, 1.0, 0.15), w)
	_hand(1.0, _vs(1.0, 0.1 + 0.3 * swing, 1.0, 0.1), _vs(1.0, -1.0, 0.0, 0.0), w)
	_curl(1.0, -0.1, 0.0, t, w)


func _thumbs_up(t: float, w: float) -> void:
	var pump := maxf(0.0, sin(t * TAU * 1.3)) * smoothstep(0.2, 0.5, t)
	_turn(_bi("head"), _pitch_axis(), -0.12 * pump * w)
	_turn(_bi("head"), _roll_axis(), -0.15 * w)
	_aim_arm(1.0, Vector3(0.6, -0.3, 0.55), Vector3(0.05, 0.9 + 0.2 * pump, 0.3), w)
	_hand(1.0, _vs(1.0, -0.35, 0.05, 0.95), _up, w)
	_curl(1.0, 1.0, 0.0, t, w)
	_aim(_bi("thumb.R"), -1, _up + _fwd * 0.1, w)
	_grow(_bi("thumb.R"), 1.0 + 0.35 * w) # WHY: a cartoon-big thumb reads from across the square


func _blep(t: float, w: float) -> void:
	_turn(_bi("head"), _roll_axis(), 0.22 * sin(t * TAU * 1.6) * w)
	_turn(_bi("head"), _pitch_axis(), -0.1 * w)
	for s in [1.0, -1.0]:
		var temple := _head_point(_vs(s, _head_half + 0.12 * _arm, 0.35 * _arm, 0.05 * _arm))
		_reach(s, temple, _vs(s, 1.0, -0.6, -0.2), w)
		var side := "R" if s > 0.0 else "L"
		_hand(s, _vs(s, 0.25, 1.0, 0.15), _vs(s, -1.0, 0.0, 0.0), w)
		_curl(s, 0.15, 0.45, t, w)
		_aim(_bi("thumb.%s" % side), -1, _vs(s, -0.6, 0.2, 0.0), w)


func _facepalm(t: float, w: float) -> void:
	var shake := sin(maxf(0.0, t - 0.7) * TAU * 0.9) * smoothstep(0.6, 0.9, t)
	_turn(_bi("chest"), _pitch_axis(), 0.12 * w)
	_turn(_bi("head"), _pitch_axis(), 0.35 * w)
	_turn(_bi("head"), _yaw_axis(), 0.2 * shake * w)
	var face := _head_point(_v(0.05 * _arm, MOUTH_UP * _arm, _face + 0.12 * _arm))
	_reach(1.0, face, _vs(1.0, 0.7, -1.0, 0.1), w)
	_hand(1.0, _head_dir(_v(-0.2, 1.0, -0.4)), _vs(1.0, 1.0, 0.0, 0.0), w)
	_curl(1.0, 0.15, 0.0, t, w)


func _mercy(t: float, w: float, lw: float) -> void:
	var feet := _feet()
	var tremble := sin(t * 55.0) * 0.012 * _leg
	_lift(_up * (-0.22 * _leg) * lw + _right * tremble * w)
	_turn(_bi("spine"), _pitch_axis(), 0.22 * w)
	_legs(feet, Vector3.ZERO, Vector3.ZERO, lw)
	_turn(_bi("head"), _pitch_axis(), 0.15 * w)
	_turn(_bi("head"), _yaw_axis(), -0.4 * w)
	_turn(_bi("head"), _roll_axis(), sin(t * 31.0) * 0.05 * w)
	for s in [1.0, -1.0]:
		var hand := _head_point(_vs(s, _head_half + 0.2 * _arm, 0.55 * _arm, 0.3 * _face + 0.25 * _arm))
		_reach(s, hand + _right * tremble, _vs(s, 1.0, -0.8, 0.0), w)
		var side := "R" if s > 0.0 else "L"
		_hand(s, _vs(s, 0.25, 1.0, 0.1), _vs(s, -1.0, 0.0, 0.0), w)
		_curl(s, -0.15, 0.0, t, w)


func _chicken(t: float, w: float, lw: float) -> void:
	var beat := sin(t * TAU * 2.0)
	var feet := _feet()
	_lift(_up * (-(0.07 + 0.05 * (0.5 + 0.5 * beat)) * _leg) * lw)
	_turn(_bi("chest"), _yaw_axis(), 0.14 * sin(t * TAU) * w)
	_legs(feet, Vector3.ZERO, Vector3.ZERO, lw)
	_turn(_bi("neck"), _pitch_axis(), 0.25 * beat * w)
	_turn(_bi("head"), _pitch_axis(), 0.15 * beat * w)
	for s in [1.0, -1.0]:
		var side := "R" if s > 0.0 else "L"
		var armpit := _pos(_bi("upper_arm.%s" % side)) + _vs(s, -0.15, -0.2, 0.3) * _arm
		_reach(s, armpit, _vs(s, 1.0, 0.7 * beat, -0.5), w)
		_curl(s, 1.0, 0.0, t, w)


func _jig(t: float, w: float, lw: float) -> void:
	var beat := t / 0.5
	var kick_side := 1.0 if int(beat) % 2 == 0 else -1.0
	var arc := sin(fposmod(beat, 1.0) * PI)
	var feet := _feet()
	_lift(_up * (0.06 * _leg * arc) * lw)
	_turn(_bi("spine"), _roll_axis(), 0.1 * arc * kick_side * w)
	var kick := _vs(kick_side, 0.15, 0.35 * arc, 0.6 * arc) * _leg
	_legs(feet, kick if kick_side > 0.0 else Vector3.ZERO, kick if kick_side < 0.0 else Vector3.ZERO, lw)
	_turn(_bi("head"), _pitch_axis(), 0.12 * arc * w)
	_turn(_bi("head"), _roll_axis(), -0.12 * arc * kick_side * w)
	for s in [1.0, -1.0]:
		var side := "R" if s > 0.0 else "L"
		var hip := _pos(_bi("thigh.%s" % side)) + _vs(s, 0.4, 0.2, -0.05) * _arm
		_reach(s, hip, _vs(s, 1.0, 0.3, -0.7), w)
		_curl(s, 0.8, 0.0, t, w)


func _jacks(t: float, w: float, lw: float) -> void:
	var cycle := t * TAU / 0.9
	var open := 0.5 - 0.5 * cos(cycle)
	var hop := absf(sin(cycle)) * 0.12 * _leg
	var feet := _feet()
	_lift(_up * hop * lw)
	var spread := 0.45 * _leg * open
	_legs(feet, _right * spread + _up * hop, -_right * spread + _up * hop, lw)
	_turn(_bi("head"), _pitch_axis(), -0.08 * open * w)
	var a := lerpf(-1.2, 1.3, open)
	for s in [1.0, -1.0]:
		_aim_arm(s, Vector3(cos(a), sin(a), 0.08), Vector3(cos(a + 0.3 * open), sin(a + 0.3 * open), 0.08), w)
		_curl(s, -0.1, 0.0, t, w)


# ------------------------------------------------------------------ tongue

func _update_tongue() -> void:
	var out := 0.0
	if emote == EmoteDefs.Id.BLEP:
		out = smoothstep(0.15, 0.35, time) * smoothstep(0.0, 0.2, _end - time)
	if out <= 0.0:
		if _tongue_pivot != null and is_instance_valid(_tongue_pivot):
			_tongue_pivot.visible = false
		return
	_ensure_tongue()
	_tongue_pivot.visible = true
	_tongue_pivot.scale = Vector3(1.0, 1.0 + 0.15 * sin(time * TAU * 4.0), 1.0) * out


func _ensure_tongue() -> void:
	if tongue != null and is_instance_valid(tongue) and tongue.get_parent() == _sk:
		return
	var head := _bi("head")
	var attach := BoneAttachment3D.new()
	attach.name = &"EmoteTongue"
	_sk.add_child(attach)
	attach.bone_name = _sk.get_bone_name(head)
	var rest := _sk.get_bone_global_rest(head)
	var dir := (_fwd * 0.7 - _up * 0.7).normalized()
	var z := _right.cross(dir).normalized()
	var x := dir.cross(z).normalized()
	var mouth := rest.origin + _up * MOUTH_UP * _arm + _fwd * (_face - 0.02 * _arm)
	_tongue_pivot = Node3D.new()
	attach.add_child(_tongue_pivot)
	_tongue_pivot.transform = rest.affine_inverse() * Transform3D(Basis(x, dir, z), mouth)
	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.07 * _arm
	capsule.height = 0.32 * _arm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = TONGUE_COLOR
	mat.roughness = 0.45
	capsule.material = mat
	mesh.mesh = capsule
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.scale = Vector3(1.4, 1.0, 0.45) # WHY: a flat tongue reads better than a round sausage
	mesh.position = Vector3(0.0, capsule.height * 0.3, 0.0)
	_tongue_pivot.add_child(mesh)
	_tongue_pivot.visible = false
	tongue = attach


# ------------------------------------------------------------------ body-space helpers

# Body space (x right, y up, z front) to skeleton space. Not normalized.
func _v(x: float, y: float, z: float) -> Vector3:
	return _right * x + _up * y + _fwd * z


# Same, mirrored for a side: s = 1 for the right side, -1 for the left.
func _vs(s: float, x: float, y: float, z: float) -> Vector3:
	return _v(s * x, y, z)


# Positive leans the top of the bone forward.
func _pitch_axis() -> Vector3:
	return _up.cross(_fwd).normalized()


# Positive tilts the top of the bone toward the character's right.
func _roll_axis() -> Vector3:
	return _up.cross(_right).normalized()


# Positive turns the bone to face the character's right.
func _yaw_axis() -> Vector3:
	return _fwd.cross(_right).normalized()


func _bi(bone_name: String) -> int:
	return _b.get(bone_name, -1)


func _pos(bone: int) -> Vector3:
	return _sk.get_bone_global_pose(bone).origin if bone >= 0 else Vector3.ZERO


# A point given relative to the head at rest (skeleton units), moved along with the head's current pose.
func _head_point(offset: Vector3) -> Vector3:
	var head := _bi("head")
	var pose := _sk.get_bone_global_pose(head)
	return pose.origin + _head_turn(head, pose) * offset


# A direction given in rest body space, turned along with the head.
func _head_dir(dir: Vector3) -> Vector3:
	var head := _bi("head")
	return _head_turn(head, _sk.get_bone_global_pose(head)) * dir


func _head_turn(head: int, pose: Transform3D) -> Basis:
	return pose.basis.orthonormalized() * _sk.get_bone_global_rest(head).basis.orthonormalized().inverse()


# Rotates `bone` (and so its children) about a skeleton-space axis.
func _turn(bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0 or absf(angle) < 0.00001:
		return
	var pose := _sk.get_bone_global_pose(bone)
	_sk.set_bone_global_pose(bone, Transform3D(Basis(axis, angle) * pose.basis, pose.origin))


# Turns `bone` so it points along `dir` (toward `child`, or along its own +Y for leaf bones), blended by w.
func _aim(bone: int, child: int, dir: Vector3, w: float) -> void:
	if bone < 0 or w <= 0.001 or dir.length_squared() < 0.0000001:
		return
	var pose := _sk.get_bone_global_pose(bone)
	var cur := (_sk.get_bone_global_pose(child).origin - pose.origin) if child >= 0 else pose.basis.y
	if cur.length_squared() < 0.0000001:
		return
	var turn := Quaternion.IDENTITY.slerp(Quaternion(cur.normalized(), dir.normalized()), w)
	_sk.set_bone_global_pose(bone, Transform3D(Basis(turn) * pose.basis, pose.origin))


# Points the upper arm and forearm of side s along body-space directions written for the right arm.
func _aim_arm(s: float, upper: Vector3, fore: Vector3, w: float) -> void:
	var side := "R" if s > 0.0 else "L"
	_aim(_bi("upper_arm.%s" % side), _bi("forearm.%s" % side), _vs(s, upper.x, upper.y, upper.z), w)
	_aim(_bi("forearm.%s" % side), _bi("hand.%s" % side), _vs(s, fore.x, fore.y, fore.z), w)


# Points the hand of side s along `point` and rolls it so the index knuckle faces `index_side`
# (skeleton space). Palm forward with fingers up = index toward the body's middle.
func _hand(s: float, point: Vector3, index_side: Vector3, w: float) -> void:
	var side := "R" if s > 0.0 else "L"
	var hand := _bi("hand.%s" % side)
	var tip := _bi("finger_1.%s" % side)
	var k0 := _bi("finger_0.%s" % side)
	var k3 := _bi("finger_3.%s" % side)
	_aim(hand, tip, point, w)
	if hand < 0 or tip < 0 or k0 < 0 or k3 < 0 or w <= 0.001:
		return
	var axis := (_pos(tip) - _pos(hand)).normalized()
	var cur := _pos(k0) - _pos(k3)
	cur -= axis * cur.dot(axis)
	var want := index_side - axis * index_side.dot(axis)
	if cur.length_squared() < 0.0000001 or want.length_squared() < 0.0000001:
		return
	_turn(hand, axis, cur.normalized().signed_angle_to(want.normalized(), axis) * w)


func _grow(bone: int, factor: float) -> void:
	if bone >= 0:
		_sk.set_bone_pose_scale(bone, _sk.get_bone_pose_scale(bone) * factor)


# Two-bone IK: puts the wrist of side s at `target`, elbow toward `pole` (skeleton space).
func _reach(s: float, target: Vector3, pole: Vector3, w: float) -> void:
	var side := "R" if s > 0.0 else "L"
	_two_bone(_bi("upper_arm.%s" % side), _bi("forearm.%s" % side), _bi("hand.%s" % side), target, pole, w)


func _two_bone(a: int, b: int, c: int, target: Vector3, pole: Vector3, w: float) -> void:
	if a < 0 or b < 0 or c < 0 or w <= 0.001:
		return
	var root := _pos(a)
	var l1 := _rest_len(a, b)
	var l2 := _rest_len(b, c)
	var to := target - root
	if to.length_squared() < 0.0000001:
		return
	var d := clampf(to.length(), absf(l1 - l2) + 0.0001, l1 + l2 - 0.0001)
	var dir := to.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var bend := pole - dir * pole.dot(dir)
	if bend.length_squared() < 0.0000001:
		bend = dir.cross(_right)
	var mid := root + dir * x + bend.normalized() * h
	_aim(a, b, mid - root, w)
	_aim(b, c, root + dir * d - _pos(b), w)


func _rest_len(a: int, b: int) -> float:
	return _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)


# Hand curl for side s: 1 = fist, 0 = as animated, < 0 = splayed. `waggle` wiggles each finger in turn.
func _curl(s: float, amount: float, waggle: float, t: float, w: float) -> void:
	var side := "R" if s > 0.0 else "L"
	var k1 := _bi("finger_1.%s" % side)
	var k3 := _bi("finger_3.%s" % side)
	if k1 < 0 or k3 < 0:
		return
	var axis := _pos(k3) - _pos(k1)
	if axis.length_squared() < 0.0000001:
		return
	axis = axis.normalized() * (-s) * CURL_SIGN
	for i in 4:
		var bend := amount + waggle * (0.5 + 0.5 * sin(t * TAU * 3.0 + i * 0.9))
		_turn(_bi("finger_%d.%s" % [i, side]), axis, bend * CURL_MAX * w)


# Ankle positions before any change this frame, so feet stay planted when the hips move.
func _feet() -> Array[Transform3D]:
	return [_sk.get_bone_global_pose(maxi(_bi("foot.R"), 0)), _sk.get_bone_global_pose(maxi(_bi("foot.L"), 0))]


# Moves the hips (and the whole body above the root) by a skeleton-space offset.
func _lift(offset: Vector3) -> void:
	var pelvis := _bi("pelvis")
	if pelvis < 0 or offset.length_squared() < 0.0000000001:
		return
	var pose := _sk.get_bone_global_pose(pelvis)
	_sk.set_bone_global_pose(pelvis, Transform3D(pose.basis, pose.origin + offset))


# Puts each ankle back at its pre-lift position plus an offset, knees forward, foot angle kept.
func _legs(feet: Array[Transform3D], offset_r: Vector3, offset_l: Vector3, w: float) -> void:
	if w <= 0.001:
		return
	for i in 2:
		var side := "R" if i == 0 else "L"
		var foot := _bi("foot.%s" % side)
		if foot < 0:
			continue
		var target: Vector3 = feet[i].origin + (offset_r if i == 0 else offset_l)
		_two_bone(_bi("thigh.%s" % side), _bi("shin.%s" % side), foot, target, _fwd, w)
		var now := _sk.get_bone_global_pose(foot)
		var keep := now.basis.get_rotation_quaternion().slerp(feet[i].basis.get_rotation_quaternion(), w)
		_sk.set_bone_global_pose(foot, Transform3D(Basis(keep), now.origin))


func _track_speed(delta: float) -> void:
	if _player == null or delta <= 0.0:
		return
	var p := _player.global_position
	if _last_pos != Vector3.INF:
		var planar := Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length() / delta
		_speed = lerpf(_speed, minf(planar, 20.0), 1.0 - exp(-10.0 * delta))
	else:
		_speed = 0.0
	_last_pos = p


func _find_player() -> Player:
	var node := get_parent()
	while node != null and not node is Player:
		node = node.get_parent()
	return node as Player


# ------------------------------------------------------------------ measuring the rig

func _meshes_key(sk: Skeleton3D) -> int:
	for c in sk.get_children():
		if c is MeshInstance3D:
			return c.get_instance_id()
	return 0


func _measure(sk: Skeleton3D) -> void:
	_sk = sk
	_mesh_key = _meshes_key(sk)
	_b.clear()
	for i in sk.get_bone_count():
		_b[sk.get_bone_name(i)] = i
	var across := _rest_origin("upper_arm.R") - _rest_origin("upper_arm.L")
	across.y = 0.0
	_right = across.normalized() if across.length_squared() > 0.000001 else Vector3.LEFT
	var toe := _rest_origin("toe.L") - _rest_origin("foot.L")
	toe -= _up * toe.dot(_up) + _right * toe.dot(_right)
	_fwd = toe.normalized() if toe.length_squared() > 0.000001 else _right.cross(_up).normalized()
	if _bi("hand.R") >= 0:
		_arm = _rest_len(_bi("upper_arm.R"), _bi("forearm.R")) + _rest_len(_bi("forearm.R"), _bi("hand.R"))
	if _bi("foot.R") >= 0:
		_leg = _rest_len(_bi("thigh.R"), _bi("shin.R")) + _rest_len(_bi("shin.R"), _bi("foot.R"))
	_probe_head()


func _rest_origin(bone_name: String) -> Vector3:
	var i := _bi(bone_name)
	return _sk.get_bone_global_rest(i).origin if i >= 0 else Vector3.ZERO


# Finds the face surface (front of the head at mouth height) and the head's half width from the body
# meshes in their rest pose, so hands and tongue land on the real head of whatever skin is worn.
func _probe_head() -> void:
	var head := _rest_origin("head")
	var face := 0.0
	var half := 0.0
	for c in _sk.get_children():
		var mi := c as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.visible:
			continue
		for s in mi.mesh.get_surface_count():
			var verts: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v in verts:
				var r := mi.transform * v - head
				var up := r.dot(_up)
				var side := r.dot(_right)
				var front := r.dot(_fwd)
				if absf(side) < 0.08 * _arm and absf(up - MOUTH_UP * _arm) < 0.1 * _arm:
					face = maxf(face, front)
				if up > 0.2 * _arm and up < 0.5 * _arm and absf(front) < 0.25 * _arm:
					half = maxf(half, absf(side))
	_face = face if face > 0.0 else 0.45 * _arm
	_head_half = half if half > 0.0 else 0.45 * _arm
