shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;

group_uniforms Optics_And_Colors;
uniform vec3 shallow_color : source_color = vec3(0.06, 0.16, 0.19);
uniform vec3 deep_color : source_color = vec3(0.015, 0.04, 0.06);
uniform vec3 subsurface_teal : source_color = vec3(0.04, 0.24, 0.26);
// Absorcao fisica RGB (vermelho absorve rapido, azul penetra mais)
uniform vec3 absorption_rgb = vec3(0.48, 0.14, 0.07);
uniform float absorption_density : hint_range(0.05, 5.0) = 1.65;
uniform float refraction_strength : hint_range(0.0, 0.25) = 0.055;
uniform float base_roughness : hint_range(0.005, 0.12) = 0.018;
uniform float sss_strength : hint_range(0.0, 2.0) = 0.55;

group_uniforms Lighting_And_Caustics;
// Direcao apontando PARA o sol (+basis.z da DirectionalLight3D)
uniform vec3 sun_direction = vec3(0.45, 0.80, 0.35);
uniform float caustic_strength : hint_range(0.0, 2.0) = 0.65;
uniform float caustic_scale : hint_range(0.2, 4.0) = 1.35;
uniform float caustic_chromatic : hint_range(0.0, 0.05) = 0.012;

group_uniforms Wind_And_Waves;
uniform vec2 wind_direction = vec2(0.82, 0.57);
uniform float swell_height : hint_range(0.0, 0.08) = 0.014;
uniform float organic_wave_strength : hint_range(0.0, 0.25) = 0.055;
uniform float micro_wave_amp : hint_range(0.0, 0.1) = 0.018;
uniform float micro_wave_speed : hint_range(0.0, 2.0) = 0.18;

group_uniforms Interaction_Ripples;
uniform vec2 ripple_center_0 = vec2(0.02, 0.20);   // Player
uniform vec2 ripple_center_1 = vec2(999.0, 999.0); // Nearest enemy 1
uniform vec2 ripple_center_2 = vec2(999.0, 999.0); // Nearest enemy 2
uniform vec2 ripple_center_3 = vec2(999.0, 999.0); // Nearest enemy 3
uniform float ripple_amp : hint_range(0.0, 0.2) = 0.036;
uniform float ripple_freq : hint_range(1.0, 40.0) = 20.0;
uniform float ripple_speed : hint_range(0.0, 10.0) = 2.8;
uniform float ripple_radius : hint_range(0.2, 6.0) = 1.65;
uniform float ripple_damping : hint_range(0.1, 4.0) = 1.35;
uniform vec2 impact_center = vec2(999.0, 999.0);
uniform float impact_age = 99.0;
uniform float impact_strength = 0.0;

group_uniforms Contact_Foam;
uniform vec3 foam_color : source_color = vec3(0.84, 0.89, 0.92);
uniform float contact_foam_depth : hint_range(0.0, 0.25) = 0.05;
uniform float contact_foam_amount : hint_range(0.0, 1.0) = 0.48;

varying vec3 world_pos;

// --- Hash & Gradient Noise 2D com Derivada Analitica Exata ---
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	float a = fract((p3.x + p3.y) * p3.z) * 6.2831853;
	return vec2(cos(a), sin(a));
}

// Retorna vec3(valor [-1..1], d/dx, d/dz)
vec3 gnoise_grad(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);

	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);

	vec2 ga = hash22(i);
	vec2 gb = hash22(i + vec2(1.0, 0.0));
	vec2 gc = hash22(i + vec2(0.0, 1.0));
	vec2 gd = hash22(i + vec2(1.0, 1.0));

	float va = dot(ga, f);
	float vb = dot(gb, f - vec2(1.0, 0.0));
	float vc = dot(gc, f - vec2(0.0, 1.0));
	float vd = dot(gd, f - vec2(1.0, 1.0));

	float k0 = va;
	float k1 = vb - va;
	float k2 = vc - va;
	float k3 = va - vb - vc + vd;

	float val = k0 + k1 * u.x + k2 * u.y + k3 * u.x * u.y;
	vec2 grad = ga + u.x * (gb - ga) + u.y * (gc - ga)
		+ u.x * u.y * (ga - gb - gc + gd)
		+ du * (vec2(k1, k2) + k3 * u.yx);

	return vec3(val, grad);
}

