// Ability or item slot: painted icon with a radial cooldown, a flash when ready and a glow while aiming.
shader_type canvas_item;

uniform vec2 size = vec2(76.0);
uniform float pad = 10.0;       // Room around the icon for the glow.
uniform float cut = 8.0;
uniform float cooldown = 0.0;   // Part of the cooldown that is left.
uniform float flash = 0.0;
uniform float locked = 0.0;
uniform float dry = 0.0;        // Not enough mana.
uniform float aim = 0.0;
uniform float hover = 0.0;
uniform float press = 0.0;
uniform float learn = 0.0;      // A skill point can go here.
uniform vec4 accent : source_color = vec4(0.4, 0.8, 1.0, 1.0);
uniform vec4 gold : source_color = vec4(0.83, 0.64, 0.31, 1.0);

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
	vec2 p = px - size * 0.5;
	vec2 inner = size - 2.0 * pad;
	float d = chamfer_box(p, inner * 0.5, cut);
	vec2 slope = vec2(dFdx(d), dFdy(d));
	slope /= max(length(slope), 0.0001);
	vec2 uv = p / inner;
	vec3 c = texture(TEXTURE, uv * (0.97 - 0.07 * hover + 0.05 * press) + 0.5, -0.7).rgb;
	float grey = dot(c, vec3(0.30, 0.59, 0.11));
	c = mix(c, vec3(grey) * vec3(0.30, 0.34, 0.42), locked);
	c = mix(c, vec3(grey) * vec3(0.25, 0.42, 1.0), dry * (1.0 - locked) * 0.8);
	// Cooldown: a dark shutter that opens clockwise, with a bright hand.
	float turn = fract(atan(p.x, -p.y) / TAU + 1.0);
	float waiting = step(0.0005, cooldown);
	float shut = waiting * step(1.0 - cooldown, turn);
	c = mix(c, vec3(grey) * vec3(0.13, 0.18, 0.27) + vec3(0.004, 0.008, 0.018), shut * 0.94);
	float hand = turn - (1.0 - cooldown);
	c += accent.rgb * waiting * smoothstep(0.035, 0.0, abs(hand)) * 0.9;
	// Glass and light.
	c *= 1.08 - 0.42 * smoothstep(0.05, 0.5, uv.y);
	c += vec3(0.10) * smoothstep(-0.18, -0.5, uv.y) * (1.0 - locked);
	c *= 1.0 + 0.22 * hover - 0.25 * press;
	c *= 1.0 - 0.55 * smoothstep(-7.0, 0.0, d);
	float band = (uv.x + uv.y) * 1.6 - mix(1.9, -1.9, flash);
	c += (vec3(0.55) + accent.rgb * 0.7) * exp(-band * band * 14.0) * step(0.001, flash);
	c += accent.rgb * flash * flash * 0.45;
	// Rim.
	float pulse = 0.5 + 0.5 * sin(TIME * 5.0);
	float lit = max(max(aim, flash), learn * (0.55 + 0.45 * pulse));
	vec3 metal = mix(gold.rgb, vec3(0.34, 0.38, 0.46), max(locked * (1.0 - learn), waiting * 0.65));
	float shine = 0.66 - 0.50 * dot(slope, normalize(vec2(0.35, 1.0)));
	vec3 rim = metal * shine * (1.0 + 0.5 * hover) + mix(accent.rgb, vec3(1.0, 0.82, 0.42), max(aim, learn)) * lit;
	c = mix(c, vec3(0.01, 0.012, 0.02), smoothstep(-4.0, -3.0, d) * 0.85);
	c = mix(c, rim, smoothstep(-2.9, -2.1, d));
	float inside = clamp(0.5 - d, 0.0, 1.0);
	float halo = exp(-max(d, 0.0) * 0.34) * lit * smoothstep(pad, pad * 0.4, d) * 0.85;
	vec3 glow = mix(accent.rgb, vec3(1.0, 0.74, 0.30), max(aim, learn));
	float shadow = exp(-max(d, 0.0) * 0.5) * 0.55 * smoothstep(pad, pad * 0.4, d);
	float a = max(inside, max(halo, shadow));
	COLOR = vec4(mix(glow * halo / max(max(halo, shadow), 0.001), c, inside), a * fade);
}
