shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;

uniform sampler2DArray tex_albedo_arr : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray tex_normal_arr : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray tex_rough_arr : filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_ripples_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_ripples_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

uniform float uv_scale_ground = 0.085;
uniform float uv_scale_cliff = 0.055;
uniform float sea_level_m = -12.0;

varying vec3 v_world_pos;
varying vec3 v_world_nrm;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 sample_triplanar_arr(sampler2DArray arr, float layer_idx, vec3 wp, vec3 wn, float sc) {
	vec3 w = pow(abs(wn), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	return texture(arr, vec3(wp.zy * sc, layer_idx)).rgb * w.x
		+ texture(arr, vec3(wp.xz * sc, layer_idx)).rgb * w.y
		+ texture(arr, vec3(wp.xy * sc, layer_idx)).rgb * w.z;
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float macro_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

vec3 layer_tint(int idx) {
	if (idx == 0) return vec3(0.96, 0.84, 0.68);
	if (idx == 1) return vec3(1.06, 0.82, 0.52);
	if (idx == 2) return vec3(0.96, 0.99, 1.04);
	if (idx == 3) return vec3(0.42, 0.34, 0.32);
	if (idx == 4) return vec3(0.68, 0.78, 0.88);
	if (idx == 5) return vec3(0.58, 0.92, 0.46);
	if (idx == 6) return vec3(0.54, 0.50, 0.46);
	return vec3(0.52, 0.48, 0.44);
}

void fragment() {
	float w[8];
	w[0] = max(COLOR.r, 0.0);
	w[1] = max(COLOR.g, 0.0);
	w[2] = max(COLOR.b, 0.0);
	w[3] = max(COLOR.a, 0.0);
	w[4] = max(UV.x, 0.0);
	w[5] = max(UV.y, 0.0);
	w[6] = max(UV2.x, 0.0);
	float road_w = clamp(UV2.y, 0.0, 1.0);

	float bio_sum = w[0] + w[1] + w[2] + w[3] + w[4] + w[5] + w[6];
	float inv_b = 1.0 / max(bio_sum, 0.0001);
	for (int i = 0; i < 7; i++) {
		w[i] = w[i] * inv_b * (1.0 - road_w);
	}
	w[7] = road_w;

	float cliff_w = smoothstep(0.84, 0.62, v_world_nrm.y);
	float ground_scale = 1.0 - cliff_w;
	vec2 uv_g = v_world_pos.xz * uv_scale_ground;

	vec3 albedo = vec3(0.0);
	vec3 nrm = vec3(0.0);
	float rough = 0.0;
	float metal = w[4] * ground_scale * 0.42;

	for (int i = 0; i < 8; i++) {
		float wi = w[i] * ground_scale;
		if (wi > 0.01) {
			float fi = float(i);
			vec2 uvi = (i == 7) ? (uv_g * 1.15) : uv_g;
			albedo += texture(tex_albedo_arr, vec3(uvi, fi)).rgb * layer_tint(i) * wi;
			nrm += texture(tex_normal_arr, vec3(uvi, fi)).rgb * wi;
			rough += texture(tex_rough_arr, vec3(uvi, fi)).r * wi;
		}
	}

	if (cliff_w > 0.01) {
		albedo += sample_triplanar_arr(tex_albedo_arr, 8.0, v_world_pos, v_world_nrm, uv_scale_cliff) * vec3(0.66, 0.58, 0.54) * cliff_w;
		nrm += sample_triplanar_arr(tex_normal_arr, 8.0, v_world_pos, v_world_nrm, uv_scale_cliff) * cliff_w;
		rough += sample_triplanar_arr(tex_rough_arr, 8.0, v_world_pos, v_world_nrm, uv_scale_cliff).r * cliff_w;
	}

	float macro_v = 0.88 + 0.24 * macro_noise(v_world_pos.xz * 0.014);
	albedo *= macro_v;

	float wet_mask = 1.0 - smoothstep(sea_level_m - 0.5, sea_level_m + 1.2, v_world_pos.y);
	albedo = mix(albedo, albedo * vec3(0.55, 0.52, 0.48), wet_mask * 0.55);
	float ash_mask = 1.0 - smoothstep(sea_level_m - 6.0, sea_level_m + 0.5, v_world_pos.y);
	albedo = mix(albedo, vec3(0.14, 0.09, 0.06), ash_mask * 0.65);

	float sand_w = clamp((w[0] + w[1]) * ground_scale, 0.0, 1.0);
	if (sand_w > 0.05) {
		vec2 rip_uv = v_world_pos.xz * 0.24;
		vec3 rip_n = texture(sand_ripples_normal, rip_uv).rgb;
		float rip_r = texture(sand_ripples_rough, rip_uv).r;
		nrm = mix(nrm, rip_n, sand_w * 0.72);
		rough = mix(rough, rip_r, sand_w * 0.68);
	}

	ALBEDO = albedo;
	NORMAL_MAP = normalize(max(nrm, vec3(0.001)));
	NORMAL_MAP_DEPTH = mix(0.80, 1.15, sand_w);
	ROUGHNESS = clamp(mix(rough, 0.28, wet_mask * 0.45), 0.22, 0.96);
	METALLIC = clamp(metal, 0.0, 0.65);
	SPECULAR = mix(0.42, 0.70, sand_w);
}
