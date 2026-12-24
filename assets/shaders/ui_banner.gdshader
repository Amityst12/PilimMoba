// Dark ribbon that fades to both sides, with two glowing lines and a glint running along them.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(0.95, 0.78, 0.4, 1.0);
uniform float open = 1.0;
uniform float dark = 0.80;

varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float wide = smoothstep(max(open, 0.001), open * 0.2, abs(p.x));
	float body = wide * dark * smoothstep(1.0, 0.82, abs(p.y));
	float line = smoothstep(0.045, 0.0, abs(abs(p.y) - 0.84)) * smoothstep(max(open, 0.001), 0.0, abs(p.x));
	float g = (p.x - (fract(TIME * 0.33) * 3.4 - 1.7)) * 4.5;
	float glint = exp(-g * g);
	vec3 c = tint.rgb * (0.05 + 0.10 * (1.0 - abs(p.y))) * wide + tint.rgb * line * (0.9 + 1.8 * glint);
	COLOR = vec4(c, max(body, line) * fade);
}
