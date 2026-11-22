shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 core_color : source_color = vec3(1.0, 0.94, 0.68);
uniform vec3 mid_color : source_color = vec3(1.0, 0.42, 0.06);
uniform vec3 edge_color : source_color = vec3(0.55, 0.06, 0.01);
uniform float emission_boost : hint_range(0.5, 10.0) = 3.8;
uniform float scroll_speed : hint_range(0.2, 6.0) = 2.4;
uniform float soft_depth_fade : hint_range(0.02, 2.0) = 0.45;

varying vec2 v_particle_data;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 43.17);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.05 + vec2(7.3, 13.9);
		a *= 0.5;
	}
	return v / 0.875;
}

void vertex() {
	float angle = INSTANCE_CUSTOM.x;
	float ca = cos(angle);
	float sa = sin(angle);
	mat4 bb = mat4(
		INV_VIEW_MATRIX[0],
		INV_VIEW_MATRIX[1],
		INV_VIEW_MATRIX[2],
		MODEL_MATRIX[3]
	);
	mat4 rot_z = mat4(
		vec4(ca, -sa, 0.0, 0.0),
		vec4(sa, ca, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		vec4(0.0, 0.0, 0.0, 1.0)
	);
	bb = bb * rot_z;
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	bb[0].xyz *= sc.x;
	bb[1].xyz *= sc.y;
	bb[2].xyz *= sc.z;
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
	v_particle_data = vec2(INSTANCE_CUSTOM.y, INSTANCE_CUSTOM.z);
}

void fragment() {
	vec2 uv = UV;
	float life = clamp(v_particle_data.x, 0.0, 1.0);
	float seed = v_particle_data.y * 17.3;

	// Tapered teardrop flame mask (wider near bottom, licking tongues upward)
	vec2 centered = vec2(uv.x - 0.5, uv.y - 0.52);
	float y_taper = mix(0.95, 1.85, clamp(1.0 - uv.y, 0.0, 1.0));
	float radial = length(vec2(centered.x * y_taper * 2.1, centered.y * 1.85));

	vec2 flow_uv = vec2(uv.x * 2.8 + seed, uv.y * 3.2 + TIME * scroll_speed + seed * 0.7);
	float warp = fbm3(flow_uv * 0.85) * 0.34;
	float tongues = fbm3(flow_uv * 1.45 + vec2(warp, TIME * scroll_speed * 0.65));

	float shape = (1.0 - radial) + (tongues - 0.48) * 0.68;
	float edge_contain = smoothstep(0.49, 0.30, length(uv - vec2(0.5)));
	float erode = mix(0.20, 0.74, life);
	float alpha_mask = smoothstep(erode, erode + 0.28, shape) * edge_contain * COLOR.a;

	// Soft depth fade against terrain/props
	float raw_d = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = vp.z / max(abs(vp.w), 1e-5);
	float depth_fade = clamp((VERTEX.z - scene_z) / max(soft_depth_fade, 0.01), 0.0, 1.0);
	if (raw_d <= 0.00001) {
		depth_fade = 1.0;
	}

	float heat = clamp((shape - erode) * 1.65 + (1.0 - uv.y) * 0.25, 0.0, 1.0);
	vec3 col = mix(edge_color, mid_color, smoothstep(0.05, 0.52, heat));
	col = mix(col, core_color, smoothstep(0.55, 0.94, heat));
	col *= COLOR.rgb;

	ALBEDO = col * emission_boost;
	ALPHA = clamp(alpha_mask * depth_fade, 0.0, 1.0);
}
