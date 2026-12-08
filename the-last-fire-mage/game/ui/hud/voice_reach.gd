class_name VoiceReach
extends Control
## I04 whisper / shout + I25 broadcast marker (S21). Owner: S21. Child of the HUD root, local only.
## - Hold `voice_whisper` (Alt) to whisper (0.2× range) or `voice_shout` (T) to shout (1.6×); sets
##   `VoiceManager.local_reach` every frame (setting `whisper_shout`; off = always normal).
## - On the Mage's screen, a villager who is shouting gets a pulsing ring at their position (from the packet's reach).
## - While a Mage's creepy broadcast (I25) runs, everyone sees "THE MAGE SPEAKS TO EVERYONE".
## Public API: `rings_shown()`, `mode_text`, `broadcast_text`. NET: local; reads synced player nodes and voice state.

## "WHISPER", "SHOUT" or "" (local, for the indicator and tests).
var mode_text := ""
## Banner while a Mage broadcast is on, else "".
var broadcast_text := ""
var _rings: Array[Vector2] = []
var _t := 0.0
var _label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label = Label.new()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.position.y -= 150.0
	_label.add_theme_font_size_override(&"font_size", 22)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 6)
	add_child(_label)


## Number of shout rings drawn this frame (Mage only).
func rings_shown() -> int:
	return _rings.size()


func _process(delta: float) -> void:
	_t += delta
	var on := GameSettings.enabled(&"whisper_shout")
	var reach := 0
	if on and InputMap.has_action(&"voice_whisper") and Input.is_action_pressed(&"voice_whisper"):
		reach = 1
	elif on and InputMap.has_action(&"voice_shout") and Input.is_action_pressed(&"voice_shout"):
		reach = 2
	VoiceManager.local_reach = reach
	mode_text = ["", "WHISPER", "SHOUT"][reach]
	broadcast_text = "THE MAGE SPEAKS TO EVERYONE" if _broadcasting() else ""
	_label.text = "\n".join(PackedStringArray([broadcast_text, mode_text]).duplicate()).strip_edges()
	_label.modulate = Color(1.0, 0.55, 0.3) if broadcast_text != "" else Color(1, 1, 1, 0.85)
	_collect_rings()
	queue_redraw()


func _broadcasting() -> bool:
	for p in Players.alive_with_role(Enums.Role.MAGE):
		var a: Node = p.call(&"get_ability", &"MageAbilities") if p.has_method(&"get_ability") else null
		if a and float(a.get(&"broadcast_left")) > 0.0:
			return true
	return false


func _collect_rings() -> void:
	_rings.clear()
	if not multiplayer.has_multiplayer_peer(): # WHY: after a session ends, is_local() errors with no peer
		return
	var me := Players.local_player() as Player
	var cam := get_viewport().get_camera_3d()
	if me == null or me.role != Enums.Role.MAGE or cam == null:
		return
	for p in Players.all():
		if p == me or not p.is_alive or VoiceManager.speaker_reach(p.peer_id) != 2 or not VoiceManager.is_speaking(p.peer_id):
			continue
		var pos: Vector3 = p.global_position + Vector3.UP * 1.2
		if cam.is_position_behind(pos):
			continue
		_rings.append(cam.unproject_position(pos))


func _draw() -> void:
	for c in _rings:
		for i in 3:
			var f := fposmod(_t * 0.9 + float(i) / 3.0, 1.0)
			draw_arc(c, 18.0 + f * 70.0, 0.0, TAU, 40, Color(1.0, 0.85, 0.4, 0.8 * (1.0 - f)), 3.0, true)