// FBM direcional de 4 oitavas com fade de alta frequencia por distancia (anti-aliasing especular)
vec2 water_fbm_grad(vec2 p, vec2 wdir, float t, float dist_fade) {
	vec2 grad = vec2(0.0);
	float amp = 0.50;
	mat2 rot = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));
	mat2 m = mat2(1.0);

	for (int i = 0; i < 4; i++) {
		float speed_mul = 1.0 + float(i) * 0.42;
		vec2 flow = wdir * (t * speed_mul) + vec2(float(i) * 3.7, float(i) * -2.3);
		float lod = (i >= 2) ? dist_fade : 1.0;
		vec3 n = gnoise_grad(m * p + flow);
		grad += (transpose(m) * n.yz) * (amp * lod);
		m = rot * m * 2.07;
		amp *= 0.48;
	}
	return grad;
}

// --- Ondas Trochoidais (Gerstner) para o Vertex + Gradiente Analitico ---
vec3 swell_displacement(vec2 xz, float t) {
	vec2 d1 = normalize(vec2(0.85, 0.52));
	vec2 d2 = normalize(vec2(-0.55, 0.83));
	float p1 = dot(xz, d1) * 0.58 + t * 0.95;
	float p2 = dot(xz, d2) * 0.82 - t * 0.72;
	float a1 = swell_height * 0.62;
	float a2 = swell_height * 0.38;

	vec3 disp = vec3(0.0);
	disp.y = sin(p1) * a1 + sin(p2) * a2;
	disp.xz = (d1 * cos(p1) * a1 + d2 * cos(p2) * a2) * 0.85;
	return disp;
}

vec2 swell_gradient(vec2 xz, float t) {
	vec2 d1 = normalize(vec2(0.85, 0.52));
	vec2 d2 = normalize(vec2(-0.55, 0.83));
	float p1 = dot(xz, d1) * 0.58 + t * 0.95;
	float p2 = dot(xz, d2) * 0.82 - t * 0.72;
	float a1 = swell_height * 0.62;
	float a2 = swell_height * 0.38;
	return d1 * (cos(p1) * a1 * 0.58) + d2 * (cos(p2) * a2 * 0.82);
}

// --- Ondas Concentricas Fisicas (Decaimento 2D + Harmonico Capilar + Perturbacao Organica) ---
vec2 concentric_grad(vec2 p, vec2 center, float t, float organic_warp) {
	vec2 d = p - center;
	float raw_dist = length(d);
	if (raw_dist < 0.03 || raw_dist > ripple_radius) {
		return vec2(0.0);
	}
	float dist = raw_dist + organic_warp * 0.032;
	float energy = inversesqrt(raw_dist + 0.14) * exp(-raw_dist * ripple_damping);
	float edge_fade = (1.0 - smoothstep(ripple_radius * 0.55, ripple_radius, raw_dist))
		* smoothstep(0.03, 0.11, raw_dist);

	float phase = dist * ripple_freq - t * ripple_speed;
	float wave_deriv = cos(phase) + 0.30 * cos(phase * 2.0 + 0.75);
	float deriv = wave_deriv * ripple_freq * ripple_amp * energy * edge_fade;
	return (d / raw_dist) * deriv;
}

// --- Onda de Impacto Propagante (Salto / Pouso / Dash) ---
vec2 impact_wave(vec2 p, vec2 center, float age, float strength, float organic_warp, out float out_foam) {
	out_foam = 0.0;
	if (age < 0.0 || age >= 1.35 || strength <= 0.01) {
		return vec2(0.0);
	}
	vec2 d = p - center;
	float raw_dist = length(d);
	if (raw_dist < 0.02 || raw_dist > 7.5) {
		return vec2(0.0);
	}
	float ring_r = 0.18 + age * 4.4;
	float dist = raw_dist + organic_warp * 0.045;
	float delta_r = dist - ring_r;
	float env = exp(-delta_r * delta_r * 5.2) * exp(-age * 1.85) * clamp(strength, 0.5, 2.0);
	if (env < 0.01) {
		return vec2(0.0);
	}
	out_foam = smoothstep(0.16, 0.72, env) * 0.72;
	float deriv = cos(delta_r * 13.5) * 0.22 * env;
	return (d / raw_dist) * deriv;
}

// --- Causticas Celulares (Voronoi Suave) ---
float voronoi_cell(vec2 x) {
	vec2 n = floor(x);
	vec2 f = fract(x);
	float md = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g) * 0.42 + 0.5;
			vec2 r = g + o - f;
			float d = dot(r, r);
			md = min(md, d);
		}
	}
	return sqrt(md);
}

