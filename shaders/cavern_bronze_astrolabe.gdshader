shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D emissive_mask : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec4 bronze_color : source_color = vec4(0.46, 0.34, 0.20, 1.0);
uniform vec4 patina_color : source_color = vec4(0.14, 0.42, 0.38, 1.0);
uniform vec4 cyan_glow : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float emission_energy = 3.2;
uniform float is_glow_channel = 0.0;

void fragment() {
	vec2 uv = UV;
	vec3 nrm = texture(normal_tex, uv).rgb;
	float rgh = texture(rough_tex, uv).r;
	float em = texture(emissive_mask, uv).r;

	float patina = smoothstep(0.44, 0.68, rgh);
	float edge_wear = smoothstep(0.32, 0.18, rgh);
	vec3 base = mix(bronze_color.rgb, patina_color.rgb, patina * 0.65);
	base = mix(base, bronze_color.rgb * 1.38 + vec3(0.08, 0.06, 0.03), edge_wear);

	float pulse = 0.80 + 0.20 * sin(TIME * 2.4 + uv.x * 6.2831);
	float channel_glow = max(is_glow_channel, smoothstep(0.45, 0.85, em) * 0.85);

	ALBEDO = mix(base, cyan_glow.rgb * 0.25, is_glow_channel);
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = 1.25;
	ROUGHNESS = mix(clamp(rgh * 0.88 + 0.12, 0.16, 0.82), 0.14, is_glow_channel);
	METALLIC = mix(0.84 * (1.0 - patina * 0.55), 0.15, is_glow_channel);
	EMISSION = cyan_glow.rgb * channel_glow * emission_energy * pulse;
}
