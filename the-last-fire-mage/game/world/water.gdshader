// I19 (S21): rolling sea with shore foam. Owner: S21. Used by WorldManager on the map's "Sea" plane.
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 deep : source_color = vec4(0.07, 0.27, 0.38, 0.86);
uniform vec4 shallow : source_color = vec4(0.18, 0.52, 0.58, 0.72);
uniform vec4 foam_color : source_color = vec4(0.92, 0.96, 0.97, 1.0);
uniform float wave_height = 0.12;
uniform float wave_scale = 0.11;
uniform float speed = 0.7;
uniform float foam_depth = 0.55;
uniform bool use_foam = true;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

varying vec3 world_pos;

float waves(vec2 p, float t) {
	return sin(p.x * wave_scale + t) * 0.5 + sin(p.y * wave_scale * 1.3 + t * 0.8) * 0.35
		+ sin((p.x + p.y) * wave_scale * 2.1 + t * 1.6) * 0.15;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * speed;
	VERTEX.y += waves(world_pos.xz, t) * wave_height;
	float e = 0.5;
	float hx = waves(world_pos.xz + vec2(e, 0.0), t) - waves(world_pos.xz - vec2(e, 0.0), t);
	float hz = waves(world_pos.xz + vec2(0.0, e), t) - waves(world_pos.xz - vec2(0.0, e), t);
	NORMAL = normalize(vec3(-hx * wave_height, 2.0 * e, -hz * wave_height));
}

void fragment() {
	float foam = 0.0;
	if (use_foam) {
		float scene_depth = texture(depth_tex, SCREEN_UV).r;
		vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, scene_depth, 1.0);
		vec4 view = INV_PROJECTION_MATRIX * ndc;
		view.xyz /= view.w;
		float diff = VERTEX.z - view.z;
		float edge = 1.0 - clamp(diff / foam_depth, 0.0, 1.0);
		float ripple = 0.5 + 0.5 * sin(world_pos.x * 1.7 + world_pos.z * 1.3 + TIME * 2.2);
		foam = step(0.35, edge * (0.6 + 0.4 * ripple)) * edge;
	}
	float shade = clamp(0.5 + 0.5 * sin(world_pos.x * 0.05 + world_pos.z * 0.04 + TIME * 0.3), 0.0, 1.0);
	vec4 water = mix(deep, shallow, shade * 0.35);
	ALBEDO = mix(water.rgb, foam_color.rgb, foam);
	ALPHA = mix(water.a, 1.0, foam);
	ROUGHNESS = mix(0.08, 0.9, foam);
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
