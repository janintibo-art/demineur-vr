shader_type spatial;
render_mode cull_disabled;

// Drapeau rouge qui ondule au vent.
uniform vec3 color : source_color = vec3(0.9, 0.08, 0.05);

void vertex() {
	float w = UV.x;
	VERTEX.z += sin(TIME * 5.0 + VERTEX.x * 6.0) * 0.06 * w;
	VERTEX.y += sin(TIME * 3.0 + VERTEX.x * 4.0) * 0.02 * w;
}

void fragment() {
	ALBEDO = color * (0.8 + 0.2 * sin(UV.x * 20.0 + TIME * 5.0));
	ROUGHNESS = 0.6;
	EMISSION = color * 0.25;
}
