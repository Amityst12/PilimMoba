// The thin line around a hero, so that the eye finds the heroes first among minions, stones and magic. The body marks the
// pixels it covers (ModelLib.take_side gives both sides a mark of their own), then this draws it once more, a little wider,
// wherever its mark is missing: only the far side of it, so that it never covers what stands in front. TANGENT holds the direction in which the line grows (tools/blender/line_normals.py).
// `line` belongs to each hero: its colour, and in alpha how strong the line is (0: none).
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;
stencil_mode read, write, compare_not_equal, 1;

uniform float width = 1.9;  // Pixels on a screen 1080 pixels high.
uniform float near = 0.12;  // Metres towards the camera, or the floor would swallow the line around the feet.
instance uniform vec4 line : source_color = vec4(0.0);

void vertex() {
	if (line.a <= 0.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);  // Every corner on one point: nothing is drawn.
	} else {
		vec3 view = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec2 side = normalize((MODELVIEW_MATRIX * vec4(TANGENT, 0.0)).xyz).xy;
		side /= max(length(side), 0.35);
		vec4 place = PROJECTION_MATRIX * vec4(view, 1.0);
		vec4 closer = PROJECTION_MATRIX * vec4(view - normalize(view) * near, 1.0);
		place.xy += side * width * line.a * 2.0 / 1080.0 * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * place.w;
		place.z = closer.z / closer.w * place.w;
		POSITION = place;
	}
}

void fragment() {
	ALBEDO = line.rgb;
	ALPHA = 1.0;
}
