// Frozen lane reeds swaying in the wind.
shader_type spatial;
render_mode cull_disabled;

varying float high;

void vertex() {
	high = VERTEX.y;
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = VERTEX.y;
	float sway = sin(TIME * 1.7 + w.x * 0.8 + w.z * 0.5) * 0.10 + sin(TIME * 3.9 + w.x * 2.3) * 0.03;
	VERTEX.x += sway * h * h;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.65));
}

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	// Deep between the stalks it is dark; the tips catch the light and let some of it through.
	float open = smoothstep(0.0, 1.1, high);
	ALBEDO = c * mix(0.22, 1.12, open);
	EMISSION = c * (c * 0.30 + 0.07) * open;
	AO = mix(0.25, 1.0, open);
	AO_LIGHT_AFFECT = 0.5;
	ROUGHNESS = 0.45;
	SPECULAR = 0.5;
}
