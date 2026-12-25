// Health and mana: glowing liquid in a steel channel, a trail for fresh damage, shield and tick marks.
shader_type canvas_item;

uniform vec2 size = vec2(320.0, 18.0);
uniform float value = 1.0;
uniform float trail = 1.0;
uniform float shield = 0.0;
uniform float ticks = 0.0;      // Thin marks over the full width.
uniform float parts = 0.0;      // Big parts: a strong line from top to bottom after each of them.
uniform float low = 0.0;
uniform float gain = 0.0;       // Flash after healing.
uniform vec4 deep : source_color = vec4(0.03, 0.30, 0.10, 1.0);
uniform vec4 bright : source_color = vec4(0.30, 0.95, 0.40, 1.0);
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	vec2 px = UV * size;
	vec2 p = abs(px - size * 0.5) - (size * 0.5 - 1.0);
	float d = max(max(p.x, p.y), (p.x + p.y + 5.0) * 0.70711);
	float x = (px.x - 3.0) / (size.x - 6.0);
	float n = texture(noise_tex, vec2(px.x / 150.0 - TIME * 0.05, px.y / 70.0 + TIME * 0.025)).g;
	float m = texture(noise_tex, vec2(px.x / 90.0 + TIME * 0.07, px.y / 50.0)).g;
	vec3 c = vec3(0.012, 0.016, 0.028) * (0.6 + 0.9 * UV.y);
	c = mix(c, mix(vec3(0.9, 0.16, 0.10), vec3(1.0, 0.85, 0.7), 0.35), step(x, trail) * step(value, x) * 0.9);
	float fill = step(x, value);
	vec3 liquid = mix(bright.rgb, deep.rgb, smoothstep(0.10, 1.0, UV.y));
	liquid += bright.rgb * smoothstep(0.50, 0.75, n * 0.6 + m * 0.5) * 0.45;
	liquid += vec3(0.32) * smoothstep(0.36, 0.14, UV.y) * smoothstep(0.02, 0.14, UV.y);
	liquid = mix(liquid, vec3(1.0, 0.12, 0.08) * (0.55 + 0.45 * liquid.g), low * (0.45 + 0.35 * sin(TIME * 7.0)));
	liquid += vec3(0.45) * gain;
	c = mix(c, liquid, fill);
	float tip = (value - x) * size.x;
	c += (bright.rgb + vec3(0.35)) * exp(-abs(tip - 1.0) * 0.55) * step(0.0, tip) * step(0.004, value) * 0.8;
	float covered = step(value, x) * step(x, value + shield);
	float weave = 0.75 + 0.25 * step(0.5, fract((px.x + px.y) / 7.0 - TIME * 0.6));
	c = mix(c, vec3(0.80, 0.90, 1.0) * weave * (1.15 - 0.5 * UV.y), covered);
	if (ticks > 0.5) {
		float mark = abs(fract(x * ticks + 0.5) - 0.5) / ticks * size.x;
		c *= 1.0 - (parts > 0.0 ? 0.42 : 0.60) * (1.0 - smoothstep(0.4, 1.1, mark)) * step(UV.y, parts > 0.0 ? 0.42 : 0.55) * step(0.01, x);
	}
	if (parts > 0.0) {
		float line = abs(fract(x * parts + 0.5) - 0.5) / parts * size.x;
		c *= 1.0 - 0.92 * (1.0 - smoothstep(1.0, 1.9, line)) * step(0.5 / parts, x);
	}
	vec3 rim = vec3(0.83, 0.64, 0.31) * (1.05 - 0.75 * UV.y);
	c = mix(c, rim, smoothstep(-1.9, -1.1, d));
	COLOR = vec4(c, clamp(0.5 - d, 0.0, 1.0) * fade);
}
