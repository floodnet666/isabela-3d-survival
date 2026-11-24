shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.768, 0.478, 0.212);
uniform vec3 horizon_color : source_color = vec3(0.925, 0.541, 0.173);
uniform vec3 celestial_color : source_color = vec3(1.0, 0.878, 0.596);
uniform vec3 celestial_dir = vec3(-0.55, 0.34, -0.76);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.55;
uniform float star_intensity : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm_sky(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += noise2(p) * a;
		p = p * 2.05 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y * 2.35, 0.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, pow(h, 0.52));

	// Veiled dusty solar disc + warm radioactive atmospheric scatter
	float sun_dot = max(dot(dir, normalize(celestial_dir)), 0.0);
	col += celestial_color * pow(sun_dot, 12.0) * 0.36;
	col += celestial_color * pow(sun_dot, 96.0) * 0.45;
	col = mix(col, celestial_color * 1.15, smoothstep(0.9965, 0.9988, sun_dot));

	// Layered sunlit clouds & warm horizon atmosphere
	if (dir.y > 0.01 && cloud_coverage > 0.01) {
		vec2 cuv = dir.xz / (dir.y + 0.18) * 0.85 + vec2(TIME * 0.0022, TIME * 0.0010);
		float n = fbm_sky(cuv * 1.9);
		float cloud_mask = smoothstep(0.58 - cloud_coverage * 0.28, 0.86, n) * smoothstep(0.01, 0.24, dir.y);
		vec3 cloud_col = mix(horizon_color * 1.06, vec3(1.0, 0.95, 0.88), 0.48 + 0.32 * pow(sun_dot, 3.0));
		col = mix(col, cloud_col, cloud_mask * 0.62);
	}

	if (star_intensity > 0.01 && dir.y > 0.08) {
		float s = step(0.997, hash21(floor(dir.xz / max(dir.y, 0.1) * 180.0)));
		col += vec3(s * star_intensity * smoothstep(0.08, 0.35, dir.y));
	}

	COLOR = col;
}
