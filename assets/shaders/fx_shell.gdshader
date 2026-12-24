// Additive shells: hexagon shield bubble, spirit bodies and afterimages, walls of light, crystal facets.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
// 0 = bubble, 1 = spirit body, 2 = wall (open cylinder), 3 = crystal facets
uniform int mode = 0;
uniform float fade = 1.0;
uniform float hit = 0.0;
// Half the opening angle of a wall around -Z in radians, 0 = all around.
uniform float cone = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float f = clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	f *= f;
	vec3 c = tint;
	float v = 0.0;
	if (mode == 0) {
		vec3 n = normalize(local + vec3(0.0, 0.0001, 0.0));
		vec2 q = n.xz / (1.15 + abs(n.y)) * 6.5;
		vec2 s = vec2(1.0, 1.7320508);
		vec2 h1 = mod(q, s) - s * 0.5;
		vec2 h2 = mod(q - s * 0.5, s) - s * 0.5;
		vec2 g = abs(dot(h1, h1) < dot(h2, h2) ? h1 : h2);
		float edge = smoothstep(0.40, 0.49, max(dot(g, s * 0.5), g.x));
		float sweep = smoothstep(0.22, 0.0, abs(fract(n.y * 0.5 - TIME * 0.45) - 0.5));
		v = f * 0.62 + edge * (0.05 + 0.24 * sweep + hit * 0.8) + 0.015 + hit * 0.18;
		c = mix(tint, vec3(1.0), 0.25 * f + 0.4 * hit);
	} else if (mode == 1) {
		float n = texture(noise_tex, local.zy * 0.55 + vec2(TIME * 0.8, -TIME * 0.5)).g;
		v = f * 0.95 + 0.10 + 0.34 * smoothstep(0.45, 0.80, n);
		c = mix(tint * tint, vec3(1.0), f * 0.16);
	} else if (mode == 2) {
		float n = texture(noise_tex, vec2(UV.x * 5.0, UV.y * 0.30 + TIME * 0.8)).g;
		float up = clamp(UV.y, 0.0, 1.0);
		v = up * up * (0.25 + 1.5 * smoothstep(0.38, 0.78, n)) + smoothstep(0.90, 1.0, up) * 0.8;
		c = mix(tint, vec3(1.0), 0.25 * up * up);
		if (cone > 0.0) {
			v *= smoothstep(cone, cone - 0.12, abs(atan(local.x, -local.z)));
		}
	} else {
		vec3 fn = normalize(cross(dFdx(local), dFdy(local)) + vec3(0.000001));
		float sparkle = 0.5 + 0.5 * sin(dot(fn, vec3(9.1, 14.7, 11.3)) + TIME * 1.6);
		vec3 rainbow = 0.5 + 0.5 * cos(TAU * (sparkle * 0.7 + vec3(0.0, 0.33, 0.67)));
		c = mix(tint, rainbow, 0.40);
		v = f * 0.9 + 0.07 + 0.45 * sparkle * sparkle * sparkle * sparkle + hit * 0.4;
	}
	ALBEDO = c * v * fade;
}
