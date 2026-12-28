// Frozen stone deck: tiled paving with drifts of snow, frozen puddles one can look into and carved, glowing runes.
// Everything is computed from the world position and stays flat at y = 0 so ability telegraphs read clearly.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 stone_tint : source_color = vec3(0.66, 0.73, 0.90);
uniform vec3 snow_color : source_color = vec3(0.60, 0.69, 0.84);
uniform vec3 ice_color : source_color = vec3(0.10, 0.34, 0.50);
uniform vec3 blue_team : source_color = vec3(0.25, 0.62, 1.0);
uniform vec3 red_team : source_color = vec3(1.0, 0.3, 0.34);
uniform vec3 rune_color : source_color = vec3(0.35, 0.85, 1.0);
uniform sampler2D emblem_tex : repeat_disable, filter_linear_mipmap;
uniform bool rich = true;  // Glitter on the snow, cracks deep in the ice.
uniform float rune_energy = 1.0;
uniform float mirror = 0.0;  // How much of the heroes the ice shows (IceMirror).
uniform sampler2D mirror_tex : repeat_disable, filter_linear, hint_default_transparent;
uniform float lane_half = 10.5;
uniform float base_half = 15.5;
uniform float base_x = 50.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, -1.0);
}

float line(float d, float w) {
	return 1.0 - smoothstep(w, w + 0.045, abs(d));
}

float rune_circle(vec2 p, float r) {
	float d = length(p);
	float a = atan(p.y, p.x);
	float m = max(line(d - r, 0.05), line(d - r * 0.80, 0.03));
	float seg = abs(fract(a / 6.28318 * 24.0) - 0.5);
	m = max(m, line(seg * d * 0.26, 0.03) * step(r * 0.82, d) * step(d, r * 0.98));
	for (int i = 0; i < 2; i++) {
		float k = float(i) * 0.7854;
		vec2 q = vec2(cos(k) * p.x - sin(k) * p.y, sin(k) * p.x + cos(k) * p.y);
		float sq = max(abs(q.x), abs(q.y)) - r * 0.555;
		m = max(m, line(sq, 0.035));
	}
	return m * step(d, r * 1.05);
}

// A crack where the noise comes close to nothing. Never thinner than two pixels, or it would flicker when the camera moves:
// what it gains in width it loses in strength.
float crack(float v, float w) {
	float wide = max(w, 2.0 * fwidth(v));
	return (1.0 - smoothstep(0.0, wide, v)) * w / wide;
}

// How high the snow lies. Read a good step apart: from pixel to pixel the picture of the noise changes by less than one of
// its 256 levels, and the snow would show the squares it is made of.
float snow_height(vec2 p, float in_base) {
	float edge = mix(smoothstep(0.52, 1.02, abs(p.y) / lane_half), smoothstep(base_half - 4.5, base_half + 1.0, abs(p.y)), in_base);
	float rough = textureLod(noise_tex, p * 0.09, 3.0).g;
	float pile = smoothstep(0.22, 1.05, edge * 0.85 + (textureLod(noise_tex, p * 0.021, 2.0).r - 0.52) * 1.1 + (rough - 0.5) * 0.7 - 0.16);
	return 0.60 * pile + smoothstep(0.1, 0.6, pile) * 0.16 * rough;
}

