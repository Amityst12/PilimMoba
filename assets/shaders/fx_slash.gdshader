// Sweeping blade arc on a flat quad: the head runs from right to left in front of the attacker (-Z).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float progress = 0.0;
uniform float side = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.x * side, -p.y);
	float head = mix(1.7, -1.7, 1.0 - pow(1.0 - clamp(progress * 1.5, 0.0, 1.0), 2.5));
	float t = (a - head) / 2.3;
	float on = step(0.0, t) * step(t, 1.0);
	float inner = mix(0.50, 0.90, t);
	float band = smoothstep(inner, inner + 0.10, r) * smoothstep(1.0, 0.95, r);
	float edge = smoothstep(0.82, 0.95, r);
	float fade = pow(1.0 - clamp(t, 0.0, 1.0), 1.4) * (1.0 - smoothstep(0.55, 1.0, progress));
	float streak = 0.7 + 0.3 * sin(r * 70.0);
	ALBEDO = (tint * 1.5 * streak + vec3(1.0) * edge * 1.1) * fade * band * on;
}
