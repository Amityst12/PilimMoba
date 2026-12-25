// Minions, pets and everything alive that is not a hero: painted vertex colours under the same light as the heroes.
// The rim lives here because hit flashes replace material_overlay.
shader_type spatial;

#include "res://assets/shaders/living.gdshaderinc"

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform bool rich = true;  // Wrinkles and weave; off on weak graphics chips.
uniform float metal = 0.0;
uniform float rough = 0.75;
uniform float rim = 0.55;
uniform float glow = 0.0;
uniform float sheen = 0.0;  // Bands of light sliding over a mirror.
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 rim_color : source_color = vec3(0.50, 0.72, 1.0);
uniform vec3 rim_from = vec3(0.80, 0.45, -0.10);
varying vec3 world_normal;
varying vec3 spot;

void vertex() {
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	spot = VERTEX;
}

void fragment() {
	float hidden = clamp(UV2.x, 0.0, 1.0);
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint;
	vec3 wn = normalize(world_normal);
	if (rich) {
		// Wrinkles run around the limbs of an elephant like rings, so they are wide and low.
		vec3 w = abs(normalize(cross(dFdx(spot), dFdy(spot)) + vec3(0.00001)));
		w /= w.x + w.y + w.z;
		vec4 skin = texture(noise_tex, spot.zy * vec2(1.1, 3.4)) * w.x + texture(noise_tex, spot.xz * 1.9) * w.y
				+ texture(noise_tex, spot.xy * vec2(1.1, 3.4)) * w.z;
		float px = max(length(dFdx(spot)), length(dFdy(spot)));
		float high = skin.r * 0.05 + skin.g * 0.016;
		NORMAL = bumped(NORMAL, VERTEX, dFdx(high), dFdy(high), (1.0 - 0.75 * metal) * smoothstep(0.06, 0.02, px));
		c *= 0.80 + 0.40 * mix(skin.g, 0.5, metal);
	}
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = surface_shade(c, hidden) * (1.0 + 0.12 * wn.y);
	AO = 1.0 - 0.85 * hidden;
	AO_LIGHT_AFFECT = 0.45;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.45;
	body = vec4(0.0, 0.0, clamp(UV2.y, 0.0, 1.0) * (1.0 - metal) * 0.6, 0.18);
	strand = 0.5;
	EMISSION = c * (0.08 * (1.0 - hidden) + glow) + rim_color * pow(f, 3.0) * rim * 1.3 * (0.25 + 0.9 * clamp(dot(wn, rim_from), 0.0, 1.0)) * (0.22 + c) * (1.0 - 0.8 * hidden);
	if (sheen > 0.0) {
		float band = abs(fract((spot.x + spot.y) * 0.9 + dot(NORMAL, VIEW) * 0.8 - TIME * 0.22) - 0.5);
		EMISSION += c * sheen * (0.35 + 1.5 * smoothstep(0.16, 0.0, band) + 0.7 * smoothstep(0.03, 0.0, abs(band - 0.24)));
	}
}
