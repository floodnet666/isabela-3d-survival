shader_type spatial;
render_mode cull_disabled, depth_draw_always, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 shallow_tint : source_color = vec4(0.05, 0.26, 0.34, 1.0);
uniform vec4 deep_tint : source_color = vec4(0.02, 0.10, 0.16, 1.0);
uniform float ripple_speed = 0.75;
uniform float refraction_scale = 0.018;

varying vec3 w_pos;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = w_pos.xz;
	float w1 = sin(p.x * 2.1 + TIME * ripple_speed) * cos(p.y * 1.9 - TIME * ripple_speed * 0.8);
	float w2 = sin((p.x + p.y) * 3.4 - TIME * ripple_speed * 1.3);
	vec2 n_off = vec2(w1 + w2 * 0.5, w2 - w1 * 0.5) * 0.06;

	NORMAL = normalize(vec3(n_off.x, 1.0, n_off.y));
	vec2 refr_uv = clamp(SCREEN_UV + n_off * refraction_scale * 10.0, vec2(0.002), vec2(0.998));
	vec3 refr_col = texture(screen_tex, refr_uv).rgb;

	float ndv = clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.2);
	float caustic = pow(max(0.0, 0.5 + 0.5 * sin(p.x * 2.8 + w2 * 2.0) * cos(p.y * 2.6 - w1 * 2.0)), 4.0) * 0.18;

	vec3 water_col = mix(refr_col * shallow_tint.rgb * 1.8, deep_tint.rgb, 0.42);
	water_col += vec3(0.0, 0.85, 1.0) * (fresnel * 0.35 + caustic);

	ALBEDO = water_col;
	ROUGHNESS = 0.05;
	METALLIC = 0.28;
	SPECULAR = 0.92;
	EMISSION = vec3(0.0, 0.22, 0.28) * caustic;
}
