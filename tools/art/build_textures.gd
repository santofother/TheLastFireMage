extends SceneTree
## Writes the S22 style textures: seamless, light, hand-painted-looking albedo maps that the town materials tint
## per palette key, plus the sprite sheets for the rune-fire VFX. Owner: S22.
## Public API: CLI `Godot --headless --path the-last-fire-mage --script ../tools/art/build_textures.gd -- --no-steam`,
## then `--import`, then `tools/art/build_materials.gd`. See `tools/art/README.md`.
## NET: offline authoring tool.
# WHY: albedo only, with the light baked in (painterly look of the concept art). No normal maps: every extra map
# costs three more texture reads per pixel with triplanar mapping, and the M1 budget is tight.

const OUT := "res://game/art/textures/%s.png"
const SIZE := 512

var rng := RandomNumberGenerator.new()


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://game/art/textures"))
	_save(_plaster(), "plaster")
	_save(_ashlar(), "ashlar")
	_save(_roof_tiles(), "roof_tiles")
	_save(_planks(), "planks")
	_save(_rock(), "rock")
	_save(_sand(), "sand")
	_save(_grass(), "grass")
	_save(_banner(), "banner")
	_save(_flame(), "flame")
	_save(_rune_glyphs(), "rune_glyphs")
	_save(_soft_dot(), "soft_dot")
	_save(_rune_circle(), "rune_circle")
	print("[Art] Wrote style textures")
	quit()


func _save(image: Image, name: String) -> void:
	var err := image.save_png(OUT % name)
	if err != OK:
		push_error("[Art] Could not save %s: %d" % [name, err])


## Seamless noise image (values 0..1 in the red channel). Width and height may differ.
func _noise(width: int, height: int, frequency: float, seed: int, octaves := 3) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = frequency
	n.fractal_octaves = octaves
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return n.get_seamless_image(width, height, false, false, 0.1, true)


func _n(image: Image, x: int, y: int) -> float:
	return image.get_pixel(posmod(x, image.get_width()), posmod(y, image.get_height())).r


func _grey(v: float, warm := 0.0) -> Color:
	# warm > 0 pushes toward yellow-brown, so the tint keeps a little sun in it.
	return Color(clampf(v, 0, 1), clampf(v * (1.0 - 0.04 * warm), 0, 1), clampf(v * (1.0 - 0.12 * warm), 0, 1))


# --- Walls ---------------------------------------------------------------------------------------

## Lime plaster: soft blotches, rain streaks and the odd patch where it has fallen off the stones.
func _plaster() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var low := _noise(SIZE, SIZE, 0.006, 11)
	var mid := _noise(SIZE, SIZE, 0.035, 12, 2)
	var streak := _noise(SIZE, 32, 0.03, 13, 2) # stretched along v = vertical on walls
	var patch := _noise(SIZE, SIZE, 0.009, 14)
	for y in SIZE:
		for x in SIZE:
			var v := 0.92 + (_n(low, x, y) - 0.5) * 0.1 + (_n(mid, x, y) - 0.5) * 0.045
			v -= maxf(0.0, _n(streak, x, y * 32 / SIZE) - 0.62) * 0.28
			var p := _n(patch, x, y)
			var c := _grey(v, 0.4)
			if p > 0.87:
				c = _stone_patch(x, y, v)
			elif p > 0.85:
				c = _grey(v * 0.86, 0.6) # broken plaster rim
			img.set_pixel(x, y, c)
	return img


func _stone_patch(x: int, y: int, v: float) -> Color:
	var row := y / 22
	var shift := 17 * (row % 2)
	var cx := posmod(x + shift, 38)
	var cy := y % 22
	if cx < 2 or cy < 2:
		return _grey(0.5, 0.5)
	var h := absi(hash(Vector2i((x + shift) / 38, row))) % 1000 / 1000.0
	return _grey(v * (0.8 + h * 0.12) - (0.04 if cy > 18 else 0.0), 1.0)


