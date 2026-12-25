// Magic trail behind a projectile and energy beams: UV.y runs from the head (0) to the tail (1).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float strength = 1.0;
uniform float taper = 1.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float n = texture(noise_tex, vec2(UV.x * 0.35, UV.y * 0.8 - TIME * 2.2)).g;
	float width = mix(1.0, mix(1.0, 0.12, UV.y), taper) * (0.78 + 0.45 * n);
	float body = smoothstep(width, 0.0, x);
	float core = smoothstep(width * 0.42, 0.0, x);
	float along = mix(smoothstep(0.0, 0.03, UV.y) * smoothstep(1.0, 0.93, UV.y), pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.5), taper);
	ALBEDO = (tint * body * (0.55 + 0.9 * n) + mix(tint, vec3(1.0), 0.7) * core * 1.1) * along * strength;
}
