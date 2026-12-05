shader_type canvas_item;

uniform vec4 navy_color : source_color = vec4(0.031, 0.043, 0.141, 1.0);
uniform vec4 magenta_glow : source_color = vec4(0.431, 0.094, 0.349, 1.0);
uniform vec4 teal_glow : source_color = vec4(0.047, 0.220, 0.380, 1.0);
uniform float base_alpha : hint_range(0.0, 1.0) = 0.88;
uniform float grid_alpha : hint_range(0.0, 0.25) = 0.075;
uniform float grid_scale : hint_range(8.0, 96.0) = 32.0;

void fragment() {
	vec2 uv = UV;
	vec3 col = navy_color.rgb;

	float d_mag_top = length((uv - vec2(0.48, 0.08)) * vec2(1.0, 1.6));
	float d_mag_bot = length((uv - vec2(0.86, 0.88)) * vec2(1.1, 1.5));
	float d_teal_l = length((uv - vec2(0.16, 0.45)) * vec2(1.2, 1.3));
	float d_teal_r = length((uv - vec2(0.88, 0.24)) * vec2(1.2, 1.4));

	col += magenta_glow.rgb * (exp(-d_mag_top * d_mag_top * 3.8) * 0.62 + exp(-d_mag_bot * d_mag_bot * 4.2) * 0.48);
	col += teal_glow.rgb * (exp(-d_teal_l * d_teal_l * 3.5) * 0.55 + exp(-d_teal_r * d_teal_r * 4.0) * 0.65);

	// 45-degree diagonal dashed diamond grid
	vec2 px = FRAGCOORD.xy / grid_scale;
	vec2 rot = vec2(px.x + px.y, px.x - px.y);
	vec2 f = abs(fract(rot) - 0.5);
	float line_a = 1.0 - smoothstep(0.0, 0.045, f.x);
	float line_b = 1.0 - smoothstep(0.0, 0.045, f.y);
	float dash_a = step(0.35, fract(rot.y * 3.0));
	float dash_b = step(0.35, fract(rot.x * 3.0));
	float grid = max(line_a * dash_a, line_b * dash_b);
	col += vec3(0.45, 0.88, 1.0) * grid * grid_alpha;

	// Subtle vignette
	float vig = length(uv - vec2(0.5)) * 1.15;
	col *= mix(1.06, 0.78, clamp(vig * vig, 0.0, 1.0));

	COLOR = vec4(col, base_alpha);
}
