shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
#include "res://shaders/noise.gdshaderinc"

// Mer de nuages au coucher du soleil, loin sous le plateau.
uniform vec3 light_color : source_color = vec3(1.0, 0.62, 0.50);
uniform vec3 shadow_color : source_color = vec3(0.30, 0.22, 0.42);
uniform vec3 horizon_color : source_color = vec3(0.98, 0.60, 0.45);
uniform float speed = 0.004;
uniform float glow = 1.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz * 0.006;
	float t = TIME * speed;
	float n = fbm2(p + vec2(t, t * 0.6), 6);
	float m = fbm2(p * 2.5 - vec2(t * 1.7, 0.0), 4);
	float c = smoothstep(0.25, 0.85, n * 0.75 + m * 0.35);
	vec3 col = mix(shadow_color, light_color * glow, c);
	col += vec3(1.0, 0.85, 0.7) * pow(c, 6.0) * 0.6;
	float d = length(wpos.xz) / 1600.0;
	col = mix(col, horizon_color, clamp(d * d, 0.0, 1.0));
	ALBEDO = col;
}
