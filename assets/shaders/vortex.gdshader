// Swirling portal: spiral arms of light around a dark eye. Used on the Frostgate pad and gate.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 tint : source_color = vec3(0.35, 0.8, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float arms = 0.5 + 0.5 * sin(a * 3.0 + log(r + 0.05) * 5.0 + TIME * 2.6);
	float fine = 0.5 + 0.5 * sin(a * 7.0 + r * 11.0 + TIME * 3.7);
	float body = pow(arms, 2.2) * (0.7 + 0.5 * fine);
	float edge = smoothstep(1.0, 0.78, r);
	float ring = smoothstep(0.10, 0.0, abs(r - 0.84));
	ALBEDO = tint * (0.18 + body * 0.75 + ring * 0.7) + vec3(0.25) * pow(arms, 8.0) * smoothstep(0.5, 0.0, r);
	ALPHA = edge * clamp(0.38 + body * 0.5 + ring * 0.4, 0.0, 0.9);
}
