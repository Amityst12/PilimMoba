// Heroes: one surface for everything they wear, so a hero costs a single draw. COLOR.a says what a part is
// made of (KINDS in tools/blender/common.py) and skin, cloth, leather, hair, metal and light each answer in
// their own way. UV holds metres on the body at rest, so the fine structure moves with the body.
// UV2 holds what tools/blender/bake_shade.py measured: how hidden and how thin a spot is.
shader_type spatial;

#include "res://assets/shaders/living.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;  // Brush strokes: cloth, leather, metal, hair (tools/make_surface_art.py).
uniform float paint = 1.0;
// A painting of its own for one hero (tools/paint_hero.py): how much brighter or darker each spot is than its plain colour, so other looks
// keep the painting. Half grey changes nothing, alpha 0 = not painted. CUSTOM0 says where on the painting a spot lies.
uniform sampler2D own_tex : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float own = 0.0;
// Small on the screen, the fine work of the painting is gone: its light and shade grow stronger there, and black clothes get a cool sheen.
uniform float far_paint = 1.0;
uniform float far_lift = 2.2;
varying vec2 own_uv;
uniform vec3 rim_color : source_color = vec3(0.50, 0.72, 1.0);
uniform vec3 rim_from = vec3(0.80, 0.45, -0.10);  // The cold light from the sky opposite the sun.
uniform float rim = 1.0;
uniform float glow = 0.55;
uniform float relief = 1.0;
uniform bool rich = true;  // Weave, grain and scratches; off on weak graphics chips.
// Another look: up to six rules, each turns one colour of one material into another (core/SkinDB.gd).
const int MOST_DYES = 6;
uniform int dyes = 0;
uniform vec4 dye_from[MOST_DYES];  // Materials (bits), hue, reach, least saturation.
uniform vec4 dye_to[MOST_DYES];    // Hue, saturation, gain, gamma.
uniform float dye_most[MOST_DYES]; // Most saturation.
varying vec3 world_normal;
varying float height;

