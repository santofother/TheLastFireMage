extends RefCounted
## S22 facade dressing from the concept art: purple town banners, lanterns beside street doors, laundry lines
## across narrow lanes and bougainvillea. Owner: S22. Called by tools/map/generate.gd right after furnish.gd.
## Public API: `run(generator)`. Adds one `ArtDressing` node under Town with batched meshes per district band.
## NET: offline authoring tool; the saved scene is identical on every peer.
# CONTRACT: everything here is mesh only (no collision, no nav, no markers), so it can never change a route.
# WHY: every item is placed only where rays find a flat, outward-facing wall with open air in front, so it never
# hangs over a door, window, shutter or parkour hold.

const WORLD_MASK := 1
const MAT := "res://game/art/town/%s.tres"
## TUNE: chance per house side.
const BANNER_CHANCE := 0.5
const LANTERN_CHANCE := 0.75
const LAUNDRY_CHANCE := 0.55
const BLOOM_CHANCE := 0.35
const LAUNDRY_CLOTHS := [Color(0.95, 0.93, 0.86), Color(0.92, 0.85, 0.68), Color(0.45, 0.18, 0.47),
	Color(0.82, 0.4, 0.25), Color(0.25, 0.55, 0.6), Color(0.55, 0.7, 0.85), Color(0.96, 0.96, 0.94)]
const BLOSSOMS := [Color(0.86, 0.16, 0.55), Color(0.93, 0.27, 0.62), Color(0.76, 0.12, 0.5), Color(0.97, 0.45, 0.72)]
const LEAVES := [Color(0.25, 0.45, 0.18), Color(0.32, 0.52, 0.2), Color(0.2, 0.38, 0.15)]
const IRON := Color(0.16, 0.14, 0.13)
const ROPE := Color(0.82, 0.76, 0.62)
const ROD := Color(0.42, 0.29, 0.18)

var g # The running generate.gd SceneTree (untyped: that script has no class_name).
var space: PhysicsDirectSpaceState3D
var rng := RandomNumberGenerator.new()
var _surfaces: Dictionary = {} # "kind:band" -> SurfaceTool
var _taken: Array[Vector4] = [] # xyz centre + radius of placed items
var _counts := {"banner": 0, "lantern": 0, "laundry": 0, "bloom": 0}
var _fails := {}


## Dresses every house. `generator` is the running generate.gd; its walls must already be in the physics world.
func run(generator: Variant) -> void:
	g = generator
	space = g.root.get_world_3d().direct_space_state
	var names: Array = g._houses.keys()
	names.sort()
	for house_name: String in names:
		var house: Dictionary = g._houses[house_name]
		var levels := int(house.spec[3])
		if levels <= 0:
			continue
		for side in 2:
			rng.seed = hash("%s:%d:s22" % [house_name, side])
			var door := side == (1 if house.east else 0)
			if door and not house_name in g._layout.sealed_doors and rng.randf() < LANTERN_CHANCE:
				_lantern(house, side)
			if levels >= 2 and rng.randf() < BANNER_CHANCE:
				_banner(house, side)
			if levels >= 2 and rng.randf() < LAUNDRY_CHANCE:
				_laundry(house, side)
			if rng.randf() < BLOOM_CHANCE:
				_bloom(house, side)
	_commit()
	print("[Art] Dressed town: %s (rejected spots: %s)" % [str(_counts), str(_fails)])


# --- Placement checks ----------------------------------------------------------------------------

func _out(side: int) -> Vector3:
	return Vector3.RIGHT * (2.0 * side - 1.0)


