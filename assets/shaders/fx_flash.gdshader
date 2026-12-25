// Camera-facing star burst for hits.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float progress = 0.0;
uniform float spin = 0.0;

void vertex() {
	mat4 face = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * face * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float grow = 0.35 + 0.65 * (1.0 - pow(clamp(1.0 - progress, 0.0, 1.0), 3.0));
	p /= grow;
	float r = length(p);
	float c = cos(spin), s = sin(spin);
	vec2 q = mat2(vec2(c, s), vec2(-s, c)) * p;
	vec2 d = mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * q;
	float star = 0.035 / (abs(q.x) + 0.02) * exp(-abs(q.y) * 3.2) + 0.035 / (abs(q.y) + 0.02) * exp(-abs(q.x) * 3.2);
	star += 0.45 * (0.03 / (abs(d.x) + 0.02) * exp(-abs(d.y) * 5.0) + 0.03 / (abs(d.y) + 0.02) * exp(-abs(d.x) * 5.0));
	float core = exp(-r * r * 9.0);
	float ring = smoothstep(0.10, 0.0, abs(r - 0.62)) * 0.35;
	float fade = pow(clamp(1.0 - progress, 0.0, 1.0), 1.6) * smoothstep(1.0, 0.6, r);
	ALBEDO = (tint * (star * 0.8 + core * 1.3 + ring) + vec3(core * core * 1.2)) * fade;
}