vec3 dyed(vec3 c, float kind) {
	float high = max(c.r, max(c.g, c.b));
	float d = high - min(c.r, min(c.g, c.b));
	float saturation = high > 0.0 ? d / high : 0.0;
	float hue = 0.0;
	if (d > 0.0001) {
		hue = fract((high == c.r ? (c.g - c.b) / d : (high == c.g ? 2.0 + (c.b - c.r) / d : 4.0 + (c.r - c.g) / d)) / 6.0);
	}
	int bit = 1 << int(clamp(kind * 5.0 + 0.01, 0.0, 5.0));
	for (int i = 0; i < dyes; i++) {
		vec4 from = dye_from[i];
		if ((int(from.x) & bit) != 0 && saturation >= from.w && saturation <= dye_most[i] && abs(fract(hue - from.y + 0.5) - 0.5) <= from.z) {
			vec4 to = dye_to[i];
			float value = clamp(to.z * pow(high, to.w), 0.0, 1.0);
			vec3 pure = clamp(abs(fract(vec3(to.x) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
			return value * mix(vec3(1.0), pure, clamp(to.y * (1.12 - 0.22 * value), 0.0, 1.0));
		}
	}
	return c;
}

void vertex() {
	if (dyes > 0) {
		COLOR.rgb = dyed(COLOR.rgb, COLOR.a);
	}
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	height = VERTEX.y;
	own_uv = CUSTOM0.xy;
}

// How high the threads, pores, wrinkles and dents stand, in metres.
float bump_at(vec2 uv, float cloth, float leather, float armor, float skin, float weave) {
	vec4 fine = texture(noise_tex, uv * 5.0);
	vec4 folds = texture(noise_tex, uv * 1.4);
	float threads = (sin((uv.x + uv.y) * 380.0) * 0.6 + sin((uv.x - uv.y) * 380.0) * 0.4) * weave;
	return cloth * (0.0011 * threads + 0.022 * folds.r + 0.004 * fine.g)
			+ leather * (0.010 * fine.r + 0.012 * folds.g + 0.004 * smoothstep(0.0, 0.12, fine.a))
			+ armor * (0.0028 * folds.r + 0.0004 * fine.b) + skin * 0.0006 * fine.g;
}

void fragment() {
	float kind = COLOR.a;
	float skin = step(kind, 0.2);
	float cloth = step(0.2, kind) * step(kind, 0.4);
	float leather = step(0.4, kind) * step(kind, 0.6);
	float hair = step(0.6, kind) * step(kind, 0.8);
	float armor = step(0.8, kind) * step(kind, 0.95);
	float light = step(0.95, kind);
	float hidden = clamp(UV2.x, 0.0, 1.0) * (1.0 - light) * (1.0 - 0.35 * skin);

	vec3 plain = COLOR.rgb;
	float painted = 0.0;
	float small = smoothstep(0.004, 0.010, max(fwidth(UV.x), fwidth(UV.y)));  // Metres on the body for one pixel.
	if (own > 0.0) {
		vec4 painting = texture(own_tex, own_uv);
		painted = own * painting.a;
		vec3 change = 2.0 * painting.rgb;
		change *= pow(max(dot(change, vec3(0.299, 0.587, 0.114)), 0.3), far_paint * small * (1.0 - skin) * (1.0 - light));
		plain = mix(plain, (plain + 0.06) * change - 0.06, painted);
	}
	vec3 c = pow(max(plain, vec3(0.0)), vec3(2.2));
	float grain = 1.0 - 0.7 * painted;  // The painting already shows what a thing is made of.

	// Weave, grain and scratches. The weave fades out before its threads get smaller than two pixels.
	vec4 n = vec4(0.5);
	float scratch = 0.0;
	float stroke = 0.0;
	// Folds, dents and locks as broad as a hand: what is left of the surface when the hero is small on the screen.
	vec4 strokes = texture(paint_tex, UV * mix(vec2(1.05), vec2(0.80), armor)) - 0.5;
	stroke = dot(strokes, vec4(cloth, leather, armor, hair)) * paint * (1.0 - painted);
	c *= max(vec3(0.15), vec3(1.0 + stroke * (2.0 * cloth + 2.3 * leather + 2.6 * armor + 2.0 * hair)));
	// Worn spots shine even on black iron and dark leather, where a mere change of brightness would drown.
	c += max(stroke, 0.0) * (0.20 * armor * (vec3(0.62, 0.74, 1.0) + c) + 0.10 * leather * (vec3(0.9, 0.7, 0.5) + c) + 0.07 * (cloth + hair) * (vec3(0.7, 0.75, 0.9) + c));
	if (rich) {
		n = texture(noise_tex, UV * mix(vec2(2.6), vec2(1.3, 11.0), armor));
		float px = max(fwidth(UV.x), fwidth(UV.y));
		float weave = smoothstep(0.0055, 0.0020, px);
		float twill = sin((UV.x + UV.y) * 380.0) * 0.6 + sin((UV.x - UV.y) * 380.0) * 0.4;
		scratch = smoothstep(0.66, 0.80, n.b) * armor;
		c *= 1.0 + grain * (0.10 * twill * cloth * weave + 0.35 * scratch
				+ (n.g - 0.5) * (0.30 * cloth + 0.42 * leather + 0.16 * armor + 0.05 * skin + 0.22 * hair));
		if (hair + light < 0.5) {
			float here = bump_at(UV, cloth, leather, armor, skin, weave);
			float right = bump_at(UV + dFdx(UV), cloth, leather, armor, skin, weave);
			float below = bump_at(UV + dFdy(UV), cloth, leather, armor, skin, weave);
			NORMAL = bumped(NORMAL, VERTEX, right - here, below - here, relief * grain * smoothstep(0.03, 0.012, px));
		}
	}
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 wn = normalize(world_normal);
	float dark = 1.0 - smoothstep(0.0, 0.10, max(c.r, max(c.g, c.b)));
	c += far_lift * small * dark * (1.0 - light) * (1.0 - skin) * (0.35 + 0.65 * clamp(wn.y, 0.0, 1.0)) * (1.0 - hidden) * (vec3(0.030, 0.038, 0.060) + 0.8 * c);
	// Heads and shoulders carry the light, the legs step back: that is where the eye should go.
	float stage = mix(0.80, 1.08, smoothstep(0.0, 1.35, height)) * (1.0 + 0.10 * wn.y);
	ALBEDO = surface_shade(c, hidden) * stage;
	AO = 1.0 - 0.85 * hidden;
	AO_LIGHT_AFFECT = 0.45;
	METALLIC = 0.58 * armor;
	ROUGHNESS = clamp(0.60 * skin + 0.90 * cloth + 0.60 * leather + 0.62 * hair + 0.42 * armor + 0.5 * light
			+ (n.r - 0.5) * (0.30 * armor + 0.25 * leather + 0.15 * skin) + 0.25 * scratch - 0.35 * stroke * (armor + leather), 0.08, 1.0);
	SPECULAR = 0.38 + 0.20 * (leather + armor) + 0.06 * skin;
	body = vec4(skin, hair, smoothstep(0.35, 0.95, UV2.y) * (1.0 - hidden) * (1.0 - hidden) * (0.8 * skin + 0.6 * cloth), 0.10 + 0.12 * cloth);
	strand = n.g;

	float edge = pow(f, 3.0) * (0.25 + 0.9 * clamp(dot(wn, rim_from), 0.0, 1.0)) * (1.0 - 0.8 * hidden);
	vec3 shine = rim_color * edge * rim * (0.8 * skin + 0.75 * cloth + 0.85 * leather + 0.75 * hair + 1.0 * armor) * (0.22 + c);
	shine += c * f * f * 0.22 * cloth * (1.0 - hidden);  // Fuzz on fabric.
	EMISSION = c * ((0.10 + 0.05 * skin) * (1.0 - hidden) + light * glow) + shine;
}
