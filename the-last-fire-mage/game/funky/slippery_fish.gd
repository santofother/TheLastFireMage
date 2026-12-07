class_name SlipperyFish
extends Area3D
## A fish lying on the docks. Run over it and your feet fly out from under you (flop). Owner: funky-physics.
## Builds its own small mesh. Layer 7 "triggers", mask players.
## NET: each owning peer checks its own players (movement is owner-authoritative) and flips the fish
## locally; other peers see the player flop (synced) but not the fish flip.
## Public API: signal `slipped(player)` (owner peer).

signal slipped(player: Node)

var _flip := 0.0
var _visual: Node3D
var _last := {} # player instance id -> msec


func _ready() -> void:
	collision_layer = 64
	collision_mask = 2
	monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 0.3, 0.35)
	shape.shape = box
	shape.position.y = 0.15
	add_child(shape)
	_visual = _fish_mesh()
	add_child(_visual)


func _physics_process(delta: float) -> void:
	var funky := GameEvents.system(&"funky") as FunkyManager
	var now := Time.get_ticks_msec()
	for body in get_overlapping_bodies():
		var p := body as Player
		if p == null or p.is_flopping or p.carried_by_id != 0 or not p.is_alive:
			continue
		if now - int(_last.get(p.get_instance_id(), 0)) < 1500:
			continue
		if not p.is_multiplayer_authority():
			continue
		var planar := Vector3(p.velocity.x, 0.0, p.velocity.z)
		var need := funky.tuning.slip_speed if funky else 2.5
		if planar.length() < need or not p.can_control() or not p.is_on_floor():
			continue
		_last[p.get_instance_id()] = now
		_flip = 1.0
		Sfx.play_3d(&"land_soft", global_position, &"SFX", 0.0, 0.0, 1.8)
		p.funk.begin_flop(funky.tuning.slip_flop if funky else 1.1, planar * 0.5 + Vector3.UP * 4.0)
		slipped.emit(p)
	if _visual:
		_flip = move_toward(_flip, 0.0, delta * 1.5)
		_visual.position.y = sin(_flip * PI) * 0.5
		_visual.rotation.z = _flip * TAU * 1.5


static func _fish_mesh() -> Node3D:
	var root := Node3D.new()
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("7fa7b8")
	skin.metallic = 0.4
	skin.roughness = 0.3
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	body.mesh = sphere
	body.material_override = skin
	body.scale = Vector3(0.42, 0.14, 0.18)
	body.position.y = 0.07
	root.add_child(body)
	var tail := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.18, 0.16, 0.03)
	tail.mesh = prism
	tail.material_override = skin
	tail.position = Vector3(-0.25, 0.07, 0.0)
	tail.rotation.z = PI / 2.0
	root.add_child(tail)
	var eye := MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.022
	dot.height = 0.044
	eye.mesh = dot
	var black := StandardMaterial3D.new()
	black.albedo_color = Color.BLACK
	eye.material_override = black
	eye.position = Vector3(0.14, 0.1, 0.06)
	root.add_child(eye)
	return root
