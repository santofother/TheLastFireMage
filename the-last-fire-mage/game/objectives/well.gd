class_name Well
extends Node3D
## A town well (S21b, I02): a water source for the bucket brigade and the home of one big tub. Owner: S21b.
## Placed in `game/map/town.tscn` (`Wells`). Builds its own low-poly look and collision (stone ring + posts on
## the world layer) so the map scene stays text; S22 can swap the look for art. Joins group `well`, which
## `ObjectiveManager.server_bucket_fill` treats as water and `ObjectiveManager` uses to place tubs.
## A plain Marker3D in group `well` (with `metadata/tub_offset`) works too: the Cistern landmark is one.
## Public API: `tub_offset` (where the round's tub is spawned, local to the well).
## NET: every peer builds the same static prop; nothing is synced.

## Where this well's tub appears each round (local offset, on the ground next to the well).
@export var tub_offset := Vector3(1.5, 0.0, 0.0)

const RING_RADIUS := 0.8
const RING_HEIGHT := 0.85
const POST_HEIGHT := 2.1


func _ready() -> void:
	add_to_group(&"well")
	set_meta(&"tub_offset", tub_offset)
	var stone := _mat(Color(0.6, 0.57, 0.52))
	var wood := _mat(Color(0.45, 0.31, 0.2))
	var ring := CylinderMesh.new()
	ring.top_radius = RING_RADIUS - 0.04
	ring.bottom_radius = RING_RADIUS
	ring.height = RING_HEIGHT
	ring.radial_segments = 10
	ring.rings = 1
	_add_mesh(ring, Vector3(0, RING_HEIGHT / 2.0, 0), stone)
	var water := CylinderMesh.new()
	water.top_radius = RING_RADIUS - 0.14
	water.bottom_radius = RING_RADIUS - 0.14
	water.height = 0.02
	water.radial_segments = 10
	_add_mesh(water, Vector3(0, RING_HEIGHT - 0.12, 0), _mat(Color(0.12, 0.25, 0.32)))
	for side in [-1.0, 1.0]:
		var post := BoxMesh.new()
		post.size = Vector3(0.12, POST_HEIGHT - RING_HEIGHT, 0.12)
		_add_mesh(post, Vector3(side * (RING_RADIUS - 0.08), (POST_HEIGHT + RING_HEIGHT) / 2.0, 0), wood)
		var slab := BoxMesh.new()
		slab.size = Vector3(1.9, 0.07, 0.75)
		var mi := _add_mesh(slab, Vector3(0, POST_HEIGHT + 0.17, side * 0.3), _mat(Color(0.55, 0.27, 0.2)))
		mi.rotation.x = side * deg_to_rad(28.0)
	var beam := BoxMesh.new()
	beam.size = Vector3(RING_RADIUS * 2.0, 0.1, 0.1)
	_add_mesh(beam, Vector3(0, POST_HEIGHT - 0.1, 0), wood)
	var pail := CylinderMesh.new()
	pail.top_radius = 0.13
	pail.bottom_radius = 0.1
	pail.height = 0.22
	pail.radial_segments = 8
	_add_mesh(pail, Vector3(0.15, 1.35, 0), _mat(Color(0.35, 0.55, 0.85)))
	var rope := BoxMesh.new()
	rope.size = Vector3(0.02, POST_HEIGHT - 0.15 - 1.46, 0.02)
	_add_mesh(rope, Vector3(0.15, (POST_HEIGHT - 0.15 + 1.46) / 2.0, 0), _mat(Color(0.7, 0.62, 0.45)))
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = 1 # CONTRACT: world layer, like the map's own walls
	body.collision_mask = 0
	var shape := CylinderShape3D.new()
	shape.radius = RING_RADIUS
	shape.height = RING_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = RING_HEIGHT / 2.0
	body.add_child(col)
	for side in [-1.0, 1.0]:
		var box := BoxShape3D.new()
		box.size = Vector3(0.14, POST_HEIGHT - RING_HEIGHT, 0.14)
		var pc := CollisionShape3D.new()
		pc.shape = box
		pc.position = Vector3(side * (RING_RADIUS - 0.08), (POST_HEIGHT + RING_HEIGHT) / 2.0, 0)
		body.add_child(pc)
	add_child(body)


func _add_mesh(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.material_override = mat
	add_child(mi)
	return mi


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m
