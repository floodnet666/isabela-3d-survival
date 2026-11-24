shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_mask : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 emission_color : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float emission_energy = 2.8;
uniform float pulse_speed = 2.1;

void fragment() {
	vec3 alb = texture(albedo_tex, UV).rgb;
	vec3 nrm = texture(normal_tex, UV).rgb;
	float rgh = texture(rough_tex, UV).r;
	float mask = smoothstep(0.25, 0.82, texture(emissive_mask, UV).r);

	float wave = 0.76 + 0.24 * sin(TIME * pulse_speed - UV.x * 8.0 + UV.y * 4.0);
	float breath = 0.88 + 0.12 * sin(TIME * 1.4);

	ALBEDO = alb;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.35;
	ROUGHNESS = clamp(rgh, 0.14, 0.94);
	METALLIC = mix(0.08, 0.65, smoothstep(0.55, 0.25, rgh));
	EMISSION = emission_color.rgb * mask * emission_energy * wave * breath;
}
