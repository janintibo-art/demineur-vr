shader_type spatial;
#include "res://shaders/noise.gdshaderinc"

// Roche des iles flottantes : strates, mousse turquoise sur le dessus.
uniform vec3 rock_color : source_color = vec3(0.42, 0.33, 0.30);
uniform vec3 strata_color : source_color = vec3(0.62, 0.40, 0.30);
uniform vec3 moss_color : source_color = vec3(0.18, 0.42, 0.36);
uniform float scale = 0.6;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(wnorm);
	vec2 uv = an.y > max(an.x, an.z) ? wpos.xz : (an.x > an.z ? wpos.zy : wpos.xy);
	float n = fbm2(uv * scale, 5);
	float strata = sin(wpos.y * 2.2 + n * 6.0) * 0.5 + 0.5;
	vec3 col = mix(rock_color, strata_color, strata * 0.6) * (0.65 + 0.6 * n);
	float moss = smoothstep(0.55, 0.85, wnorm.y + (n - 0.5) * 0.6);
	col = mix(col, moss_color * (0.7 + 0.6 * n), moss);
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