float caustic_layer(vec2 p, float t) {
	float c1 = voronoi_cell(p + vec2(t * 0.22, -t * 0.16));
	float c2 = voronoi_cell(p * 1.18 + vec2(-t * 0.19, t * 0.24) + vec2(4.1, 2.7));
	return pow(clamp(c1 * c2 * 1.35, 0.0, 1.0), 3.4);
}

// --- Reconstrucao de Profundidade (Forward+ / Mobile / Compatibility) ---
bool is_sky_raw_depth(float raw_depth) {
#ifdef CURRENT_RENDERER
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return raw_depth >= 0.99999;
#else
	return raw_depth <= 0.00001;
#endif
#else
	return raw_depth <= 0.00001;
#endif
}

vec3 view_pos_from_depth(vec2 uv, float raw_depth, mat4 inv_proj) {
#ifdef CURRENT_RENDERER
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(uv, raw_depth) * 2.0 - 1.0;
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_depth);
#endif
#else
	vec3 ndc = vec3(uv * 2.0 - 1.0, raw_depth);
#endif
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	float w = (abs(vp.w) < 1e-5) ? 1e-5 : vp.w;
	return vp.xyz / w;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 disp = swell_displacement(wp.xz, TIME);
	if (impact_age >= 0.0 && impact_age < 1.35 && impact_strength > 0.01) {
		float ir = length(wp.xz - impact_center);
		float ring_r = 0.18 + impact_age * 4.4;
		float dr = ir - ring_r;
		float env = exp(-dr * dr * 5.2) * exp(-impact_age * 1.85) * clamp(impact_strength, 0.5, 2.0);
		disp.y += sin(dr * 13.5) * 0.028 * env;
	}
	VERTEX += (inverse(MODEL_MATRIX) * vec4(disp, 0.0)).xyz;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 wdir = normalize(wind_direction + vec2(0.0001));
	float t = TIME * max(micro_wave_speed * 2.8, 0.18);
	float cam_dist = length(VERTEX);

	float micro_lod = 1.0 - smoothstep(5.0, 28.0, cam_dist);

	float gust_raw = gnoise_grad(p * 0.14 + wdir * (TIME * 0.07)).x * 0.5 + 0.5;
	float gust = smoothstep(0.28, 0.78, gust_raw);
	float wind_amp = (organic_wave_strength + micro_wave_amp * 2.0) * mix(0.24, 1.35, gust);

	// 1. Gradiente das ondas macro + vento + micro-ondulacoes capilares
	vec2 grad = swell_gradient(p, TIME);
	grad += water_fbm_grad(p * 1.15, wdir, t, micro_lod) * wind_amp;

	// 2. Ondulacoes concentricas organicas (jogadora + 3 inimigos mais proximos)
	float warp = gnoise_grad(p * 2.6 + vec2(TIME * 0.35, -TIME * 0.25)).x;
	grad += concentric_grad(p, ripple_center_0, TIME, warp);
	grad += concentric_grad(p, ripple_center_1, TIME + 0.35, warp);
	grad += concentric_grad(p, ripple_center_2, TIME + 0.80, warp);
	grad += concentric_grad(p, ripple_center_3, TIME + 1.25, warp);
	float impact_foam = 0.0;
	grad += impact_wave(p, impact_center, impact_age, impact_strength, warp, impact_foam);

	vec3 world_n = normalize(vec3(-grad.x, 1.0, -grad.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Fresnel fisico de Schlick para agua pura (IOR = 1.333 -> F0 = 0.0204)
	float NoV = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.0204 + 0.9796 * pow(1.0 - NoV, 5.0);

	// --- Profundidade Real & Refracao sem Ghosting ---
	float base_raw_depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec3 bed_view_base = view_pos_from_depth(SCREEN_UV, base_raw_depth, INV_PROJECTION_MATRIX);
	bool sky_base = is_sky_raw_depth(base_raw_depth) || (bed_view_base.z > 0.0) || (length(bed_view_base) > 180.0);
	float base_ray_depth = sky_base ? 50.0 : max(length(bed_view_base) - cam_dist, 0.0);

	float ref_depth_factor = clamp(base_ray_depth * 0.65, 0.0, 1.0);
	vec2 ref_offset = vec2(-NORMAL.x, NORMAL.y) * refraction_strength * ref_depth_factor;
	vec2 ref_uv = clamp(SCREEN_UV + ref_offset, vec2(0.002), vec2(0.998));

	float ref_raw_depth = textureLod(depth_texture, ref_uv, 0.0).r;
	vec3 bed_view_ref = view_pos_from_depth(ref_uv, ref_raw_depth, INV_PROJECTION_MATRIX);
	bool ref_valid = !is_sky_raw_depth(ref_raw_depth) && (bed_view_ref.z < VERTEX.z) && (length(bed_view_ref) <= 180.0);

	vec2 final_uv = ref_valid ? ref_uv : SCREEN_UV;
	vec3 bed_view = ref_valid ? bed_view_ref : bed_view_base;
	bool sky_hit = ref_valid ? false : sky_base;

	vec3 bed_world = (INV_VIEW_MATRIX * vec4(bed_view, 1.0)).xyz;
	float vertical_depth = sky_hit ? 50.0 : max(world_pos.y - bed_world.y, 0.0);
	float optical_depth = sky_hit ? 50.0 : max(length(bed_view) - cam_dist, 0.0);

	// --- Lei de Beer-Lambert ---
	vec3 transmittance = exp(-absorption_rgb * absorption_density * optical_depth);
	vec3 water_volume = mix(deep_color, shallow_color, exp(-optical_depth * 0.75));
	vec3 screen_col = textureLod(screen_texture, final_uv, 0.0).rgb;

	// --- Causticas Projetadas no Fundo Real (com paralaxe e dispersao RGB) ---
	vec3 sun_dir = normalize(sun_direction);
	vec3 caustics = vec3(0.0);
	if (!sky_hit && vertical_depth < 8.0) {
		vec2 c_uv = bed_world.xz * caustic_scale + sun_dir.xz * (vertical_depth * 0.40) + grad * 0.35;
		float cr = caustic_layer(c_uv + vec2(caustic_chromatic, 0.0), TIME);
		float cg = caustic_layer(c_uv, TIME);
		float cb = caustic_layer(c_uv - vec2(caustic_chromatic, 0.0), TIME);
		float c_depth_mask = smoothstep(0.015, 0.14, vertical_depth) * exp(-vertical_depth * 0.42);
		float sun_vis = clamp(sun_dir.y * 1.2, 0.15, 1.0);
		caustics = vec3(cr, cg, cb) * caustic_strength * c_depth_mask * sun_vis;
	}

	vec3 lit_bed = screen_col * vec3(0.68, 0.86, 1.0) * (vec3(1.0) + caustics * 1.8);
	vec3 refracted = mix(water_volume, lit_bed, transmittance * 0.45);

	// --- Subsurface Scattering nas cristas e inclinacoes contra a luz ---
	vec3 view_dir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float sss_align = pow(clamp(dot(view_dir_w, -sun_dir + world_n * 0.60), 0.0, 1.0), 3.0);
	float wave_thin = clamp(length(grad) * 1.9, 0.0, 1.0);
	vec3 sss = subsurface_teal * (sss_align * (0.30 + 0.70 * wave_thin) * sss_strength);

	// --- Menisco / Micro-Espuma de Contato (pes, droids, pedras e margem) ---
	float foam_noise = gnoise_grad(p * 28.0 + wdir * (TIME * 0.5)).x * 0.5 + 0.5;
	float edge_ratio = 1.0 - smoothstep(0.003, contact_foam_depth, vertical_depth);
	float contact_foam = smoothstep(0.46, 0.84, edge_ratio * 0.85 + (foam_noise - 0.5) * 0.75)
		* contact_foam_amount * step(0.002, vertical_depth);
	float crest_foam = smoothstep(0.45, 0.78, length(grad) + (foam_noise - 0.5) * 0.25) * 0.28;
	float foam = clamp(contact_foam + crest_foam + impact_foam, 0.0, 1.0);

	// --- Composicao PBR com Conservacao de Energia ---
	float refl_fresnel = max(fresnel, 0.09);
	EMISSION = (refracted + sss) * (1.0 - refl_fresnel) * (1.0 - foam);
	ALBEDO = mix(water_volume * 0.10, foam_color, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.25, 0.05, foam);

	float dist_aa_rough = clamp(cam_dist * 0.002, 0.0, 0.06);
	ROUGHNESS = clamp(mix(base_roughness + gust * 0.018 + dist_aa_rough, 0.78, foam), 0.010, 0.85);
	ALPHA = clamp(smoothstep(0.0, 0.012, vertical_depth) + foam * 0.5, 0.0, 1.0);
}
