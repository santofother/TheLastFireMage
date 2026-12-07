class_name LobbyStall
extends Node3D
## A market stall on the docks, sized for 1 m villagers: counter, back shelf, posts, a striped bouncy
## awning, a sign and the Interactables players press E on. Owner: lobby (funky-physics).
## Built in code by LobbyWorld (`LobbyStall.create(kind)`); the open side faces +Z (the pier).
## NET: same build on every peer, so Interactable paths match. LobbyWorld handles `interacted` (server).
## Public API: `kind` (&"host" | &"wardrobe"), `uses` (Array[Interactable]), `awning_bouncer`.

const FURNITURE_LAYER := 256 # CONTRACT: physics layer 9: blocks players, camera passes through
const WIDTH := 2.6
const DEPTH := 1.3

var kind: StringName = &"host"
## The Interactables of this stall (host: settings; wardrobe: change look + guidebook).
var uses: Array[Interactable] = []
var awning_bouncer: Bouncer


static func create(stall_kind: StringName) -> LobbyStall:
	var stall := LobbyStall.new()
	stall.kind = stall_kind
	stall.name = "HostStall" if stall_kind == &"host" else "WardrobeStall"
	stall._build()
	return stall


func _build() -> void:
	var host := kind == &"host"
	var stripe := Color("c0392b") if host else Color("2e86c1")
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = FURNITURE_LAYER
	body.collision_mask = 0
	add_child(body)
	_box(body, "Counter", Vector3(WIDTH - 0.2, 0.55, 0.5), Vector3(0, 0.275, DEPTH * 0.5 - 0.25), _wood(), true)
	_box(body, "CounterTop", Vector3(WIDTH, 0.06, 0.62), Vector3(0, 0.58, DEPTH * 0.5 - 0.25), _wood(true), true)
	_box(body, "Back", Vector3(WIDTH - 0.2, 1.4, 0.12), Vector3(0, 0.7, -DEPTH * 0.5 + 0.06), _wood(), true)
	_box(body, "Shelf", Vector3(WIDTH - 0.3, 0.05, 0.3), Vector3(0, 1.0, -DEPTH * 0.5 + 0.2), _wood(true), false)
	for x: float in [-WIDTH * 0.5 + 0.05, WIDTH * 0.5 - 0.05]:
		for z: float in [-DEPTH * 0.5 + 0.05, DEPTH * 0.5 - 0.05]:
			var h := 2.05 if z < 0.0 else 1.75
			_post(body, Vector3(x, h * 0.5, z), h)
	# Sloped striped awning: low at the front (mantle-able from the counter), springy on top.
	var awning := MeshInstance3D.new()
	awning.name = "Awning"
	var plane := BoxMesh.new()
	plane.size = Vector3(WIDTH + 0.4, 0.06, DEPTH + 0.5)
	awning.mesh = plane
	awning.material_override = _stripes(stripe)
	var tilt := atan2(0.3, DEPTH)
	awning.position = Vector3(0, 1.93, 0.1)
	awning.rotation.x = tilt
	add_child(awning)
	var roof := CollisionShape3D.new()
	var roof_box := BoxShape3D.new()
	roof_box.size = plane.size
	roof.shape = roof_box
	roof.transform = awning.transform
	body.add_child(roof)
	awning_bouncer = Bouncer.new()
	awning_bouncer.name = "AwningBounce"
	awning_bouncer.speed_scale = 0.85
	awning_bouncer.wobble = awning
	var area := CollisionShape3D.new()
	var area_box := BoxShape3D.new()
	area_box.size = Vector3(WIDTH + 0.3, 0.35, DEPTH + 0.4)
	area.shape = area_box
	awning_bouncer.add_child(area)
	awning_bouncer.position = Vector3(0, 2.12, 0.1)
	awning_bouncer.rotation.x = tilt
	add_child(awning_bouncer)
	_sign("HOST'S STALL" if host else "WARDROBE", "game settings  ·  start the round" if host else "new looks  ·  the guidebook", stripe)
	if host:
		_crystal_ball(Vector3(-0.55, 0.61, DEPTH * 0.5 - 0.25))
		_box(self, "Scroll", Vector3(0.5, 0.08, 0.08), Vector3(0.45, 0.65, DEPTH * 0.5 - 0.2), _paper(), false)
		_box(self, "Bell", Vector3(0.12, 0.14, 0.12), Vector3(0.95, 0.68, DEPTH * 0.5 - 0.25), _metal(), false)
		uses.append(_use("Settings", &"stall_host", "Game settings & start", Vector3(0, 0, DEPTH * 0.5 + 0.2)))
	else:
		_rack()
		_book(Vector3(0.75, 0.62, DEPTH * 0.5 - 0.25))
		uses.append(_use("Wardrobe", &"stall_wardrobe", "Change your look", Vector3(-0.5, 0, DEPTH * 0.5 + 0.2)))
		uses.append(_use("Guidebook", &"stall_book", "Read the guidebook", Vector3(0.75, 0, DEPTH * 0.5 + 0.2)))


