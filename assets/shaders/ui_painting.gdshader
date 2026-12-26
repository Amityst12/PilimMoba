// The place behind the puppet of a painting (LivingPainting): the aurora wanders, magic flows and fire flickers.
shader_type canvas_item;

uniform sampler2D map : filter_linear;   // Red: aurora. Green: magic that flows. Blue: fire. From tools/make_puppets.py.
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float pulse = 0.0;               // A wave of light after a click or a choice.

void fragment() {
	vec4 m = texture(map, UV);
	vec2 flow = vec2(texture(noise_tex, UV * vec2(3.1, 2.3) + vec2(TIME * 0.05, TIME * 0.09)).r,
			texture(noise_tex, UV * vec2(2.7, 3.3) + vec2(-TIME * 0.06, TIME * 0.07)).r) - 0.5;
	vec2 flame = vec2(texture(noise_tex, UV * vec2(9.0, 5.0) + vec2(0.0, TIME * 0.75)).r,
			texture(noise_tex, UV * vec2(7.0, 6.0) + vec2(0.4, TIME * 0.95)).r) - 0.5;
	float sway = textureLod(noise_tex, vec2(UV.x * 1.3 + TIME * 0.010, TIME * 0.015), 3.0).r - 0.5;
	vec3 c = texture(TEXTURE, UV + flow * m.g * 0.010 + flame * vec2(0.020, 0.034) * m.b + vec2(sway * 0.020 * m.r, 0.0)).rgb;
	// Folds of light that wander through the sky.
	float curtain = textureLod(noise_tex, vec2(UV.x * 3.6 - TIME * 0.020, UV.y * 0.30 + TIME * 0.010), 3.0).r;
	c *= mix(1.0, 0.62 + curtain * 0.95, m.r);
	float wave = texture(noise_tex, UV * 2.2 + vec2(TIME * 0.10, -TIME * 0.13)).r;
	c *= 1.0 + m.g * (wave * 1.1 - 0.35 + pulse * 0.8);
	float flicker = texture(noise_tex, vec2(TIME * 0.37, 0.3)).r + 0.5 * texture(noise_tex, vec2(TIME * 0.91, 0.7)).r;
	c *= 1.0 + m.b * (flicker - 0.70) * 0.5;
	// A grain too fine to see hides the steps in the smooth sky.
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) - 0.5;
	COLOR = vec4(c * (1.0 + pulse * 0.10) + grain * (2.5 / 255.0), 1.0);
}