## A flat outward wall over a rectangle (half sizes along the facade and up), with open air in front.
## Returns {point, normal, along} or {}.
func _flat(house: Dictionary, side: int, z: float, y: float, half_w: float, half_h: float, clear := 1.1) -> Dictionary:
	var band: int = house.band
	# WHY: lanes bend, so judge the wall against the facade's own direction here, not the ±X axis.
	var tangent: Vector3 = (g._facade_point(band, side, z + 0.25, 0.0, y) - g._facade_point(band, side, z - 0.25, 0.0, y))
	tangent = (tangent * Vector3(1, 0, 1)).normalized()
	var out := Vector3.UP.cross(tangent).normalized()
	if out.dot(_out(side)) < 0.0:
		out = -out
	var centre := {}
	for i in 4:
		for j in 5:
			var dz := lerpf(-half_w, half_w, i / 3.0)
			var dy := lerpf(-half_h, half_h, j / 4.0)
			var on: Vector3 = g._facade_point(band, side, z + dz, 0.0, y + dy)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(on + out * 0.9, on - out * 0.12, WORLD_MASK))
			if hit.is_empty():
				_fails.miss = int(_fails.get("miss", 0)) + 1
				return {}
			if (hit.position - on).dot(out) > 0.035:
				_fails.proud = int(_fails.get("proud", 0)) + 1
				return {}
			if (hit.normal as Vector3).dot(out) < 0.9:
				_fails.normal = int(_fails.get("normal", 0)) + 1
				return {}
			if i == 1 and j == 2:
				centre = hit
	var p: Vector3 = centre.position
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(p + out * 0.04, p + out * clear, WORLD_MASK)).is_empty():
		_fails.blocked = int(_fails.get("blocked", 0)) + 1
		return {}
	return {"point": p, "normal": out, "along": Vector3.UP.cross(out).normalized()}


func _free(at: Vector3, radius: float) -> bool:
	for t: Vector4 in _taken:
		if Vector3(t.x, t.y, t.z).distance_to(at) < t.w + radius:
			return false
	return true


func _take(at: Vector3, radius: float) -> void:
	_taken.append(Vector4(at.x, at.y, at.z, radius))


func _candidates(house: Dictionary) -> Array[float]:
	var z0 := float(house.spec[1])
	var z1 := float(house.spec[2])
	var result: Array[float] = []
	for t: float in [0.5, 0.36, 0.64, 0.22, 0.78]:
		result.append(lerpf(z0, z1, t))
	return result


# --- Items ---------------------------------------------------------------------------------------

func _banner(house: Dictionary, side: int) -> void:
	var levels := int(house.spec[3])
	var top: float = house.base + levels * house.spacing - 0.14
	var y := top - 0.95
	for z in _candidates(house):
		var spot := _flat(house, side, z, y, 0.42, 0.72)
		if spot.is_empty() or not _free(spot.point, 0.8):
			continue
		_take(spot.point, 0.8)
		var n: Vector3 = spot.normal
		var a: Vector3 = spot.along
		var hang: Vector3 = spot.point + n * 0.08 + Vector3.UP * 0.66
		var props := _st("props", house.band)
		_box(props, hang + n * 0.02, a * 0.4, Vector3.UP * 0.025, n * 0.025, ROD)
		for s: float in [-1.0, 1.0]:
			_box(props, hang + a * s * 0.42 + n * 0.02, a * 0.035, Vector3.UP * 0.035, n * 0.035, Color(0.85, 0.66, 0.3))
		var cloth := _st("banner", house.band)
		var rows := 4
		for r in rows:
			var v0 := float(r) / rows
			var v1 := float(r + 1) / rows
			var bow0 := sin(v0 * PI * 0.9) * 0.05
			var bow1 := sin(v1 * PI * 0.9) * 0.05
			var p00 := hang - a * 0.32 - Vector3.UP * v0 * 1.36 + n * bow0
			var p10 := hang + a * 0.32 - Vector3.UP * v0 * 1.36 + n * bow0
			var p01 := hang - a * 0.32 - Vector3.UP * v1 * 1.36 + n * bow1
			var p11 := hang + a * 0.32 - Vector3.UP * v1 * 1.36 + n * bow1
			_quad_uv(cloth, [p00, p10, p11, p01], [Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)])
		_counts.banner += 1
		return


