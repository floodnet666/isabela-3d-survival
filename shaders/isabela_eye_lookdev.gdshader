/*
MIT License
Adapted from ibrews/MetaHumanGodot eye.gdshader (Copyright (c) 2026 Alex Coulombe Presents).
Works with SK_Isabela single-atlas eyeball texture (M_Isabela_Eyes) adding iris tint,
limbal ring contrast, upper-lid shadow, and wet corneal clearcoat.
*/

shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D texture_albedo : source_color, filter_linear_mipmap;
uniform vec4 iris_color : source_color = vec4(0.22, 0.55, 0.85, 1.0);
uniform float iris_tint_strength : hint_range(0.0, 1.0) = 0.0;
uniform float sclera_brightness : hint_range(0.6, 1.25) = 0.96;
uniform float limbal_amount : hint_range(0.0, 1.0) = 0.35;
uniform float lid_shadow : hint_range(0.0, 1.0) = 0.25;
uniform float roughness_val : hint_range(0.01, 0.6) = 0.04;
uniform float specular_val : hint_range(0.0, 1.0) = 0.95;
uniform float clearcoat_val : hint_range(0.0, 1.0) = 0.90;
uniform float clearcoat_roughness_val : hint_range(0.01, 0.5) = 0.03;

void fragment() {
	vec3 tex_rgb = texture(texture_albedo, UV).rgb;
	float max_c = max(tex_rgb.r, max(tex_rgb.g, tex_rgb.b));
	float min_c = min(tex_rgb.r, min(tex_rgb.g, tex_rgb.b));
	float sat = (max_c - min_c) / max(max_c, 0.001);
	float luma = dot(tex_rgb, vec3(0.299, 0.587, 0.114));

	// Separate iris from pale sclera and deep black pupil
	float not_sclera = smoothstep(0.68, 0.42, luma) * smoothstep(0.04, 0.14, luma);
	float iris_mask = clamp(not_sclera + smoothstep(0.18, 0.35, sat) * smoothstep(0.04, 0.12, luma), 0.0, 1.0);
	float sclera_mask = smoothstep(0.55, 0.78, luma) * (1.0 - smoothstep(0.18, 0.35, sat));

	vec3 tinted_iris = iris_color.rgb * clamp(luma * 2.2 + 0.12, 0.12, 1.35);
	vec3 col = mix(tex_rgb, tinted_iris, iris_mask * iris_tint_strength);
	col = mix(col, col * sclera_brightness, sclera_mask);

	// Subtle dark limbal contrast along iris-sclera boundary
	float limbal = iris_mask * (1.0 - iris_mask) * 4.0;
	col *= 1.0 - limbal_amount * limbal * 0.45;

	// Upper-lid ambient shadow
	col *= 1.0 - lid_shadow * smoothstep(0.58, 0.92, 1.0 - UV.y) * 0.55;

	ALBEDO = col;
	ROUGHNESS = roughness_val;
	SPECULAR = specular_val;
	METALLIC = 0.0;
	CLEARCOAT = clearcoat_val;
	CLEARCOAT_ROUGHNESS = clearcoat_roughness_val;
}
