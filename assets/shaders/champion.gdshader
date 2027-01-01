// Minions, pets and everything alive that is not a hero: painted vertex colours under the same light as the heroes.
// The rim lives here because hit flashes replace material_overlay.
shader_type spatial;

#include "res://assets/shaders/living.gdshaderinc"

uniform sampler2D paint_tex : filter_linear_mipmap, repeat_enable;  // Painted hide or cloth: RG slope, B brightness (tools/make_surface_art.py).
uniform float paint_scale = 1.0;  // Repeats per metre.
uniform float paint = 1.0;
uniform bool painted = true;  // Off for what is made of light or glass.
// A painting of their own (tools/paint_hero.py units), used as in hero.gdshader: half grey changes nothing, alpha 0 = not painted.
uniform sampler2D own_tex : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float own = 0.0;
uniform float far_paint = 1.0;  // Small on the screen the light and shade of the painting grow stronger.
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
varying vec3 shape;
varying vec2 own_uv;

void vertex() {
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	spot = VERTEX;
	shape = NORMAL;
	own_uv = CUSTOM0.xy;
}

void fragment() {
	float hidden = clamp(UV2.x, 0.0, 1.0);
	vec3 plain = COLOR.rgb;
	float covered = 0.0;
	if (own > 0.0) {
		vec4 painting = texture(own_tex, own_uv);
		covered = own * painting.a;
		vec3 change = 2.0 * painting.rgb;
		float small = smoothstep(0.004, 0.010, length(fwidth(spot)) * 0.7);
		change *= pow(max(dot(change, vec3(0.299, 0.587, 0.114)), 0.3), far_paint * small);
		plain = mix(plain, (plain + 0.06) * change - 0.06, covered);
	}
	vec3 c = pow(max(plain, vec3(0.0)), vec3(2.2)) * tint;
	vec3 wn = normalize(world_normal);
	if (painted) {
		// Seen from three sides and measured on the body, so it moves with the body.
		vec3 n = normalize(shape);
		vec3 w = pow(abs(n), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec3 p = spot * paint_scale;
		vec3 dx = texture(paint_tex, p.zy).rgb;
		vec3 dy = texture(paint_tex, p.xz).rgb;
		vec3 dz = texture(paint_tex, p.xy).rgb;
		vec3 tilt = vec3(0.0, dx.g - 0.5, dx.r - 0.5) * w.x + vec3(dy.r - 0.5, 0.0, dy.g - 0.5) * w.y + vec3(dz.r - 0.5, dz.g - 0.5, 0.0) * w.z;
		float side = dot(NORMAL, normalize((VIEW_MATRIX * vec4(world_normal, 0.0)).xyz)) < 0.0 ? -1.0 : 1.0;
		NORMAL = normalize(NORMAL + side * (VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * tilt, 0.0)).xyz * paint * (1.0 - 0.5 * metal) * (1.0 - 0.7 * covered));
		c *= 1.0 + (dx.b * w.x + dy.b * w.y + dz.b * w.z - 0.5) * 1.7 * paint * (1.0 - covered);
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