void fragment() {
	vec2 p = wpos.xz;
	vec4 tex = texture(albedo_tex, p / 8.0);
	float height = tex.a;
	vec3 broad = texture(noise_tex, p * 0.021).rgb;
	float mid = texture(noise_tex, p * 0.09).g;
	float fine = texture(noise_tex, p * 0.55).b;

	float side = smoothstep(0.0, 1.0, abs(p.y) / lane_half);
	// The stones are calmer where people fight, and turn from warm to cold over many metres.
	float walk = (1.0 - smoothstep(0.45, 0.98, side));
	vec3 stone = mix(tex.rgb, textureLod(albedo_tex, p / 8.0, 5.0).rgb, 0.34 * walk);
	vec3 col = stone * stone_tint * (0.72 + 0.5 * mid);
	col *= mix(vec3(0.74, 0.84, 1.02), vec3(1.16, 1.05, 0.94), smoothstep(0.34, 0.66, broad.b));
	float in_base = smoothstep(base_x - 1.0, base_x + 3.0, abs(p.x));

	// Puddles that froze over, with a clear outline; only the highest stones still look out of them.
	vec2 swell = vec2(textureLod(noise_tex, p * 0.021, 1.0).r, textureLod(noise_tex, p * 0.09, 3.0).g);  // Without the small grain.
	float smooth_mid = textureLod(noise_tex, p * 0.09, 4.5).g;
	float level = textureLod(noise_tex, p * 0.021, 3.0).g * 0.72 + smooth_mid * 0.28;
	float ice = smoothstep(0.562, 0.592, level + (0.5 - height) * 0.08) * (1.0 - in_base);
	// The eye looks into the ice: cracks near the surface, fainter ones and pale clouds further down.
	vec3 look = normalize(wpos - CAMERA_POSITION_WORLD);
	vec2 slide = look.xz / max(-look.y, 0.3);
	float near = crack(texture(noise_tex, (p + slide * 0.12) * 0.07).a, 0.045);
	float far = rich ? crack(texture(noise_tex, (p + slide * 0.85) * 0.12 + 0.37).a, 0.080) : 0.0;
	float milk = smoothstep(0.42, 0.72, texture(noise_tex, (p + slide * 0.55) * 0.06).r);
	vec3 ice_col = mix(ice_color, vec3(0.13, 0.25, 0.40), 0.35) * mix(0.32, 0.80, milk) * mix(0.75, 1.15, height);
	ice_col += vec3(0.14, 0.36, 0.46) * far * 0.18 + vec3(0.62, 0.84, 0.95) * near * 0.42;
	ice_col = mix(ice_col, vec3(0.34, 0.50, 0.64), smoothstep(0.650, 0.574, level) * 0.42);  // Thin and pale towards the edge.
	col = mix(col, ice_col, ice * 0.90);

	// Snow packs into the joints, piles up along the railings and thins out where everyone walks.
	float edge = mix(smoothstep(0.52, 1.02, side), smoothstep(base_half - 4.5, base_half + 1.0, abs(p.y)), in_base);
	float cover = edge * 0.85 + (broad.r - 0.52) * 1.1 + (mid - 0.5) * 0.7 - 0.16;
	float snow = smoothstep(0.30, 0.52, cover + (0.55 - height) * 0.55);
	float deep = edge * 0.85 + (swell.x - 0.52) * 1.1 + (swell.y - 0.5) * 0.7 - 0.16;
	float pile = smoothstep(0.22, 1.05, deep);
	// Just before the snow begins the stones are wet and dark.
	col *= 1.0 - 0.34 * smoothstep(0.10, 0.30, cover + (0.55 - height) * 0.55) * (1.0 - snow);
	snow = max(snow, (1.0 - smoothstep(0.10, 0.34, height)) * 0.28 * (1.0 - 0.7 * walk));
	col = mix(col, snow_color * (0.86 + 0.16 * fine) * (0.80 + 0.34 * pile), snow);

	// Carved runes: a great circle at mid, smaller ones at the towers and fountains.
	float runes = rune_circle(p, 8.0);
	// The elephant crest of the bridge, carved into the middle of the great circle.
	runes = max(runes, texture(emblem_tex, p / 8.4 + 0.5).r);
	float x = abs(p.x);
	runes = max(runes, rune_circle(vec2(x - 58.5, p.y), 6.6));
	runes = max(runes, rune_circle(vec2(x - 22.0, p.y), 3.4));
	runes = max(runes, rune_circle(vec2(x - 38.0, p.y), 3.4));
	float channel = line(abs(p.y) - 0.22, 0.03) * step(8.3, x) * step(x, 46.4) * step(3.6, abs(x - 22.0)) * step(3.6, abs(x - 38.0));
	runes = max(runes, channel * step(0.3, fract(x * 0.5)));
	runes *= 1.0 - 0.75 * snow;
	float side_t = smoothstep(9.0, 21.0, x);
	vec3 glow = mix(rune_color, p.x < 0.0 ? blue_team : red_team, side_t);
	float pulse = 0.75 + 0.25 * sin(TIME * 1.4 - x * 0.35);

	vec3 team = p.x < 0.0 ? blue_team : red_team;
	col = mix(col, col * (0.55 + team * 1.1), in_base * 0.35);
	col = mix(col, col * 0.45, runes * 0.7);

	// Thin clouds drift past the sun.
	float cloud = texture(noise_tex, p * 0.0085 + vec2(TIME * 0.0042, TIME * 0.0026)).r;
	col *= mix(0.66, 1.06, smoothstep(0.36, 0.60, cloud));

	ALBEDO = col;
	EMISSION = glow * runes * pulse * 0.36 * rune_energy;  // Low on purpose: spells must stand out against it.
	if (rich) {
		// Single snow crystals flash up when the light, the crystal and the eye line up.
		vec2 cell = floor(p * 7.0);
		float r = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
		vec2 at = fract(p * 7.0) - 0.5 - (vec2(fract(r * 57.0), fract(r * 131.0)) - 0.5) * 0.5;
		float flash = smoothstep(0.93, 1.0, sin(r * 90.0 + dot(CAMERA_POSITION_WORLD.xz, vec2(0.9, 1.3)) + TIME * 0.8));
		EMISSION += vec3(0.85, 0.94, 1.0) * flash * step(0.55, r) * smoothstep(0.20, 0.05, length(at)) * snow * 1.3;
	}
	// Wind has piled the snow up.
	float here = snow_height(p, in_base);
	vec2 slope = vec2(snow_height(p + vec2(0.45, 0.0), in_base) - here, snow_height(p + vec2(0.0, 0.45), in_base) - here) / 0.45;
	slope = clamp(slope * 1.6, vec2(-0.8), vec2(0.8));
	vec3 bent = normalize(vec3(-slope.x, slope.y, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP = mix(mix(texture(normal_tex, p / 8.0).rgb, vec3(0.5, 0.5, 1.0), clamp(ice * 1.3, 0.0, 0.97)), bent, clamp(snow * 1.1, 0.0, 1.0));
	NORMAL_MAP_DEPTH = mix(mix(1.1, 0.75, walk), 1.0, snow);
	ROUGHNESS = mix(mix(0.82, 0.06, ice), 0.78, snow);
	SPECULAR = mix(mix(0.35, 1.0, ice), 0.25, snow);
	if (mirror > 0.0) {
		vec2 bend = (vec2(textureLod(noise_tex, p * 0.11, 2.0).r, textureLod(noise_tex, p * 0.13 + 0.3, 2.0).g) - 0.5) * 0.018;
		vec2 at = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + bend;
		vec4 seen = vec4(0.0);
		for (int i = 0; i < 4; i++) {
			vec4 one = textureLod(mirror_tex, at + vec2(float(i % 2) - 0.5, float(i / 2) - 0.5) * 0.0022, 0.0);
			// What glows must not outshine the body it sits on: red strokes on the ground would look like an attack.
			seen += vec4(one.rgb / (1.0 + 1.6 * max(one.r, max(one.g, one.b))), min(one.a, 1.0)) * 0.25;  // Spirits add up to more than whole.
		}
		float shown = ice * (1.0 - snow) * mirror;
		ALBEDO *= 1.0 - 0.60 * seen.a * shown;
		EMISSION += seen.rgb * 1.10 * shown;
	}
}
