shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec3 ring_color : source_color = vec3(1.0, 0.58, 0.16);
uniform float progress : hint_range(0.0, 1.0) = 0.25;
uniform float energy : hint_range(0.5, 10.0) = 3.8;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	return fract(sin(dot(p, vec2(41.2, 289.7))) * 43758.5453);
}

void fragment() {
	vec2 c = UV - vec2(0.5);
	float r = length(c) * 2.0;
	float ang = atan(c.y, c.x);
	float rays = 0.78 + 0.22 * sin(ang * 14.0 + progress * 4.0) * cos(ang * 9.0 - progress * 2.0);
	float target_r = mix(0.18, 0.94, progress);
	float width = mix(0.16, 0.06, progress);
	float ring = exp(-pow((r - target_r) / max(width, 0.02), 2.0) * 4.5);
	float inner_flash = exp(-r * r * 14.0) * (1.0 - progress);
	float fade = (1.0 - smoothstep(0.65, 1.0, progress)) * smoothstep(1.0, 0.88, r);
	float intensity = (ring * rays + inner_flash * 0.85) * fade;
	ALBEDO = ring_color * energy * intensity;
	ALPHA = clamp(intensity, 0.0, 1.0);
}
