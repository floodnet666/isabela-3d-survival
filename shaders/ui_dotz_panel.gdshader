shader_type canvas_item;

uniform vec4 glass_color : source_color = vec4(0.031, 0.063, 0.141, 0.82);
uniform vec4 accent_color : source_color = vec4(0.0, 0.941, 1.0, 1.0);
uniform float scanline_alpha : hint_range(0.0, 0.20) = 0.055;
uniform float top_wash_strength : hint_range(0.0, 0.60) = 0.22;
uniform float hatch_width_px : hint_range(0.0, 24.0) = 0.0;
uniform float border_alpha : hint_range(0.0, 1.0) = 0.82;

void fragment() {
	vec2 uv = UV;
	vec2 rect_px = max(vec2(1.0), 1.0 / max(fwidth(uv), vec2(0.0001)));
	vec2 p = uv * rect_px;

	vec3 col = glass_color.rgb;
	// Top luminous cyan/accent gradient wash
	float wash = exp(-uv.y * 4.8) * top_wash_strength;
	col = mix(col, accent_color.rgb, wash);

	// Crisp horizontal scanlines
	float scan = 0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159);
	col += accent_color.rgb * scan * scanline_alpha;

	// Optional 45-degree diagonal left-edge hatch strip
	if (hatch_width_px > 0.5 && p.x < hatch_width_px) {
		float stripe = step(0.5, fract((p.x + p.y) / 9.0));
		col = mix(col * 0.45, accent_color.rgb, stripe * 0.88);
	}

	// 1px outer border + corner micro-brackets
	float bx = min(p.x, rect_px.x - p.x);
	float by = min(p.y, rect_px.y - p.y);
	float edge = step(min(bx, by), 1.25);
	float corner_x = step(bx, 14.0) * step(by, 2.5);
	float corner_y = step(by, 14.0) * step(bx, 2.5);
	float bracket = max(corner_x, corner_y);
	col = mix(col, accent_color.rgb, edge * border_alpha);
	col = mix(col, mix(accent_color.rgb, vec3(1.0), 0.35), bracket * 0.92);

	float alpha = max(glass_color.a, max(edge * border_alpha, bracket * 0.92));
	COLOR = vec4(col, alpha);
}
