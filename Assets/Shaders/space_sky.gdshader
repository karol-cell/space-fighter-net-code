shader_type sky;

uniform int sky_quality : hint_range(0, 2) = 1;
uniform float star_threshold : hint_range(0.95, 0.9995) = 0.993;
uniform float star_frequency : hint_range(0.2, 3.0) = 0.90;
uniform float star_brightness : hint_range(0.2, 5.0) = 1.45;
uniform float nebula_intensity : hint_range(0.0, 2.5) = 0.58;
uniform float nebula_contrast : hint_range(0.5, 3.0) = 1.70;
uniform vec3 void_color : source_color = vec3(0.002, 0.003, 0.008);
uniform vec3 nebula_primary_color : source_color = vec3(0.022, 0.072, 0.138);
uniform vec3 nebula_secondary_color : source_color = vec3(0.095, 0.028, 0.075);
uniform vec3 nebula_accent_color : source_color = vec3(0.070, 0.105, 0.150);

float hash31(vec3 p) {
	p = fract(p * vec3(443.8975, 397.2973, 491.1871));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float value_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	vec4 nx0 = mix(vec4(n000, n010, n001, n011), vec4(n100, n110, n101, n111), f.x);
	vec2 nxy = mix(nx0.xz, nx0.yw, f.y);
	return mix(nxy.x, nxy.y, f.z);
}

float fbm2(vec3 p) {
	float total = value_noise(p) * 0.5;
	p = p * 2.07 + vec3(13.7, -7.3, 5.1);
	total += value_noise(p) * 0.25;
	return total * 1.3333;
}

float fbm3(vec3 p) {
	float total = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		total += value_noise(p) * amp;
		p = p * 2.07 + vec3(13.7, -7.3, 5.1);
		amp *= 0.5;
	}
	return total;
}

float star_layer(vec3 dir, float scale, float threshold_val) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	vec3 rnd = hash33(cell);
	if (rnd.x < threshold_val) {
		return 0.0;
	}
	vec3 local = fract(p) - 0.5;
	vec3 star_offset = (rnd - 0.5) * 0.55;
	float dist = length(local - star_offset);
	float core = smoothstep(0.21, 0.0, dist);
	float intensity_norm = clamp((rnd.x - threshold_val) / max(1.0 - threshold_val, 0.0001), 0.0, 1.0);
	return (core * core) * (0.45 + 1.55 * intensity_norm);
}

