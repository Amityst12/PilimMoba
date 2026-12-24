// Flat ground decal used for ability telegraphs, shock rings and markers.
// Drawn on a horizontal PlaneMesh slightly above the ground.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(1.0, 0.4, 0.25, 0.85);
// 0 = ring, 1 = disc, 2 = rectangle, 3 = skillshot (rectangle with moving chevrons)
uniform int shape = 0;
// Telegraph fill: circles grow from the center, rectangles grow along their length.
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// Rim thickness in normalized units (fraction of the radius / half-width).
uniform float edge_width = 0.06;
// Rim thickness along the length of rectangles (fraction of the length).
uniform float end_width = 0.01;
uniform float fill_alpha : hint_range(0.0, 1.0) = 0.15;
uniform float progress_alpha : hint_range(0.0, 1.0) = 0.35;
uniform float pulse_speed = 0.0;
// Real size in metres: (radius, radius) or (width, length).
uniform vec2 size = vec2(1.0);
// Half the opening angle of a fan around -Z in radians, 0 = the whole disc.
uniform float cone = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap, hint_default_white;

float aa_edge(float edge, float x) {
	float w = max(fwidth(x), 0.0005) * 1.25;
	return smoothstep(edge - w, edge + w, x);
}

void fragment() {
	float alpha = 0.0;
	float bright = 0.0;
	float pulse = 1.0 + (pulse_speed > 0.0 ? 0.15 * sin(TIME * pulse_speed) : 0.0);
	// The rim flickers just before the hit.
	pulse *= 1.0 + 0.4 * progress * progress * progress * progress * sin(TIME * 28.0);
	float busy = step(0.001, progress);
	if (shape <= 1) {
		vec2 p = UV * 2.0 - 1.0;
		float d = length(p);
		float inside = 1.0 - aa_edge(0.995, d);
		float rim = inside * aa_edge(1.0 - edge_width, d);
		float side = 1000.0;    // Metres to the nearer side of a fan.
		if (cone > 0.0) {
			side = d * size.x * sin(clamp(cone - abs(atan(p.x, -p.y)), -1.57, 1.57));
			inside *= smoothstep(-0.02, 0.02, side);
			rim = max(rim, 1.0 - smoothstep(0.10, 0.14, side)) * inside;
		}
		if (shape == 0) {
			alpha = max(rim * pulse, busy * (1.0 - aa_edge(progress, d)) * progress_alpha * inside);
		} else {
			float x = min((1.0 - d) * size.x, side);    // Metres inside the rim.
			float energy = texture(noise_tex, p * size.x * 0.13 + vec2(TIME * 0.05, -TIME * 0.04)).g;
			float front = busy * exp(-abs(progress - d) * size.x / 0.14);
			float filled = busy * (1.0 - aa_edge(progress, d)) * progress_alpha
					* (0.35 + 0.9 * energy + 0.5 * pow(clamp(d / max(progress, 0.01), 0.0, 1.0), 3.0));
			float count = max(floor(size.x * 4.0), 8.0);
			float along = abs(fract((atan(p.y, p.x) / TAU + 0.5) * count + TIME * 0.25) - 0.5) * TAU * d * size.x / count;
			float ticks = busy * (1.0 - smoothstep(0.03, 0.06, along)) * smoothstep(0.16, 0.20, x) * (1.0 - smoothstep(0.42, 0.46, x));
			alpha = max(rim * pulse, (fill_alpha * (0.5 + energy) + exp(-x / 0.5) * 0.30 + filled + front * 0.5 + ticks * 0.5) * inside);
			bright = busy * (rim * 0.5 + front * 0.6);
		}
	} else {
		// x: -1..1 across the width, y: 0 at the origin end .. 1 at the far end.
		vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
		float ax = abs(p.x);
		float inside = (1.0 - aa_edge(0.995, ax)) * (1.0 - aa_edge(0.998, p.y)) * aa_edge(0.002, p.y);
		float rim = max(aa_edge(1.0 - edge_width, ax), aa_edge(1.0 - end_width, p.y)) * inside;
		float x = min((1.0 - ax) * size.x * 0.5, (1.0 - p.y) * size.y);
		float energy = texture(noise_tex, vec2(p.x * size.x * 0.5, p.y * size.y - TIME * 1.6) * vec2(0.20, 0.10)).g;
		float front = busy * exp(-abs(progress - p.y) * size.y / 0.2);
		float filled = busy * (1.0 - aa_edge(progress, p.y)) * progress_alpha * (0.4 + 1.1 * energy);
		float chevrons = 0.0;
		if (shape == 3) {
			float c = fract(p.y * 7.0 - TIME * 1.6 - ax * 0.35);
			chevrons = (aa_edge(0.0, c) * (1.0 - aa_edge(0.12, c))) * 0.3;
		}
		alpha = max(rim * pulse, (fill_alpha * (0.5 + energy) + exp(-x / 0.4) * 0.26 + filled + front * 0.5 + chevrons) * inside);
		bright = busy * (rim * 0.5 + front * 0.6);
	}
	bright = clamp(bright, 0.0, 1.0);
	ALBEDO = mix(color.rgb, vec3(1.0), bright * 0.35) * (1.0 + bright * 0.7);
	ALPHA = clamp(alpha, 0.0, 1.0) * color.a;
}
