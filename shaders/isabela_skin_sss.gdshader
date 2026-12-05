/*
MIT License
Adapted from MatMADNESS HumanShaders (Copyright (c) 2025 MatMADNESS, built upon
RustyRoboticsBV/GodotStandardLightShader) and ibrews/MetaHumanGodot
(Copyright (c) 2026 Alex Coulombe Presents / Agile Lens).
Adapted for SK_Isabela glTF ORM (R=AO, G=Roughness, B=Metallic) & OpenGL Normal maps.
*/

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

group_uniforms albedo;
uniform vec4 albedo : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float skin_exposure : hint_range(0.5, 1.6) = 1.0;
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;

group_uniforms roughness;
uniform float roughness : hint_range(0.05, 1.0) = 0.62;
uniform float specular : hint_range(0.0, 1.0, 0.01) = 0.42;
uniform bool double_specularity = true;
uniform bool has_orm_texture = true;
uniform sampler2D texture_orm : hint_default_white, filter_linear_mipmap, repeat_enable;

group_uniforms normal;
uniform bool has_normal_texture = true;
uniform bool invert_normal_y = false;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_strength : hint_range(0.0, 3.0) = 1.0;

group_uniforms ambient_occlusion;
uniform bool use_ambient_occlusion = true;
uniform float ao_strength : hint_range(0.0, 2.0) = 0.55;
uniform float ao_block_light : hint_range(0.0, 1.0) = 0.35;

group_uniforms subsurface_scattering;
uniform bool use_subsurface_scattering = true;
uniform float subsurface_scattering_strength : hint_range(0.0, 1.0, 0.01) = 0.35;
uniform float skin_smoothness : hint_range(0.0, 6.0) = 2.0;
uniform float skin_fallof_smoothness : hint_range(0.7, 2.0, 0.01) = 1.05;
uniform float sss_depth_scale : hint_range(1.0, 16.0) = 6.0;
uniform bool tinted_shadow_penumbra = true;

varying mat3 TBN;
varying vec3 final_albedo;
varying float final_metallic;
varying float ao;
varying float linear_depth;

vec3 overlay_blend(vec3 base, vec3 blend) {
	vec3 limit = step(0.5, base);
	return mix(2.0 * base * blend, 1.0 - 2.0 * (1.0 - base) * (1.0 - blend), limit);
}

vec3 sample_skin_normal(vec2 uv, float lod_bias) {
	if (!has_normal_texture) {
		return normalize(TBN * vec3(0.0, 0.0, 1.0));
	}
	vec3 nmap = textureLod(texture_normal, uv, lod_bias).rgb;
	nmap = mix(vec3(0.5, 0.5, 1.0), nmap, normal_strength);
	float gy = invert_normal_y ? (1.0 - nmap.g) : nmap.g;
	vec3 n_tan = vec3(nmap.r * 2.0 - 1.0, gy * 2.0 - 1.0, max(0.15, nmap.b * 2.0 - 1.0));
	return normalize(TBN * n_tan);
}

float screen_space_dither(vec2 screen_pos) {
	return fract(dot(vec2(171.0, 231.0), screen_pos) / 53.2);
}

void fragment() {
	vec2 base_uv = UV;
	TBN = mat3(TANGENT, BINORMAL, NORMAL);

	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, FRAGCOORD.z);
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view.xyz /= max(abs(view.w), 0.0001);
	linear_depth = clamp(1.0 + (view.z / sss_depth_scale), 0.0, 1.0);
	float smooth_depth = smoothstep(0.0, 0.6, linear_depth);

	vec3 orm = has_orm_texture ? texture(texture_orm, base_uv).rgb : vec3(1.0, 0.85, 0.0);
	ao = orm.r;
	float rough_tex = orm.g;
	final_metallic = orm.b * 0.08;

	vec4 albedo_tex = texture(texture_albedo, base_uv);
	final_albedo = clamp(albedo.rgb * albedo_tex.rgb * skin_exposure, vec3(0.0), vec3(1.5));
	ALBEDO = final_albedo * (1.0 - final_metallic);

	SPECULAR = clamp(specular, 0.0, 1.0);
	if (use_ambient_occlusion) {
		SPECULAR *= mix(1.0, ao, ao_strength * 0.5);
	}
	ROUGHNESS = clamp(rough_tex * roughness, 0.08, 1.0);

	if (has_normal_texture) {
		vec3 n_final = texture(texture_normal, base_uv).rgb;
		if (invert_normal_y) {
			n_final.g = 1.0 - n_final.g;
		}
		NORMAL_MAP = n_final;
		NORMAL_MAP_DEPTH = normal_strength;
	}

	if (use_ambient_occlusion) {
		AO = mix(1.0, ao, clamp(ao_strength, 0.0, 1.0));
		AO_LIGHT_AFFECT = ao_block_light * 0.4;
	}

	if (use_subsurface_scattering && smooth_depth > 0.0) {
		float dither = mix(0.85, 1.15, screen_space_dither(FRAGCOORD.xy));
		float sss_ao = use_ambient_occlusion ? mix(1.0, ao, 0.5) : 1.0;
		SSS_STRENGTH = subsurface_scattering_strength * 1.8 * dither * sss_ao * smooth_depth;
	}
}

