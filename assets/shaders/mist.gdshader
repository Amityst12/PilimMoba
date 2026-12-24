// Slow scrolling mist sheet inside the abyss.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 color : source_color = vec3(0.13, 0.27, 0.42);
uniform vec3 color2 : source_color = vec3(0.16, 0.46, 0.56);
uniform float alpha = 0.6;
uniform float scale = 0.016;
uniform vec2 drift = vec2(0.006, 0.002);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * scale;
	float a = texture(noise_tex, uv + TIME * drift).r;
	float b = texture(noise_tex, uv * 2.7 - TIME * drift * 1.7 + a * 0.12).g;
	float m = smoothstep(0.28, 0.78, a * 0.62 + b * 0.38);
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float soft = clamp((VERTEX.z - v.z / v.w) * 0.12, 0.0, 1.0);
	ALBEDO = mix(color, color2, smoothstep(0.55, 0.9, b)) * (0.25 + 0.6 * m);
	ALPHA = m * alpha * soft;
}
