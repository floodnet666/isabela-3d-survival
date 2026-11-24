shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform sampler2D holo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 holo_color : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform vec4 sub_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform float emission_strength = 2.6;
uniform float scanline_density = 180.0;
uniform float flicker_speed = 11.0;
uniform float edge_fade = 0.08;
uniform float scroll_speed = 0.0;

void fragment() {
	vec2 uv = sub_rect.xy + UV * sub_rect.zw;
	uv.x = fract(uv.x + TIME * scroll_speed);
	float tex_val = texture(holo_tex, uv).r;

	float scan = 0.72 + 0.28 * sin(UV.y * scanline_density - TIME * 5.5);
	float pulse = 0.82 + 0.18 * sin(TIME * 2.2);
	float flicker = 0.91 + 0.09 * sin(TIME * flicker_speed) * cos(TIME * 3.7);

	float ex = smoothstep(0.0, edge_fade, UV.x) * smoothstep(1.0, 1.0 - edge_fade, UV.x);
	float ey = smoothstep(0.0, edge_fade, UV.y) * smoothstep(1.0, 1.0 - edge_fade, UV.y);
	float frame_alpha = ex * ey;

	float glow_mask = smoothstep(0.08, 0.68, tex_val);
	float intensity = (glow_mask * 0.92 + 0.05) * scan * pulse * flicker * frame_alpha;

	ALBEDO = holo_color.rgb * intensity * emission_strength;
	ALPHA = clamp(intensity, 0.0, 1.0);
}
