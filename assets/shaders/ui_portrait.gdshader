// Round portrait with a gold rim, a ring for experience and a grey state while dead.
shader_type canvas_item;

uniform float diameter = 90.0;
uniform float ring = 6.0;        // Width of the experience ring, 0 hides it.
uniform float xp = 0.0;
uniform float grey = 0.0;
uniform vec4 rim : source_color = vec4(0.83, 0.64, 0.31, 1.0);
uniform vec4 xp_color : source_color = vec4(0.62, 0.42, 1.0, 1.0);

varying float fade;

void vertex() {
	fade = COLOR.a;
}

void fragment() {
	vec2 p = (UV - 0.5) * diameter;
	float r = length(p);
	float outer = diameter * 0.5 - 1.0;
	float face = outer - 2.5 - (ring > 0.0 ? ring + 2.0 : 0.0);
	vec3 c = texture(TEXTURE, p / (face * 2.0) + 0.5, -0.7).rgb;
	c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))) * vec3(0.42, 0.46, 0.56), grey);
	c *= 1.0 - 0.55 * smoothstep(face - min(9.0, face * 0.3), face, r);
	float shine = 0.72 - 0.50 * (p.y / max(r, 0.001)) - 0.12 * (p.x / max(r, 0.001));
	if (ring > 0.0) {
		float turn = fract(atan(p.x, -p.y) / TAU + 1.0);
		float middle = face + 2.0 + ring * 0.5;
		vec3 band = vec3(0.02, 0.025, 0.05);
		float glow = 1.0 - 0.6 * smoothstep(0.0, ring * 0.5, abs(r - middle));
		band = mix(band, xp_color.rgb * (0.75 + 0.75 * glow), step(turn, xp));
		band += xp_color.rgb * smoothstep(0.02, 0.0, abs(turn - xp)) * step(0.002, xp);
		c = mix(c, band, smoothstep(face + 1.2, face + 2.0, r));
	}
	float line = max(1.0 - smoothstep(0.7, 1.5, abs(r - face - 0.5)), smoothstep(outer - 2.6, outer - 1.8, r));
	c = mix(c, rim.rgb * shine, line);
	COLOR = vec4(c, clamp(outer + 0.5 - r, 0.0, 1.0) * fade);
}
