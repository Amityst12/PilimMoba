shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// The blink of a body that was just hit. It is brightest along the outline, so a black hero does not turn into a grey ghost.
uniform vec3 color : source_color = vec3(1.0, 0.95, 0.9);

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.3);
	ALBEDO = color;
	ALPHA = 0.04 + 0.5 * rim;
}
