class_name PhysicsProp
extends RigidBody3D
## Kickable physics toy: barrel, crate or beach ball. Owner: funky-physics. Group `funky_prop`.
## Placed by LobbyWorld; works anywhere. Builds its own shape and look from `kind`.
## NET: the server simulates; clients freeze the body (kinematic) and ease toward the synced `net_xform`
## (child "Sync", 20 Hz, authority 1). Players push it by asking the server (FunkyManager.request_kick);
## props never collide with player capsules themselves (mask: world, props, furniture), so a laggy
## capsule can't launch them. Fast props knock villagers over (FunkyManager._bowl_players).
## Public API: `kind`, `push(impulse, at)` (server), `reset_home()` (server), `reach()`, `kick_mass()`,
## `is_active()`, `net_xform` (synced).

const PROPS_LAYER := 16 # CONTRACT: physics layer 5 "props"
const MASK := 1 | 16 | 256 # world, props, furniture
const LOOKS := {
	&"barrel": "res://game/map/props/third_party/quaternius_fantasy_props/Barrel.gltf",
	&"crate": "res://game/map/props/third_party/quaternius_fantasy_props/Crate_Wooden.gltf",
}

## &"barrel", &"crate" or &"ball".
@export var kind: StringName = &"crate"
## Synced pose: position xyz + quaternion xyzw.
var net_xform := PackedFloat32Array()
var home := Transform3D.IDENTITY
## NET: server. Who pushed it last and when (the kicker isn't bowled over by their own kick).
var last_pusher_id := 0
var last_push_msec := 0

var _radius := 0.4


func _ready() -> void:
	add_to_group(&"funky_prop")
	home = global_transform
	collision_layer = PROPS_LAYER
	collision_mask = MASK
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	continuous_cd = true
	_build()
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_interval = 0.05
	sync.delta_interval = 0.05
	var config := SceneReplicationConfig.new()
	config.add_property(^".:net_xform")
	config.property_set_spawn(^".:net_xform", true)
	config.property_set_replication_mode(^".:net_xform", SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE) # FIX(S24, Claude): resting props send nothing
	sync.replication_config = config
	add_child(sync)
	net_xform = _pack()
	# WHY: a prop at rest sends nothing, so make sure a late joiner gets its pose (ARCHITECTURE, RPC and sync rules).
	NetworkManager.player_registered.connect(func(id: int, _n: String) -> void:
		if id != 1 and Net.is_server(self) and Net.is_online(self):
			_rpc_pose.rpc_id(id, net_xform))


## NET: server. Adds `impulse` (N s) at world point `at`.
func push(impulse: Vector3, at: Vector3) -> void:
	if not Net.is_server(self) or not impulse.is_finite():
		return
	sleeping = false
	apply_impulse(impulse, at - global_position)


## NET: server. Back to where the level placed it, at rest.
func reset_home() -> void:
	if not Net.is_server(self):
		return
	global_transform = home
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	net_xform = _pack()


## Rough size (m) for reach checks.
func reach() -> float:
	return _radius * 1.6


## Mass used to turn "metres per second into it" into an impulse.
func kick_mass() -> float:
	return mass


func is_active() -> bool:
	return is_inside_tree() and can_process() and is_visible_in_tree()


func _physics_process(delta: float) -> void:
	var server := Net.is_server(self)
	if freeze == server:
		freeze = not server
	if server:
		if global_position.y < home.origin.y - 6.0 or not global_position.is_finite():
			reset_home()
		net_xform = _pack()
	elif net_xform.size() == 7:
		var target := Vector3(net_xform[0], net_xform[1], net_xform[2])
		var q := Quaternion(net_xform[3], net_xform[4], net_xform[5], net_xform[6]).normalized()
		var w := 1.0 - exp(-18.0 * delta)
		if global_position.distance_to(target) > 4.0:
			w = 1.0
		global_transform = Transform3D(Basis(global_basis.get_rotation_quaternion().slerp(q, w)),
			global_position.lerp(target, w))


@rpc("authority", "call_remote", "reliable")
func _rpc_pose(pose: PackedFloat32Array) -> void:
	net_xform = pose


func _pack() -> PackedFloat32Array:
	var q := global_basis.get_rotation_quaternion()
	var p := global_position
	return PackedFloat32Array([p.x, p.y, p.z, q.x, q.y, q.z, q.w])


func _build() -> void:
	var shape := CollisionShape3D.new()
	var mat := PhysicsMaterial.new()
	var size := Vector3.ONE
	match kind:
		&"barrel":
			var c := CylinderShape3D.new()
			c.radius = 0.27
			c.height = 0.7
			shape.shape = c
			mass = 6.0
			mat.friction = 0.7
			mat.bounce = 0.2
			_radius = 0.38
			size = Vector3(0.54, 0.7, 0.54)
		&"ball":
			var s := SphereShape3D.new()
			s.radius = 0.38
			shape.shape = s
			mass = 0.35
			mat.friction = 0.6
			mat.bounce = 0.75
			linear_damp = 0.15
			angular_damp = 0.4
			_radius = 0.38
		_:
			var b := BoxShape3D.new()
			b.size = Vector3(0.55, 0.55, 0.55)
			shape.shape = b
			mass = 4.0
			mat.friction = 0.8
			mat.bounce = 0.1
			_radius = 0.4
			size = b.size
	physics_material_override = mat
	add_child(shape)
	if kind == &"ball":
		add_child(_ball_mesh(0.38))
	elif LOOKS.has(kind):
		var look := (load(LOOKS[kind]) as PackedScene).instantiate() as Node3D
		add_child(look)
		_fit(look, size)


# Scales and centres an imported model into a box of `size` around the body's origin.
static func _fit(look: Node3D, size: Vector3) -> void:
	var box := AABB()
	var first := true
	for node in look.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var b := (look.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb() if look.is_inside_tree() \
			else mi.transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first or box.size.y <= 0.0:
		return
	var s := minf(size.y / box.size.y, minf(size.x / maxf(box.size.x, 0.01), size.z / maxf(box.size.z, 0.01)))
	look.scale = Vector3.ONE * s
	look.position = -box.get_center() * s


static func _ball_mesh(radius: float) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	var shader := Shader.new()
	shader.code = """shader_type spatial;
void fragment() {
	float band = floor(fract(UV.x * 3.0) * 2.0);
	vec3 a = vec3(0.95, 0.25, 0.2);
	vec3 b = vec3(1.0, 0.95, 0.85);
	vec3 c = vec3(0.2, 0.55, 0.95);
	ALBEDO = (UV.y < 0.08 || UV.y > 0.92) ? b : mix(band > 0.5 ? a : c, b, step(0.5, fract(UV.x * 6.0)));
	ROUGHNESS = 0.4;
}"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	return mi
