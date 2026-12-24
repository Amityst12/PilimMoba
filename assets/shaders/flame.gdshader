shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform float energy = 3.2;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = clamp((COLOR.g < 0.8 ? 0.82 - COLOR.g : 0.0) * 2.0, 0.0, 1.0);
	float t = TIME * 7.0 + w.x * 3.1 + w.z;
	VERTEX.x += sin(t + VERTEX.y * 7.0) * 0.09 * h;
	VERTEX.z += cos(t * 1.27 + VERTEX.y * 6.0) * 0.09 * h;
	VERTEX.y += sin(t * 1.9) * 0.10 * h;
}

void fragment() {
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * energy;
}
