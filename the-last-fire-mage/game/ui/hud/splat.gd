class_name Splat
extends ColorRect
## I07 seagull poop on the Mage's screen (S21). Owner: S21. Child of the HUD root, local only.
## `splat(seconds)` blurs the screen with white blotches that fade out. Public: `left` (seconds remaining).

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;
float blob(vec2 uv, vec2 c, float r) { return 1.0 - smoothstep(r * 0.7, r, distance(uv * vec2(1.6, 1.0), c * vec2(1.6, 1.0))); }
void fragment() {
	vec3 blurred = textureLod(screen_tex, SCREEN_UV, 3.5 * amount).rgb;
	float w = max(max(blob(UV, vec2(0.38, 0.42), 0.16), blob(UV, vec2(0.61, 0.55), 0.12)), blob(UV, vec2(0.5, 0.3), 0.08));
	COLOR = vec4(mix(blurred, vec3(0.93, 0.93, 0.88), w * 0.85), amount);
}
"""

## Seconds of splat left.
var left := 0.0
var _length := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = sh
	visible = false


## Covers the screen for `seconds` (fades out over the last half).
func splat(seconds: float) -> void:
	left = seconds
	_length = maxf(0.1, seconds)
	visible = true


func _process(delta: float) -> void:
	if left <= 0.0:
		visible = false
		return
	left -= delta
	(material as ShaderMaterial).set_shader_parameter(&"amount", clampf(left / (_length * 0.5), 0.0, 1.0))
