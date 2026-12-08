class_name Juice
extends Control
## I17 juice (S21), the local half: a red screen pulse when you take damage, and a camera kick + short hit-stop
## (the mage model's animation pauses) when your knife lands. Owner: S21. Child of the HUD root.
## Never touches Engine.time_scale (multiplayer). The stun ragdoll is the server half, in FunkyManager.
## Public API: `pulse_alpha` (current pulse strength, tests), `kicks` (knife kicks played, tests).
## NET: local only, from GameEvents.player_damaged. Setting `juice`.

const PULSE_TIME := 0.45 # TUNE: seconds the damage pulse fades over
const HIT_STOP := 0.07 # TUNE: seconds the mage animation freezes on a knife hit
const KICK := 0.035 # TUNE: camera pitch kick in radians

## Current damage pulse alpha (0 = none).
var pulse_alpha := 0.0
## Knife hit kicks played so far.
var kicks := 0

var _rect: ColorRect


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type canvas_item;
uniform float strength = 0.0;
void fragment() {
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(0.75, 0.05, 0.02, smoothstep(0.25, 0.75, d) * strength);
}
"""
	_rect.material = mat
	add_child(_rect)
	GameEvents.player_damaged.connect(_on_damaged)


func _process(delta: float) -> void:
	if pulse_alpha > 0.0:
		pulse_alpha = maxf(0.0, pulse_alpha - delta / PULSE_TIME)
	(_rect.material as ShaderMaterial).set_shader_parameter(&"strength", pulse_alpha)
	_rect.visible = pulse_alpha > 0.0


func _on_damaged(peer_id: int, amount: float, source_id: int, cause: StringName) -> void:
	if not GameSettings.enabled(&"juice"):
		return
	var me := Players.local_player() as Player
	if me == null:
		return
	if peer_id == me.peer_id and amount > 0.0:
		pulse_alpha = clampf(0.35 + amount / 40.0, 0.35, 0.9)
	if source_id == me.peer_id and cause == &"knife":
		_kick(me)


func _kick(me: Player) -> void:
	kicks += 1
	# WHY: kick the camera itself, not the rig: the rig's pitch is the player's mouse look.
	var cam := me.camera
	if cam and not cam.has_meta(&"juice_kick"):
		var base := cam.rotation.x
		cam.set_meta(&"juice_kick", true)
		var t := create_tween()
		t.tween_property(cam, "rotation:x", base + KICK, 0.04)
		t.tween_property(cam, "rotation:x", base, 0.12)
		t.tween_callback(cam.remove_meta.bind(&"juice_kick"))
	for ap: AnimationPlayer in me.find_children("*", "AnimationPlayer", true, false):
		if ap.is_playing():
			var was := ap.speed_scale
			ap.speed_scale = 0.0
			get_tree().create_timer(HIT_STOP).timeout.connect(func() -> void:
				if is_instance_valid(ap):
					ap.speed_scale = was)
