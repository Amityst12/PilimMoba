// Champion / minion surface: painted vertex colours, soft wrapped light and a cool rim so silhouettes
// stand out from the dark bridge. The rim lives here because hit flashes replace material_overlay.
shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform float metal = 0.0;
uniform float rough = 0.75;
uniform float rim = 0.55;
uniform float glow = 0.0;
uniform float sheen = 0.0;  // Bands of light sliding over a mirror.
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 rim_color : source_color = vec3(0.62, 0.80, 1.0);
varying float up;
varying vec3 spot;

void vertex() {
	up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	spot = VERTEX;
}

void fragment() {
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint;
	float f = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = c * (1.0 + 0.18 * up);
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.45;
	EMISSION = c * (0.10 + glow) + rim_color * pow(f, 3.0) * rim * (0.35 + 0.65 * clamp(up + 0.4, 0.0, 1.0)) * (0.25 + c);
	if (sheen > 0.0) {
		float band = abs(fract((spot.x + spot.y) * 0.9 + dot(NORMAL, VIEW) * 0.8 - TIME * 0.22) - 0.5);
		EMISSION += c * sheen * (0.35 + 1.5 * smoothstep(0.16, 0.0, band) + 0.7 * smoothstep(0.03, 0.0, abs(band - 0.24)));
	}
}
