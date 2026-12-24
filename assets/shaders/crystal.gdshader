// Faceted glowing crystal: dark core, bright silhouette, drifting inner light.
shader_type spatial;

uniform vec3 tint : source_color = vec3(0.45, 0.85, 1.0);
uniform float energy = 1.4;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 abyss_color : source_color = vec3(0.07, 0.17, 0.27);
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float f = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float vein = texture(noise_tex, wpos.xy * 0.35 + wpos.zz * 0.2 + vec2(0.0, -TIME * 0.05)).g;
	vec3 c = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * tint;
	float deep = smoothstep(-4.0, -34.0, wpos.y);
	ALBEDO = c * 0.55 * (1.0 - deep);
	EMISSION = c * energy * (0.22 + 0.5 * pow(vein, 2.0) * 1.8 + 1.1 * pow(1.0 - f, 2.5)) * (1.0 - deep * 0.8) + abyss_color * deep * 0.5;
	ROUGHNESS = 0.12;
	SPECULAR = 0.8;
}
