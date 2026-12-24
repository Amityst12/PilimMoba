// Slow rays of light turning behind titles.
shader_type canvas_item;
render_mode blend_add;

uniform vec4 tint : source_color = vec4(1.0, 0.75, 0.35, 1.0);
uniform vec2 centre = vec2(0.5, 0.3);
uniform float aspect = 1.778;
uniform float strength = 0.5;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	vec2 p = (UV - centre) * vec2(aspect, 1.0);
	float r = length(p);
	float turn = atan(p.y, p.x) / TAU;
	float a = texture(noise_tex, vec2(turn * 2.0 + TIME * 0.010, 0.31)).g;
	float b = texture(noise_tex, vec2(turn * 3.0 - TIME * 0.014, 0.77)).g;
	float rays = smoothstep(0.42, 0.78, a * 0.55 + b * 0.55);
	float body = rays * smoothstep(0.95, 0.05, r) * smoothstep(0.0, 0.10, r) + 0.55 * exp(-r * r * 14.0);
	COLOR = vec4(tint.rgb * body * strength, fade);
}
