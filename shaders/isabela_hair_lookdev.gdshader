/*
MIT License
Adapted from ibrews/MetaHumanGodot hair_card.gdshader (Copyright (c) 2026 Alex Coulombe Presents).
Preserves SK_Isabela strand diffuse/normal/ORM while allowing live Look-Dev color & root darkening.
*/

shader_type spatial;
render_mode cull_disabled, alpha_to_coverage, diffuse_burley, specular_schlick_ggx;

uniform vec4 hair_color : source_color = vec4(0.85, 0.30, 0.10, 1.0);
uniform float hair_tint_strength : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_texture = true;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_orm_texture = true;
uniform sampler2D texture_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float alpha_threshold : hint_range(0.05, 0.95) = 0.45;
uniform float root_darkening : hint_range(0.0, 1.0) = 0.35;
uniform float roughness_val : hint_range(0.1, 1.0) = 0.55;
uniform float specular_val : hint_range(0.0, 1.0) = 0.32;

void fragment() {
	vec4 base_tex = texture(texture_albedo, UV);
	float a = smoothstep(alpha_threshold - 0.08, alpha_threshold + 0.08, base_tex.a);
	if (a <= 0.005) {
		discard;
	}

	// Preserve strand brightness variation when recoloring hair
	float luma = dot(base_tex.rgb, vec3(0.299, 0.587, 0.114));
	vec3 recolored = hair_color.rgb * clamp(luma * 1.95 + 0.12, 0.15, 1.45);
	vec3 col = mix(base_tex.rgb, recolored, hair_tint_strength);

	float darken = mix(1.0 - root_darkening, 1.0, clamp(base_tex.a * 1.15, 0.0, 1.0));
	ALBEDO = col * darken;

	float orm_rough = has_orm_texture ? texture(texture_orm, UV).g : 1.0;
	ROUGHNESS = clamp(roughness_val * mix(0.75, 1.15, orm_rough), 0.12, 1.0);
	SPECULAR = specular_val;
	METALLIC = 0.0;
	if (has_normal_texture) {
		NORMAL_MAP = texture(texture_normal, UV).rgb;
		NORMAL_MAP_DEPTH = 0.85;
	}
	ALPHA = a;
}