## Cut limestone blocks in staggered courses, light from above baked in.
func _ashlar() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var low := _noise(SIZE, SIZE, 0.008, 21)
	var grain := _noise(SIZE, SIZE, 0.08, 22, 2)
	rng.seed = 2201
	const COURSES := 8
	var course_h := SIZE / COURSES
	# Block edges per course, wrapping at SIZE.
	var starts: Array[PackedInt32Array] = []
	var shades: Array[PackedFloat32Array] = []
	for c in COURSES:
		var edges := PackedInt32Array()
		var tone := PackedFloat32Array()
		var at := rng.randi_range(0, 120)
		var first := at
		while at < first + SIZE - 60:
			edges.append(at)
			tone.append(rng.randf_range(0.78, 0.97))
			at += rng.randi_range(72, 150)
		starts.append(edges)
		shades.append(tone)
	for y in SIZE:
		var c := y / course_h
		var ly := y % course_h
		var edges := starts[c]
		var first := edges[0]
		var span := SIZE
		for x in SIZE:
			var px := x if x >= first else x + span
			var k := edges.size() - 1
			while k > 0 and px < edges[k]:
				k -= 1
			var left := px - edges[k]
			var right := (edges[k + 1] if k + 1 < edges.size() else first + span) - px
			var d := mini(mini(left, right), mini(ly, course_h - 1 - ly))
			var v := shades[c][k] + (_n(low, x, y) - 0.5) * 0.08 + (_n(grain, x, y) - 0.5) * 0.07
			if d < 3:
				v = 0.5
			elif d < 9:
				v *= lerpf(0.8, 1.0, float(d - 3) / 6.0)
			if ly >= 3 and ly < 7:
				v *= 1.06 # sunlit top arris
			elif course_h - 1 - ly < 7 and course_h - 1 - ly >= 3:
				v *= 0.9
			img.set_pixel(x, y, _grey(v, 0.8))
	return img


# --- Roofs, wood ---------------------------------------------------------------------------------

## Barrel tiles. Channels run along u (they run down the slope of a roof whose ridge is along z, the common case
## in this town), courses break along u.
func _roof_tiles() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var grime := _noise(SIZE, SIZE, 0.012, 31)
	var speck := _noise(SIZE, SIZE, 0.1, 32, 2)
	const CHANNELS := 12
	const COURSES := 6
	var ch := float(SIZE) / CHANNELS
	var co := float(SIZE) / COURSES
	for y in SIZE:
		var i := int(y / ch)
		var t := fposmod(y, ch) / ch
		var profile := 0.42 + 0.58 * pow(sin(PI * t), 0.55)
		for x in SIZE:
			var j := int(x / co)
			var s := fposmod(x, co) / co
			var h := absi(hash(Vector2i(i, j))) % 1000 / 1000.0
			var v := profile * (0.86 + h * 0.16)
			if s < 0.07:
				v *= 0.55 # shadow under the tile above
			elif s < 0.16:
				v *= 1.08 # lit lip
			v += (_n(grime, x, y) - 0.5) * 0.12 + (_n(speck, x, y) - 0.5) * 0.05
			var c := _grey(v, 0.3)
			if h > 0.93 and _n(speck, x, y) > 0.6:
				c = c.lerp(Color(0.86, 0.86, 0.62), 0.45) # lichen
			img.set_pixel(x, y, c)
	return img


## Weathered boards. Boards run along v (vertical on walls: doors, shutters, boarded doors).
func _planks() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var grain := _noise(SIZE, 24, 0.09, 41, 3)
	var low := _noise(SIZE, SIZE, 0.01, 42)
	rng.seed = 4101
	const BOARDS := 6
	var bw := float(SIZE) / BOARDS
	var tones := PackedFloat32Array()
	var joints := PackedInt32Array()
	for b in BOARDS:
		tones.append(rng.randf_range(0.74, 0.92))
		joints.append(rng.randi_range(0, SIZE - 1))
	for y in SIZE:
		for x in SIZE:
			var b := int(x / bw)
			var t := fposmod(x, bw) / bw
			var v := tones[b] + (_n(grain, x, y * 24 / SIZE) - 0.5) * 0.2 + (_n(low, x, y) - 0.5) * 0.08
			if t < 0.035 or t > 0.975:
				v = 0.32
			elif t < 0.09:
				v *= 0.86
			var dj := absi(posmod(y - joints[b] + SIZE / 2, SIZE) - SIZE / 2)
			if dj < 2:
				v = 0.34
			elif dj < 12 and (absf(t - 0.25) < 0.04 or absf(t - 0.75) < 0.04) and dj > 5 and dj < 9:
				v = 0.28 # nail heads
			img.set_pixel(x, y, _grey(v, 1.0))
	return img


# --- Ground --------------------------------------------------------------------------------------

