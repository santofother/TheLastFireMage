class_name RagdollRig
extends SkeletonModifier3D
## Cosmetic ragdoll for the villager and mage rigs: floppy rigid-body limbs that drive the skeleton.
## Owner: funky-physics. Created by PlayerFunk under a Skeleton3D (added last so it wins over the clips).
## NET: every peer runs its own copy, visuals only. The hips are pulled toward a target the caller sets
## every physics tick (the player's capsule), so all peers see the body in the same place; only the
## flailing differs. Bodies are on physics layer 0 (nothing detects them) and only collide with the world
## and furniture, so they never block players, rays or the camera.
## WHY: plain RigidBody3D + ConeTwistJoint3D instead of PhysicalBone3D, so the setup is the same under
## Jolt and does not depend on the editor's "Create physical skeleton" data (bodies come from bone names).
##
## Public API: `build() -> bool`, `start(velocity)`, `stop()`, `drive(target_hips, delta)`,
## `is_running()`, `hips_position()`, `body_count()`, `max_spread()` (tests), `settle()` / `is_settled()`
## (S21b death ragdoll: freeze a corpse where it lies; it wakes again if its target moves away).

## Bone, bone the capsule reaches to ("" = sphere above it), radius (m, for a 1 m villager), mass (kg).
const PARTS := [
	["pelvis", "spine", 0.1, 3.0],
	["spine", "chest", 0.1, 2.0],
	["chest", "neck", 0.11, 3.0],
	["head", "", 0.13, 1.5],
	["upper_arm.L", "forearm.L", 0.04, 0.6],
	["forearm.L", "hand.L", 0.035, 0.5],
	["upper_arm.R", "forearm.R", 0.04, 0.6],
	["forearm.R", "hand.R", 0.035, 0.5],
	["thigh.L", "shin.L", 0.055, 1.0],
	["shin.L", "foot.L", 0.045, 0.8],
	["thigh.R", "shin.R", 0.055, 1.0],
	["shin.R", "foot.R", 0.045, 0.8],
]
const WORLD_MASK := 1 | 256 # CONTRACT: physics layers 1 (world) and 9 (furniture)
const VILLAGER_HEAD_HEIGHT := 0.76 # head bone height of the 1 m villager rig; other rigs scale from it
const SWING_DEG := 55.0 # TUNE: how far a limb swings from its build pose
const TWIST_DEG := 25.0 # TUNE
const HIPS_FOLLOW := 14.0 # TUNE: 1/s, how hard the hips chase the target
const BLEND_OUT := 0.22 # TUNE: s to blend back to the animation after a flop
const TELEPORT_DISTANCE := 3.0 # m: further than this the whole body jumps to the target

var _parts: Array[Dictionary] = [] # {bone, body, offset}, parents first
var _running := false
var _blend_left := 0.0
var _built := false
var _hips_target := Vector3.ZERO
var _last_target := Vector3.ZERO
var _settled := false
var _settled_at := Vector3.ZERO
const SETTLE_WAKE := 0.6 # TUNE: m the target must move before a settled corpse simulates again


## Creates the bodies and joints from the current pose. Returns false if the rig lacks the bones.
func build() -> bool:
	if _built:
		return true
	var sk := get_skeleton()
	if sk == null or sk.find_bone("pelvis") < 0 or sk.find_bone("head") < 0:
		return false
	var scale := maxf(0.5, _bone_world(sk, sk.find_bone("head")).origin.y - sk.global_position.y) / VILLAGER_HEAD_HEIGHT
	var by_bone := {}
	for spec: Array in PARTS:
		var bone := sk.find_bone(spec[0])
		if bone < 0:
			continue
		var start := _bone_world(sk, bone)
		var end_bone := sk.find_bone(spec[1]) if spec[1] != "" else -1
		var radius: float = spec[2] * scale
		var a := start.origin
		var b: Vector3
		if end_bone >= 0:
			b = _bone_world(sk, end_bone).origin
		else: # head: a ball sitting on top of the neck
			var up := (a - _bone_world(sk, sk.get_bone_parent(bone)).origin).normalized()
			b = a + (up if up.is_finite() and not up.is_zero_approx() else Vector3.UP) * radius * 1.6
		var length := maxf(a.distance_to(b), 0.01)
		var body := RigidBody3D.new()
		body.name = "Rag_" + String(spec[0]).replace(".", "_")
		body.top_level = true
		body.collision_layer = 0
		body.collision_mask = 0
		body.mass = spec[3]
		body.linear_damp = 0.15
		body.angular_damp = 2.5
		body.can_sleep = false
		body.freeze = true
		body.physics_material_override = _material()
		var shape := CollisionShape3D.new()
		if end_bone >= 0:
			var capsule := CapsuleShape3D.new()
			capsule.radius = radius
			capsule.height = maxf(length + radius * 2.0, radius * 2.01)
			shape.shape = capsule
		else:
			var sphere := SphereShape3D.new()
			sphere.radius = radius
			shape.shape = sphere
		body.add_child(shape)
		var t := Transform3D(_basis_along((b - a) / length), (a + b) * 0.5 if end_bone >= 0 else b)
		add_child(body)
		body.global_transform = t
		var part := {"bone": bone, "body": body, "offset": t.affine_inverse() * start}
		_parts.append(part)
		by_bone[bone] = part
	for part in _parts:
		var parent := sk.get_bone_parent(part.bone)
		while parent >= 0 and not by_bone.has(parent):
			parent = sk.get_bone_parent(parent)
		if parent < 0:
			continue
		var joint := ConeTwistJoint3D.new()
		joint.top_level = true
		add_child(joint)
		var anchor := _bone_world(sk, part.bone).origin
		var dir: Vector3 = (part.body.global_position - anchor)
		joint.global_transform = Transform3D(_basis_x_along(dir.normalized() if dir.length() > 0.001 else Vector3.DOWN), anchor)
		joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(SWING_DEG))
		joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(TWIST_DEG))
		joint.node_a = joint.get_path_to(by_bone[parent].body)
		joint.node_b = joint.get_path_to(part.body)
	_parts.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.bone < y.bone)
	_built = not _parts.is_empty()
	active = false
	return _built


