// Frozen lane reeds swaying in the wind.
shader_type spatial;
render_mode cull_disabled;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = VERTEX.y;
	float sway = sin(TIME * 1.7 + w.x * 0.8 + w.z * 0.5) * 0.10 + sin(TIME * 3.9 + w.x * 2.3) * 0.03;
	VERTEX.x += sway * h * h;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.65));
}

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = c;
	EMISSION = c * c * 0.35;
	ROUGHNESS = 0.45;
	SPECULAR = 0.5;
}