void sky() {
	if (AT_CUBEMAP_PASS) {
		COLOR = void_color + nebula_primary_color * 0.04;
	} else {
		vec3 dir = normalize(EYEDIR);
		vec3 sky_col = void_color;
		float freq = max(star_frequency, 0.1);
		float band = 1.0 - abs(dot(dir, normalize(vec3(0.35, 0.82, -0.25))));

		if (sky_quality <= 0) {
			float band_glow = smoothstep(0.18, 0.96, band);
			sky_col += (nebula_primary_color * 0.22 + nebula_secondary_color * 0.12) * (band_glow * band_glow) * nebula_intensity;

			float s_hero = star_layer(dir, 145.0 * freq, clamp(star_threshold + 0.0025, 0.96, 0.9994));
			float s_mid = star_layer(dir, 300.0 * freq, clamp(star_threshold - 0.001, 0.95, 0.999));
			vec3 hero_tint = mix(vec3(0.76, 0.88, 1.0), vec3(1.0, 0.88, 0.72), hash31(floor(dir * 145.0 * freq)));
			vec3 star_col = hero_tint * s_hero * 2.1 + vec3(0.84, 0.92, 1.0) * s_mid * 1.25;
			COLOR = sky_col + star_col * star_brightness;
		} else if (sky_quality == 1) {
			float band_mask = smoothstep(0.24, 0.90, band);
			float region_noise = fbm2(dir * 1.45);
			float region_mask = smoothstep(0.42, 0.74, region_noise * (0.64 + 0.52 * band_mask));

			if (region_mask > 0.008) {
				float cloud_base = fbm2(dir * 2.15 + vec3(2.4, -1.7, 3.1));
				float cloud_detail = fbm2(dir * 4.6 + vec3(4.2, -2.8, 8.1));
				float primary_mask = pow(clamp(cloud_base * 1.28 - 0.28, 0.0, 1.0), nebula_contrast) * region_mask;
				float secondary_mask = pow(clamp(cloud_detail * 1.25 - 0.30, 0.0, 1.0), nebula_contrast) * region_mask;
				sky_col += (nebula_primary_color * primary_mask * 0.82 + nebula_secondary_color * secondary_mask * 0.72) * nebula_intensity;
			}

			float s_hero = star_layer(dir, 145.0 * freq, clamp(star_threshold + 0.0025, 0.96, 0.9994));
			float s_mid = star_layer(dir, 300.0 * freq, star_threshold);
			float s_fine = star_layer(dir, 580.0 * freq, clamp(star_threshold - 0.0035, 0.95, 0.999)) * (0.38 + 0.62 * region_mask);
			vec3 hero_tint = mix(vec3(0.76, 0.88, 1.0), vec3(1.0, 0.88, 0.72), hash31(floor(dir * 145.0 * freq)));
			vec3 star_col = hero_tint * s_hero * 2.1 + vec3(0.86, 0.93, 1.0) * s_mid * 1.2 + vec3(0.68, 0.82, 0.98) * s_fine * 0.55;
			COLOR = sky_col + star_col * star_brightness;
		} else {
			float band_mask = smoothstep(0.24, 0.90, band);
			float region_noise = fbm3(dir * 1.45);
			float region_mask = smoothstep(0.40, 0.72, region_noise * (0.64 + 0.52 * band_mask));

			if (region_mask > 0.004) {
				float warp = fbm3(dir * 2.5 + vec3(5.2, -3.1, 1.7)) - 0.44;
				vec3 warped_dir = dir * 2.15 + vec3(warp * 0.65, warp * 0.52, -warp * 0.58);
				float cloud_base = fbm3(warped_dir);
				float cloud_detail = fbm3(warped_dir * 2.35 + vec3(4.2, -2.8, 8.1));
				float dust_rift = smoothstep(0.40, 0.70, cloud_detail);

				float primary_mask = pow(clamp(cloud_base * 1.32 - 0.30, 0.0, 1.0), nebula_contrast) * region_mask;
				float secondary_mask = pow(clamp(cloud_detail * 1.30 - 0.32, 0.0, 1.0), nebula_contrast * 1.08) * region_mask;
				float filament_mask = pow(clamp(1.0 - abs(cloud_detail * 1.85 - 0.82), 0.0, 1.0), 3.2) * primary_mask;

				vec3 neb = nebula_primary_color * primary_mask * 0.85;
				neb += nebula_secondary_color * secondary_mask * 0.75;
				neb += nebula_accent_color * filament_mask * 0.65;
				neb *= mix(1.0, 0.32, dust_rift * 0.75) * nebula_intensity;
				sky_col += neb;
			}

			float s_hero = star_layer(dir, 145.0 * freq, clamp(star_threshold + 0.0025, 0.96, 0.9994));
			float s_mid = star_layer(dir, 300.0 * freq, star_threshold);
			float s_fine = star_layer(dir, 580.0 * freq, clamp(star_threshold - 0.0035, 0.95, 0.999)) * (0.38 + 0.62 * region_mask);

			vec3 hero_tint = mix(vec3(0.76, 0.88, 1.0), vec3(1.0, 0.88, 0.72), hash31(floor(dir * 145.0 * freq)));
			vec3 star_col = hero_tint * s_hero * 2.1 + vec3(0.86, 0.93, 1.0) * s_mid * 1.2 + vec3(0.68, 0.82, 0.98) * s_fine * 0.55;
			COLOR = sky_col + star_col * star_brightness;
		}
	}
}
