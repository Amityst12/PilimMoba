// The player's own markers on the ground: range, aim, the ring under the hero, a marked unit,
// the reach of a tower and a click. Everything is measured in metres, so lines keep their
// thickness at every size.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec4 color : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// 0 = range, 1 = target circle, 2 = line, 3 = own ring, 4 = marked unit, 5 = tower, 6 = click.
uniform float bold = 0.0;  // 1: a range to be noticed at a glance.
uniform int shape = 0;
// Circles: (radius, radius). Lines: (width, length).
uniform vec2 size = vec2(1.0);
// Room around the shape for its glow.
uniform float margin = 0.5;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
// 1 = the tower is shooting at you.
uniform float alarm : hint_range(0.0, 1.0) = 0.0;

float line(float x, float half_width, float px) {
	return 1.0 - smoothstep(half_width - px * 0.5, half_width + px, abs(x));
}

// `count` dashes along a circle, `duty` is the painted part of each.
float dashes(float turn, float d, float count, float duty, float px) {
	float metres = TAU * d / count;
	return 1.0 - smoothstep(0.5 * duty * metres - px, 0.5 * duty * metres + px, abs(fract(turn * count) - 0.5) * metres);
}

// An arrow head: `deep` metres from its base, `aside` metres from its middle.
float arrow(float deep, float aside, float high, float half_width, float px) {
	return (1.0 - smoothstep(-px, px, abs(aside) - half_width * (1.0 - deep / high))) * smoothstep(-px, px, deep);
}

