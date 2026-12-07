shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec4 shield_color : source_color = vec4(0.15, 0.85, 1.0, 1.0);
uniform float hit_intensity : hint_range(0.0, 2.0) = 0.0;
uniform vec3 hit_local_dir = vec3(0.0, 0.0, -1.0);
uniform float fresnel_power : hint_range(0.5, 8.0) = 2.4;
uniform float hex_scale : hint_range(2.0, 40.0) = 12.0;
uniform float emission_strength : hint_range(1.0, 10.0) = 3.6;

varying vec3 v_local_pos;

float hex_dist(vec2 p) {
	p = abs(p);
	float c = dot(p, normalize(vec2(1.0, 1.7320508)));
	return max(c, p.x);
}

float hex_grid(vec2 uv) {
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(uv, r) - h;
	vec2 b = mod(uv - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	float edge = 0.5 - hex_dist(gv);
	return smoothstep(0.02, 0.11, edge);
}

void vertex() {
	v_local_pos = normalize(VERTEX);
}

void fragment() {
	vec3 dir = normalize(v_local_pos);
	float fresnel = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), fresnel_power);

	// Triplanar-style blend of hexagonal grid to avoid polar pinching
	vec3 w = abs(dir);
	w = pow(w, vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);

	float hx = 1.0 - hex_grid(dir.yz * hex_scale);
	float hy = 1.0 - hex_grid(dir.xz * hex_scale);
	float hz = 1.0 - hex_grid(dir.xy * hex_scale);
	float hex_lines = hx * w.x + hy * w.y + hz * w.z;

	// Directional impact hotspot + animated energy ripple
	vec3 hit_dir = normalize(hit_local_dir);
	float dir_dot = clamp(dot(dir, hit_dir), -1.0, 1.0);
	float hotspot = smoothstep(0.15, 0.96, dir_dot);
	float ripple = 0.5 + 0.5 * sin(dir_dot * 16.0 - TIME * 18.0);
	float energy_wave = hotspot * (0.55 + 0.45 * ripple);

	float pattern = mix(0.28, 1.0, hex_lines);
	float alpha = hit_intensity * clamp(fresnel * 0.9 + energy_wave * 0.85, 0.0, 1.0) * pattern;

	ALBEDO = shield_color.rgb * emission_strength;
	ALPHA = clamp(alpha, 0.0, 1.0);
}
