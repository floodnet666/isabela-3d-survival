shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform vec3 shallow_color : source_color = vec3(0.08, 0.36, 0.38);
uniform vec3 deep_color : source_color = vec3(0.02, 0.12, 0.16);
uniform vec3 absorption_rgb = vec3(0.42, 0.12, 0.06);
uniform float absorption_density : hint_range(0.05, 5.0) = 1.45;
uniform float refraction_strength : hint_range(0.0, 0.25) = 0.045;
uniform vec3 sun_direction = vec3(0.45, 0.80, 0.35);
uniform float caustic_strength : hint_range(0.0, 2.0) = 0.72;
uniform float radius_m = 22.0;

varying vec3 world_pos;
varying vec2 local_xz;

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	float a = fract((p3.x + p3.y) * p3.z) * 6.2831853;
	return vec2(cos(a), sin(a));
}

vec3 gnoise_grad(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	vec2 ga = hash22(i);
	vec2 gb = hash22(i + vec2(1.0, 0.0));
	vec2 gc = hash22(i + vec2(0.0, 1.0));
	vec2 gd = hash22(i + vec2(1.0, 1.0));
	float k0 = dot(ga, f);
	float k1 = dot(gb, f - vec2(1.0, 0.0)) - k0;
	float k2 = dot(gc, f - vec2(0.0, 1.0)) - k0;
	float k3 = k0 - dot(gb, f - vec2(1.0, 0.0)) - dot(gc, f - vec2(0.0, 1.0)) + dot(gd, f - vec2(1.0, 1.0));
	float val = k0 + k1 * u.x + k2 * u.y + k3 * u.x * u.y;
	vec2 grad = ga + u.x * (gb - ga) + u.y * (gc - ga) + u.x * u.y * (ga - gb - gc + gd) + du * (vec2(k1, k2) + k3 * u.yx);
	return vec3(val, grad);
}

float voronoi_c(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 r = g + hash22(n + g) * 0.42 + 0.5 - f;
			md = min(md, dot(r, r));
		}
	}
	return sqrt(md);
}

vec3 view_pos_from_depth(vec2 uv, float raw_depth, mat4 inv_proj) {
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_depth);
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return vp.xyz / max(abs(vp.w), 1e-5) * sign(vp.w);
}

void vertex() {
	local_xz = VERTEX.xz;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wp.x * 0.45 + TIME * 1.4) * cos(wp.z * 0.42 - TIME * 1.1) * 0.014;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (length(local_xz) > radius_m) {
		discard;
	}
	vec2 p = world_pos.xz;
	float cam_dist = length(VERTEX);
	vec3 g1 = gnoise_grad(p * 1.35 + vec2(TIME * 0.28, TIME * 0.16));
	vec3 g2 = gnoise_grad(p * 2.75 - vec2(TIME * 0.22, -TIME * 0.31));
	vec2 grad = (g1.yz * 0.045 + g2.yz * 0.025);
	vec3 world_n = normalize(vec3(-grad.x, 1.0, -grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	vec2 wave_v = (VIEW_MATRIX * vec4(-grad.x, 0.0, -grad.y, 0.0)).xy;

	float NoV = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - NoV, 5.0);

	float raw_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec3 bed_v = view_pos_from_depth(SCREEN_UV, raw_d, INV_PROJECTION_MATRIX);
	bool sky_base = (raw_d <= 0.00001) || (bed_v.z > 0.0) || (length(bed_v) > 180.0);
	float base_depth = sky_base ? 10.0 : max(length(bed_v) - cam_dist, 0.0);

	vec2 ref_uv = clamp(SCREEN_UV + wave_v * (refraction_strength * 2.6) * clamp(base_depth * 0.6, 0.0, 1.0), vec2(0.002), vec2(0.998));
	float ref_d = textureLod(depth_texture, ref_uv, 0.0).r;
	vec3 bed_ref = view_pos_from_depth(ref_uv, ref_d, INV_PROJECTION_MATRIX);
	bool ref_ok = (ref_d > 0.00001) && (bed_ref.z < VERTEX.z) && (length(bed_ref) <= 180.0);

	vec2 f_uv = ref_ok ? ref_uv : SCREEN_UV;
	vec3 bed_final = ref_ok ? bed_ref : bed_v;
	bool sky_hit = ref_ok ? false : sky_base;
	vec3 bed_world = (INV_VIEW_MATRIX * vec4(bed_final, 1.0)).xyz;
	float v_depth = sky_hit ? 6.0 : max(world_pos.y - bed_world.y, 0.0);
	float o_depth = sky_hit ? 6.0 : max(length(bed_final) - cam_dist, 0.0);

	vec3 trans = exp(-absorption_rgb * absorption_density * o_depth);
	vec3 water_vol = mix(deep_color, shallow_color, exp(-o_depth * 0.7));
	vec3 screen_c = textureLod(screen_texture, f_uv, 0.0).rgb;

	vec3 s_dir = normalize(sun_direction);
	float c1 = voronoi_c(bed_world.xz * 1.2 + vec2(TIME * 0.22, -TIME * 0.16));
	float caust = pow(clamp(c1 * 1.25, 0.0, 1.0), 3.2) * caustic_strength * smoothstep(0.02, 0.18, v_depth) * exp(-v_depth * 0.45);
	vec3 refr = mix(water_vol, screen_c * vec3(0.72, 0.90, 1.0) * (1.0 + caust * 1.4), trans * 0.55);

	float shore_foam = (1.0 - smoothstep(0.005, 0.06, v_depth)) * step(0.002, v_depth) * 0.45;
	EMISSION = refr * (1.0 - max(fresnel, 0.08)) * (1.0 - shore_foam);
	ALBEDO = mix(water_vol * 0.12, vec3(0.86, 0.92, 0.95), shore_foam);
	METALLIC = 0.0;
	SPECULAR = 0.25;
	ROUGHNESS = clamp(mix(0.02, 0.72, shore_foam), 0.015, 0.80);
	ALPHA = clamp(smoothstep(0.0, 0.02, v_depth) + shore_foam * 0.4, 0.0, 1.0);
}
