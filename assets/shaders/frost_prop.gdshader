// Shared material for the Blender-made kit: vertex colours, triplanar rock detail, settled snow
// on upward faces and a depth fade into the abyss below the bridge.
shader_type spatial;

uniform sampler2D detail_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 snow_color : source_color = vec3(0.70, 0.79, 0.92);
uniform vec3 abyss_color : source_color = vec3(0.07, 0.17, 0.27);
uniform float detail_scale = 0.32;
uniform float detail_strength = 0.75;
uniform float snow = 1.0;
uniform float metal = 0.0;
uniform float rough = 0.88;
uniform float rim = 0.25;
// A painting of their own (tools/paint_hero.py towers), used as in champion.gdshader: half grey changes nothing, alpha 0 = not painted.
uniform sampler2D own_tex : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform float own = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying vec2 own_uv;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize(mat3(MODEL_MATRIX) * NORMAL);
	own_uv = CUSTOM0.xy;
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = wpos * detail_scale;
	vec3 dx = texture(detail_tex, p.zy).rgb;
	vec3 dy = texture(detail_tex, p.xz).rgb;
	vec3 dz = texture(detail_tex, p.xy).rgb;
	float lum = dx.b * w.x + dy.b * w.y + dz.b * w.z;
	vec3 bump = vec3(0.0, dx.g - 0.5, dx.r - 0.5) * w.x + vec3(dy.r - 0.5, 0.0, dy.g - 0.5) * w.y + vec3(dz.r - 0.5, dz.g - 0.5, 0.0) * w.z;
	vec3 plain = COLOR.rgb;
	float covered = 0.0;
	float painted_light = 1.0;
	if (own > 0.0) {
		vec4 painting = texture(own_tex, own_uv);
		covered = own * painting.a;
		vec3 change = 2.0 * painting.rgb;
		plain = mix(plain, (plain + 0.06) * change - 0.06, covered);
		painted_light = mix(1.0, clamp(dot(change, vec3(0.299, 0.587, 0.114)), 0.45, 1.25), covered);
	}
	vec3 nn = normalize(n + bump * detail_strength * 1.6 * (1.0 - 0.7 * covered));

	vec3 base = pow(max(plain, vec3(0.0)), vec3(2.2)) * tint * mix(1.0, 0.45 + 1.1 * lum, detail_strength * (1.0 - 0.75 * covered));
	float drift = texture(noise_tex, wpos.xz * 0.13).g;
	float s = smoothstep(0.80, 1.02, nn.y * 0.5 + n.y * 0.5 + (drift - 0.5) * 1.1) * snow;
	float hidden = clamp(UV2.x, 0.0, 1.0);  // Measured by tools/blender/bake_shade.py.
	s *= (1.0 - 0.7 * hidden) * (1.0 - 0.6 * covered);  // Snow would bury the painting: a thin cover is left, and it takes its light and shade.
	base = mix(base, snow_color * (0.82 + 0.25 * lum) * painted_light, s);
	base *= mix(vec3(1.0), 0.28 + 0.4 * sqrt(base), hidden);
	AO = 1.0 - 0.85 * hidden;
	AO_LIGHT_AFFECT = 0.4;

	float deep = smoothstep(-1.5, -30.0, wpos.y);
	ALBEDO = base * (1.0 - deep);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = abyss_color * deep * 0.9 + vec3(0.35, 0.62, 1.0) * fres * rim * (1.0 - deep);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
	ROUGHNESS = mix(rough, 0.65, s);
	METALLIC = metal * (1.0 - s);
	SPECULAR = 0.4;
}