## Limestone cliff: chunky facets lit from above, cracks between them, faint strata.
func _rock() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var low := _noise(SIZE, SIZE, 0.007, 51)
	var strata := _noise(SIZE, 48, 0.02, 52, 2)
	rng.seed = 5101
	const CELLS := 7
	var points: Array[Vector2] = []
	var tones := PackedFloat32Array()
	for i in CELLS * CELLS:
		points.append(Vector2(rng.randf_range(0.15, 0.85), rng.randf_range(0.15, 0.85)))
		tones.append(rng.randf_range(0.72, 0.98))
	var cell := float(SIZE) / CELLS
	for y in SIZE:
		for x in SIZE:
			var at := Vector2(x, y) / cell
			var base := Vector2i(floori(at.x), floori(at.y))
			var f1 := INF
			var f2 := INF
			var nearest := 0
			var to_point := Vector2.ZERO
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var c := base + Vector2i(dx, dy)
					var index := posmod(c.x, CELLS) + posmod(c.y, CELLS) * CELLS
					var p := Vector2(c) + points[index]
					var d := at.distance_to(p)
					if d < f1:
						f2 = f1
						f1 = d
						nearest = index
						to_point = p - at
					elif d < f2:
						f2 = d
			var v := tones[nearest] + (_n(low, x, y) - 0.5) * 0.12
			v += clampf(to_point.y, -0.6, 0.6) * 0.12 # facets lit from above
			v -= maxf(0.0, _n(strata, x, y * 48 / SIZE) - 0.6) * 0.3
			if f2 - f1 < 0.05:
				v = lerpf(0.42, v, (f2 - f1) / 0.05)
			img.set_pixel(x, y, _grey(v, 0.7))
	return img


func _sand() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var low := _noise(SIZE, SIZE, 0.01, 61)
	var warp := _noise(SIZE, SIZE, 0.006, 62)
	rng.seed = 6101
	for y in SIZE:
		for x in SIZE:
			var ripple := sin((float(x) + _n(warp, x, y) * 90.0) / SIZE * TAU * 9.0) * 0.03
			var v := 0.93 + (_n(low, x, y) - 0.5) * 0.08 + ripple + rng.randf_range(-0.045, 0.045)
			img.set_pixel(x, y, _grey(v, 0.6))
	return img


func _grass() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	var low := _noise(SIZE, SIZE, 0.008, 71)
	var mid := _noise(SIZE, SIZE, 0.05, 72, 2)
	rng.seed = 7101
	for y in SIZE:
		for x in SIZE:
			var v := 0.86 + (_n(low, x, y) - 0.5) * 0.22 + (_n(mid, x, y) - 0.5) * 0.1 + rng.randf_range(-0.1, 0.1)
			img.set_pixel(x, y, Color(clampf(v * 0.96, 0, 1), clampf(v, 0, 1), clampf(v * 0.84, 0, 1)))
	return img


# --- Cloth ---------------------------------------------------------------------------------------

## The town banner from the concept art: royal purple, gold border, gold laurel wreath.
func _banner() -> Image:
	const W := 128
	const H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGB8)
	var weave := _noise(W, H, 0.12, 81, 1)
	var purple := Color(0.36, 0.11, 0.38)
	var gold := Color(0.93, 0.73, 0.3)
	for y in H:
		for x in W:
			var c := purple * (0.9 + (_n(weave, x, y) - 0.5) * 0.18)
			var inset := mini(mini(x, W - 1 - x), mini(y, H - 1 - y))
			if inset >= 7 and inset < 12:
				c = gold * (0.85 + 0.15 * float(inset - 7) / 5.0)
			elif y > H - 40 and (x / 16) % 2 == 0 and y > H - 22:
				c = gold * 0.8 # fringe tabs
			img.set_pixel(x, y, Color(c.r, c.g, c.b))
	var centre := Vector2(W / 2.0, H * 0.46)
	for side: float in [-1.0, 1.0]:
		for k in 9:
			var a := deg_to_rad(lerpf(110.0, 245.0, k / 8.0))
			var dir := Vector2(cos(a) * side * -1.0, sin(a))
			var at := centre + dir * 34.0
			_leaf(img, at, Vector2(-dir.y, dir.x) * side, gold)
	for y in range(int(centre.y) - 8, int(centre.y) + 9):
		for x in range(int(centre.x) - 8, int(centre.x) + 9):
			if Vector2(x, y).distance_to(centre) < 7.5:
				img.set_pixel(x, y, gold)
	return img


func _leaf(img: Image, at: Vector2, along: Vector2, colour: Color) -> void:
	along = along.normalized()
	var across := Vector2(-along.y, along.x)
	for y in range(int(at.y) - 10, int(at.y) + 11):
		for x in range(int(at.x) - 10, int(at.x) + 11):
			var d := Vector2(x, y) - at
			var e := pow(d.dot(along) / 9.0, 2) + pow(d.dot(across) / 4.0, 2)
			if e < 1.0 and x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				img.set_pixel(x, y, colour * (0.8 + 0.2 * (1.0 - e)))


# --- VFX sprites (white, tinted by particle colour) ----------------------------------------------

