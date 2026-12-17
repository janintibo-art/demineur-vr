shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Case de pierre facon demineur classique : biseau clair en haut a gauche,
// sombre en bas a droite, veines de cristal lumineuses et fissures.

uniform vec3 base_color : source_color = vec3(0.50, 0.50, 0.53);
uniform vec3 vein_color : source_color = vec3(0.25, 0.85, 1.0);
uniform float half_size = 0.76;
uniform float bevel = 0.13;

// Donnees par case (MultiMesh) : r = graine, g = fissure, b = surbrillance
varying vec3 lpos;
varying vec3 lnorm;
varying vec4 cdata;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = p * 2.07 + vec2(1.3, 7.1);
		a *= 0.5;
	}
	return v;
}

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
	cdata = INSTANCE_CUSTOM;
}

void fragment() {
	float seed = cdata.r * 10.0;
	float crack = cdata.g;
	float highlight = cdata.b;
	vec2 p = (abs(lnorm.y) > 0.5) ? lpos.xz : ((abs(lnorm.x) > 0.5) ? lpos.zy : lpos.xy);
	p += vec2(seed * 3.7, seed * 1.9);
	float n = fbm(p * 3.2);
	float fine = vnoise(p * 22.0);
	vec3 col = base_color * (0.72 + 0.45 * n + 0.08 * fine);
	vec3 nl = lnorm;
	float emis = 0.0;

	if (lnorm.y > 0.5) {
		float ex = half_size - abs(lpos.x);
		float ez = half_size - abs(lpos.z);
		float e = min(ex, ez);
		if (e < bevel) {
			bool light_side = (ex < ez) ? (lpos.x < 0.0) : (lpos.z < 0.0);
			col *= light_side ? 1.35 : 0.55;
			vec3 tilt = (ex < ez) ? vec3(sign(lpos.x), 0.0, 0.0) : vec3(0.0, 0.0, sign(lpos.z));
			nl = normalize(vec3(0.0, 1.0, 0.0) + tilt * 0.9);
		} else {
			float v = abs(fbm(p * 1.6 + vec2(9.0, 3.0)) - 0.5);
			emis = smoothstep(0.012, 0.0, v);
		}
		if (crack > 0.0) {
			float c = abs(fbm(p * 4.5 + vec2(seed * 13.0, 2.0)) - 0.5);
			float lines = smoothstep(0.02 + 0.05 * crack, 0.0, c) * step(0.05, e);
			col = mix(col, vec3(0.05, 0.03, 0.02), lines * min(1.0, crack * 1.5));
			emis += lines * crack * 0.8;
		}
	} else {
		col *= 0.7;
	}

	ALBEDO = col;
	ROUGHNESS = 0.82 - 0.2 * fine;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(nl, 0.0)).xyz);
	vec3 hl = vec3(1.0, 0.75, 0.25) * highlight * (0.35 + 0.25 * sin(TIME * 8.0));
	EMISSION = vein_color * emis * 0.9 + vec3(1.0, 0.45, 0.1) * emis * crack * 2.0 + hl;
}
