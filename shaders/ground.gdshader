shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

// Sol revele sous les cases : terre sombre et sable chaud.
uniform vec3 color_a : source_color = vec3(0.32, 0.22, 0.16);
uniform vec3 color_b : source_color = vec3(0.55, 0.42, 0.30);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = fbm2(wpos.xz * 1.3, 4);
	float g = vnoise2(wpos.xz * 30.0);
	ALBEDO = mix(color_a, color_b, n) * (0.85 + 0.25 * g);
	ROUGHNESS = 0.95;
}
