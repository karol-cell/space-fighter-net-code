shader_type canvas_item;

uniform vec4 vignette_color : source_color = vec4(0.95, 0.08, 0.06, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float inner_radius : hint_range(0.1, 0.9) = 0.42;
uniform float outer_radius : hint_range(0.5, 1.5) = 0.98;

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered * vec2(1.0, 0.88));
	float mask = smoothstep(inner_radius, outer_radius, dist);
	COLOR = vec4(vignette_color.rgb, mask * intensity * vignette_color.a);
}
