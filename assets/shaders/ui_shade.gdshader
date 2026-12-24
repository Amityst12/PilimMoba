// Darkens one side of the picture so that text on it stays readable, plus a soft vignette.
shader_type canvas_item;

uniform vec4 tint : source_color = vec4(0.010, 0.018, 0.045, 1.0);
uniform float side = 0.80;      // Strength at the left edge.
uniform float reach = 0.52;     // Where the shade ends, as a part of the width.
uniform float vignette = 0.45;
uniform float mirror = 0.0;    // 1 = the right side too.
uniform float below = 0.0;     // Strength at the bottom edge.

void fragment() {
	float left = side * pow(clamp(1.0 - UV.x / max(reach, 0.01), 0.0, 1.0), 1.15);
	left = max(left, mirror * side * pow(clamp(1.0 - (1.0 - UV.x) / max(reach, 0.01), 0.0, 1.0), 1.15));
	vec2 v = UV * 2.0 - 1.0;
	float edge = vignette * smoothstep(0.55, 1.75, dot(v, v));
	COLOR = vec4(tint.rgb, clamp(max(max(left, edge), below * smoothstep(0.56, 0.92, UV.y)) * COLOR.a, 0.0, 1.0));
}
