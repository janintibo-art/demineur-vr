shader_type sky;

// Ciel du decor : degrade, soleil, etoiles et aurore boreale.
uniform vec3 top_color : source_color = vec3(0.1, 0.12, 0.32);
uniform vec3 horizon_color : source_color = vec3(0.98, 0.55, 0.42);
uniform vec3 bottom_color : source_color = vec3(0.16, 0.1, 0.22);
uniform vec3 sun_color : source_color = vec3(1.0, 0.8, 0.6);
uniform float stars = 0.0;
uniform float aurora = 0.0;
uniform vec3 aurora_color : source_color = vec3(0.2, 1.0, 0.6);

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float h = d.y;
	vec3 col;
	if (h > 0.0) {
		col = mix(horizon_color, top_color, pow(clamp(h, 0.0, 1.0), 0.45));
	} else {
		col = mix(horizon_color, bottom_color, pow(clamp(-h, 0.0, 1.0), 0.4));
	}
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, -LIGHT0_DIRECTION), 0.0);
		col += sun_color * (smoothstep(0.9993, 0.9996, s) * 6.0 + pow(s, 80.0) * 0.6 + pow(s, 6.0) * 0.18);
	}
	if (!AT_CUBEMAP_PASS) {
		if (stars > 0.0 && h > 0.0) {
			vec3 p = d * 260.0;
			vec3 c = floor(p);
			float r = hash3(c);
			float tw = 0.6 + 0.4 * sin(TIME * (1.0 + r * 3.0) + r * 40.0);
			float star = step(0.997, r) * smoothstep(0.45, 0.0, length(fract(p) - 0.5));
			col += vec3(0.9, 0.95, 1.0) * star * stars * 2.5 * tw * smoothstep(0.0, 0.2, h);
		}
		if (aurora > 0.0 && h > 0.03) {
			vec2 uv = d.xz / (h + 0.25);
			float wave = sin(uv.x * 2.2 + TIME * 0.15 + sin(uv.y * 1.7 + TIME * 0.11) * 2.5);
			float band = smoothstep(0.55, 1.0, wave) * smoothstep(0.03, 0.3, h) * smoothstep(0.85, 0.35, h);
			float rays = 0.6 + 0.4 * sin(uv.x * 40.0 + TIME);
			col += mix(aurora_color, vec3(0.7, 0.3, 1.0), smoothstep(0.2, 0.7, h)) * band * rays * aurora;
		}
	}
	COLOR = col;
}
