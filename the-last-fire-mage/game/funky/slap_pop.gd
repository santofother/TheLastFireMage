class_name SlapPop
extends Label3D
## Comic "SLAP!" text that pops at a hit and fades. Owner: funky-physics. NET: visuals only.
## Public API: `static spawn(parent, pos, text := "SLAP!")`.

const WORDS := ["SLAP!", "THWAP!", "SMACK!", "BONK!"]
var _age := 0.0


static func spawn(parent: Node, pos: Vector3, text := "") -> SlapPop:
	var pop := SlapPop.new()
	pop.text = text if text != "" else WORDS[randi() % WORDS.size()]
	pop.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pop.no_depth_test = true
	pop.font_size = 96
	pop.outline_size = 24
	pop.pixel_size = 0.004
	pop.modulate = Color("ffd23f")
	pop.outline_modulate = Color("5a1a10")
	parent.add_child(pop)
	pop.global_position = pos
	return pop


func _process(delta: float) -> void:
	_age += delta
	scale = Vector3.ONE * (0.6 + minf(_age * 6.0, 0.7))
	position.y += delta * 0.8
	modulate.a = clampf(1.6 - _age * 2.2, 0.0, 1.0)
	if _age > 0.75:
		queue_free()