func _lantern(house: Dictionary, side: int) -> void:
	var y: float = house.base + 2.08
	for s: float in [1.0, -1.0]:
		var z: float = house.entry_z + s * (g.DOOR / 2.0 + 0.34)
		var spot := _flat(house, side, z, y, 0.12, 0.2, 0.6)
		if spot.is_empty() or not _free(spot.point, 0.35):
			continue
		_take(spot.point, 0.35)
		var n: Vector3 = spot.normal
		var a: Vector3 = spot.along
		var p: Vector3 = spot.point
		var props := _st("props", house.band)
		_box(props, p + n * 0.02, a * 0.07, Vector3.UP * 0.1, n * 0.02, IRON) # wall plate
		_box(props, p + n * 0.17 + Vector3.UP * 0.06, a * 0.02, Vector3.UP * 0.02, n * 0.15, IRON) # arm
		var body := p + n * 0.3 - Vector3.UP * 0.1
		_box(props, body + Vector3.UP * 0.15, a * 0.1, Vector3.UP * 0.025, n * 0.1, IRON) # cap
		_box(props, body + Vector3.UP * 0.2, a * 0.03, Vector3.UP * 0.04, n * 0.03, IRON)
		_box(props, body - Vector3.UP * 0.13, a * 0.085, Vector3.UP * 0.02, n * 0.085, IRON) # base
		for c: Vector3 in [a + n, a - n, -a + n, -a - n]:
			_box(props, body + c * 0.075, a * 0.012, Vector3.UP * 0.13, n * 0.012, IRON)
		_box(_st("glow", house.band), body, a * 0.07, Vector3.UP * 0.12, n * 0.07, Color.WHITE)
		_counts.lantern += 1
		return


func _laundry(house: Dictionary, side: int) -> void:
	# Between the first-floor window heads (1.76 m) and the next floor, well above any head.
	var y: float = house.base + house.spacing + 1.9
	for step in 9:
		var z := lerpf(float(house.spec[1]), float(house.spec[2]), 0.1 + step * 0.1)
		var spot := _flat(house, side, z, y, 0.08, 0.08, 0.3)
		if spot.is_empty():
			continue
		var a_pt: Vector3 = spot.point
		var n: Vector3 = spot.normal
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a_pt + n * 0.05, a_pt + n * 6.5, WORLD_MASK))
		if hit.is_empty() or (hit.normal as Vector3).dot(n) > -0.6:
			_fails.no_far_wall = int(_fails.get("no_far_wall", 0)) + 1
			continue
		var b_pt: Vector3 = hit.position
		var span := a_pt.distance_to(b_pt)
		var mid := (a_pt + b_pt) / 2.0
		if span < 2.2 or not _free(mid, span / 2.0):
			continue
		_take(mid, span / 2.0)
		var props := _st("props", house.band)
		var dir := (b_pt - a_pt) / span
		var side_axis := Vector3.UP.cross(dir).normalized()
		var sag := 0.18 + span * 0.04
		var points: Array[Vector3] = []
		for k in 11:
			var t := k / 10.0
			points.append(a_pt.lerp(b_pt, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t))
		for k in range(1, points.size()):
			_beam(props, points[k - 1], points[k], 0.012, ROPE)
		for end: Vector3 in [a_pt, b_pt]:
			_box(props, end, side_axis * 0.03, Vector3.UP * 0.03, dir * 0.03, IRON) # hooks
		var cloth := _st("cloth", house.band)
		var t := rng.randf_range(0.12, 0.25)
		while t < 0.85:
			var w := rng.randf_range(0.3, 0.6)
			var h := rng.randf_range(0.35, 0.75)
			var t1 := minf(t + w / span, 0.9)
			var p0 := points[0].lerp(points[10], t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
			var p1 := points[0].lerp(points[10], t1) - Vector3.UP * sag * 4.0 * t1 * (1.0 - t1)
			# Pegged on the rope, swinging very slightly out of the lane plane.
			var swing := side_axis * rng.randf_range(-0.06, 0.06)
			_quad_c(cloth, [p0, p1, p1 - Vector3.UP * h + swing, p0 - Vector3.UP * h + swing],
				LAUNDRY_CLOTHS[rng.randi() % LAUNDRY_CLOTHS.size()])
			t = t1 + rng.randf_range(0.04, 0.14)
		_counts.laundry += 1
		return


func _bloom(house: Dictionary, side: int) -> void:
	var z0 := float(house.spec[1])
	var z1 := float(house.spec[2])
	var corner := z0 + 0.7 if rng.randf() < 0.5 else z1 - 0.7
	var top: float = house.base + minf(int(house.spec[3]) * house.spacing - 0.4, 3.6)
	var surface := _st("bloom", house.band)
	var placed := 0
	var y := top
	while y > house.base + 0.5:
		var z := corner + rng.randf_range(-0.35, 0.35)
		var spot := _flat(house, side, z, y, 0.18, 0.18, 0.4)
		if not spot.is_empty() and _free(spot.point, 0.12):
			_cluster(surface, spot, 0.3 + 0.25 * (y - house.base) / maxf(top - house.base, 0.1))
			placed += 1
		y -= rng.randf_range(0.22, 0.34)
	# A crown spreading along the top, the way bougainvillea spills over a wall.
	for k in 4:
		var z := corner + (k - 1.5) * 0.35 * (1.0 if corner < (z0 + z1) / 2.0 else -1.0)
		var spot := _flat(house, side, z, top, 0.18, 0.18, 0.4)
		if not spot.is_empty() and _free(spot.point, 0.12):
			_cluster(surface, spot, 0.6)
			placed += 1
	if placed > 0:
		_take(g._facade_point(house.band, side, corner, 0.0, (top + house.base) / 2.0), 0.4)
		_counts.bloom += 1


func _cluster(surface: SurfaceTool, spot: Dictionary, flower_share: float) -> void:
	var n: Vector3 = spot.normal
	var a: Vector3 = spot.along
	for i in 9:
		var at: Vector3 = spot.point + a * rng.randf_range(-0.2, 0.2) + Vector3.UP * rng.randf_range(-0.18, 0.18) \
			+ n * rng.randf_range(0.03, 0.14)
		var flower := rng.randf() < flower_share
		var size := rng.randf_range(0.06, 0.1) if flower else rng.randf_range(0.08, 0.14)
		var colour: Color = BLOSSOMS[rng.randi() % BLOSSOMS.size()] if flower else LEAVES[rng.randi() % LEAVES.size()]
		var tilt := Basis(n, rng.randf_range(0, TAU))
		var u := tilt * a * size
		var v := tilt * Vector3.UP * size
		var lean := n * rng.randf_range(-0.03, 0.03)
		_quad_c(surface, [at - u - v, at + u - v + lean, at + u + v, at - u + v - lean], colour)


# --- Mesh building -------------------------------------------------------------------------------

func _st(kind: String, band: int) -> SurfaceTool:
	var key := "%s:%d" % [kind, band]
	if not _surfaces.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		_surfaces[key] = st
	return _surfaces[key]


func _quad_c(st: SurfaceTool, p: Array, colour: Color) -> void:
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_color(colour)
		st.add_vertex(p[k])


func _quad_uv(st: SurfaceTool, p: Array, uv: Array) -> void:
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[k])
		st.add_vertex(p[k])


