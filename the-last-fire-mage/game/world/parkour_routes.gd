class_name ParkourRoutes
extends Node3D
## Parkour v2 (S21): rooftop planks across streets and step-ups (awning or crate stairs) from the street onto
## roofs, placed only where they don't block the map's own routes. Owner: S21. Node `ParkourRoutes` in `game/map/town.tscn` (group `parkour_routes`), log `[World]`.
## Every piece was found by a roof probe and crossed by a bot (`game/world/tests/parkour_test.gd` re-checks them
## on the shipped map). Setting `parkour_routes` (World tab) shows/hides them and also turns on the ledge catch in
## `player.gd` (falling short of a ledge with movement held pulls you up). No climbing: every step-up is a normal
## 1.2–2 m mantle.
## Public API: `routes_on() -> bool`, `pieces() -> Array[StaticBody3D]`, consts `PLANKS`, `STEPS`.
## NET: none. Every peer builds the same pieces and follows the synced setting (polled twice a second).

## [roof edge A, roof edge B]: a plank runs from just behind A to just past B (probed 2026-12-07).
## WHY so few: the map already has ~20 designed rooftop routes (groups `map_traversal`, `map_walk_link`, lanes,
## doors, stairs; checked by map_test). A probe kept only pieces 1.2 m clear of every one of those paths and 3.2 m
## clear of their headroom; the other candidates blocked a lane, a gate or an eaves/flower-box jump.
const PLANKS := [
	[Vector3(-8.00, 13.23, -39.50), Vector3(-11.00, 12.90, -39.50)],
]
## Step-ups against a facade: `wall` = foot of the wall at street level, `normal` points out into the street,
## `roof` = roof height reached. `awning` = one canvas step (with a front valance to grab), `crates` = two-step stair.
## (No awning spot survived the route check; the `awning` kind stays for future spots.)
const STEPS := [
	{"wall": Vector3(21.00, 9.29, -39.00), "normal": Vector3(0.0, 0.0, 1.0), "roof": 13.96, "kind": &"crates"},
]
const PLANK_WIDTH := 0.8 # TUNE: narrow enough to feel risky
const PLANK_OVERLAP := 0.35 # metres the plank rests on each roof
const AWNING_DEPTH := 1.2
const CRATE_DEPTH := 2.0 # lower crate; the upper one is half as deep
const POLL := 0.5

var _pieces: Array[StaticBody3D] = []
var _on := true
var _poll_left := 0.0


func _ready() -> void:
	add_to_group(&"parkour_routes")
	var wood := _material(Color(0.52, 0.36, 0.22))
	var canvas := _material(Color(0.78, 0.25, 0.2))
	var crate := _material(Color(0.6, 0.45, 0.28))
	for pair: Array in PLANKS:
		_add_plank(pair[0], pair[1], wood)
	for step: Dictionary in STEPS:
		_add_step(step, canvas, crate)
	_apply(GameSettings.enabled(&"parkour_routes"), true)


func _process(delta: float) -> void:
	_poll_left -= delta
	if _poll_left <= 0.0:
		_poll_left = POLL
		_apply(GameSettings.enabled(&"parkour_routes"))


## True when the planks and step-ups are out (setting `parkour_routes`).
func routes_on() -> bool:
	return _on


## Every collision body this node built (planks, awning slab + valance, crates).
func pieces() -> Array[StaticBody3D]:
	return _pieces


## Start point on a street facing the wall for step `step` (tests and bots).
static func step_start(step: Dictionary) -> Vector3:
	var depth := AWNING_DEPTH if step["kind"] == &"awning" else CRATE_DEPTH
	return (step["wall"] as Vector3) + (step["normal"] as Vector3) * (depth + 0.8) + Vector3.UP * 0.1


func _apply(on: bool, force := false) -> void:
	if on == _on and not force:
		return
	_on = on
	visible = on
	for body in _pieces:
		body.collision_layer = 1 if on else 0
	print("[World] parkour routes %s (%d pieces)" % ["on" if on else "off", _pieces.size()])


func _add_plank(a: Vector3, b: Vector3, mat: Material) -> void:
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var pa := a - dir * PLANK_OVERLAP
	var pb := b + dir * PLANK_OVERLAP
	var basis := Basis.looking_at((pb - pa).normalized(), Vector3.UP)
	_add_box(Vector3(PLANK_WIDTH, 0.12, pa.distance_to(pb)), Transform3D(basis, (pa + pb) * 0.5 + Vector3.DOWN * 0.02), mat)


func _add_step(step: Dictionary, canvas: Material, crate: Material) -> void:
	var wall: Vector3 = step["wall"]
	var normal: Vector3 = (step["normal"] as Vector3).normalized()
	var rise: float = float(step["roof"]) - wall.y
	var basis := Basis.looking_at(-normal, Vector3.UP)
	if step["kind"] == &"awning":
		var top := maxf(1.8, rise * 0.5)
		_add_box(Vector3(2.4, 0.15, AWNING_DEPTH), Transform3D(basis, wall + normal * 0.62 + Vector3.UP * (top - 0.075)), canvas)
		# WHY: a thin slab has no face at mantle-probe height; the hanging valance gives the jump something to grab.
		_add_box(Vector3(2.4, 0.7, 0.08), Transform3D(basis, wall + normal * 1.18 + Vector3.UP * (top - 0.35)), canvas)
	else:
		var t1 := rise / 3.0
		var t2 := rise * 2.0 / 3.0
		_add_box(Vector3(1.8, t1, CRATE_DEPTH), Transform3D(basis, wall + normal * (CRATE_DEPTH * 0.5 + 0.02) + Vector3.UP * (t1 * 0.5)), crate)
		_add_box(Vector3(1.8, t2 - t1, CRATE_DEPTH * 0.5), Transform3D(basis, wall + normal * (CRATE_DEPTH * 0.25 + 0.02) + Vector3.UP * ((t1 + t2) * 0.5)), crate)


func _add_box(size: Vector3, xf: Transform3D, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.name = "Piece%d" % _pieces.size()
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)
	body.transform = xf
	_pieces.append(body)


func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m
