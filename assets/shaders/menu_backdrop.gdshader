// The painted valley behind the menu. The aurora flows and the castle windows flicker.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;

uniform sampler2D art : source_color, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float blur = 0.0;
uniform float gain = 0.94;

// The picture is already finished, so the tone curve of the camera (ACES) is undone here.
vec3 untone(vec3 y) {
	y = clamp(y, vec3(0.0), vec3(0.97)) * 0.985;
	vec3 a = 1.0 - y * 0.983729;
	vec3 b = 0.0245786 - y * 0.432951;
	vec3 c = -(0.000090537 + y * 0.238081);
	return (-b + sqrt(max(b * b - 4.0 * a * c, vec3(0.0)))) / (2.0 * a) / 1.8;
}

void fragment() {
	float sky = smoothstep(0.40, 0.16, UV.y);
	float sway = texture(noise_tex, vec2(UV.x * 1.4 + TIME * 0.010, TIME * 0.016)).r - 0.5;
	vec2 uv = UV + vec2(sway * 0.018 * sky, 0.0);
	vec3 c = textureLod(art, uv, blur).rgb;
	float aurora = sky * smoothstep(0.03, 0.26, max(c.g, c.b * 0.55) - c.r);
	float curtain = texture(noise_tex, vec2(UV.x * 5.0 - TIME * 0.022, UV.y * 0.35 + TIME * 0.012)).r;
	// Brighter and darker folds that keep their colour.
	c = mix(c, c * (0.45 + curtain * 1.25), aurora);
	float windows = smoothstep(0.10, 0.40, c.r - c.b);
	c *= 1.0 + windows * (0.7 + 0.8 * texture(noise_tex, UV * 7.0 + vec2(TIME * 0.11, TIME * 0.07)).r);
	ALBEDO = untone(c * gain) + c * (windows * 1.2 + aurora * smoothstep(0.55, 0.9, curtain) * 0.35);
}
