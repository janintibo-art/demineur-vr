shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled;

// Anti-nausee : assombrit les bords de la vue pendant les deplacements.
uniform float strength = 0.0;
varying vec3 ldir;

void vertex() {
	ldir = VERTEX;
}

void fragment() {
	float c = dot(normalize(ldir), vec3(0.0, 0.0, -1.0));
	float a = smoothstep(0.82, 0.45, c);
	ALBEDO = vec3(0.0);
	ALPHA = a * strength * 0.95;
}
