// The dark over everything the own team does not see. The depth of each pixel tells where on the ground it is.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D sight_tex : filter_linear, repeat_disable;
uniform vec4 area = vec4(-66.0, -26.0, 132.0, 52.0);
uniform vec3 color : source_color = vec3(0.1, 0.15, 0.24);
uniform float strength = 0.7;

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	vec3 at = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	ALBEDO = color;
	ALPHA = texture(sight_tex, (at.xz - area.xy) / area.zw).a * strength;
}
