shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec3 flash_color : source_color = vec3(1.0, 0.82, 0.36);
uniform float energy : hint_range(0.5, 10.0) = 4.6;
uniform float fade : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	mat4 bb = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	bb[0].xyz *= sc.x;
	bb[1].xyz *= sc.y;
	bb[2].xyz *= sc.z;
	MODELVIEW_MATRIX = VIEW_MATRIX * bb;
}

void fragment() {
	vec2 c = (UV - vec2(0.5)) * 2.0;
	float r = length(c);
	float ang = atan(c.y, c.x);
	float spikes = pow(abs(cos(ang * 3.0)), 6.0) * 0.72 + pow(abs(cos(ang * 2.0 + 0.7)), 8.0) * 0.48;
	float core = exp(-r * r * 18.0);
	float star = exp(-r * (3.8 - spikes * 2.2)) * (0.28 + spikes);
	float val = (core * 1.4 + star) * smoothstep(1.0, 0.55, r) * fade;
	vec3 col = mix(flash_color, vec3(1.0, 0.98, 0.90), clamp(core, 0.0, 1.0));
	ALBEDO = col * energy * val;
	ALPHA = clamp(val, 0.0, 1.0);
}