float distribution_ggx(float cos_theta_m, float alpha) {
	float a2 = alpha * alpha;
	float d = 1.0 + (a2 - 1.0) * cos_theta_m * cos_theta_m;
	return a2 / max(PI * d * d, 0.0001);
}

float geometry_ggx(float ndotl, float ndotv, float alpha) {
	return 0.5 / max(mix(2.0 * ndotl * ndotv, ndotl + ndotv, alpha), 0.0001);
}

float schlick_fresnel(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}

void light() {
	vec3 light_col = LIGHT_COLOR / PI;
	vec3 h_vec = normalize(VIEW + LIGHT);
	float ndotl = max(dot(NORMAL, LIGHT), 0.0);
	float ndotv = max(dot(NORMAL, VIEW), 0.0);
	float ndoth = max(dot(NORMAL, h_vec), 0.0);
	float ldoth = max(dot(LIGHT, h_vec), 0.0);

	float wrap = 0.5;
	float normal_depth = max(1.5 - linear_depth, 1.0);
	float s = skin_smoothness;
	vec3 dn_r = sample_skin_normal(UV, (1.0 * s) * normal_depth);
	vec3 dn_g = sample_skin_normal(UV, (0.75 * s) * normal_depth);
	vec3 dn_b = sample_skin_normal(UV, (0.55 * s) * normal_depth);

	float sf = skin_fallof_smoothness;
	float wr = smoothstep(0.40 / sf, 1.2 * sf, dot(dn_r, LIGHT) * wrap + (1.0 - wrap));
	float wg = smoothstep(0.425 / sf, 1.2 * sf, dot(dn_g, LIGHT) * wrap + (1.0 - wrap));
	float wb = smoothstep(0.44 / sf, 1.2 * sf, dot(dn_b, LIGHT) * wrap + (1.0 - wrap));
	vec3 diff_light = vec3(wr, wg, wb);
	if (use_ambient_occlusion) {
		diff_light *= mix(1.0, ao, ao_block_light);
	}

	vec3 att = vec3(ATTENUATION);
	if (tinted_shadow_penumbra) {
		att = overlay_blend(min(vec3(ATTENUATION), 1.0), vec3(1.18, 0.84, 0.66)) * max(ATTENUATION, 0.35);
	}
	DIFFUSE_LIGHT += diff_light * att * light_col;

	float dielectric = 0.04 * specular * specular;
	vec3 f0 = mix(vec3(dielectric), final_albedo, vec3(final_metallic));
	float f90 = clamp(50.0 * f0.g, 0.0, 1.0);
	vec3 F = f0 + (f90 - f0) * schlick_fresnel(ldoth);

	float alpha = ROUGHNESS * ROUGHNESS;
	float D = distribution_ggx(ndoth, alpha);
	float G = geometry_ggx(ndotl, ndotv, alpha);
	vec3 spec_brdf = max(ndotl * D * G * F, 0.0);
	if (double_specularity) {
		float a2 = min(alpha + 0.28, 1.0);
		float D2 = distribution_ggx(ndoth, a2);
		float G2 = geometry_ggx(ndotl, ndotv, a2);
		vec3 spec_brdf2 = max(ndotl * D2 * G2 * F, 0.0);
		spec_brdf = mix(spec_brdf2, spec_brdf, 0.62) * 1.45;
	}
	SPECULAR_LIGHT += spec_brdf * LIGHT_COLOR * ATTENUATION;
	if (use_ambient_occlusion) {
		SPECULAR_LIGHT *= mix(1.0, ao, ao_block_light);
	}
}
