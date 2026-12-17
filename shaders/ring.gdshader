shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, fog_disabled, depth_draw_opaque;

// Anneaux de la planete (disque plat, UV au centre = 0.5).
uniform vec3 color : source_color = vec3(0.95, 0.80, 0.70);
uniform float inner = 0.55;

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float band = sin(r * 120.0) * 0.25 + sin(r * 37.0) * 0.25 + 0.6;
	float a = smoothstep(inner, inner + 0.03, r) * smoothstep(1.0, 0.95, r) * band;
	ALBEDO = color * (0.8 + 0.4 * band);
	ALPHA = clamp(a, 0.0, 1.0) * 0.75;
}
