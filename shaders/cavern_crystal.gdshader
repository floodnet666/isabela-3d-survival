shader_type spatial;
render_mode cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec4 crystal_color : source_color = vec4(0.06, 0.88, 1.0, 1.0);
uniform vec4 core_color : source_color = vec4(0.55, 1.0, 1.0, 1.0);
uniform float emission_energy = 3.8;
uniform float refraction_strength = 0.025;
uniform float pulse_offset = 0.0;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 2.4);

	vec2 refr_uv = clamp(SCREEN_UV + n.xy * refraction_strength, vec2(0.002), vec2(0.998));
	vec3 bg = texture(screen_tex, refr_uv).rgb;

	float pulse = 0.82 + 0.18 * sin(TIME * 2.3 + pulse_offset);
	vec3 body_col = mix(bg * 0.45 + crystal_color.rgb * 0.55, core_color.rgb, ndv * 0.55);

	ALBEDO = body_col;
	ROUGHNESS = 0.08;
	METALLIC = 0.12;
	SPECULAR = 0.90;
	EMISSION = mix(crystal_color.rgb, core_color.rgb, ndv * 0.65 + fresnel * 0.35) * emission_energy * pulse;
}
