shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform vec4 beam_color : source_color = vec4(1.0, 0.91, 0.72, 1.0);
uniform float beam_energy = 0.38;

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float fres = pow(abs(dot(n, v)), 1.75);
	float v_fade = smoothstep(0.0, 0.20, UV.y) * smoothstep(1.0, 0.18, UV.y);

	float streak_a = 0.78 + 0.22 * sin(UV.x * 37.7 + TIME * 0.35 + UV.y * 5.0);
	float streak_b = 0.82 + 0.18 * sin(UV.x * 62.8 - TIME * 0.22 + UV.y * 9.0);
	float dust = 0.90 + 0.10 * sin(UV.y * 42.0 - TIME * 1.4);

	float alpha = fres * v_fade * streak_a * streak_b * dust * beam_energy;
	ALBEDO = beam_color.rgb * alpha;
	ALPHA = clamp(alpha, 0.0, 0.75);
}
