shader_type sky;

uniform vec3 bg_color : source_color = vec3(0.003, 0.005, 0.012);
uniform vec3 deep_void_color : source_color = vec3(0.001, 0.002, 0.005);
uniform vec3 nebula_color_1 : source_color = vec3(0.16, 0.05, 0.32); // deep violet
uniform vec3 nebula_color_2 : source_color = vec3(0.02, 0.16, 0.28); // cyan / teal
uniform vec3 nebula_color_3 : source_color = vec3(0.25, 0.08, 0.12); // cosmic magenta / amber
uniform float nebula_intensity : hint_range(0.0, 3.0) = 1.25;

uniform float star_threshold : hint_range(0.9, 1.0) = 0.995;
uniform float star_frequency : hint_range(0.1, 2.0) = 0.8;
uniform float star_brightness : hint_range(0.0, 10.0) = 1.2;

float hash(vec3 p) {
	p = fract(p * vec3(443.897, 441.423, 437.195));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);

	float n000 = hash(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash(i + vec3(1.0, 1.0, 1.0));

	return mix(
		mix(mix(n000, n100, u.x), mix(n010, n110, u.x), u.y),
		mix(mix(n001, n101, u.x), mix(n011, n111, u.x), u.y),
		u.z
	);
}

float fbm(vec3 p) {
	float val = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		val += amp * noise(p);
		p = p * 2.08 + vec3(17.3, 31.7, 53.1);
		amp *= 0.5;
	}
	return val;
}

void sky() {
	vec3 dir = normalize(EYEDIR);

	// 1. Deep cosmic gradient based on elevation and subtle noise
	float elevation = clamp(dir.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 cosmic_base = mix(deep_void_color, bg_color, elevation);

	// 2. Layered subtle nebulae
	float n_cloud1 = fbm(dir * 2.2);
	float n_cloud2 = fbm(dir * 3.4 + vec3(42.1, 15.3, 88.7));
	float n_cloud3 = fbm(dir * 5.1 + vec3(-21.8, 64.2, -19.5));

	// Threshold clouds for organic cosmic filaments and dust lanes
	float neb1 = smoothstep(0.48, 0.82, n_cloud1);
	float neb2 = smoothstep(0.52, 0.86, n_cloud2) * (0.4 + 0.6 * neb1);
	float neb3 = smoothstep(0.55, 0.88, n_cloud3) * neb1;

	vec3 nebula_rgb = vec3(0.0);
	nebula_rgb += nebula_color_1 * neb1 * 1.2;
	nebula_rgb += nebula_color_2 * neb2 * 1.5;
	nebula_rgb += nebula_color_3 * neb3 * 1.8;
	nebula_rgb *= nebula_intensity;

	// 3. Multi-scale stars (Sparse and clean for high contrast)
	float freq_mult = star_frequency;
	
	// Fine pinprick stars (Heavily reduced to minimize visual clutter)
	float n_star_fine = noise(dir * (200.0 * freq_mult));
	float star_fine = pow(smoothstep(star_threshold, star_threshold + 0.003, n_star_fine), 6.0) * 0.35;
	vec3 star_fine_color = mix(vec3(0.85, 0.95, 1.0), vec3(1.0, 0.92, 0.8), hash(floor(dir * (200.0 * freq_mult))));

	// Medium stars (moderate count, varied brightness and color)
	float n_star_med = noise(dir * (90.0 * freq_mult) + vec3(13.4, 71.9, 39.2));
	float star_med = pow(smoothstep(star_threshold - 0.004, star_threshold + 0.001, n_star_med), 8.0) * 2.5;
	float star_med_tint = hash(floor(dir * (90.0 * freq_mult) + vec3(13.4, 71.9, 39.2)));
	vec3 star_med_color = mix(vec3(0.65, 0.85, 1.0), vec3(1.0, 0.82, 0.55), star_med_tint);

	// Prominent bright stars with soft glowing halo to catch ACES bloom
	float n_star_bright = noise(dir * (35.0 * freq_mult) + vec3(-58.1, 24.3, 102.7));
	float star_bright_core = pow(smoothstep(star_threshold - 0.008, star_threshold, n_star_bright), 12.0) * 7.0;
	float star_bright_halo = pow(smoothstep(star_threshold - 0.015, star_threshold, n_star_bright), 5.0) * 1.0;
	vec3 star_bright_color = mix(vec3(0.8, 0.92, 1.0), vec3(1.0, 0.88, 0.7), hash(floor(dir * (35.0 * freq_mult))));
	vec3 star_bright_rgb = star_bright_color * (star_bright_core + star_bright_halo);

	vec3 stars_rgb = (star_fine * star_fine_color + star_med * star_med_color + star_bright_rgb) * star_brightness;

	// Combine deep cosmic void, layered nebulae, and stars
	COLOR = cosmic_base + nebula_rgb + stars_rgb;
}
