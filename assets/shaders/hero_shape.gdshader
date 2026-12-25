// Puts nothing but the shape of a half see-through hero into the depth. What is painted after it shows the front alone,
// or teeth, bones and the far arm would shine through the skin (ModelLib.veil).
shader_type spatial;
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled, depth_draw_always;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
