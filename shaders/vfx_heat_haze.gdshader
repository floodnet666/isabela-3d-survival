shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float distortion_strength : hint_range(0.0, 0.04) = 0.009;
uniform float scroll_speed : hint_range(0.2, 6.0) = 2.6;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

void vertex() {
	mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	bb[0].xyz *= sc.x;
	bb[1].xyz *= sc.y;
	bb[2].xyz *= sc.z;
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
}

void fragment() {
	vec2 c = UV - vec2(0.5);
	float falloff = smoothstep(0.42, 0.06, length(c));
	vec2 p = UV * 5.0 + vec2(0.0, TIME * scroll_speed);
	float nx = vnoise(p) - 0.5;
	float ny = vnoise(p + vec2(11.3, 4.7)) - 0.5;
	vec2 offset = vec2(nx, ny) * distortion_strength * falloff * COLOR.a;
	vec3 bg = textureLod(screen_texture, clamp(SCREEN_UV + offset, vec2(0.002), vec2(0.998)), 0.0).rgb;
	ALBEDO = bg;
	ALPHA = falloff * 0.55 * COLOR.a;
}
