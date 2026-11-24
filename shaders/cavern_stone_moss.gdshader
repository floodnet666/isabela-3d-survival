shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 stone_tint : source_color = vec4(0.48, 0.46, 0.43, 1.0);
uniform vec4 moss_tint : source_color = vec4(0.24, 0.44, 0.20, 1.0);
uniform float uv_scale = 0.22;
uniform float normal_strength = 1.25;
uniform float water_level_y = 7.94;
uniform vec3 oculus_center = vec3(0.0, 8.0, -2.0);
uniform float oculus_radius = 14.0;
uniform float edge_wear_amount = 0.26;
uniform float moss_amount = 0.72;

varying vec3 w_pos;
varying vec3 w_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 blend_w = pow(abs(w_nrm), vec3(4.0));
	blend_w /= max(blend_w.x + blend_w.y + blend_w.z, 0.0001);

	vec2 uv_x = (w_pos.zy + vec2(w_pos.x * 0.25, 0.0)) * uv_scale;
	vec2 uv_y = w_pos.xz * uv_scale;
	vec2 uv_z = (w_pos.xy + vec2(w_pos.z * 0.25, 0.0)) * uv_scale;

	vec3 alb = texture(albedo_tex, uv_x).rgb * blend_w.x
	         + texture(albedo_tex, uv_y).rgb * blend_w.y
	         + texture(albedo_tex, uv_z).rgb * blend_w.z;
	alb *= stone_tint.rgb;

	vec3 nrm = texture(normal_tex, uv_x).rgb * blend_w.x
	         + texture(normal_tex, uv_y).rgb * blend_w.y
	         + texture(normal_tex, uv_z).rgb * blend_w.z;

	float rgh = texture(rough_tex, uv_x).r * blend_w.x
	          + texture(rough_tex, uv_y).r * blend_w.y
	          + texture(rough_tex, uv_z).r * blend_w.z;

	// Edge wear highlight from high-frequency roughness & grazing curvature
	float wear_n = vnoise(w_pos.xz * 0.85 + w_pos.y * 0.65);
	float edge_w = smoothstep(0.58, 0.90, 1.0 - rgh) * wear_n * edge_wear_amount;
	alb = mix(alb, alb * 1.48 + vec3(0.06, 0.055, 0.045), edge_w);

	// Upward-facing moss concentrated near moisture & Oculus sunlight reach
	float up_w = smoothstep(0.45, 0.86, w_nrm.y);
	float patch_n = vnoise(w_pos.xz * 0.38) * 0.65 + vnoise(w_pos.xz * 1.45) * 0.35;
	float d_oc = length(w_pos.xz - oculus_center.xz);
	float sun_reach = exp(-(d_oc * d_oc) / max(1.0, oculus_radius * oculus_radius));
	float wet_reach = 1.0 - smoothstep(water_level_y, water_level_y + 1.8, w_pos.y);
	float moss_mask = clamp(up_w * smoothstep(0.32, 0.72, patch_n + sun_reach * 0.35 + wet_reach * 0.25) * moss_amount, 0.0, 1.0);

	vec3 m_alb = texture(moss_tex, uv_y * 1.6).rgb * moss_tint.rgb;
	vec3 m_nrm = texture(moss_normal_tex, uv_y * 1.6).rgb;
	alb = mix(alb, m_alb, moss_mask);
	nrm = mix(nrm, m_nrm, moss_mask * 0.75);
	rgh = mix(rgh, 0.92, moss_mask);

	// Wet stone zone near shallow water pools
	float wet_mask = 1.0 - smoothstep(water_level_y - 0.15, water_level_y + 0.42, w_pos.y);
	alb *= mix(1.0, 0.52, wet_mask);
	rgh = mix(rgh, 0.16, wet_mask * 0.88);

	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = clamp(rgh, 0.10, 0.98);
	METALLIC = 0.04;
	SPECULAR = mix(0.38, 0.78, wet_mask);
}
