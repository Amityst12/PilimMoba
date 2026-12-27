// Faceted glowing crystal: one looks into it, the sun shines through it, and its outline is bright.
shader_type spatial;

uniform vec3 tint : source_color = vec3(0.45, 0.85, 1.0);
uniform float energy = 1.4;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 abyss_color : source_color = vec3(0.07, 0.17, 0.27);
varying vec3 wpos;
varying vec3 clear;  // The colour of the light that comes out at the other side.

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// A pattern that fills the body of the crystal instead of lying on its surface.
float inside(vec3 at) {
	return texture(noise_tex, at.xy * 0.35 + at.zz * 0.2 + vec2(0.0, -TIME * 0.05)).g;
}

void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	// Every face bends the look another way, so the inside breaks up along the edges.
	vec3 into = mat3(INV_VIEW_MATRIX) * refract(-VIEW, NORMAL, 0.72);
	float front = inside(wpos + into * 0.25);
	float back = inside(wpos + into * 0.9 + 3.7);
	float crack = 1.0 - smoothstep(0.0, 0.07, texture(noise_tex, (wpos.xy + wpos.zz * 0.6 + into.xz * 0.5) * 0.42).a);
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint;
	float deep = smoothstep(-4.0, -34.0, wpos.y);
	ALBEDO = c * mix(0.26, 0.56, front) * (1.0 - deep);
	float glow = 0.06 + 0.62 * front * front + 0.55 * back * back * back + 0.22 * crack + 0.95 * pow(1.0 - f, 2.5);
	EMISSION = c * energy * glow * (1.0 - deep * 0.8) + abyss_color * deep * 0.5;
	clear = c * c * (1.0 - deep) * (0.4 + 0.9 * back);  // Twice through the body: a richer colour.
	ROUGHNESS = 0.10;
	SPECULAR = 0.9;
}

void light() {
	vec3 power = LIGHT_COLOR * ATTENUATION;
	float lit = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += lit * power / PI;
	// What falls on the far side comes out here, brightest where one looks towards the light.
	float through = clamp(dot(VIEW, -normalize(LIGHT + NORMAL * 0.45)) * 0.6 + 0.45, 0.0, 1.0);
	DIFFUSE_LIGHT += clear * through * through * 0.8 * power / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, h), 0.0, 1.0), 180.0) * 2.0 * lit * power;
}
