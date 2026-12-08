// Salmara shading (S22). Owner: S22. One stylised light model shared by the town, the props and the characters,
// so people and places read as one painted world: soft wrapped sun, a painted light/shadow edge, a faint paint
// grain, calmer textures, a warm rim and a little foot shade on characters. Shadows take their colour from the
// environment's (cool) ambient light. ArtStyle (game/art/art_style.gd) fills these uniforms from the
// StandardMaterial3D it replaces; the "look" group comes from its WORLD / CHARACTER profiles.
// Included by salmara.gdshader (cull back) and salmara_double.gdshader (two-sided). M1 budget: one or three
// texture reads, two value-noise lookups, no extra passes.

uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_albedo_texture = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_normal_texture = false;
uniform float normal_scale = 1.0;
uniform bool world_triplanar = false;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform float triplanar_sharpness = 1.0;
uniform bool use_vertex_color = false;
uniform bool vertex_color_srgb = false;
uniform float roughness : hint_range(0.0, 1.0) = 0.9;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.5;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

group_uniforms look;
// 1 = the texture as painted, 0 = only its average colour. Busy textures (cobbles) are calmed down.
uniform float texture_detail : hint_range(0.0, 1.0) = 1.0;
// How far light wraps past the terminator (0 = plain Lambert).
uniform float wrap : hint_range(0.0, 1.0) = 0.3;
// Blend from smooth Lambert (0) to a soft painted two-tone edge (1).
uniform float band : hint_range(0.0, 1.0) = 0.5;
uniform float band_softness : hint_range(0.02, 1.0) = 0.4;
// Sun-coloured fresnel rim on the lit silhouette (characters pop off light walls).
uniform float rim : hint_range(0.0, 2.0) = 0.0;
// Painted highlight strength on smooth or metal surfaces (rough cloth and plaster stay matte).
uniform float gloss : hint_range(0.0, 1.0) = 0.3;
// Brush-like brightness mottling, same on walls and people.
uniform float grain : hint_range(0.0, 0.3) = 0.05;
uniform float grain_scale = 2.0;
// Characters: grain follows the body instead of the world.
uniform bool grain_local = false;
// Characters: darken towards the feet (ambient + some direct) so they sit on the ground.
uniform float foot_shade : hint_range(0.0, 1.0) = 0.0;
uniform float foot_height = 0.45;
group_uniforms;

varying vec3 v_tri_pos;
varying vec3 v_tri_weights;
varying vec3 v_grain_pos;
varying float v_height;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// WHY: same projection as BaseMaterial3D world triplanar, so the painted (lit-top-edge) textures keep their
	// orientation after the swap.
	v_tri_weights = pow(abs(world_normal), vec3(triplanar_sharpness));
	v_tri_weights /= dot(v_tri_weights, vec3(1.0));
	v_tri_pos = (world_pos * uv1_scale + uv1_offset) * vec3(1.0, -1.0, 1.0);
	v_grain_pos = grain_local ? VERTEX * length(MODEL_MATRIX[0].xyz) : world_pos;
	v_height = world_pos.y - MODEL_MATRIX[3].y;
	if (use_vertex_color && vertex_color_srgb) {
		COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92),
				lessThan(COLOR.rgb, vec3(0.04045)));
	}
	UV = UV * uv1_scale.xy + uv1_offset.xy;
}

vec4 salmara_tri(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.xy) * w.z + texture(tex, p.zy * vec2(-1.0, 1.0)) * w.x + texture(tex, p.xz * vec2(1.0, -1.0)) * w.y;
}

float salmara_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float salmara_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(salmara_hash(i), salmara_hash(i + vec3(1.0, 0.0, 0.0)), f.x),
			mix(salmara_hash(i + vec3(0.0, 1.0, 0.0)), salmara_hash(i + vec3(1.0, 1.0, 0.0)), f.x), f.y),
			mix(mix(salmara_hash(i + vec3(0.0, 0.0, 1.0)), salmara_hash(i + vec3(1.0, 0.0, 1.0)), f.x),
			mix(salmara_hash(i + vec3(0.0, 1.0, 1.0)), salmara_hash(i + vec3(1.0, 1.0, 1.0)), f.x), f.y), f.z);
}

void fragment() {
	vec4 base = albedo;
	if (use_albedo_texture) {
		vec4 t = world_triplanar ? salmara_tri(albedo_texture, v_tri_pos, v_tri_weights) : texture(albedo_texture, UV);
		if (texture_detail < 0.999) {
			// The smallest mip is the texture's average colour: pull the texture towards it.
			t.rgb = mix(textureLod(albedo_texture, vec2(0.5), 14.0).rgb, t.rgb, texture_detail);
		}
		base *= t;
	}
	if (use_vertex_color) {
		base *= COLOR;
	}
	if (grain > 0.0) {
		vec3 gp = v_grain_pos * grain_scale;
		float g = salmara_noise(gp) * 0.65 + salmara_noise(gp * 2.7 + vec3(7.1)) * 0.35;
		base.rgb *= 1.0 + (g - 0.5) * 2.0 * grain;
	}
	ALBEDO = base.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = specular;
	if (use_normal_texture) {
		NORMAL_MAP = world_triplanar ? salmara_tri(normal_texture, v_tri_pos, v_tri_weights).rgb : texture(normal_texture, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	if (foot_shade > 0.0) {
		AO = mix(1.0 - foot_shade, 1.0, smoothstep(0.0, foot_height, v_height));
		AO_LIGHT_AFFECT = 0.45;
	}
	EMISSION = emission.rgb * emission_energy;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + wrap) / (1.0 + wrap), 0.0, 1.0);
	float painted = smoothstep(0.5 - band_softness * 0.5, 0.5 + band_softness * 0.5, wrapped);
	float shade = mix(wrapped, painted, band) * ATTENUATION;
	// LIGHT_COLOR already holds energy * PI (Godot's PBR convention), so divide it back out.
	vec3 light_rgb = LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += light_rgb * shade;
	if (rim > 0.0 && LIGHT_IS_DIRECTIONAL) {
		float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		DIFFUSE_LIGHT += light_rgb * fresnel * rim * clamp(ndl + 0.5, 0.0, 1.0) * ATTENUATION;
	}
	if (gloss > 0.0 && ROUGHNESS < 0.8) {
		vec3 h = normalize(VIEW + LIGHT);
		float power = exp2(9.0 * (1.0 - ROUGHNESS) + 2.0);
		float s = smoothstep(0.35, 0.75, pow(clamp(dot(NORMAL, h), 0.0, 1.0), power));
		vec3 tint = mix(vec3(0.6), ALBEDO, METALLIC);
		SPECULAR_LIGHT += light_rgb * s * gloss * (0.8 - ROUGHNESS) * tint * ATTENUATION;
	}
}