func _flame() -> Image:
	const W := 128
	const H := 256
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		var v := 1.0 - float(y) / H # 0 at the bottom
		var width := 0.92 * pow(1.0 - v, 0.65) * minf(1.0, v * 3.5 + 0.45)
		for x in W:
			var u := absf(float(x) / W * 2.0 - 1.0)
			var r := u / maxf(width, 0.001)
			var a := clampf(1.0 - r, 0, 1) * clampf((1.0 - v) * 3.0, 0, 1)
			a = smoothstep(0.0, 0.7, a)
			var core := smoothstep(0.35, 1.0, a)
			img.set_pixel(x, y, Color(1.0, 0.75 + 0.25 * core, 0.45 + 0.55 * core, a))
	return img


## 4x4 atlas of glowing rune glyphs (stems, branches, chevrons, rings), white on transparent.
func _rune_glyphs() -> Image:
	const CELL := 64
	var img := Image.create(CELL * 4, CELL * 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	rng.seed = 9101
	for gy in 4:
		for gx in 4:
			var segs: Array[PackedVector2Array] = []
			var o := Vector2(gx * CELL, gy * CELL)
			var top := Vector2(32, 10)
			var bottom := Vector2(32, 54)
			segs.append(PackedVector2Array([top, bottom]))
			for s in rng.randi_range(2, 3):
				var y := rng.randf_range(16, 46)
				var dir := -1.0 if rng.randf() < 0.5 else 1.0
				match rng.randi() % 4:
					0: # branch
						segs.append(PackedVector2Array([Vector2(32, y), Vector2(32 + dir * 16, y - 12)]))
					1: # chevron
						segs.append(PackedVector2Array([Vector2(20, y - 8), Vector2(32, y), Vector2(44, y - 8)]))
					2: # bar
						segs.append(PackedVector2Array([Vector2(22, y), Vector2(42, y)]))
					3: # ring
						var ring := PackedVector2Array()
						for k in 9:
							var a := TAU * k / 8.0
							ring.append(Vector2(32 + dir * 9, y) + Vector2(cos(a), sin(a)) * 6.0)
						segs.append(ring)
			for y in CELL:
				for x in CELL:
					var p := Vector2(x, y)
					var d := INF
					for line: PackedVector2Array in segs:
						for k in range(1, line.size()):
							d = minf(d, _segment_distance(p, line[k - 1], line[k]))
					var a := clampf(1.6 - d / 1.4, 0, 1) + exp(-d / 3.5) * 0.55
					img.set_pixel(int(o.x) + x, int(o.y) + y, Color(1, 1, 1, clampf(a, 0, 1)))
	return img


func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0, 1)
	return p.distance_to(a + ab * t)


func _soft_dot() -> Image:
	const S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(S, S) / 2.0) / (S / 2.0)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(exp(-d * d * 4.0) - 0.02, 0, 1)))
	return img


## Fire-trap rune seen from above: two rings, eight glyph marks between them, a triangle sigil. White + alpha.
func _rune_circle() -> Image:
	const S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var segs: Array[PackedVector2Array] = []
	var c := Vector2(S, S) / 2.0
	for k in 8:
		var a := TAU * k / 8.0
		var d := Vector2(cos(a), sin(a))
		var t := Vector2(-d.y, d.x)
		var p := c + d * 0.79 * S / 2.0
		segs.append(PackedVector2Array([p - d * 12.0, p + d * 12.0]))
		if k % 2 == 0:
			segs.append(PackedVector2Array([p + d * 6.0 - t * 8.0, p + d * 12.0, p + d * 6.0 + t * 8.0]))
		else:
			segs.append(PackedVector2Array([p - t * 7.0, p + t * 7.0]))
	var tri := PackedVector2Array()
	for k in 4:
		var a := TAU * k / 3.0 - PI / 2.0
		tri.append(c + Vector2(cos(a), sin(a)) * 0.42 * S / 2.0)
	segs.append(tri)
	for y in S:
		for x in S:
			var p := Vector2(x + 0.5, y + 0.5)
			var r := p.distance_to(c) / (S / 2.0)
			var d := INF
			for line: PackedVector2Array in segs:
				for k in range(1, line.size()):
					d = minf(d, _segment_distance(p, line[k - 1], line[k]))
			for ring: float in [0.95, 0.63]:
				d = minf(d, absf(r - ring) * S / 2.0 - 1.5)
			var a := clampf(1.6 - d / 1.4, 0, 1) + exp(-maxf(d, 0.0) / 4.0) * 0.45
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0, 1) if r < 1.0 else 0.0))
	return img