## Goes limp from the current animated pose, all parts moving at `velocity`.
func start(velocity: Vector3) -> void:
	if not build():
		return
	var sk := get_skeleton()
	sk.move_child(self, -1) # WHY: run after every other modifier (pose overlay) so the ragdoll wins.
	for part in _parts:
		var body: RigidBody3D = part.body
		body.global_transform = _orthonormal(_bone_world(sk, part.bone) * (part.offset as Transform3D).affine_inverse())
		body.freeze = false
		body.collision_mask = WORLD_MASK
		body.linear_velocity = velocity
		body.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	_hips_target = hips_position()
	_last_target = _hips_target
	_settled = false
	_running = true
	_blend_left = 0.0
	influence = 1.0
	active = true


## Blends back to the animation, then parks the bodies.
func stop() -> void:
	if _running and _blend_left <= 0.0:
		_blend_left = BLEND_OUT


func is_running() -> bool:
	return _running


## Freezes every body where it is (the pose stays applied). Used for corpses once they stop moving, so a
## dead body costs nothing. `drive()` wakes it if the target moves more than SETTLE_WAKE.
func settle() -> void:
	if not _running or _settled or _parts.is_empty():
		return
	_settled = true
	_settled_at = _last_target
	for part in _parts:
		var body: RigidBody3D = part.body
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO
		body.freeze = true


func is_settled() -> bool:
	return _settled


## Pulls the hips toward `target` (world) this tick. Call every physics tick while running.
func drive(target: Vector3, delta: float) -> void:
	if not _running or _parts.is_empty():
		return
	if _settled:
		if target.distance_to(_settled_at) <= SETTLE_WAKE:
			return
		_settled = false
		for part in _parts:
			(part.body as RigidBody3D).freeze = false
	var hips: RigidBody3D = _parts[0].body
	var shift := target - hips.global_position
	if shift.length() > TELEPORT_DISTANCE:
		for part in _parts:
			(part.body as RigidBody3D).global_position += shift
	var target_vel := (target - _last_target) / maxf(delta, 0.001)
	_last_target = target
	if target_vel.length() > 40.0:
		target_vel = Vector3.ZERO
	hips.linear_velocity = (target - hips.global_position) * HIPS_FOLLOW + target_vel


func hips_position() -> Vector3:
	return (_parts[0].body as RigidBody3D).global_position if not _parts.is_empty() else Vector3.ZERO


func body_count() -> int:
	return _parts.size()


## Largest distance of any part from the hips (tests: the body must not fly apart).
func max_spread() -> float:
	var out := 0.0
	for part in _parts:
		var p := (part.body as RigidBody3D).global_position
		if not p.is_finite():
			return INF
		out = maxf(out, p.distance_to(hips_position()))
	return out


func _process_modification_with_delta(delta: float) -> void:
	if not _running:
		return
	if _blend_left > 0.0:
		_blend_left -= delta
		influence = clampf(_blend_left / BLEND_OUT, 0.0, 1.0)
		if _blend_left <= 0.0:
			_park()
			return
	var sk := get_skeleton()
	var inv := sk.global_transform.affine_inverse()
	for part in _parts:
		var world := (part.body as RigidBody3D).global_transform * (part.offset as Transform3D)
		if world.origin.is_finite():
			sk.set_bone_global_pose(part.bone, inv * world)


func _park() -> void:
	_running = false
	_settled = false
	active = false
	influence = 1.0
	for part in _parts:
		var body: RigidBody3D = part.body
		body.freeze = true
		body.collision_mask = 0
		body.linear_velocity = Vector3.ZERO
		body.angular_velocity = Vector3.ZERO


static func _bone_world(sk: Skeleton3D, bone: int) -> Transform3D:
	return sk.global_transform * sk.get_bone_global_pose(bone)


static func _orthonormal(t: Transform3D) -> Transform3D:
	return Transform3D(t.basis.orthonormalized(), t.origin)


# Basis whose Y axis is `dir` (capsules are Y-up).
static func _basis_along(dir: Vector3) -> Basis:
	var y := dir.normalized() if dir.is_finite() and not dir.is_zero_approx() else Vector3.UP
	var helper := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := helper.cross(y).normalized()
	return Basis(x, y, x.cross(y).normalized())


# Basis whose X axis is `dir` (cone-twist joints twist around X).
static func _basis_x_along(dir: Vector3) -> Basis:
	var b := _basis_along(dir)
	return Basis(b.y, -b.x, b.z)


static var _shared_material: PhysicsMaterial
static func _material() -> PhysicsMaterial:
	if _shared_material == null:
		_shared_material = PhysicsMaterial.new()
		_shared_material.friction = 0.8
		_shared_material.bounce = 0.15
	return _shared_material