func _use(node_name: String, use_kind: StringName, text: String, pos: Vector3) -> Interactable:
	var area := Interactable.new()
	area.name = node_name
	area.kind = use_kind
	area.prompt = text
	area.max_distance = 2.2
	area.collision_layer = 8
	area.collision_mask = 0
	area.position = pos
	add_child(area)
	return area


func _sign(title: String, subtitle: String, color: Color) -> void:
	var board := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2.1, 0.42, 0.06)
	board.mesh = mesh
	board.material_override = _wood(true)
	board.position = Vector3(0, 2.42, DEPTH * 0.5 + 0.1)
	add_child(board)
	var label := Label3D.new()
	label.text = title
	label.font = UiStyle.title_font()
	label.font_size = 72
	label.pixel_size = 0.0035
	label.outline_size = 10
	label.modulate = Color("ffe3a3")
	label.outline_modulate = color.darkened(0.5)
	label.position = Vector3(0, 2.46, DEPTH * 0.5 + 0.14)
	add_child(label)
	var sub := Label3D.new()
	sub.text = subtitle
	sub.font_size = 36
	sub.pixel_size = 0.0035
	sub.outline_size = 8
	sub.modulate = Color("f2dcae")
	sub.outline_modulate = Color("2a160c")
	sub.position = Vector3(0, 2.29, DEPTH * 0.5 + 0.14)
	add_child(sub)


func _crystal_ball(pos: Vector3) -> void:
	_box(self, "BallStand", Vector3(0.18, 0.08, 0.18), pos + Vector3(0, 0.04, 0), _metal(), false)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.13
	sphere.height = 0.26
	ball.mesh = sphere
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.35, 1.0, 0.75)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.emission_enabled = true
	glass.emission = Color("8f5bff")
	glass.emission_energy_multiplier = 1.4
	ball.material_override = glass
	ball.position = pos + Vector3(0, 0.2, 0)
	add_child(ball)


func _rack() -> void:
	var z := -DEPTH * 0.5 + 0.35
	for x: float in [-1.05, 0.15]:
		_post(self, Vector3(x, 0.75, z), 1.5, 0.025)
	var rail := MeshInstance3D.new()
	var bar := CylinderMesh.new()
	bar.top_radius = 0.02
	bar.bottom_radius = 0.02
	bar.height = 1.25
	rail.mesh = bar
	rail.material_override = _metal()
	rail.position = Vector3(-0.45, 1.48, z)
	rail.rotation.z = PI / 2.0
	add_child(rail)
	var colors := [Color("d9534f"), Color("4a7fc1"), Color("e9c46a"), Color("8a5a9e"), Color("5aa469")]
	for i in colors.size():
		var cloth := StandardMaterial3D.new()
		cloth.albedo_color = colors[i]
		_box(self, "Shirt%d" % i, Vector3(0.2, 0.5, 0.06), Vector3(-0.95 + i * 0.24, 1.2, z), cloth, false)
	var mirror := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.5, 0.9)
	mirror.mesh = quad
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("cfe6f0")
	glass.metallic = 1.0
	glass.roughness = 0.05
	mirror.material_override = glass
	mirror.position = Vector3(0.85, 1.15, -DEPTH * 0.5 + 0.13)
	add_child(mirror)


func _book(pos: Vector3) -> void:
	var cover := StandardMaterial3D.new()
	cover.albedo_color = Color("7a1f1f")
	_box(self, "BookCover", Vector3(0.46, 0.05, 0.34), pos + Vector3(0, 0.025, 0), cover, false)
	_box(self, "BookPagesL", Vector3(0.21, 0.04, 0.3), pos + Vector3(-0.11, 0.07, 0), _paper(), false).rotation.z = 0.12
	_box(self, "BookPagesR", Vector3(0.21, 0.04, 0.3), pos + Vector3(0.11, 0.07, 0), _paper(), false).rotation.z = -0.12
	var glow := OmniLight3D.new()
	glow.light_color = Color("ffd98a")
	glow.light_energy = 0.6
	glow.omni_range = 1.2
	glow.position = pos + Vector3(0, 0.35, 0.1)
	add_child(glow)


func _box(parent: Node, node_name: String, size: Vector3, pos: Vector3, material: Material, solid: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	if solid and parent is StaticBody3D:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = pos
		parent.add_child(shape)
	return mi


func _post(parent: Node, pos: Vector3, height: float, radius := 0.05) -> void:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mi.mesh = mesh
	mi.material_override = _wood()
	mi.position = pos
	parent.add_child(mi)
	if parent is StaticBody3D:
		var shape := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = radius
		cyl.height = height
		shape.shape = cyl
		shape.position = pos
		parent.add_child(shape)


static func _wood(light := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("b07a45") if light else Color("7a4e2a")
	m.roughness = 0.85
	return m


static func _paper() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("f4e4c1")
	return m


static func _metal() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("c9a23a")
	m.metallic = 0.8
	m.roughness = 0.35
	return m


static func _stripes(color: Color) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
uniform vec3 stripe : source_color;
void fragment() {
	float band = step(0.5, fract(UV.x * 7.0));
	ALBEDO = mix(vec3(0.97, 0.93, 0.84), stripe, band);
	ROUGHNESS = 0.9;
}"""
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter(&"stripe", color)
	return m
