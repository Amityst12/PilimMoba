// Column of light: soft at the top, bright at the foot, with rising streaks.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float progress = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void fragment() {
	float n = texture(noise_tex, vec2(UV.x * 2.0, UV.y * 0.25 + TIME * 0.9)).g;
	float streaks = smoothstep(0.45, 0.75, n);
	float rise = pow(clamp(UV.y, 0.0, 1.0), 1.7);  // The clamps keep MSAA edges from producing NaN.
	float rim = smoothstep(0.0, 0.6, abs(dot(NORMAL, VIEW)));  // Its sides fade out: no hard edge in the air.
	ALBEDO = (tint * (0.35 + 1.3 * streaks) + vec3(0.35) * rise * streaks) * rise * rim * pow(clamp(1.0 - progress, 0.0, 1.0), 1.3);
}