## Axis-aligned-in-its-own-frame box: centre plus three half-extent vectors.
func _box(st: SurfaceTool, c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, colour: Color) -> void:
	for axis: Array in [[ax, ay, az], [ay, az, ax], [az, ax, ay]]:
		for s: float in [-1.0, 1.0]:
			var f: Vector3 = c + axis[0] * s
			var u: Vector3 = axis[1]
			var v: Vector3 = axis[2] * s
			var quad := [f - u - v, f - u + v, f + u + v, f + u - v]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(colour)
				st.add_vertex(quad[k])


func _beam(st: SurfaceTool, a: Vector3, b: Vector3, r: float, colour: Color) -> void:
	var d := b - a
	var side := Vector3.UP.cross(d).normalized() * r
	var up := d.cross(side).normalized() * r
	_box(st, (a + b) / 2.0, d / 2.0, up, side, colour)


func _commit() -> void:
	var root := Node3D.new()
	root.name = "ArtDressing"
	g._add(g._town, root)
	var keys: Array = _surfaces.keys()
	keys.sort()
	for key: String in keys:
		var kind := key.get_slice(":", 0)
		var st: SurfaceTool = _surfaces[key]
		# WHY: normals follow the winding; the dress materials are double-sided, and Godot flips back-face normals.
		st.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.name = "%s_%s" % [kind.capitalize().replace(" ", ""), key.get_slice(":", 1)]
		mesh.mesh = st.commit()
		mesh.material_override = load(MAT % ("dress_" + kind))
		if kind in ["bloom", "glow"]:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g._add(root, mesh)
