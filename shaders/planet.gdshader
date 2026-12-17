shader_type spatial;
render_mode fog_disabled;
#include "res://shaders/noise.gdshaderinc"

// Planete geante a bandes, dans le ciel.
uniform vec3 c1 : source_color = vec3(0.85, 0.55, 0.45);
uniform vec3 c2 : source_color = vec3(0.45, 0.30, 0.55);
uniform vec3 c3 : source_color = vec3(0.95, 0.85, 0.70);

varying vec3 lpos;

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	float y = lpos.y + fbm2(lpos.xz * 2.0, 4) * 0.15;
	float b = sin(y * 22.0) * 0.5 + 0.5;
	float b2 = sin(y * 7.0 + 1.3) * 0.5 + 0.5;
	vec3 col = mix(c1, c2, b);
	col = mix(col, c3, b2 * 0.4);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	EMISSION = col * 0.08;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION += vec3(1.0, 0.6, 0.5) * rim * 0.8;
}
