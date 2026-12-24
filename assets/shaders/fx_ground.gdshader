// Magic on the ground: rune circles, glowing cracks, spilled liquids and sound rings.
// Premultiplied output: ALBEDO is light that is added, ALPHA is how much of the floor it covers.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 deep : source_color = vec3(0.05);
// 0 = rune circle, 1 = cracks, 2 = liquid, 3 = sound rings
uniform int mode = 0;
uniform float progress = 0.0;
uniform float fade = 1.0;
uniform float sides = 6.0;
uniform float seed = 0.0;
// Half the opening angle of a fan around -Z in radians, 0 = the whole circle.
uniform float cone = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float line(float d, float w, float aa) {
	return 1.0 - smoothstep(w, w + aa, abs(d));
}

float polygon(vec2 p, float n, float spin) {
	float seg = TAU / n;
	float a = atan(p.y, p.x + 0.00001) + spin;
	return cos(floor(0.5 + a / seg) * seg - a) * length(p);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = fwidth(UV.x) * 3.0 + 0.002;
	float a = atan(p.y, p.x + 0.00001) / TAU + 0.5;
	vec3 glow = vec3(0.0);
	float cover = 0.0;
	if (mode == 0) {
		float open = 0.25 + 0.75 * progress;
		p /= open;
		r /= open;
		float spin = TIME * 0.5 + progress * 1.5;
		float v = line(r - 0.95, 0.014, aa) + line(r - 0.79, 0.006, aa) + 0.7 * line(r - 0.40, 0.008, aa);
		float ca = fract(a + spin * 0.06) * 26.0;
		vec2 cell = vec2(fract(ca), (r - 0.81) / 0.12);
		if (cell.y > 0.0 && cell.y < 1.0 && cell.x > 0.16 && cell.x < 0.84) {
			vec2 g = floor(vec2((cell.x - 0.16) / 0.68 * 3.0, cell.y * 4.0));
			v += step(0.50, hash(g + floor(ca) * 7.0 + seed)) * 0.7;
		}
		float k = 0.79 * cos(PI / sides);
		float star = line(polygon(p, sides, spin) - k, 0.008, aa) + line(polygon(p, sides, -spin) - k, 0.008, aa);
		v += star * step(r, 0.80) * 0.9;
		float halo = exp(-abs(r - 0.95) * 13.0) * 0.40 + 0.10 * smoothstep(1.0, 0.2, r);
		glow = (tint * (v * 1.05 + halo * 0.8) + vec3(v * 0.12)) * smoothstep(1.0, 0.985, r) * (1.0 + 1.5 * (1.0 - progress));
		cover = 0.22 * smoothstep(1.0, 0.9, r) * fade;
		glow *= fade;
	} else if (mode == 1) {
		vec2 q = p * 3.0 + seed;
		q += (texture(noise_tex, p * 0.30 + seed * 0.37).gr - 0.5) * 1.1;
		vec2 ip = floor(q);
		vec2 f = q - ip;
		float d1 = 8.0;
		float d2 = 8.0;
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 o = vec2(float(x), float(y));
				float d = length(o + vec2(hash(ip + o), hash(ip + o + 17.3)) - f);
				if (d < d1) {
					d2 = d1;
					d1 = d;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
		float edge = d2 - d1;
		float reach = progress * (0.62 + 0.55 * texture(noise_tex, vec2(a * 2.0, seed)).g);
		float inside = smoothstep(reach, reach - 0.35, r) * smoothstep(1.0, 0.9, r);
		float w = 0.24 * (1.0 - 0.55 * r) * inside + 0.0001;
		float crack = (1.0 - smoothstep(w * 0.55, w, edge)) * step(0.02, inside);
		float heat = (1.0 - smoothstep(0.0, w * 0.6, edge)) * step(0.02, inside);
		glow = (tint * (crack * 0.35 + heat * 2.0) + vec3(heat * heat * 0.6) + tint * 0.18 * inside * (1.0 - r)) * fade * fade;
		cover = crack * 0.82 * smoothstep(0.0, 0.5, fade);
	} else if (mode == 2) {
		float n = texture(noise_tex, p * 0.11 + seed * 0.37).g;
		float reach = progress * (0.70 + 0.36 * n);
		float inside = 1.0 - smoothstep(reach - 0.02, reach + 0.005, r);
		float rim = smoothstep(reach - 0.17, reach - 0.02, r) * inside;
		vec2 q = p * 6.0 + seed;
		vec2 id = floor(q);
		float h = hash(id);
		vec2 c = fract(q) - 0.5 - (vec2(h, hash(id + 5.0)) - 0.5) * 0.5;
		float life = fract(TIME * (0.6 + h * 0.7) + hash(id + 9.0));
		float bubble = line(length(c) - 0.28 * life, 0.025, 0.05) * (1.0 - life) * step(0.3, h);
		float shine = smoothstep(0.66, 0.80, texture(noise_tex, p * 0.28 + vec2(TIME * 0.05, -TIME * 0.04)).g);
		vec3 liquid = mix(deep, tint, 0.30 + 0.70 * rim);
		cover = inside * 0.90 * fade;
		glow = (liquid * (0.60 + 0.6 * rim) + tint * bubble * 1.1 + vec3(shine * 0.10)) * inside * fade;
	} else {
		float t = r * 3.0 - progress * 4.0;
		float w = fract(t);
		float bars = 0.55 + 0.45 * sin(a * TAU * 18.0 + floor(t) * 2.1);
		float v = smoothstep(0.45, 0.94, w) * (1.0 - smoothstep(0.94, 1.0, w)) * bars * step(r, progress * 1.6);
		v += line(r - min(progress * 1.5, 0.96), 0.016, aa) * 1.4;
		glow = (tint * v * 1.5 + vec3(v * v * 0.25)) * smoothstep(1.0, 0.93, r) * smoothstep(0.0, 0.12, r) * fade;
	}
	if (cone > 0.0) {
		float inside = smoothstep(cone, cone - 0.07, abs(atan(p.x, -p.y)));
		glow *= inside;
		cover *= inside;
	}
	ALBEDO = max(glow, vec3(0.0));
	ALPHA = clamp(cover, 0.0, 1.0);
}
