// Forged plate behind every panel: dark steel, bevelled gold rim with cut corners, frost along the top.
shader_type canvas_item;

uniform vec2 size = vec2(100.0);
uniform vec4 plate : source_color = vec4(0.030, 0.045, 0.085, 0.95);
uniform vec4 gold : source_color = vec4(0.83, 0.64, 0.31, 1.0);
uniform vec4 light : source_color = vec4(0.25, 0.65, 1.0, 0.0);  // Coloured light along the rim, alpha = strength.
uniform float cut = 12.0;
uniform float border = 2.0;
uniform float frost = 0.6;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying float fade;

void vertex() {
	fade = COLOR.a;
}

float chamfer_box(vec2 p, vec2 half_size, float c) {
	p = abs(p) - half_size;
	p = p.y > p.x ? p.yx : p;
	p.y += c;
	if (p.y < 0.0 && p.y - p.x * 0.41421 < 0.0) {
		return p.x;
	}
	return p.x < p.y ? (p.x + p.y) * 0.70711 : length(p);
}

void fragment() {
	vec2 px = UV * size;
	float d = chamfer_box(px - size * 0.5, size * 0.5 - 1.0, cut);
	vec2 slope = vec2(dFdx(d), dFdy(d));
	slope /= max(length(slope), 0.0001);
	float n = texture(noise_tex, px / 300.0).g;
	vec3 c = plate.rgb * (1.45 - 0.75 * UV.y) * (0.82 + 0.36 * n);
	c *= 1.0 - 0.5 * smoothstep(-16.0, 0.0, d);
	c += light.rgb * light.a * smoothstep(-30.0, 0.0, d) * 0.55;
	c += vec3(0.50, 0.72, 0.95) * frost * 0.30 * smoothstep(0.30, 0.0, px.y / 30.0 - n * 0.75);
	float shine = 0.62 - 0.52 * dot(slope, normalize(vec2(0.35, 1.0)));
	float glint = smoothstep(0.985, 1.0, sin(px.x * 0.006 - px.y * 0.01 - TIME * 0.5)) * 0.6;
	float rim = smoothstep(-border - 0.8, -border + 0.2, d);
	c = mix(c, gold.rgb * (shine + glint) * (0.85 + 0.3 * n), rim);
	c = mix(c, gold.rgb * 0.42, (1.0 - smoothstep(0.3, 1.1, abs(d + border + 3.5))) * 0.8);
	COLOR = vec4(c, mix(plate.a, 1.0, rim) * clamp(0.5 - d, 0.0, 1.0) * fade * gold.a);
}
