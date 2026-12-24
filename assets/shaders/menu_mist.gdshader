// A drifting bank of mist on a flat card.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.66, 0.80, 0.98);
uniform float alpha = 0.5;
uniform float speed = 0.012;
uniform float seed = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void fragment() {
	vec2 p = UV * vec2(1.5, 0.45) + seed;
	float n = texture(noise_tex, p + vec2(TIME * speed, 0.0)).r * 0.62
			+ texture(noise_tex, p * 2.4 - vec2(TIME * speed * 1.7, TIME * 0.005)).r * 0.38;
	float shape = smoothstep(0.0, 0.62, UV.y) * smoothstep(1.0, 0.72, UV.y) * smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
	ALBEDO = color;
	ALPHA = clamp(smoothstep(0.30, 0.78, n) * shape * alpha, 0.0, 1.0);
}
