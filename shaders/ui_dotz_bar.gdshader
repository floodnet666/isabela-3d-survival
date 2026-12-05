shader_type canvas_item;

uniform float fill_ratio : hint_range(0.0, 1.0) = 1.0;
uniform float segments : hint_range(4.0, 40.0) = 18.0;
uniform float skew_x : hint_range(-0.6, 0.6) = 0.22;
uniform vec4 fill_color : source_color = vec4(1.0, 0.090, 0.333, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.48, 0.62, 1.0);
uniform vec4 track_color : source_color = vec4(0.08, 0.14, 0.24, 0.72);

void fragment() {
	vec2 uv = UV;
	// Skew horizontal coordinate for Dot-Z parallelogram segments
	float sx = clamp(uv.x + (0.5 - uv.y) * skew_x, 0.0, 1.0);
	float cell_f = sx * segments;
	float idx = floor(cell_f);
	float local_x = fract(cell_f);

	// Gap between segments & slim top/bottom margin
	float gap_x = smoothstep(0.06, 0.13, local_x) * (1.0 - smoothstep(0.84, 0.92, local_x));
	float mask_y = smoothstep(0.04, 0.14, uv.y) * (1.0 - smoothstep(0.86, 0.96, uv.y));
	float seg_mask = gap_x * mask_y;

	float seg_center = (idx + 0.5) / segments;
	float active = step(seg_center, max(fill_ratio, 0.0001)) * step(0.001, fill_ratio);

	// Bright leading segment bloom
	float lead = exp(-abs(seg_center - fill_ratio) * segments * 1.4) * active;
	vec3 active_col = mix(fill_color.rgb, glow_color.rgb, 0.30 + 0.55 * lead + (1.0 - uv.y) * 0.18);
	vec3 col = mix(track_color.rgb, active_col, active);
	float a = mix(track_color.a, 0.96, active) * seg_mask;

	// Thin cyan-slate baseline under bar
	float base_line = step(0.92, uv.y) * 0.45;
	col = mix(col, glow_color.rgb, base_line * 0.5);
	a = max(a, base_line * 0.55);

	COLOR = vec4(col, a);
}