void fragment() {
	float alpha = 0.0;
	float bright = 0.0;
	if (shape == 2) {
		vec2 m = vec2((UV.x - 0.5) * (size.x + margin * 2.0), (1.0 - UV.y) * (size.y + margin));
		float px = max(fwidth(m.x), fwidth(m.y));
		float half_width = max(size.x * 0.5, 0.01);
		float tip = min(0.55, half_width * 0.6);
		float x = max(abs(m.x) - half_width, (m.y - size.y + abs(m.x) / half_width * tip) * 0.85);
		float inside = 1.0 - smoothstep(-px, px, x);
		float rim = line(x + 0.03, 0.035, px);
		float flow = fract((m.y + abs(m.x) * 0.9) / 1.6 - TIME * 1.5);
		float chevron = flow * flow * flow * (1.0 - smoothstep(0.95, 1.0, flow));
		float energy = texture(noise_tex, vec2(m.x * 0.22, m.y * 0.16 - TIME * 0.55)).g;
		alpha = rim + exp(-abs(x) / 0.16) * 0.35 + inside * (0.10 + exp(min(x, 0.0) / 0.4) * 0.24 + chevron * 0.42 * (0.5 + energy));
		alpha *= smoothstep(0.35, 1.7, m.y);
		bright = rim * 0.7 + chevron * inside * 0.35;
	} else {
		vec2 p = (UV * 2.0 - 1.0) * (size.x + margin);
		float d = length(p);
		float px = max(fwidth(p.x), fwidth(p.y));
		float turn = atan(p.y, p.x) / TAU + 0.5;
		float x = d - size.x;
		float inside = 1.0 - smoothstep(-px, px, x);
		float halo = exp(-abs(x) / 0.15);
		float inward = inside * exp(min(x, 0.0));    // 1 at the rim, softer towards the middle.
		if (shape == 0) {
			float rim = line(x + 0.03, 0.035 + 0.035 * bold, px);
			float wave = 0.5 + 0.5 * sin(turn * TAU * 3.0 + TIME * 1.3);
			float ticks = dashes(turn + TIME * 0.004, d, max(floor(size.x * 5.0), 8.0), 0.16, px)
					* smoothstep(0.10, 0.14, -x) * (1.0 - smoothstep(0.26, 0.31, -x));
			alpha = rim * (0.6 + 0.4 * max(wave, bold)) + halo * (0.30 + 0.25 * bold) + inward * (0.20 + 0.22 * bold) + ticks * 0.55;
			bright = rim * wave * 0.6;
		} else if (shape == 1) {
			float k = clamp(size.x / 2.6, 0.45, 1.0);
			float rim = line(x + 0.04, 0.045, px);
			float ring = line(d - size.x * 0.76, 0.022, px) * dashes(turn + TIME * 0.03, d, 16.0, 0.55, px);
			float aside = (fract(turn * 4.0 - TIME * 0.12) - 0.5) * TAU * d / 4.0;
			float arrows = arrow(-x - 0.10 * k, aside, 0.50 * k, 0.27 * k, px);
			float c = cos(TIME * 0.35);
			float s = sin(TIME * 0.35);
			float energy = texture(noise_tex, mat2(vec2(c, s), vec2(-s, c)) * p * 0.15).g;
			float fill = inside * (0.10 + 0.34 * pow(clamp(d / size.x, 0.0, 1.0), 4.0)) * (0.55 + 0.9 * energy);
			float centre = line(d - 0.20 * k, 0.022, px) + 1.0 - smoothstep(0.055 - px, 0.055 + px, d);
			alpha = rim + halo * 0.35 + ring * 0.7 + arrows * 0.9 + fill + centre * 0.8;
			bright = rim * 0.6 + arrows * 0.4 + centre * 0.5;
		} else if (shape == 3) {
			float rim = line(x, 0.035, px) * (0.30 + 0.70 * dashes(turn + TIME * 0.05, d, 3.0, 0.74, px));
			// The nose shows where the hero is facing.
			float nose = arrow(-p.y - size.x - 0.10, p.x, 0.26, 0.17, px);
			alpha = rim * 0.95 + exp(-abs(x) / 0.10) * 0.30 + inside * exp(min(x, 0.0) / 0.35) * 0.16 + nose * 0.95;
			bright = rim * 0.5 + nose * 0.5;
		} else if (shape == 4) {
			float beat = 0.05 * sin(TIME * 6.0);
			float spin = turn + 0.125 + TIME * 0.06;
			float brackets = line(x - beat, 0.055, px) * dashes(spin, d, 4.0, 0.52, px);
			float aside = (fract(spin * 4.0 + 0.5) - 0.5) * TAU * d / 4.0;
			float arrows = arrow(0.32 + beat - x, aside, 0.30, 0.14, px);
			alpha = brackets + arrows * 0.95 + line(x + 0.14, 0.018, px) * 0.5 + halo * 0.32 + inside * exp(min(x, 0.0) / 0.4) * 0.24;
			bright = brackets * 0.5 + arrows * 0.5;
		} else if (shape == 5) {
			float rim = line(x + 0.04, 0.045, px);
			float band = smoothstep(-0.62, -0.58, x) * (1.0 - smoothstep(-0.20, -0.16, x));
			float stripes = smoothstep(0.42, 0.58, abs(fract(turn * 90.0 + d * 0.9 - TIME * (0.25 + alarm)) - 0.5) * 2.0);
			float waves = pow(fract(d * 0.42 + TIME * (0.35 + alarm * 0.9)), 5.0) * inside * exp(min(x, 0.0) / 3.0);
			alpha = rim * (0.75 + 0.25 * alarm) + halo * 0.32 + band * stripes * 0.5
					+ inside * exp(min(x, 0.0) / 1.5) * (0.14 + 0.20 * alarm) + waves * (0.08 + 0.34 * alarm);
			bright = rim * (0.35 + 0.5 * alarm);
		} else {
			float go = 1.0 - pow(1.0 - progress, 3.0);
			float aside = (fract(turn * 4.0) - 0.5) * TAU * d / 4.0;
			float chevrons = line(d - mix(size.x, size.x * 0.34, go) - abs(aside) * 0.9, 0.055, px) * (1.0 - smoothstep(0.20, 0.24, abs(aside)));
			float ring = line(d - size.x * (0.2 + 0.75 * go), 0.045 * (1.0 - progress) + 0.005, px) * (1.0 - go);
			float middle = 1.0 - smoothstep(0.09 - px, 0.09 + px, d);
			alpha = (chevrons + ring * 0.7 + middle * 0.8 + exp(-d / 0.25) * 0.35) * (1.0 - smoothstep(0.6, 1.0, progress));
			bright = chevrons * 0.6 + middle * 0.6;
		}
	}
	bright = clamp(bright, 0.0, 1.0);
	ALBEDO = mix(color.rgb, vec3(1.0), bright * 0.5) * (1.0 + bright * 0.8);
	ALPHA = clamp(alpha, 0.0, 1.0) * color.a;
}
