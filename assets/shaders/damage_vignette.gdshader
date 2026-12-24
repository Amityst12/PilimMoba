shader_type canvas_item;
// Red frame around the screen while the player is being hurt.
uniform float amount = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = pow(abs(p.x), 3.0) * 0.8 + pow(abs(p.y), 3.0) * 0.9;
	COLOR = vec4(0.72, 0.03, 0.05, smoothstep(0.35, 1.5, d) * amount);
}
